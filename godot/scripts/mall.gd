extends Node3D
class_name Mall
## M6: Al Basateen Mall's car park (mission 8 "Precision"): a big surface car park beside the avenue, a row of nose-in
## bays in front of the mall (one free bay marked with a yellow P = the target) and a parallel space between two parked
## cars at a planter kerb. The car park is open ground (no fines, no kerb walls); parked cars, the planter and the mall
## are solids. Numbers: data/missions.json "mall". Local frame like the press: x = metres RIGHT of the kerb (outward),
## y = metres AHEAD along the road from `at`.

var world: World
var D: Dictionary
var e: Dictionary = {}
var dir := 1
var at := 110.0
var heading := 0.0
var K := Vector2.ZERO        # kerb point (world) at `at`
var hw := 13.85
var bounds := Rect2()        # world box (kept free of ordinary buildings)
var solids: Array = []       # the parked cars + planter + mall (world.solids entries, "pal" boxes)
var parked: Array = []       # parked car poses {x, y, a} (world)
var tris := 0

func setup(w: World, place: Dictionary, data: Dictionary) -> void:
	world = w; D = data
	var net := w.net
	var ri := int(place.road)
	if ri < 0 or ri >= net.edges.size():
		return
	e = net.edges[ri]
	dir = int(place.get("dir", 1))
	var L: float = e.len
	at = clampf(float(D.get("at", 110.0)) if dir > 0 else L - float(D.get("at", 110.0)), 50.0, L - 50.0)
	hw = float(e.hw)
	heading = Net.hd_dir(e, at, dir)
	K = Net.at_dir(e, at, dir, hw)
	var B: Array = D.building
	var lot: Array = D.lot
	var pts := [W(0.0, float(lot[2])), W(float(B[1]), float(lot[2])), W(float(B[1]), float(lot[3])), W(0.0, float(lot[3]))]
	bounds = Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		bounds = bounds.expand(p)
	_solids()

## local (right, ahead) -> world
func W(rx: float, ay: float) -> Vector2:
	return K + G.RT(heading) * rx + G.F(heading) * ay

## world -> local (right, ahead)
func Lc(p: Vector2) -> Vector2:
	var q := p - K
	return Vector2(q.dot(G.RT(heading)), q.dot(G.F(heading)))

## inside the car park (open ground: no fines, no kerb walls) — also the driveway strip across the pavement
func in_lot(x: float, y: float) -> bool:
	if e.is_empty():
		return false
	var q := Lc(Vector2(x, y))
	var lot: Array = D.lot
	return q.x > 0.15 and q.x < float(lot[1]) and q.y > float(lot[2]) and q.y < float(lot[3])

## the road spot in front of the driveway (GPS target): {e, dir, s}
func entry_target() -> Dictionary:
	return {"e": e, "dir": dir, "s": at + (float(D.entry) - 6.0) * dir}

# ---------------------------------------------------------------- bays
func bay(i: int) -> Dictionary:
	## nose-in bay i: centre (world), heading into the bay (towards the mall), half width / half depth
	var b: Dictionary = D.bays
	var c := Vector2(float(b.x0) + float(b.depth) / 2.0, float(b.y0) + float(b.w) * (i + 0.5))
	return {"c": W(c.x, c.y), "lc": c, "a": heading + PI / 2.0, "hw": float(b.w) / 2.0, "hd": float(b.depth) / 2.0}

func target_bay() -> Dictionary:
	return bay(int(D.bays.target))

## the parallel space: target centre (car 0.25 m off the kerb), heading = the road's way (kerb on the car's right)
func par_target() -> Dictionary:
	var p: Dictionary = D.par
	var cy := (float(p.rearY) + float(p.frontY)) / 2.0
	var cx := float(p.kerbX) - 0.95 - 0.25
	return {"c": W(cx, cy), "lc": Vector2(cx, cy), "a": heading}

func _solids() -> void:
	solids.clear(); parked.clear()
	var b: Dictionary = D.bays
	for i in b.parked:
		var bb := bay(int(i))
		parked.append({"x": bb.c.x, "y": bb.c.y, "a": bb.a})
	var p: Dictionary = D.par
	for yy in [float(p.rearY), float(p.frontY)]:
		var c := W(float(p.kerbX) - 1.2, yy)
		parked.append({"x": c.x, "y": c.y, "a": heading})
	# #17: every box is turned exactly like the thing it stands for (they used to be upright boxes: on the real map's
	# slanted street the parked cars, planter and mall were hit metres away from where they are drawn, or missed)
	for q in parked:
		solids.append({"x": q.x, "y": q.y, "a": float(q.a), "w": 1.85, "d": 4.6, "pal": true, "draw": false, "what": "You hit a parked car", "mall": true, "h": 1.5})
	var isl: Array = p.island
	var ic := W((float(isl[0]) + float(isl[1])) / 2.0, (float(isl[2]) + float(isl[3])) / 2.0)
	var iw := float(isl[1]) - float(isl[0]); var ih := float(isl[3]) - float(isl[2])
	solids.append({"x": ic.x, "y": ic.y, "a": heading, "w": iw, "d": ih, "pal": true, "draw": false, "what": "You hit the planter kerb", "mall": true, "h": 0.5})
	var B: Array = D.building
	var bc := W((float(B[0]) + float(B[1])) / 2.0, (float(B[2]) + float(B[3])) / 2.0)
	var bw := float(B[1]) - float(B[0]); var bh := float(B[3]) - float(B[2])
	solids.append({"x": bc.x, "y": bc.y, "a": heading, "w": bw, "d": bh, "pal": true, "draw": false, "what": "You hit the mall", "mall": true})

## how a car stands in the target bay: {inside, ang (deg), off (m from the bay centre line)}
func bay_check(x: float, y: float, a: float) -> Dictionary:
	var t := target_bay()
	var f := G.F(float(t.a)); var r := G.RT(float(t.a))
	var c := Vector2(x, y)
	var cf := G.F(a); var cr := G.RT(a)
	var inside := true
	for k in [[2.3, 0.95], [2.3, -0.95], [-2.3, 0.95], [-2.3, -0.95]]:
		var w: Vector2 = c + cf * float(k[0]) + cr * float(k[1]) - t.c
		if absf(w.dot(r)) > float(t.hw) + 0.05 or absf(w.dot(f)) > float(t.hd) + 0.35:
			inside = false
	var ang := rad_to_deg(absf(G.wrapA(a - float(t.a))))
	return {"inside": inside, "ang": ang, "off": absf((c - t.c).dot(r)), "dist": c.distance_to(t.c)}

## how a car stands in the parallel space: {inside, ang, gap (m from the kerb), on_kerb}
func par_check(x: float, y: float, a: float) -> Dictionary:
	var p: Dictionary = D.par
	var q := Lc(Vector2(x, y))
	var la := G.wrapA(a - heading)
	var ang := rad_to_deg(absf(la))
	var cf := Vector2(sin(la), cos(la)); var cr := Vector2(cos(la), -sin(la))
	var front := q.y + absf(cf.y) * 2.3
	var rear := q.y - absf(cf.y) * 2.3
	var right_x := -1e9
	for k in [[2.3, 0.95], [-2.3, 0.95], [2.3, -0.95], [-2.3, -0.95]]:
		var w: Vector2 = q + cf * float(k[0]) + cr * float(k[1])
		right_x = maxf(right_x, w.x)
	var kx := float(p.kerbX)
	var inside := front < float(p.frontY) - 2.3 + 0.05 and rear > float(p.rearY) + 2.3 - 0.05
	return {"inside": inside, "ang": ang, "gap": kx - right_x, "on_kerb": right_x > kx - 0.02, "dist": q.distance_to(par_target().lc)}

# ---------------------------------------------------------------- meshes
func build_meshes() -> void:
	if e.is_empty():
		return
	var nd := Node3D.new(); nd.name = "MallFrame"
	nd.position = G.v3(K.x, K.y)
	nd.rotation.y = -heading
	add_child(nd)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # flat paint is wound either way
	var S := Palace.PB.new()
	var lot: Array = D.lot
	var B: Array = D.building
	var x0 := float(lot[0]); var x1 := float(lot[1]); var y0 := float(lot[2]); var y1 := float(lot[3])
	var ASPH := Color8(58, 60, 64); var WHITE := Color(0.95, 0.95, 0.92); var YEL := Color8(240, 196, 40)
	var walk := Net.walk_w(e.type)
	# driveway across the pavement + the car park asphalt (a little above the pavement so it shows)
	var ent := float(D.entry)
	S.rect(Rect2(0.0, ent - 5.5, x0 + 0.1, 11.0), 0.2, ASPH)
	S.rect(Rect2(0.0, y1 - 11.0, x0 + 0.1, 11.0), 0.2, ASPH)
	S.rect(Rect2(x0, y0, x1 - x0 + 2.0, y1 - y0), 0.205, ASPH)
	# kerb + planting strip between the pavement and the car park (except the two driveways)
	for seg in [[y0, ent - 5.5], [ent + 5.5, y1 - 11.0]]:
		S.box(Rect2(walk - 0.2, float(seg[0]), x0 - walk + 0.2, float(seg[1]) - float(seg[0])), 0.0, 0.32, Color8(150, 150, 140), Color8(92, 130, 70))
	# nose-in bays: white lines, the target with a yellow box + P, a wheel stop at the head of each bay
	var b: Dictionary = D.bays
	var bx0 := float(b.x0); var bd := float(b.depth); var bw := float(b.w)
	for i in int(b.n) + 1:
		var yy := float(b.y0) + bw * i
		S.rect(Rect2(bx0, yy - 0.06, bd, 0.12), 0.215, WHITE)
	S.rect(Rect2(bx0 - 0.06, float(b.y0), 0.12, bw * int(b.n)), 0.215, WHITE)
	var tb: Vector2 = target_bay().lc
	S.rect(Rect2(tb.x - bd / 2.0 + 0.25, tb.y - bw / 2.0 + 0.25, bd - 0.5, 0.12), 0.217, YEL)
	S.rect(Rect2(tb.x - bd / 2.0 + 0.25, tb.y + bw / 2.0 - 0.37, bd - 0.5, 0.12), 0.217, YEL)
	S.rect(Rect2(tb.x - bd / 2.0 + 0.25, tb.y - bw / 2.0 + 0.25, 0.12, bw - 0.5), 0.217, YEL)
	for i in int(b.n):
		var yy := float(b.y0) + bw * (i + 0.5)
		S.box(Rect2(bx0 + bd - 0.7, yy - 0.8, 0.25, 1.6), 0.2, 0.32, Color8(230, 200, 60))
	# arrows on the aisle: one way, in at the first driveway
	for yy in [-28.0, -8.0, 12.0]:
		S.flat([Vector2(16.0, yy), Vector2(17.2, yy), Vector2(17.2, yy + 3.0), Vector2(18.0, yy + 3.0), Vector2(16.6, yy + 4.8), Vector2(15.2, yy + 3.0), Vector2(16.0, yy + 3.0)], 0.217, WHITE)
	# the planter island with its kerb (the parallel space is along its west face)
	var p: Dictionary = D.par
	var isl: Array = p.island
	S.box(Rect2(float(isl[0]), float(isl[2]), float(isl[1]) - float(isl[0]), float(isl[3]) - float(isl[2])), 0.2, 0.42, Color8(170, 168, 160), Color8(84, 124, 64))
	for k in 3:
		var py := float(isl[2]) + 4.0 + k * 8.0
		S.cyl(float(isl[0]) + 5.0, py, 0.22, 0.42, 4.2, 6, Color8(120, 90, 60))
		S.cyl(float(isl[0]) + 5.0, py, 1.6, 4.0, 4.9, 8, Color8(70, 120, 60))
	var px := float(p.kerbX) - 2.2
	S.rect(Rect2(px - 0.06, float(p.rearY) - 3.5, 0.12, float(p.frontY) - float(p.rearY) + 7.0), 0.215, WHITE)
	var pc: Vector2 = par_target().lc
	S.rect(Rect2(px + 0.3, pc.y - 0.06, 1.5, 0.12), 0.217, YEL)
	# the mall: long two-storey block, glass front, a canopy, the name
	var bx := float(B[0]); var bx1 := float(B[1]); var by0 := float(B[2]); var by1 := float(B[3])
	var CREAM := Color8(226, 214, 190)
	S.box(Rect2(bx, by0, bx1 - bx, by1 - by0), 0.0, 13.0, CREAM, Color8(200, 190, 170))
	S.box(Rect2(bx - 0.06, by0 + 3.0, 0.06, by1 - by0 - 6.0), 0.3, 9.6, Color8(40, 58, 70))
	for yy in range(int(by0) + 6, int(by1) - 4, 6):
		S.box(Rect2(bx - 0.25, float(yy) - 0.15, 0.25, 0.3), 0.0, 10.0, CREAM)
	S.box(Rect2(bx - 4.0, -9.0, 4.0, 18.0), 4.2, 4.6, Color8(240, 240, 236))
	S.box(Rect2(bx - 1.2, -14.0, 1.2, 28.0), 10.6, 13.6, Color8(30, 110, 70))
	var mi := S.mesh(mat)
	mi.visibility_range_end = 900.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nd.add_child(mi)
	tris += S.tris
	var arb: Font = load("res://fonts/NotoSansArabic-Bold.woff2") if ResourceLoader.exists("res://fonts/NotoSansArabic-Bold.woff2") else null
	var lab := func(txt: String, pos: Vector3, size: int, col: Color, font: Font, rot := -PI / 2) -> void:
		var l := Label3D.new(); l.text = txt; l.font_size = size; l.pixel_size = 0.01; l.modulate = col
		l.position = pos; l.rotation.y = rot; l.double_sided = false; l.visibility_range_end = 700.0
		if font:
			l.font = font
		nd.add_child(l)
	lab.call("AL BASATEEN MALL", Vector3(bx - 1.25, 12.6, 0.0), 170, Color(1, 1, 1), null)
	lab.call("البساتين مول", Vector3(bx - 1.25, 11.3, 0.0), 120, Color(1, 0.86, 0.4), arb)
	lab.call("P", Vector3(tb.x - 1.2, 0.23, -tb.y), 150, Color8(240, 196, 40), null)
	var flat_p: Label3D = nd.get_child(nd.get_child_count() - 1)
	flat_p.rotation = Vector3(-PI / 2, -PI / 2, 0)
	lab.call("MALL PARKING  ·  مواقف المول", Vector3(1.0, 2.6, -ent), 40, Color(1, 1, 1), arb)
	# the parked cars (same family sedan look as the courtyard's parked cars)
	var paints := [Color(0.92, 0.92, 0.9), Color(0.55, 0.57, 0.6), Color(0.12, 0.2, 0.38), Color(0.62, 0.1, 0.1), Color(0.08, 0.08, 0.09)]
	var k := 0
	var tpl: Node3D = null   # g26: one car is built, the others are copies sharing its meshes (was one build each)
	for q in parked:
		var car: Node3D
		if tpl == null:
			var pcar := PlayerCar.new()
			add_child(pcar)
			car = pcar
			pcar.setup(G.car("sedan"), Color.WHITE, "auto", true)
			tpl = car
		else:
			car = tpl.duplicate(Node.DUPLICATE_GROUPS)
			add_child(car)
		var body: MeshInstance3D = car.get_node_or_null("Body/BodyMesh")
		if body and body.mesh:
			for si in body.mesh.get_surface_count():
				if body.mesh.surface_get_material(si) == CarFX.body():
					var bm := CarFX.car_body(); bm.set_shader_parameter("paint", paints[k % paints.size()])
					body.set_surface_override_material(si, bm)
		car.position = G.v3(float(q.x), float(q.y))
		car.rotation.y = -float(q.a)
		for c in car.find_children("*", "GeometryInstance3D", true, false):
			(c as GeometryInstance3D).visibility_range_end = 150.0   # g25: was 260 (each parked car ~4k triangles)
		k += 1
