class_name Palace
extends Node3D
## M2 (6 Dec 2026): Zone A of Qasr al-Hisan — the palace guest estate, rough build.
## Laid out as a FORECOURT (owner, 6 Dec: "does it damage our palace aesthetic?"): one straight palm-lined axis from the
## Grand Gate to the inner gate, the gold dome of the main palace at its end; low matching sandstone buildings on both
## sides (reception + guest house north, learner garage + viewing terrace south); garden first on the north; the big
## courtyard arena tucked to the south behind a hedge and tree line, the garage doors facing it (away from the drive).
## Behind the inner wall (x > 200 m) only cheap scenery: walls, palms, the main palace block, gold dome, two towers.
##
## Local coordinates: lx = metres east of the west (front) wall, ly = metres north of the Palace Drive centre line.
## Everything the later steps need (M3 walking / keys, M5 arena, M7 garage) reads `areas` (world-coordinate rects).
## Solids go into world.solids with "pal": true (box-vs-car test in drive.gd); the Grand Gate leaves are one solid that
## switches off while the gate is open. Meshes: few big ArrayMeshes (stone / green / asphalt / paving) + palms + lamps.

const ZONE := 200.0          # Zone A = the front 200 m of the plot
const GATE_W := 14.0         # Grand Gate opening
const OPEN_AT := 40.0        # gate opens when your car is this close (either side)
const CLOSE_AT := 55.0       # ... and closes again once you are this far away

const SAND := Color8(232, 214, 182)
const SAND2 := Color8(224, 203, 168)
const TRIM := Color8(246, 238, 220)
const WALLC := Color8(214, 192, 156)
const GOLD := Color8(214, 170, 70)
const BRONZE := Color8(74, 54, 34)
const DOOR := Color8(58, 44, 34)
const GRASS := Color8(104, 146, 66)
const GRASS2 := Color8(92, 132, 58)
const HEDGE := Color8(54, 96, 42)
const WHITE := Color(0.93, 0.93, 0.9)
const YELLOW := Color(0.95, 0.78, 0.2)

var world: World
var plot := Rect2()
var O := Vector2.ZERO        # world point of the Grand Gate centre (west wall, drive centre line)
var areas := {}              # name -> Rect2 in WORLD coordinates
var gate := {"f": 0.0, "target": 0.0, "solid": {}}
var leaves: Array = []       # [Node3D north, Node3D south]
var tris := 0
var meshes := 0
var mat: ShaderMaterial

# local rects (lx, ly, w, h) — the agreed sizes from the planning doc, placed as a forecourt
const L_RECEPTION := Rect2(25, 14, 30, 18)
const L_PORTICO := Rect2(31, 10.8, 18, 3.2)
const L_GUEST := Rect2(72, 22, 40, 16)
const L_PARKING := Rect2(76, 9.4, 30, 6.6)
const L_GARDEN := Rect2(120, 16, 70, 114)
const L_GARAGE := Rect2(22, -28, 36, 14)
const L_APRON := Rect2(20, -42, 64, 14)
const L_LANE := Rect2(62, -28, 8, 18.6)
const L_TERRACE := Rect2(120, -35, 40, 7)
const L_ARENA := Rect2(72, -138.6, 120, 96.6)
const L_PLAZA := Rect2(146, -22, 53.4, 44)
const CIRCLE := Vector2(178, 0)
const CIRCLE_R := 14.0
const FOUNTAIN_R := 5.0
const CROSS_X := 40.0        # raised zebra crossing reception <-> garage

func L(lx: float, ly: float) -> Vector2:
	return O + Vector2(lx, ly)

func LR(r: Rect2) -> Rect2:
	return Rect2(O + r.position, r.size)

## stage 0 (also in headless tests): layout + walls/buildings as solids
func setup(w: World, rect: Rect2) -> void:
	world = w; plot = rect
	O = Vector2(rect.position.x, rect.position.y + rect.size.y / 2.0)
	for k in ["RECEPTION", "GUEST", "PARKING", "GARDEN", "GARAGE", "APRON", "LANE", "TERRACE", "ARENA", "PLAZA"]:
		areas[k.to_lower()] = LR(get("L_" + k))
	areas["zone_a"] = Rect2(O + Vector2(0, -rect.size.y / 2.0), Vector2(ZONE, rect.size.y))
	areas["gate"] = Rect2(L(-2, -GATE_W / 2), Vector2(4, GATE_W))
	areas["inner_gate"] = Rect2(L(ZONE - 2, -GATE_W / 2), Vector2(4, GATE_W))
	_solids()

func _box_solid(r: Rect2, what: String) -> Dictionary:
	var c := O + r.get_center()
	var s := {"x": c.x, "y": c.y, "a": 0.0, "w": r.size.x, "d": r.size.y, "pal": true, "draw": false, "what": what}
	world.solids.append(s)
	return s

func _solids() -> void:
	var H := plot.size.y / 2.0
	var X1 := plot.size.x
	var T := 0.8
	var wall := "You hit the palace wall"
	# outer wall (front split by the Grand Gate)
	_box_solid(Rect2(-T / 2, GATE_W / 2, T, H - GATE_W / 2), wall)
	_box_solid(Rect2(-T / 2, -H, T, H - GATE_W / 2), wall)
	_box_solid(Rect2(0, H - T / 2, X1, T), wall)
	_box_solid(Rect2(0, -H - T / 2, X1, T), wall)
	_box_solid(Rect2(X1 - T / 2, -H, T, 2 * H), wall)
	# gate pylons (both gates) + the inner wall (closed in v1.0)
	for gx in [0.0, ZONE]:
		for sd in [1.0, -1.0]:
			_box_solid(Rect2(gx - 2, (GATE_W / 2 if sd > 0 else -GATE_W / 2 - 4), 4, 4), wall)
	_box_solid(Rect2(ZONE - 0.6, -H, 1.2, 2 * H), "You hit the inner wall")
	# Grand Gate leaves: one solid, off while the gate is open
	gate.solid = _box_solid(Rect2(2.6, -GATE_W / 2, 0.4, GATE_W), "You hit the gate")
	# buildings
	_box_solid(L_RECEPTION, "You hit the reception building")
	_box_solid(L_PORTICO, "You hit the reception porch")
	_box_solid(L_GUEST, "You hit the guest house")
	_box_solid(L_GARAGE, "You hit the garage")
	_box_solid(L_TERRACE, "You hit the viewing terrace")
	# garden hedge (entrance gap at lx 155 for people, a bollard keeps cars out)
	var g := L_GARDEN
	_box_solid(Rect2(g.position.x, g.position.y - 0.5, 155 - 1.5 - g.position.x, 1.0), "You hit the hedge")
	_box_solid(Rect2(156.5, g.position.y - 0.5, g.end.x - 156.5, 1.0), "You hit the hedge")
	_box_solid(Rect2(g.position.x - 0.5, g.position.y, 1.0, g.size.y), "You hit the hedge")
	_box_solid(Rect2(g.end.x - 0.5, g.position.y, 1.0, g.size.y), "You hit the hedge")
	_box_solid(Rect2(g.position.x, g.end.y - 0.5, g.size.x, 1.0), "You hit the hedge")
	var bp := L(155, g.position.y)
	world.solids.append({"x": bp.x, "y": bp.y, "r": 0.35, "pal": true, "draw": false, "what": "You hit a bollard"})
	# arena: hedge on the drive side, railing all round, gate gap at its north-west corner (lx 72..82)
	var a := L_ARENA
	_box_solid(Rect2(86, -39.2, a.end.x - 86, 1.4), "You hit the hedge")
	_box_solid(Rect2(82, a.end.y - 0.15, a.end.x - 82, 0.3), "You hit the arena railing")
	_box_solid(Rect2(a.position.x - 0.15, a.position.y, 0.3, a.size.y), "You hit the arena railing")
	_box_solid(Rect2(a.end.x - 0.15, a.position.y, 0.3, a.size.y), "You hit the arena railing")
	_box_solid(Rect2(a.position.x, a.position.y - 0.15, a.size.x, 0.3), "You hit the arena railing")
	# fountain in the turning circle
	var fc := L(CIRCLE.x, CIRCLE.y)
	world.solids.append({"x": fc.x, "y": fc.y, "r": FOUNTAIN_R + 0.2, "pal": true, "draw": false, "what": "You hit the fountain"})

## the gate (game + tests): called from Drive.step with your car's position
func update_gate(dt: float, p: Vector2) -> void:
	var gp := L(1.3, 0)
	var dist := p.distance_to(gp)
	var in_mouth := absf(p.x - gp.x) < 6.0 and absf(p.y - gp.y) < GATE_W / 2 + 1.0
	if dist < OPEN_AT or in_mouth:
		gate.target = 1.0
	elif dist > CLOSE_AT:
		gate.target = 0.0
	gate.f = move_toward(float(gate.f), float(gate.target), dt / 2.6)   # 2.6 s to open fully
	(gate.solid as Dictionary)["off"] = float(gate.f) > 0.8

func _process(_dt: float) -> void:
	if leaves.size() == 2:
		var sl := ease(float(gate.f), -1.8) * (GATE_W / 2 + 0.2)
		var pn := L(2.8, GATE_W / 4 + sl); var ps := L(2.8, -GATE_W / 4 - sl)
		leaves[0].position = G.v3(pn.x, pn.y); leaves[1].position = G.v3(ps.x, ps.y)

func set_night(on: bool) -> void:
	if mat:
		mat.set_shader_parameter("night", 1.0 if on else 0.0)

# ---------------------------------------------------------------- meshes
class PB:
	## tiny mesh builder (world coordinates x, y north, h up -> Vector3(x, h, -y)); colour alpha = palace shader style
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var tris := 0
	func tri3(a: Vector3, b: Vector3, d: Vector3, nn: Vector3, col: Color) -> void:
		for p in [a, b, d]:
			v.append(p); n.append(nn); c.append(col); uv.append(Vector2(p.x, p.z))
		tris += 1
	func quad3(a: Vector3, b: Vector3, d: Vector3, e: Vector3, nn: Vector3, col: Color) -> void:
		tri3(a, b, d, nn, col); tri3(a, d, e, nn, col)
	func flat(poly: Array, h: float, col: Color) -> void:
		for i in range(1, poly.size() - 1):
			tri3(Vector3(poly[0].x, h, -poly[0].y), Vector3(poly[i].x, h, -poly[i].y), Vector3(poly[i + 1].x, h, -poly[i + 1].y), Vector3.UP, col)
	func rect(r: Rect2, h: float, col: Color) -> void:
		flat([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)], h, col)
	func vface(a: Vector2, b: Vector2, h0: float, h1: float, col: Color) -> void:
		## vertical face a -> b; outward normal on the right of a->b (counter-clockwise outlines face out)
		var dd := (b - a).normalized()
		var nn := Vector3(dd.y, 0, dd.x)   # (dy, -dx) in map coords -> 3D (x, 0, -y)
		quad3(Vector3(a.x, h0, -a.y), Vector3(b.x, h0, -b.y), Vector3(b.x, h1, -b.y), Vector3(a.x, h1, -a.y), nn, col)
	func box(r: Rect2, h0: float, h1: float, col: Color, top := Color(0, 0, 0, -1)) -> void:
		var P := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			vface(P[i], P[(i + 1) % 4], h0, h1, col)
		flat(P, h1, col if top.a < 0.0 else top)
	func cyl(cx: float, cy: float, r: float, h0: float, h1: float, seg: int, col: Color, top := true) -> void:
		for i in seg:
			var a0 := TAU * i / seg; var a1 := TAU * (i + 1) / seg
			var p0 := Vector2(cx + cos(a0) * r, cy + sin(a0) * r); var p1 := Vector2(cx + cos(a1) * r, cy + sin(a1) * r)
			var am := (a0 + a1) / 2.0
			quad3(Vector3(p0.x, h0, -p0.y), Vector3(p1.x, h0, -p1.y), Vector3(p1.x, h1, -p1.y), Vector3(p0.x, h1, -p0.y), Vector3(cos(am), 0, -sin(am)), col)
			if top:
				tri3(Vector3(cx, h1, -cy), Vector3(p0.x, h1, -p0.y), Vector3(p1.x, h1, -p1.y), Vector3.UP, col)
	func dome(cx: float, cy: float, r: float, h0: float, seg: int, rings: int, col: Color, k := 1.0) -> void:
		## half sphere (k > 1 = taller, onion-ish)
		for j in rings:
			var t0 := PI / 2 * j / rings; var t1 := PI / 2 * (j + 1) / rings
			for i in seg:
				var a0 := TAU * i / seg; var a1 := TAU * (i + 1) / seg
				var P := []
				var N := []
				for q in [[a0, t0], [a1, t0], [a1, t1], [a0, t1]]:
					var dir := Vector3(cos(q[0]) * cos(q[1]), sin(q[1]), -sin(q[0]) * cos(q[1]))
					P.append(Vector3(cx + dir.x * r, h0 + dir.y * r * k, -cy + dir.z * r))
					N.append(dir)
				var nn: Vector3 = (N[0] + N[1] + N[2] + N[3]).normalized()
				if j == rings - 1:
					tri3(P[0], P[1], P[2], nn, col)
				else:
					quad3(P[0], P[1], P[2], P[3], nn, col)
	func cone(cx: float, cy: float, r: float, h0: float, h1: float, seg: int, col: Color) -> void:
		for i in seg:
			var a0 := TAU * i / seg; var a1 := TAU * (i + 1) / seg
			var am := (a0 + a1) / 2.0
			var nn := Vector3(cos(am), r / maxf(h1 - h0, 0.01), -sin(am)).normalized()
			tri3(Vector3(cx + cos(a0) * r, h0, -cy - sin(a0) * r), Vector3(cx + cos(a1) * r, h0, -cy - sin(a1) * r), Vector3(cx, h1, -cy), nn, col)
	func mesh(m: Material) -> MeshInstance3D:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_TEX_UV] = uv
		var am := ArrayMesh.new()
		if not v.is_empty():
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(0, m)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		return mi

static func st(col: Color, style: float) -> Color:
	return Color(col.r, col.g, col.b, style)

func build_meshes() -> void:
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/palace.gdshader")
	var S := PB.new()       # stone, gold, bronze, water (palace shader)
	var V := PB.new()       # grass, hedges, paint (vertex colour)
	var A := PB.new()       # asphalt
	var W := PB.new()       # paving
	_ground(V, A, W)
	_walls(S)
	_gates(S)
	_buildings(S)
	_garden(S, V, W)
	_arena(V, A)
	_beyond(S)
	var parts := [[S, mat, true], [V, world.mats.veg, false], [A, world.mats.asphalt, false], [W, world.mats.walk, false]]
	for pt in parts:
		var mi: MeshInstance3D = (pt[0] as PB).mesh(pt[1])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if pt[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 1400.0
		add_child(mi)
		tris += (pt[0] as PB).tris; meshes += 1
	_leaves()
	_monograms()
	_palms_lamps()

func _ground(V: PB, A: PB, W: PB) -> void:
	var H := plot.size.y / 2.0 - 0.4
	# lawns on both sides of the drive (the drive + its pavements are the road mesh)
	V.rect(LR(Rect2(0.4, 9.4, ZONE - 0.8, H - 9.4)), 0.02, GRASS)
	V.rect(LR(Rect2(0.4, -H, ZONE - 0.8, H - 9.4)), 0.02, GRASS)
	V.rect(LR(Rect2(146, -9.4, ZONE - 146.6, 18.8)), 0.02, GRASS)
	# forecourt paving + the turning circle (asphalt) with the drive's last metres
	W.rect(LR(L_PLAZA), 0.03, Color.WHITE)
	A.rect(LR(Rect2(146, -5.9, CIRCLE.x - 146, 11.8)), 0.04, Color.WHITE)
	var ring := []
	for i in 28:
		var a := TAU * i / 28.0
		ring.append(L(CIRCLE.x + cos(a) * CIRCLE_R, CIRCLE.y + sin(a) * CIRCLE_R))
	A.flat(ring, 0.04, Color.WHITE)
	# the short paved way from the circle to the (closed) inner gate
	W.rect(LR(Rect2(CIRCLE.x + CIRCLE_R - 1, -6, ZONE - CIRCLE.x - CIRCLE_R + 0.4, 12)), 0.035, Color.WHITE)
	# guest parking (10 bays off the drive)
	A.rect(LR(L_PARKING), 0.04, Color.WHITE)
	for i in 11:
		var x := L_PARKING.position.x + 1.5 + i * 2.7
		V.rect(LR(Rect2(x - 0.06, 10.0, 0.12, 5.4)), 0.06, WHITE)
	V.rect(LR(Rect2(L_PARKING.position.x + 1.5, 15.35, 27.0, 0.12)), 0.06, WHITE)
	# garage apron + the service lane from the drive (also the way to the arena gate)
	A.rect(LR(L_APRON), 0.04, Color.WHITE)
	A.rect(LR(L_LANE), 0.04, Color.WHITE)
	for i in 7:   # learner bays in front of the 6 garage doors
		V.rect(LR(Rect2(L_GARAGE.position.x + i * 6.0 - 0.06, -34.0, 0.12, 5.6)), 0.06, WHITE)
	# raised zebra crossing reception <-> garage
	var u := -5.9 + 0.3
	while u < 5.9 - 0.3:
		V.rect(LR(Rect2(CROSS_X - 1.5, u, 3.0, 0.55)), 0.07, WHITE)
		u += 1.1
	V.rect(LR(Rect2(CROSS_X - 2.2, -5.9, 0.25, 11.8)), 0.07, YELLOW)
	V.rect(LR(Rect2(CROSS_X + 1.95, -5.9, 0.25, 11.8)), 0.07, YELLOW)

func _wall(S: PB, a: Vector2, b: Vector2, h: float, t: float) -> void:
	## a straight wall from a to b (local), thickness t, coping on top
	var dd := (b - a).normalized(); var nn := Vector2(-dd.y, dd.x)
	var q := [L(a.x, a.y) - nn * t / 2, L(b.x, b.y) - nn * t / 2, L(b.x, b.y) + nn * t / 2, L(a.x, a.y) + nn * t / 2]
	for i in 4:
		S.vface(q[i], q[(i + 1) % 4], 0.0, h, st(WALLC, 1.0))
	var q2 := [q[0] - nn * 0.2 - dd * 0.2, q[1] - nn * 0.2 + dd * 0.2, q[2] + nn * 0.2 + dd * 0.2, q[3] + nn * 0.2 - dd * 0.2]
	for i in 4:
		S.vface(q2[i], q2[(i + 1) % 4], h, h + 0.35, st(TRIM, 1.0))
	S.flat(q2, h + 0.35, st(TRIM, 1.0))
	# pilasters every 24 m
	var len := a.distance_to(b)
	var s := 12.0
	while s < len - 6.0:
		var p := a + dd * s
		S.box(Rect2(L(p.x, p.y) - Vector2(0.8, 0.8), Vector2(1.6, 1.6)), 0.0, h + 0.9, st(SAND2, 1.0), st(TRIM, 1.0))
		s += 24.0

func _walls(S: PB) -> void:
	var H := plot.size.y / 2.0
	var X1 := plot.size.x
	_wall(S, Vector2(0, GATE_W / 2 + 4), Vector2(0, H), 4.5, 0.8)
	_wall(S, Vector2(0, -H), Vector2(0, -GATE_W / 2 - 4), 4.5, 0.8)
	_wall(S, Vector2(0, H), Vector2(X1, H), 4.5, 0.8)
	_wall(S, Vector2(X1, -H), Vector2(0, -H), 4.5, 0.8)
	_wall(S, Vector2(X1, H), Vector2(X1, -H), 4.5, 0.8)
	_wall(S, Vector2(ZONE, GATE_W / 2 + 4), Vector2(ZONE, H), 6.0, 1.2)
	_wall(S, Vector2(ZONE, -H), Vector2(ZONE, -GATE_W / 2 - 4), 6.0, 1.2)

func _gate_frame(S: PB, gx: float, hp: float) -> void:
	## two pylons with gold caps + a lintel over the opening (gx = local x of the gate line)
	for sd in [1.0, -1.0]:
		var y0: float = GATE_W / 2 if sd > 0 else -GATE_W / 2 - 4
		S.box(LR(Rect2(gx - 2, y0, 4, 4)), 0.0, hp, st(SAND, 0.8), st(TRIM, 1.0))
		S.box(LR(Rect2(gx - 2.3, y0 - 0.3, 4.6, 4.6)), hp, hp + 0.6, st(TRIM, 1.0))
		var c := L(gx, y0 + 2)
		S.cyl(c.x, c.y, 1.5, hp + 0.6, hp + 1.2, 10, st(GOLD, 0.6), false)
		S.dome(c.x, c.y, 1.5, hp + 1.2, 10, 4, st(GOLD, 0.6), 1.3)
		S.cone(c.x, c.y, 0.18, hp + 1.2 + 1.9, hp + 3.0, 6, st(GOLD, 0.6))
	S.box(LR(Rect2(gx - 1.3, -GATE_W / 2, 2.6, GATE_W)), 7.2, hp - 0.6, st(SAND, 1.0), st(TRIM, 1.0))
	S.box(LR(Rect2(gx - 1.35, -GATE_W / 2, 2.7, GATE_W)), 7.0, 7.3, st(GOLD, 0.6))
	S.box(LR(Rect2(gx - 1.35, -GATE_W / 2, 2.7, GATE_W)), hp - 0.8, hp - 0.55, st(GOLD, 0.6))

func _gates(S: PB) -> void:
	_gate_frame(S, 0.0, 11.0)
	_gate_frame(S, ZONE, 12.5)
	# inner gate leaves: closed in v1.0 (bronze lattice)
	S.box(LR(Rect2(ZONE + 0.9, -GATE_W / 2, 0.3, GATE_W)), 0.0, 5.2, st(BRONZE, 0.2))

func _leaves() -> void:
	for sd in [1.0, -1.0]:
		var P := PB.new()
		P.box(Rect2(-0.15, -GATE_W / 4 - 0.05, 0.3, GATE_W / 2 + 0.1), 0.05, 4.6, st(BRONZE, 0.2))
		P.box(Rect2(-0.2, -GATE_W / 4 - 0.05, 0.4, GATE_W / 2 + 0.1), 4.6, 4.85, st(GOLD, 0.6))
		var mi := P.mesh(mat)
		var nd := Node3D.new(); nd.name = "GateLeaf%s" % ("N" if sd > 0 else "S")
		nd.add_child(mi)
		add_child(nd)
		leaves.append(nd)
		tris += P.tris; meshes += 1
	_process(0.0)

func _monograms() -> void:
	## the owner's monogram (ح + م, ChatGPT art, 6 Dec 2026) on both faces of the Grand Gate and on the inner gate
	var tex_path := "res://textures/palace/monogram.png"
	if not ResourceLoader.exists(tex_path):
		return
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex_path)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; m.alpha_scissor_threshold = 0.45
	m.metallic = 0.75; m.roughness = 0.3
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	G.lite_mat(m)
	for it in [[0.0, -1.0, 9.15, 3.0], [0.0, 1.0, 9.15, 3.0], [ZONE, -1.0, 9.9, 3.6]]:
		var q := QuadMesh.new(); q.size = Vector2(it[3], it[3])
		var mi := MeshInstance3D.new(); mi.mesh = q; mi.material_override = m
		var p := L(float(it[0]) + float(it[1]) * 1.32, 0.0)
		mi.position = G.v3(p.x, p.y, float(it[2]))
		mi.rotation.y = PI / 2 * float(it[1])   # faces -x (outside, west) or +x (inside)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		tris += 2; meshes += 1

func _building(S: PB, r: Rect2, h: float, col: Color) -> void:
	S.box(LR(r), 0.0, h, st(col, 0.8), st(col.darkened(0.12), 1.0))
	S.box(LR(r.grow(0.25)), h, h + 0.35, st(GOLD, 0.6))           # gold band under the parapet
	S.box(LR(r.grow(0.15)), h + 0.35, h + 1.1, st(TRIM, 1.0))      # parapet

func _buildings(S: PB) -> void:
	# reception + Fine Relief Office: portico of 4 columns, small gold dome on a drum
	_building(S, L_RECEPTION, 8.4, SAND)
	for x in [32.0, 37.0, 43.0, 48.0]:
		S.box(LR(Rect2(x - 0.3, 11.2, 0.6, 0.6)), 0.0, 6.0, st(TRIM, 1.0))
	S.box(LR(L_PORTICO), 6.0, 6.8, st(TRIM, 1.0))
	S.box(LR(Rect2(L_PORTICO.position.x - 0.1, L_PORTICO.position.y - 0.1, L_PORTICO.size.x + 0.2, 0.25)), 6.55, 6.8, st(GOLD, 0.6))
	S.box(LR(Rect2(37, 13.96, 6, 0.05)), 0.0, 3.6, st(DOOR, 0.1))
	var rc := L(L_RECEPTION.get_center().x, L_RECEPTION.get_center().y)
	S.cyl(rc.x, rc.y, 4.2, 9.5, 11.0, 16, st(SAND, 1.0), false)
	S.dome(rc.x, rc.y, 4.2, 11.0, 16, 5, st(GOLD, 0.6), 1.15)
	S.cone(rc.x, rc.y, 0.25, 11.0 + 4.6, 17.0, 6, st(GOLD, 0.6))
	# guest house (2 floors)
	_building(S, L_GUEST, 8.4, SAND2)
	S.box(LR(Rect2(89, 21.96, 6, 0.05)), 0.0, 3.4, st(DOOR, 0.1))
	S.box(LR(Rect2(87.5, 20.4, 9, 1.6)), 3.6, 4.0, st(TRIM, 1.0))   # door canopy
	# learner garage: arched windows to the drive, 6 bay doors on the arena side
	_building(S, L_GARAGE, 4.2, SAND2)
	for i in 6:
		S.box(LR(Rect2(L_GARAGE.position.x + 0.8 + i * 6.0, L_GARAGE.position.y - 0.05, 4.4, 0.05)), 0.0, 3.4, st(DOOR, 0.1))
	# viewing terrace: raised platform + shade pergola
	var t := L_TERRACE
	S.box(LR(t), 0.0, 1.2, st(SAND2, 1.0), st(TRIM, 1.0))
	for x in [t.position.x + 0.4, t.position.x + t.size.x / 2, t.end.x - 0.4]:
		for y in [t.position.y + 0.4, t.end.y - 0.4]:
			S.box(LR(Rect2(x - 0.2, y - 0.2, 0.4, 0.4)), 1.2, 4.4, st(TRIM, 1.0))
	S.box(LR(t.grow(0.3)), 4.4, 4.7, st(SAND, 1.0))
	S.box(LR(Rect2(t.position.x - 0.3, t.end.y + 0.05, t.size.x + 0.6, 0.2)), 4.4, 4.7, st(GOLD, 0.6))
	# fountain in the turning circle
	var fc := L(CIRCLE.x, CIRCLE.y)
	S.cyl(fc.x, fc.y, FOUNTAIN_R, 0.0, 0.7, 20, st(TRIM, 1.0), false)
	S.cyl(fc.x, fc.y, FOUNTAIN_R - 0.35, 0.0, 0.7, 20, st(TRIM, 1.0), false)
	var ring := []
	for i in 20:
		ring.append(fc + Vector2(cos(TAU * i / 20.0), sin(TAU * i / 20.0)) * (FOUNTAIN_R - 0.35))
	S.flat(ring, 0.55, st(Color8(40, 100, 120), 0.4))
	S.cyl(fc.x, fc.y, 0.45, 0.55, 2.3, 8, st(TRIM, 1.0))
	S.cyl(fc.x, fc.y, 1.3, 2.3, 2.55, 12, st(GOLD, 0.6))
	S.cone(fc.x, fc.y, 0.3, 2.55, 3.6, 6, st(GOLD, 0.6))

func _garden(S: PB, V: PB, W: PB) -> void:
	var g := L_GARDEN
	# hedges (1.2 m), entrance gap at lx 155
	var hd := st(HEDGE, 1.0)
	V.box(LR(Rect2(g.position.x, g.position.y - 0.5, 155 - 1.5 - g.position.x, 1.0)), 0.0, 1.2, hd)
	V.box(LR(Rect2(156.5, g.position.y - 0.5, g.end.x - 156.5, 1.0)), 0.0, 1.2, hd)
	V.box(LR(Rect2(g.position.x - 0.5, g.position.y, 1.0, g.size.y)), 0.0, 1.2, hd)
	V.box(LR(Rect2(g.end.x - 0.5, g.position.y, 1.0, g.size.y)), 0.0, 1.2, hd)
	V.box(LR(Rect2(g.position.x, g.end.y - 0.5, g.size.x, 1.0)), 0.0, 1.2, hd)
	var bp := L(155, g.position.y)
	S.cyl(bp.x, bp.y, 0.3, 0.0, 0.9, 8, st(TRIM, 1.0))
	# shaded paths: the cross + a ring round the pavilion, darker lawn panels
	var cx := 155.0; var cy := 73.0
	W.rect(LR(Rect2(cx - 1.25, g.position.y + 0.5, 2.5, g.size.y - 1.0)), 0.035, Color.WHITE)
	W.rect(LR(Rect2(g.position.x + 0.5, cy - 1.25, g.size.x - 1.0, 2.5)), 0.035, Color.WHITE)
	W.rect(LR(Rect2(L_PLAZA.position.x + 4, 9.4, 3.0, g.position.y - 9.4 + 0.5)), 0.03, Color.WHITE)   # plaza -> garden
	W.rect(LR(Rect2(L_PLAZA.position.x + 4, 13.5, cx - L_PLAZA.position.x - 4, 2.5)), 0.03, Color.WHITE)
	var ring := []
	for i in 24:
		ring.append(L(cx + cos(TAU * i / 24.0) * 9.0, cy + sin(TAU * i / 24.0) * 9.0))
	W.flat(ring, 0.034, Color.WHITE)
	for q in [[1, 1], [1, -1], [-1, 1], [-1, -1]]:
		var x0: float = cx + q[0] * 4.0; var y0: float = cy + q[1] * 4.0
		var rr := Rect2(minf(x0, x0 + q[0] * 26.0), minf(y0, y0 + q[1] * 46.0), 26.0, 46.0)
		V.rect(LR(rr.intersection(g.grow(-3.0))), 0.025, GRASS2)
	# pavilion: octagon platform, 8 columns, gold dome
	var pc := L(cx, cy)
	S.cyl(pc.x, pc.y, 5.0, 0.0, 0.5, 8, st(TRIM, 1.0))
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var p := pc + Vector2(cos(a), sin(a)) * 4.4
		S.box(Rect2(p - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), 0.5, 3.8, st(TRIM, 1.0))
	S.cyl(pc.x, pc.y, 5.0, 3.8, 4.4, 8, st(SAND, 1.0))
	S.dome(pc.x, pc.y, 4.6, 4.4, 12, 4, st(GOLD, 0.6), 1.1)
	S.cone(pc.x, pc.y, 0.2, 4.4 + 5.0, 10.4, 6, st(GOLD, 0.6))

func _arena(V: PB, A: PB) -> void:
	var a := L_ARENA
	A.rect(LR(a), 0.04, Color.WHITE)
	A.rect(LR(Rect2(72, -42.4, 10, 2.0)), 0.04, Color.WHITE)   # the gate mouth
	# hedge + railing
	V.box(LR(Rect2(86, -39.2, a.end.x - 86, 1.4)), 0.0, 1.6, st(HEDGE, 1.0))
	var rail := st(Color8(240, 236, 226), 1.0)
	for seg in [Rect2(82, a.end.y - 0.06, a.end.x - 82, 0.12), Rect2(a.position.x - 0.06, a.position.y, 0.12, a.size.y),
			Rect2(a.end.x - 0.06, a.position.y, 0.12, a.size.y), Rect2(a.position.x, a.position.y - 0.06, a.size.x, 0.12)]:
		V.box(LR(seg), 0.95, 1.1, rail)
	var x := a.position.x
	while x <= a.end.x + 0.01:
		for y in [a.position.y, a.end.y]:
			if not (y == a.end.y and x < 82):
				V.box(LR(Rect2(x - 0.08, y - 0.08, 0.16, 0.16)), 0.0, 1.1, rail)
		x += 6.0
	var y2 := a.position.y
	while y2 <= a.end.y + 0.01:
		for xx in [a.position.x, a.end.x]:
			V.box(LR(Rect2(xx - 0.08, y2 - 0.08, 0.16, 0.16)), 0.0, 1.1, rail)
		y2 += 6.0
	# markings (rough: the M5 lesson layouts come later): outer lane loop, a parking row, start line
	var m := a.grow(-8.0)
	for e in [Rect2(m.position.x, m.position.y, m.size.x, 0.15), Rect2(m.position.x, m.end.y - 0.15, m.size.x, 0.15),
			Rect2(m.position.x, m.position.y, 0.15, m.size.y), Rect2(m.end.x - 0.15, m.position.y, 0.15, m.size.y)]:
		V.rect(LR(e), 0.06, WHITE)
	var m2 := a.grow(-16.0)
	for e in [Rect2(m2.position.x, m2.position.y, m2.size.x, 0.15), Rect2(m2.position.x, m2.end.y - 0.15, m2.size.x, 0.15),
			Rect2(m2.position.x, m2.position.y, 0.15, m2.size.y), Rect2(m2.end.x - 0.15, m2.position.y, 0.15, m2.size.y)]:
		V.rect(LR(e), 0.06, YELLOW)
	for i in 9:
		V.rect(LR(Rect2(a.position.x + 26 + i * 3.0, a.position.y + 1.0, 0.12, 5.5)), 0.06, WHITE)
	V.rect(LR(Rect2(a.position.x + 1.0, m.end.y - 4.0, 7.0, 0.4)), 0.06, WHITE)

func _beyond(S: PB) -> void:
	## behind the inner wall (closed in v1.0): the main palace as simple shapes, seen over the wall
	var col := Color8(238, 224, 196)
	_building(S, Rect2(300, -50, 120, 100), 15.2, col)
	_building(S, Rect2(320, 50, 80, 30), 10.6, SAND)
	_building(S, Rect2(320, -80, 80, 30), 10.6, SAND)
	var dc := L(360, 0)
	S.cyl(dc.x, dc.y, 17.0, 16.3, 23.0, 20, st(col, 1.0), false)
	S.cyl(dc.x, dc.y, 17.6, 23.0, 23.6, 20, st(GOLD, 0.6), false)
	S.dome(dc.x, dc.y, 17.0, 23.6, 20, 7, st(GOLD, 0.6), 1.12)
	S.cyl(dc.x, dc.y, 0.6, 23.6 + 19.0, 23.6 + 21.0, 6, st(GOLD, 0.6))
	S.cone(dc.x, dc.y, 0.9, 23.6 + 21.0, 23.6 + 24.0, 6, st(GOLD, 0.6))
	for sd in [1.0, -1.0]:
		var tc := L(360, sd * 92.0)
		S.box(Rect2(tc - Vector2(3.5, 3.5), Vector2(7, 7)), 0.0, 26.0, st(col, 0.8), st(TRIM, 1.0))
		S.cyl(tc.x, tc.y, 2.4, 26.0, 42.0, 10, st(col, 1.0), false)
		S.cyl(tc.x, tc.y, 3.1, 42.0, 43.0, 10, st(GOLD, 0.6))
		S.cyl(tc.x, tc.y, 2.0, 43.0, 46.0, 10, st(TRIM, 1.0), false)
		S.dome(tc.x, tc.y, 2.0, 46.0, 10, 3, st(GOLD, 0.6), 1.5)
		S.cone(tc.x, tc.y, 0.15, 49.0, 51.0, 5, st(GOLD, 0.6))

func _palms_lamps() -> void:
	var palms := []
	var lamps := []
	var H := plot.size.y / 2.0
	# the palm avenue along the drive (gaps at the reception / garage fronts, the service lane, the parking)
	var x := 14.0
	while x < 146.0:
		var north_free := not (x > 22 and x < 60) and not (x > 72 and x < 110)
		var south_free := not (x > 20 and x < 72)
		if north_free:
			palms.append({"p": L(x, 11.0), "a": randf() * TAU, "s": 1.15})
		if south_free:
			palms.append({"p": L(x, -11.0), "a": randf() * TAU, "s": 1.15})
		x += 10.0
	for lx in range(20, 150, 30):
		lamps.append({"p": L(float(lx), 9.8), "a": PI})
		lamps.append({"p": L(float(lx), -9.8), "a": 0.0})
	# round the plaza, the arena tree line, the garden, along the inner side of the walls, behind the inner wall
	for i in 10:
		var a := TAU * (i + 0.5) / 10.0
		palms.append({"p": L(CIRCLE.x + cos(a) * (CIRCLE_R + 3.5), CIRCLE.y + sin(a) * (CIRCLE_R + 3.5)), "a": a, "s": 1.1})
	for lx in range(90, 192, 9):
		palms.append({"p": L(float(lx), -37.0), "a": randf() * TAU, "s": 1.0})
	for gx in range(126, 190, 12):
		for gy in [24.0, 50.0, 96.0, 122.0]:
			if absf(gx - 155) > 4:
				palms.append({"p": L(float(gx), gy), "a": randf() * TAU, "s": 0.95})
	for lx in range(8, 196, 14):
		palms.append({"p": L(float(lx), H - 3.0), "a": randf() * TAU, "s": 1.0})
		if lx < 66 or lx > 196:
			palms.append({"p": L(float(lx), -H + 3.0), "a": randf() * TAU, "s": 1.0})
	for ly in range(-130, 131, 13):
		if absf(ly) > 12:
			palms.append({"p": L(4.0, float(ly)), "a": randf() * TAU, "s": 1.0})
			palms.append({"p": L(ZONE + 7.0, float(ly)), "a": randf() * TAU, "s": 1.25})
	# arena flood lamps at the corners, arms inward
	var a2 := L_ARENA
	for c in [[a2.position.x + 1, a2.position.y + 1, PI / 4 * 1], [a2.end.x - 1, a2.position.y + 1, -PI / 4],
			[a2.position.x + 1, a2.end.y - 1, PI * 3 / 4], [a2.end.x - 1, a2.end.y - 1, -PI * 3 / 4]]:
		lamps.append({"p": L(c[0], c[1]), "a": c[2] + PI})
	world._multi("PalacePalms", world._palm_mesh(), palms, 900.0, true)
	world._multi("PalaceLamps", world._lamp_mesh(), lamps, 600.0, false)
	world._multi("PalaceLampPools", world._pool_mesh(), lamps, 400.0, false, true)
	stats_palms = palms.size(); stats_lamps = lamps.size()

var stats_palms := 0
var stats_lamps := 0
