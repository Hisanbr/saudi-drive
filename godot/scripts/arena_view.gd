extends Node3D
class_name ArenaView
## M5: draws the courtyard arena (Arena is logic only): paint (one static mesh), cones + the current layout's lines
## (one mesh, rebuilt only when the layout changes or a cone falls), ground labels, the practice board, the little
## street's traffic light and pedestrian, and three parked cars (sedan models shared with the traffic look).
## Budget: ~3k triangles, ~6 draws + 3 cars + 12 labels.

var ar: Arena
var P: Palace
var mat: StandardMaterial3D
var dyn: MeshInstance3D
var lamps := {}          # "red" / "amber" / "green" -> StandardMaterial3D
var ped: Node3D
var cars: Array = []     # PlayerCar per parked car
var _light := ""
const WHITE := Color(0.95, 0.95, 0.92)
const YELLOW := Color(0.96, 0.78, 0.18)
const ORANGE := Color(1.0, 0.42, 0.05)
const DARK := Color(0.16, 0.16, 0.17)
const RED := Color(0.78, 0.1, 0.08)

func setup(arena: Arena, palace: Palace, font: Font = null) -> void:
	ar = arena; P = palace
	mat = StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # flat paint is wound either way
	var st := _static_paint()
	add_child(st)
	dyn = MeshInstance3D.new(); dyn.name = "ArenaDyn"; add_child(dyn)
	_labels(font)
	_light_build()
	_ped_build()
	_cars_build()
	ar.changed.connect(rebuild)
	rebuild()

func _mi(B: Palace.PB, nm: String) -> MeshInstance3D:
	var mi := B.mesh(mat); mi.name = nm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 450.0
	return mi

func L(x: float, y: float) -> Vector2:
	return P.L(x, y)

func R(x0: float, y0: float, x1: float, y1: float) -> Rect2:
	## local corners -> world rect
	return P.LR(Rect2(minf(x0, x1), minf(y0, y1), absf(x1 - x0), absf(y1 - y0)))

func outline(B: Palace.PB, x0: float, y0: float, x1: float, y1: float, col: Color, w := 0.15, h := 0.065) -> void:
	B.rect(R(x0, y0, x1, y0 + w), h, col); B.rect(R(x0, y1 - w, x1, y1), h, col)
	B.rect(R(x0, y0, x0 + w, y1), h, col); B.rect(R(x1 - w, y0, x1, y1), h, col)

func seg(B: Palace.PB, a: Vector2, b: Vector2, w: float, col: Color, h := 0.065) -> void:
	## a painted strip between two local points
	var d := (b - a).normalized(); var n := Vector2(-d.y, d.x) * w / 2.0
	B.flat([P.O + a + n, P.O + a - n, P.O + b - n, P.O + b + n], h, col)

func poly_outline(B: Palace.PB, pts: Array, col: Color, w := 0.15) -> void:
	for i in pts.size():
		seg(B, pts[i], pts[(i + 1) % pts.size()], w, col)

# ---------------------------------------------------------------- static paint
func _static_paint() -> MeshInstance3D:
	var B := Palace.PB.new()
	var D: Dictionary = ar.D
	# the practice board's stop box (inside the arena gate)
	var b: Dictionary = D.board
	outline(B, float(b.x0), float(b.y0), float(b.x1), float(b.y1), YELLOW, 0.2)
	for i in 4:   # "stop" hatching
		seg(B, Vector2(float(b.x0) + 1.5 + i * 2.2, float(b.y0) + 0.6), Vector2(float(b.x0) + 2.6 + i * 2.2, float(b.y0) + 1.6), 0.25, YELLOW)
	# the practice board itself: a post + a dark panel facing north-west (the label is a Label3D)
	var bp := L(85.0, -45.0)
	B.box(Rect2(bp.x - 0.08, bp.y - 0.08, 0.16, 0.16), 0.0, 2.1, Color(0.3, 0.3, 0.32))
	B.box(Rect2(bp.x - 1.7, bp.y - 0.06, 3.4, 0.12), 1.3, 2.5, DARK)
	# 2 · the reversing lane: south box (start, yellow) + north box (finish, white)
	var rv: Dictionary = ar.ex("reverse").lane
	outline(B, float(rv.x) - 1.5, float(rv.yS) - 2.6, float(rv.x) + 1.5, float(rv.yS) + 2.6, WHITE, 0.12)   # #22: gold only while it is yours
	outline(B, float(rv.x) - 1.5, float(rv.yN) - float(rv.box), float(rv.x) + 1.5, float(rv.yN) + float(rv.box), WHITE)
	# 3 · slalom: a dashed entry line
	var sl: Dictionary = ar.ex("slalom").line
	for i in 4:
		B.rect(R(float(sl.x) - 4.0 + i * 2.2, float(sl.y0) + 5.9, float(sl.x) - 3.0 + i * 2.2, float(sl.y0) + 6.1), 0.065, WHITE)
	# 6 · bay row (straight) and 7 · angled bays
	var r: Dictionary = ar.ex("bay").row
	B.rect(R(float(r.x0), float(r.yBack), float(r.x0) + float(r.count) * float(r.w), float(r.yBack) + 0.15), 0.065, WHITE)
	for i in int(r.count) + 1:
		var x := float(r.x0) + i * float(r.w)
		B.rect(R(x - 0.075, float(r.yBack), x + 0.075, float(r.yBack) + float(r.depth)), 0.065, WHITE)
	var ra: Dictionary = ar.ex("angled").row
	for i in int(ra.count):
		poly_outline(B, _bay_poly(ar.bay_of("angled", i)), WHITE, 0.13)
	# 8 · parallel parking: raised kerb (red / white blocks) + the gap's outline on the ground
	var k: Dictionary = ar.ex("parallel").kerb
	var y := float(k.y0)
	var red := true
	while y > float(k.y1):
		B.box(R(float(k.x) - 0.3, y - 1.0, float(k.x), y), 0.04, 0.16, RED if red else WHITE)
		red = not red
		y -= 1.0
	# the little street (situations): darker asphalt, edge lines, the stop line, the zebra, the start box, a parking bay
	var s: Dictionary = D.street
	var x0 := float(s.x0); var x1 := float(s.x1)
	B.rect(R(x0, float(s.y1), x1, float(s.y0)), 0.05, Color(0.2, 0.2, 0.21))
	for xx in [x0 + 0.1, x1 - 0.1]:
		B.rect(R(xx - 0.08, float(s.y1), xx + 0.08, float(s.y0)), 0.065, WHITE)
	B.rect(R(x0, float(s.light.y) - 0.25, x1, float(s.light.y) + 0.25), 0.066, WHITE)
	var zy := float(s.zebra.y); var zh := float(s.zebra.hw)
	var zx := x0 + 0.4
	while zx < x1 - 0.4:
		B.rect(R(zx, zy - zh, zx + 0.5, zy + zh), 0.066, WHITE)
		zx += 1.0
	var cx := (x0 + x1) / 2.0
	outline(B, cx - 1.6, float(s.startY) - 3.0, cx + 1.6, float(s.startY) + 3.0, WHITE, 0.12)   # #22: gold only while it is yours
	var pu: Dictionary = s.pullout
	outline(B, float(pu.x) - 1.3, float(pu.y) - 3.0, float(pu.x) + 1.3, float(pu.y) + 3.0, WHITE, 0.12)
	# pavement on the street's west side (the pedestrian waits there) with a kerb
	B.box(R(x0 - 2.6, zy - 3.0, x0, zy + 3.0), 0.04, 0.16, Color(0.78, 0.76, 0.72))
	B.box(R(x1, zy - 3.0, x1 + 2.6, zy + 3.0), 0.04, 0.16, Color(0.78, 0.76, 0.72))
	return _mi(B, "ArenaPaint")

func _bay_poly(bb: Dictionary) -> Array:
	var f := G.F(float(bb.a)); var rt := G.RT(float(bb.a))
	var c: Vector2 = bb.c; var hw := float(bb.hw); var hd := float(bb.hd)
	return [c + f * hd + rt * hw, c + f * hd - rt * hw, c - f * hd - rt * hw, c - f * hd + rt * hw]

# ---------------------------------------------------------------- the current layout (cones, the three-point street, target bays)
func rebuild() -> void:
	var B := Palace.PB.new()
	for id in ar.cones:
		for k in ar.cones[id]:
			var c: Vector2 = P.O + k.p
			if k.hit:
				var f: Vector2 = k.get("fall", Vector2(0, 1))
				var tip := c + f * 0.7
				B.flat([c + Vector2(-f.y, f.x) * 0.2, c - Vector2(-f.y, f.x) * 0.2, tip], 0.12, ORANGE)
				continue
			B.box(Rect2(c.x - 0.22, c.y - 0.22, 0.44, 0.44), 0.04, 0.08, Color(0.1, 0.1, 0.1))
			B.cone(c.x, c.y, 0.19, 0.08, 0.75, 8, ORANGE)
			B.cyl(c.x, c.y, 0.11, 0.42, 0.52, 8, WHITE, false)
	# the three-point turn's street (its width changes with the layout): kerb lines + start box
	var s3: Dictionary = ar.ex("threept").street
	var ys := ar.street3()
	var tx0 := float(s3.x0); var tx1 := float(s3.x1)
	for yy in [ys.x, ys.y]:
		var x := tx0
		var red := true
		while x < tx1:
			B.rect(R(x, yy - 0.12, minf(x + 1.0, tx1), yy + 0.12), 0.066, RED if red else WHITE)
			red = not red; x += 1.0
	# #22 (owner: "everything is highlighted and not highlighted at the same time"): the stations stay plain white; only
	# the exercise you are doing gets GOLD marks (its start box / target), the rest of the arena stays quiet
	var c := ar.cur
	var sy := ys.x + float(ar.lay.threept.w) * 0.25
	outline(B, tx0 + 5.0, sy - 1.2, tx0 + 11.0, sy + 1.2, YELLOW if c == "threept" else WHITE, 0.24 if c == "threept" else 0.12)
	for id in ["bay", "angled"]:
		if c == id:
			poly_outline(B, _bay_poly(ar.target_bay(id)), YELLOW, 0.26)
	var pp := ar.par()
	outline(B, float(pp.kx), float(pp.yc) - float(pp.gap) / 2.0, float(pp.kx) + 2.4, float(pp.yc) + float(pp.gap) / 2.0, YELLOW if c == "parallel" else WHITE, 0.24 if c == "parallel" else 0.12)
	if c == "reverse":
		var rv: Dictionary = ar.ex("reverse").lane
		outline(B, float(rv.x) - 1.5, float(rv.yS) - 2.6, float(rv.x) + 1.5, float(rv.yS) + 2.6, YELLOW, 0.26)
	if c in ["light", "zebra", "pullout"]:
		var s: Dictionary = ar.D.street
		var cx := (float(s.x0) + float(s.x1)) / 2.0
		outline(B, cx - 1.6, float(s.startY) - 3.0, cx + 1.6, float(s.startY) + 3.0, YELLOW, 0.26)
	if c == "slalom":   # the weave as a dotted gold line: where your car should go, cone by cone
		var x := ar.ex("slalom")
		var cx2 := float(x.line.x)
		var ks: Array = ar.cones.get("slalom", [])
		var s0 := 1.0   # the line follows the side you took the first cone on
		var sides: Array = ar.R.get("side", [])
		if not sides.is_empty():
			s0 = 1.0 if float(sides[0]) >= 0.0 else -1.0
		var pts: Array = [Vector2(cx2, float(x.line.y0) + 6.0)]
		for i in ks.size():
			pts.append((ks[i].p as Vector2) + Vector2(1.7 * s0 * (1.0 if i % 2 == 0 else -1.0), 0.0))
		pts.append(Vector2(cx2, ar.last_slalom_y() - 6.0))
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]; var b: Vector2 = pts[i + 1]
			var n := maxi(2, int(a.distance_to(b) / 1.4))
			for j in n:
				if j % 2 == 0:
					seg(B, a.lerp(b, float(j) / n), a.lerp(b, float(j + 1) / n), 0.22, YELLOW, 0.07)
	var mi := _mi(B, "x")
	dyn.mesh = mi.mesh
	mi.free()
	_cars_place()

# ---------------------------------------------------------------- labels on the ground + the board
func _labels(font: Font) -> void:
	var items := [["1 · START", Vector2(float(ar.LS.lx), float(ar.LS.boxY) + 4.5)], ["2 · REVERSE", Vector2(102, -56.5)],
		["3 · SLALOM", Vector2(116, -47.5)], ["4 · NARROW", Vector2(132, -48.5)], ["5 · TURN ROUND", Vector2(137, -97.5)],
		["6 · BAYS", Vector2(103, -123.5)], ["7 · ANGLED", Vector2(158, -126.5)], ["8 · PARALLEL", Vector2(181, -49.0)],
		["LITTLE STREET · 9 10 11", Vector2(159.5, -46.0)]]
	for it in items:
		var lb := Label3D.new()
		lb.text = it[0]; lb.font_size = 96; lb.pixel_size = 0.012; lb.outline_size = 0
		lb.modulate = Color(0.97, 0.97, 0.93); lb.double_sided = false
		if font:
			lb.font = font
		var w := L(it[1].x, it[1].y)
		lb.position = Vector3(w.x, 0.08, -w.y)
		lb.rotation = Vector3(-PI / 2, PI, 0)   # flat on the ground, read by a car driving south
		lb.visibility_range_end = 160.0
		add_child(lb)
	var bd := Label3D.new()
	bd.text = "COURTYARD ARENA\nstop in the yellow box\nfor the practice menu"
	bd.font_size = 64; bd.pixel_size = 0.0042; bd.width = 700.0; bd.autowrap_mode = TextServer.AUTOWRAP_OFF; bd.modulate = Color(1.0, 0.86, 0.42)
	if font:
		bd.font = font
	var bp := L(85.0, -45.0)
	bd.position = Vector3(bp.x, 1.9, -(bp.y + 0.09))   # on the panel's north face (seen by cars coming in from the gate)
	bd.rotation.y = PI
	bd.visibility_range_end = 120.0
	add_child(bd)

# ---------------------------------------------------------------- the traffic light (little street)
func _light_build() -> void:
	var s: Dictionary = ar.D.street
	var B := Palace.PB.new()
	var p := L(float(s.x0) - 1.0, float(s.light.y) - 0.6)
	B.box(Rect2(p.x - 0.07, p.y - 0.07, 0.14, 0.14), 0.0, 3.0, Color(0.25, 0.26, 0.27))
	B.box(Rect2(p.x - 0.22, p.y - 0.14, 0.44, 0.28), 2.9, 4.05, DARK)
	add_child(_mi(B, "ArenaLightPole"))
	var cols := {"red": Color(1, 0.12, 0.08), "amber": Color(1, 0.62, 0.05), "green": Color(0.15, 1, 0.35)}
	var hs := {"red": 3.82, "amber": 3.47, "green": 3.12}
	for k in ["red", "amber", "green"]:
		var m := StandardMaterial3D.new(); m.albedo_color = cols[k] * 0.25; m.emission_enabled = true; m.emission = cols[k]
		m.emission_energy_multiplier = 0.0
		lamps[k] = m
		var sp := SphereMesh.new(); sp.radius = 0.12; sp.height = 0.24; sp.radial_segments = 10; sp.rings = 5
		var mi := MeshInstance3D.new(); mi.mesh = sp; mi.material_override = m
		mi.position = Vector3(p.x, hs[k], -(p.y + 0.15))
		add_child(mi)

# ---------------------------------------------------------------- the pedestrian (simple figure)
func _ped_build() -> void:
	var B := Palace.PB.new()
	for sd in [-0.11, 0.11]:
		B.cyl(sd, 0.0, 0.08, 0.0, 0.85, 6, Color(0.2, 0.22, 0.3), false)
	B.cyl(0.0, 0.0, 0.2, 0.85, 1.45, 8, Color(0.92, 0.92, 0.88))   # white thobe
	B.cyl(0.0, 0.0, 0.07, 1.45, 1.55, 6, Color(0.72, 0.52, 0.38), false)
	B.dome(0.0, 0.0, 0.13, 1.55, 8, 3, Color(0.85, 0.85, 0.82), 1.3)   # ghutra
	var mi := B.mesh(mat); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	ped = Node3D.new(); ped.name = "ArenaPedestrian"; add_child(ped)
	ped.add_child(mi)

# ---------------------------------------------------------------- the parked cars
func _cars_build() -> void:
	var paints := [Color(0.92, 0.92, 0.9), Color(0.55, 0.57, 0.6), Color(0.12, 0.2, 0.38)]
	for i in 3:
		var pc := PlayerCar.new()
		add_child(pc)
		pc.setup(G.car("sedan"), Color.WHITE, "auto", true)
		var body: MeshInstance3D = pc.get_node_or_null("Body/BodyMesh")
		if body and body.mesh:
			for si in body.mesh.get_surface_count():
				if body.mesh.surface_get_material(si) == CarFX.body():
					var bm := CarFX.car_body(); bm.set_shader_parameter("paint", paints[i])
					body.set_surface_override_material(si, bm)
		cars.append(pc)
	_cars_place()

func _cars_place() -> void:
	var ps := ar.prop_poses()
	for i in mini(ps.size(), cars.size()):
		var c: Node3D = cars[i]
		c.position = G.v3(float(ps[i].x), float(ps[i].y))
		c.rotation.y = -float(ps[i].a)

# ---------------------------------------------------------------- every frame (only cheap moves)
func update(delta: float) -> void:
	if ar == null:
		return
	if ar.light != _light:
		_light = ar.light
		for k in lamps:
			(lamps[k] as StandardMaterial3D).emission_energy_multiplier = 2.2 if k == _light else 0.0
	var w := L(ar.ped.x, ar.ped.y)
	ped.position = Vector3(w.x, 0.04 + (absf(sin(ar.ped.x * 4.0)) * 0.03 if ar.ped_on else 0.0), -w.y)
	ped.rotation.y = -PI / 2.0   # faces east, across the street
	if bool(ar.pull.on) or ar._street_home:
		_cars_place()
