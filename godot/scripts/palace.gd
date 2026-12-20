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
const OPEN_S := 2.6          # g10 (owner: "a gate with dignity"): the leaves swing open once you stop. #22 owner: "make it
                             # faster, opening and closing" (was 4.5 s)
const SWING := 1.68          # open angle of each leaf (~96°, inwards)
const STOP_OUT := -6.0       # stop line outside the gate (lx), driving in (east)
const STOP_IN := 12.0        # stop line inside, driving out (west)
const CLOSE_AT := 16.0       # the gate closes behind you once you are this far from it (and not stopped at a line)
const NAME_AR := "قصر حسان المامو"
const NAME_EN := "QASR HISAN AL-MAMU"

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
var gate := {"f": 0.0, "target": 0.0, "solid": {}, "leaves": []}
var leaves: Array = []       # [Node3D north, Node3D south] — each turns round its hinge (north + / south −)
var chime: AudioStreamPlayer3D
var opened := 0              # times the gate opened (tests)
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
	# #22 (owner: "it says I hit the gate while it is already open enough to go through"): while the gate moves, only the
	# two LEAVES are solid (each turned with its swing), so the gap between them is free as soon as it is there
	for sd in [1.0, -1.0]:
		var ls := {"x": 0.0, "y": 0.0, "a": 0.0, "w": 0.4, "d": GATE_W / 2.0 - 0.1, "pal": true, "draw": false, "what": "You hit the gate", "off": true, "sd": sd}
		world.solids.append(ls)
		(gate.leaves as Array).append(ls)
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

## g10: stopped at a gate stop line, facing the gate? (outside driving east, or inside driving west)
func at_line(p: Vector2, a: float) -> String:
	var lx := p.x - O.x; var ly := p.y - O.y
	if lx > STOP_OUT - 12.0 and lx < STOP_OUT + 1.5 and absf(ly) < 7.5 and sin(a) > 0.5:
		return "out"
	if lx > STOP_IN - 1.5 and lx < STOP_IN + 12.0 and absf(ly) < 9.0 and sin(a) < -0.5:
		return "in"
	return ""

func is_open() -> bool:
	return float(gate.f) >= 0.85

## the gate (game + tests): called from Drive.step with your car. g10: it opens only for a car that STOPS at a stop line
## (soft chime, 4.5 s), stays open while you are in the gateway, and closes behind you once you are 16 m away.
var held := false      # M7: the reception keeps your city key — the gate does not open for you from inside
var refused := 0       # times you stopped at the inside line while held (the game shows why, once per stop)
var _ref_on := false
func update_gate(dt: float, p: Vector2, v := 99.0, a := 0.0) -> void:
	var lx := p.x - O.x; var ly := p.y - O.y
	var in_mouth := lx > -4.5 and lx < 9.0 and absf(ly) < GATE_W / 2 + 1.0
	var line := at_line(p, a)
	var stopped_in := line == "in" and absf(v) < 0.5
	if held and stopped_in and float(gate.target) < 0.5:
		if not _ref_on:
			_ref_on = true; refused += 1
		line = ""
	elif not stopped_in:
		_ref_on = false
	if float(gate.target) < 0.5:
		if line != "" and absf(v) < 0.5:
			gate.target = 1.0; opened += 1
			if chime and chime.is_inside_tree():
				chime.play()
	elif not in_mouth and line == "" and p.distance_to(L(1.3, 0)) > CLOSE_AT:
		gate.target = 0.0
	gate.f = move_toward(float(gate.f), float(gate.target), dt / OPEN_S)
	_gate_solids()

## #22: shut = one solid across the gateway; moving or open = the two leaves where they are drawn
func _gate_solids() -> void:
	var f := float(gate.f)
	(gate.solid as Dictionary)["off"] = f > 0.01
	var k := smoothstep(0.0, 1.0, f) * SWING
	for ls in gate.leaves:
		var sd := float(ls.sd)
		var dir := Vector2(sin(k), -sd * cos(k))   # from the hinge to the leaf's free end (map)
		var c := L(2.8, sd * GATE_W / 2.0) + dir * (GATE_W / 4.0)
		ls.x = c.x; ls.y = c.y
		ls.a = (PI - k) if sd > 0 else k
		ls.off = f <= 0.01

## autopilot (tests): speed cap that stops the car at the stop line while the gate is shut
func pilot_cap(p: Vector2, a: float) -> float:
	if is_open():
		return 99.0
	var lx := p.x - O.x; var ly := p.y - O.y
	if absf(ly) > 9.0:
		return 99.0
	var ds := 99.0
	if sin(a) > 0.7 and lx < STOP_OUT and lx > STOP_OUT - 60.0:
		ds = (STOP_OUT - 2.6) - lx
	elif sin(a) < -0.7 and lx > STOP_IN and lx < STOP_IN + 60.0:
		ds = lx - (STOP_IN + 2.6)
	if ds > 60.0:
		return 99.0
	return sqrt(2.0 * 2.0 * maxf(ds, 0.0))

func _process(_dt: float) -> void:
	if leaves.size() == 2:
		var k := smoothstep(0.0, 1.0, float(gate.f)) * SWING
		leaves[0].rotation.y = k; leaves[1].rotation.y = -k
	if lamp_mat:
		var st_ := lamp_state()
		if st_ != _lamp_last:
			_lamp_last = st_
			var c: Color = {"off": Color(0.25, 0.18, 0.08), "amber": Color(1.0, 0.62, 0.08), "green": Color(0.15, 1.0, 0.35)}[st_]
			lamp_mat.albedo_color = c
			lamp_mat.emission_enabled = st_ != "off"
			lamp_mat.emission = c; lamp_mat.emission_energy_multiplier = 2.2

## M3 (owner): pillar lamps on the gate pylons — amber blinks once you have stopped and the gate starts, green while the
## leaves swing open / stand open, steady amber while it closes, off when shut
var lamp_mat: StandardMaterial3D
var _lamp_last := ""
func lamp_state() -> String:
	var f := float(gate.f)
	if float(gate.target) > 0.5:
		if f < 0.22:
			return "amber" if int(Time.get_ticks_msec() / 300) % 2 == 0 else "off"
		return "green"
	return "amber" if f > 0.02 else "off"

## 0..1 while the gate is opening (the game shows "Gate opening…" with this as its bar), -1 otherwise
func opening() -> float:
	if float(gate.target) > 0.5 and float(gate.f) < 0.999:
		return float(gate.f)
	return -1.0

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
		for p in [a, d, b]:   # g27: clockwise seen from the normal = Godot's front face (was a back face: no sun per pixel)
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
	var PV := PB.new()      # g10: warm sandstone pavers (Palace Drive inside the gate, the forecourt)
	_ground(V, A, W, PV)
	_walls(S)
	_gates(S)
	_gate_signs(S)
	_buildings(S)
	_garden(S, V, W)
	_arena(V, A)
	_beyond(S)
	var pav: Material = (world.mats.walk as Material).duplicate()
	if pav is StandardMaterial3D:
		var ps := pav as StandardMaterial3D
		ps.albedo_color = Color(ps.albedo_color.r * 1.0, ps.albedo_color.g * 0.86, ps.albedo_color.b * 0.66)
	elif pav is ShaderMaterial:   # #21: the pavement is a night-lit shader now (World._std_night)
		var pt0: Color = (pav as ShaderMaterial).get_shader_parameter("tint")
		(pav as ShaderMaterial).set_shader_parameter("tint", Color(pt0.r, pt0.g * 0.86, pt0.b * 0.66))
	var parts := [[S, mat, true], [V, world.mats.veg, false], [A, world.mats.asphalt, false], [W, world.mats.walk, false], [PV, pav, false]]
	for pt in parts:
		var mi: MeshInstance3D = (pt[0] as PB).mesh(pt[1])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if pt[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 1400.0
		add_child(mi)
		tris += (pt[0] as PB).tris; meshes += 1
	_leaves()
	_gate_names()
	_gate_aids()
	_marker()
	_palms_lamps()

const GRANITE := Color8(84, 74, 66)
const GRANITE_B := Color8(16, 16, 18)     # M3: black granite (Palace Road name stone)
const GRANITE_D := Color8(30, 30, 33)
const RUBY := Color8(150, 14, 36)        # #22: polished ruby (Palace Road name stone)
const RUBY_D := Color8(110, 8, 26)
func _ground(V: PB, A: PB, W: PB, PV: PB) -> void:
	var H := plot.size.y / 2.0 - 0.4
	# g10: Palace Drive inside the gate + the forecourt are warm sandstone pavers with a darker granite border (not
	# asphalt; world.gd draws the drive's asphalt only up to the gate). Stop lines in front of the gate, both ways.
	var dh := 5.9
	var pd: Array = world.net.edges.filter(func(e): return e.name == "Palace Drive")
	if not pd.is_empty():
		dh = float(pd[0].hw)
	PV.rect(LR(Rect2(-0.6, -dh, 146.6, 2 * dh)), 0.025, Color.WHITE)
	for sd in [1.0, -1.0]:
		V.rect(LR(Rect2(-0.6, (dh - 0.55) if sd > 0 else -dh, 146.6, 0.55)), 0.03, GRANITE)
	for i in 7:   # granite bands across the drive every 20 m
		V.rect(LR(Rect2(14.0 + i * 20.0, -dh, 0.45, 2 * dh)), 0.03, GRANITE)
	# M3 (owner): a WIDE stop bar across the whole road at each gate line (outside on Palace Road's asphalt)
	V.rect(LR(Rect2(STOP_OUT - 0.9, -dh + 0.15, 0.9, 2 * dh - 0.3)), 0.06, WHITE)  # stop bar outside
	V.rect(LR(Rect2(STOP_IN, -dh + 0.15, 0.9, 2 * dh - 0.3)), 0.06, WHITE)          # stop bar inside
	# lawns on both sides of the drive (the drive + its pavements are the road mesh)
	V.rect(LR(Rect2(0.4, 9.4, ZONE - 0.8, H - 9.4)), 0.02, GRASS)
	V.rect(LR(Rect2(0.4, -H, ZONE - 0.8, H - 9.4)), 0.02, GRASS)
	V.rect(LR(Rect2(146, -9.4, ZONE - 146.6, 18.8)), 0.02, GRASS)
	# forecourt paving + the turning circle (pavers, g10) with the drive's last metres
	W.rect(LR(L_PLAZA), 0.03, Color.WHITE)
	PV.rect(LR(Rect2(146, -5.9, CIRCLE.x - 146, 11.8)), 0.04, Color.WHITE)
	var ring := []
	for i in 28:
		var a := TAU * i / 28.0
		ring.append(L(CIRCLE.x + cos(a) * CIRCLE_R, CIRCLE.y + sin(a) * CIRCLE_R))
	PV.flat(ring, 0.04, Color.WHITE)
	for i in 28:   # granite ring round the turning circle
		var a0 := TAU * i / 28.0; var a1 := TAU * (i + 1) / 28.0
		var q := [L(CIRCLE.x + cos(a0) * CIRCLE_R, CIRCLE.y + sin(a0) * CIRCLE_R), L(CIRCLE.x + cos(a1) * CIRCLE_R, CIRCLE.y + sin(a1) * CIRCLE_R),
			L(CIRCLE.x + cos(a1) * (CIRCLE_R - 0.55), CIRCLE.y + sin(a1) * (CIRCLE_R - 0.55)), L(CIRCLE.x + cos(a0) * (CIRCLE_R - 0.55), CIRCLE.y + sin(a0) * (CIRCLE_R - 0.55))]
		V.flat(q, 0.05, GRANITE)
	# the short paved way from the circle to the (closed) inner gate
	W.rect(LR(Rect2(CIRCLE.x + CIRCLE_R - 1, -6, ZONE - CIRCLE.x - CIRCLE_R + 0.4, 12)), 0.035, Color.WHITE)
	# guest parking (10 bays off the drive)
	A.rect(LR(L_PARKING), 0.04, Color.WHITE)
	for i in 11:   # First Hour (owner: "the ped crossing is still inside my palace"): full-length stall lines in a row
		# read as a zebra from the drive — now short ticks at the back line and the front corners only
		var x := L_PARKING.position.x + 1.5 + i * 2.7
		V.rect(LR(Rect2(x - 0.06, 14.35, 0.12, 1.0)), 0.06, WHITE)
		V.rect(LR(Rect2(x - 0.06, 10.0, 0.12, 0.45)), 0.06, WHITE)
	V.rect(LR(Rect2(L_PARKING.position.x + 1.5, 15.35, 27.0, 0.12)), 0.06, WHITE)
	# garage apron + the service lane from the drive (also the way to the arena gate)
	A.rect(LR(L_APRON), 0.04, Color.WHITE)
	A.rect(LR(L_LANE), 0.04, Color.WHITE)
	for i in 7:   # learner bays in front of the 6 garage doors
		V.rect(LR(Rect2(L_GARAGE.position.x + i * 6.0 - 0.06, -34.0, 0.12, 5.6)), 0.06, WHITE)
	# M3 (owner): no zebra crossing on Palace Drive (people walk across freely inside the walls)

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
	## g10: two bronze leaves hinged at the pylons, gold frame; each carries HALF of the owner's monogram (both faces), so
	## the monogram parts in the middle as the gate swings open
	var hl := GATE_W / 2.0
	var tex_path := "res://textures/palace/monogram.png"
	var mono: StandardMaterial3D = null
	if ResourceLoader.exists(tex_path):
		mono = StandardMaterial3D.new()
		mono.albedo_texture = load(tex_path)
		mono.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; mono.alpha_scissor_threshold = 0.45
		mono.metallic = 0.75; mono.roughness = 0.3
		mono.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC; mono.cull_mode = BaseMaterial3D.CULL_DISABLED
		G.lite_mat(mono)
	for sd in [1.0, -1.0]:
		var P := PB.new()
		# local: hinge at (0, 0); the leaf runs towards the gate centre (−y for the north leaf, +y for the south one)
		var y0: float = -hl + 0.05 if sd > 0 else 0.05
		P.box(Rect2(-0.15, y0, 0.3, hl - 0.1), 0.05, 5.2, st(BRONZE, 0.2))
		P.box(Rect2(-0.2, y0, 0.4, hl - 0.1), 5.2, 5.45, st(GOLD, 0.6))                 # top rail
		P.box(Rect2(-0.19, y0, 0.38, hl - 0.1), 0.45, 0.65, st(GOLD, 0.6))              # kick rail
		for yy in [y0, y0 + hl - 0.1 - 0.22]:                                            # stiles at both edges
			P.box(Rect2(-0.19, yy, 0.38, 0.22), 0.05, 5.2, st(GOLD, 0.6))
		var mi := P.mesh(mat)
		var nd := Node3D.new(); nd.name = "GateLeaf%s" % ("N" if sd > 0 else "S")
		nd.add_child(mi)
		var hp := L(2.8, sd * hl)
		nd.position = G.v3(hp.x, hp.y)
		add_child(nd)
		leaves.append(nd)
		tris += P.tris; meshes += 1
		if mono:
			# one mesh per leaf: its half of the monogram on both faces, next to the meeting edge (local map y y_in..y_out).
			# Outside (west face) the texture runs north -> south (north leaf = left half); inside (east face) south -> north.
			var y_in: float = -hl + 0.05 if sd > 0 else hl - 0.05     # meeting edge
			var y_out: float = y_in + (2.3 if sd > 0 else -2.3)
			var st2 := SurfaceTool.new(); st2.begin(Mesh.PRIMITIVE_TRIANGLES)
			for face in [-1.0, 1.0]:
				var x: float = face * 0.205
				var u_in: float = 0.5                                     # the meeting edge is the middle of the monogram
				var u_out: float = (0.0 if sd > 0 else 1.0) if face < 0 else (1.0 if sd > 0 else 0.0)
				var nrm := Vector3(face, 0, 0)
				var A := [Vector3(x, 5.15, -y_in), Vector3(x, 5.15, -y_out), Vector3(x, 0.55, -y_out), Vector3(x, 0.55, -y_in)]
				var U := [Vector2(u_in, 0), Vector2(u_out, 0), Vector2(u_out, 1), Vector2(u_in, 1)]
				var order := [0, 1, 2, 0, 2, 3]
				# front-facing towards +normal: wind so the visible side looks along -nrm
				var front_ccw: bool = (A[1] - A[0]).cross(A[2] - A[0]).dot(nrm) > 0.0
				if not front_ccw:
					order = [0, 2, 1, 0, 3, 2]
				for i in order:
					st2.set_normal(nrm); st2.set_uv(U[i]); st2.add_vertex(A[i])
			var qm := MeshInstance3D.new(); qm.mesh = st2.commit(); qm.material_override = mono
			qm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nd.add_child(qm)
			tris += 4; meshes += 1
	_process(0.0)
	# the chime (made here: two soft bell notes)
	chime = AudioStreamPlayer3D.new(); chime.stream = _chime_wav(); chime.volume_db = -6.0; chime.unit_size = 18.0
	var cp := L(1.3, 0)
	chime.position = G.v3(cp.x, cp.y, 6.0)
	add_child(chime)

static func _chime_wav() -> AudioStreamWAV:
	var rate := 22050
	var dur := 2.2
	var n := int(rate * dur)
	var data := PackedByteArray(); data.resize(n * 2)
	var notes := [[784.0, 0.0], [1046.5, 0.32]]   # G5 then C6
	for i in n:
		var t := float(i) / rate
		var y := 0.0
		for nt in notes:
			var tt: float = t - float(nt[1])
			if tt < 0.0:
				continue
			var env := exp(-tt * 2.6) * minf(1.0, tt * 200.0)
			var f: float = nt[0]
			y += env * (sin(TAU * f * tt) * 0.6 + sin(TAU * f * 2.0 * tt) * 0.22 + sin(TAU * f * 3.01 * tt) * 0.1)
		data.encode_s16(i * 2, int(clampf(y * 0.45, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = rate; w.stereo = false; w.data = data
	return w

func _name_labels(parent: Node3D, pos: Vector3, face: float, ar_size: int, en_size: int, gap: float) -> void:
	## gold letters (Arabic over English, one Label3D = one draw) on a face looking along −x (face −1) or +x (+1)
	var l := Label3D.new()
	if ResourceLoader.exists("res://fonts/NotoSansArabic-Bold.woff2"):
		var fa: FontFile = load("res://fonts/NotoSansArabic-Bold.woff2")
		var fv := FontVariation.new(); fv.base_font = fa; fv.fallbacks = [ThemeDB.fallback_font]
		l.font = fv
	l.text = NAME_AR + "\n" + NAME_EN
	l.font_size = ar_size; l.pixel_size = 0.01; l.line_spacing = -0.25 * ar_size
	l.modulate = Color(0.98, 0.8, 0.38); l.outline_modulate = Color(0.32, 0.22, 0.1); l.outline_size = 6
	l.shaded = true; l.double_sided = false
	l.position = pos
	l.rotation.y = PI / 2 * face
	parent.add_child(l)
	tris += 2; meshes += 1

func _gate_names() -> void:
	## g10: the palace name in gold on the Grand Gate lintel (both faces)
	var p := L(-1.37, 0.0)   # the outside face (you read it as you stop at the line)
	_name_labels(self, G.v3(p.x, p.y, 8.85), -1.0, 92, 58, 1.25)

func _marker() -> void:
	## g10: a stone marker with the gold name where Palace Road leaves the Makkah Road roundabout, facing the ring
	var pr: Array = world.net.edges.filter(func(e): return e.name == "Palace Road")
	if pr.is_empty():
		return
	var e: Dictionary = pr[0]
	var ring: Dictionary = e.n0 if e.n0.kind == "ring" else e.n1
	var s0: float = 9.0 if is_same(ring, e.n0) else float(e.len) - 9.0
	var side := -1.0 if is_same(ring, e.n0) else 1.0   # east of the road
	var p: Vector2 = Net.at(e, s0, side * (float(e.hw) + Net.walk_w(e.type) + 2.6))
	var C := Vector2(ring.x, ring.y)
	var dv := (C - p).normalized()
	var nd := Node3D.new(); nd.name = "PalaceMarker"
	nd.position = G.v3(p.x, p.y)
	nd.rotation.y = atan2(-dv.y, -dv.x)
	add_child(nd)
	var P := PB.new()
	# #22 (owner: "my palace stone resembles the Kaaba — make it a red ruby stone with golden text"): no black block with
	# a gold band any more. A low sandstone plinth, a polished RUBY slab framed in gold, two sandstone end posts with
	# gold caps (breaks the block outline); the gold name sits on the ruby face.
	P.box(Rect2(-0.85, -3.7, 1.7, 7.4), 0.0, 0.28, st(TRIM, 1.0))                     # plinth
	P.box(Rect2(-0.7, -3.55, 1.4, 7.1), 0.28, 0.42, st(SAND2, 1.0))                     # step
	for sy in [-1.0, 1.0]:                                                              # end posts + gold caps
		P.box(Rect2(-0.55, sy * 3.05 - 0.45, 1.1, 0.9), 0.42, 2.55, st(SAND, 1.0))
		P.box(Rect2(-0.6, sy * 3.05 - 0.5, 1.2, 1.0), 2.55, 2.7, st(GOLD, 0.6))
		P.box(Rect2(-0.3, sy * 3.05 - 0.2, 0.6, 0.4), 2.7, 2.95, st(GOLD, 0.6))
	P.box(Rect2(-0.42, -2.6, 0.84, 5.2), 0.42, 2.2, st(RUBY, 0.52), st(RUBY_D, 0.52))  # the ruby slab
	P.box(Rect2(-0.46, -2.62, 0.92, 5.24), 0.42, 0.5, st(GOLD, 0.6))                    # gold frame: bottom
	P.box(Rect2(-0.46, -2.62, 0.92, 5.24), 2.2, 2.32, st(GOLD, 0.6))                    # gold frame: top
	var mi := P.mesh(mat)
	mi.visibility_range_end = 700.0
	nd.add_child(mi)
	tris += P.tris; meshes += 1
	marker_at = p
	_name_labels(nd, Vector3(-0.44, 1.3, 0.0), -1.0, 40, 28, 0.62)

var marker_at := Vector2.INF

## M3: posts + plates of the two "Stop here" signs (drawn with the stone, no extra draw call)
func _gate_signs(S: PB) -> void:
	for side in [1.0, -1.0]:
		var sp := L((STOP_OUT - 1.4) if side > 0 else (STOP_IN + 2.3), -7.6 if side > 0 else 7.6)
		S.box(Rect2(sp.x - 0.05, sp.y - 0.05, 0.1, 0.1), 0.0, 2.3, st(Color8(150, 150, 150), 1.0))
		S.box(Rect2(sp.x - 0.04, sp.y - 0.75, 0.08, 1.5), 1.45, 2.35, st(Color8(250, 250, 246), 1.0))

## M3 (owner's g10-a notes): make the gate clear — "STOP · قف" painted before each stop bar, a small sign "Stop here —
## the gate will open" at the right of the road, lamps on the pylons (lamp_state)
func _gate_aids() -> void:
	var arb: Font = null
	if ResourceLoader.exists("res://fonts/NotoSansArabic-Bold.woff2"):
		var fv := FontVariation.new(); fv.base_font = load("res://fonts/NotoSansArabic-Bold.woff2"); fv.fallbacks = [ThemeDB.fallback_font]
		arb = fv
	for side in [1.0, -1.0]:   # +1: outside, driving east (in); -1: inside, driving west (out)
		var lx: float = (STOP_OUT - 4.2) if side > 0 else (STOP_IN + 0.9 + 4.2)
		var ly: float = -3.0 if side > 0 else 3.0                           # the driving half of the road
		var paint := Label3D.new(); paint.text = "STOP · قف"; paint.font_size = 160; paint.pixel_size = 0.012
		if arb:
			paint.font = arb
		paint.modulate = Color(0.96, 0.96, 0.94); paint.outline_size = 0; paint.shaded = false
		var p := L(lx, ly)
		paint.position = G.v3(p.x, p.y) + Vector3(0, 0.08, 0)
		paint.rotation = Vector3(-PI / 2, (-PI / 2) if side > 0 else (PI / 2), 0)   # flat, letters read by the driver
		paint.rotation_order = EULER_ORDER_YXZ
		paint.visibility_range_end = 160.0
		add_child(paint)
		# the small sign at the right-hand side of the road, just before the bar
		var sl: float = (STOP_OUT - 1.4) if side > 0 else (STOP_IN + 2.3)
		var sy: float = -7.6 if side > 0 else 7.6
		var sp := L(sl, sy)
		var tx := Label3D.new(); tx.text = "STOP HERE · قف هنا\nthe gate will open"; tx.font_size = 22; tx.pixel_size = 0.01
		if arb:
			tx.font = arb
		tx.modulate = Color(0.75, 0.08, 0.08); tx.outline_size = 0; tx.shaded = true; tx.double_sided = false
		tx.position = G.v3(sp.x - 0.06 * side, sp.y) + Vector3(0, 1.9, 0)
		tx.rotation.y = (-PI / 2) if side > 0 else (PI / 2)
		tx.visibility_range_end = 120.0
		add_child(tx)
	# pylon lamps: one shared material (two faces of each pylon: towards the road outside and inside)
	lamp_mat = StandardMaterial3D.new(); lamp_mat.albedo_color = Color(0.25, 0.18, 0.08)
	var Lm := PB.new()
	for sd in [1.0, -1.0]:
		var yc: float = (GATE_W / 2 + 2.0) * sd
		for fx in [-2.0, 2.0]:
			var c := L(fx + 0.12 * signf(fx), yc - 2.0 * sd + 0.5 * sd)
			Lm.box(Rect2(c.x - 0.16, c.y - 0.16, 0.32, 0.32), 3.6, 4.1, Color.WHITE)
	var lm := Lm.mesh(lamp_mat); lm.name = "GateLamps"; add_child(lm); tris += Lm.tris; meshes += 1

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
	# M5: the exercise markings are drawn by ArenaView (arena_view.gd) from data/arena.json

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
	# g10 (owner: "Palace Road should be decorated to change the atmosphere"): a ceremonial avenue from the Makkah Road
	# roundabout to the gate — palm rows outside both pavements, palms in the planted median, lamps on both sides
	var rp := []; var rl := []
	var pr: Array = world.net.edges.filter(func(e): return e.name == "Palace Road")
	if not pr.is_empty():
		var e: Dictionary = pr[0]
		var hw: float = e.hw
		var out := hw + Net.walk_w(e.type) + 1.4
		var sx := 26.0
		while sx < float(e.len) - 16.0:
			for sd in [1.0, -1.0]:
				rp.append({"p": Net.at(e, sx, sd * out), "a": randf() * TAU, "s": 1.2})
			var ui := clampi(roundi((sx + 8.0) / float(e.len) * e.n), 0, e.n)
			if int(sx) % 32 < 16 and int(e.uo[ui]) != 1:
				rp.append({"p": Net.at(e, sx + 8.0, 0.0), "a": randf() * TAU, "s": 0.85})
			sx += 16.0
		var lx := 30.0
		while lx < float(e.len) - 16.0:
			var hd2 := Net.hd(e, lx)
			rl.append({"p": Net.at(e, lx, hw + 0.9), "a": hd2 - PI / 2.0})
			rl.append({"p": Net.at(e, lx, -hw - 0.9), "a": hd2 + PI / 2.0})
			lx += 32.0
	world._multi("PalaceRoadPalms", world._palm_mesh(), rp, 900.0, true)
	world._multi("PalaceRoadLamps", world._lamp_mesh(), rl, 600.0, false)
	world._multi("PalaceRoadPools", world._pool_mesh(), rl, 400.0, false, true)
	road_palms = rp.size(); road_lamps = rl.size()
	world._multi("PalacePalms", world._palm_mesh(), palms, 900.0, true)
	world._multi("PalaceLamps", world._lamp_mesh(), lamps, 600.0, false)
	world._multi("PalaceLampPools", world._pool_mesh(), lamps, 400.0, false, true)
	stats_palms = palms.size(); stats_lamps = lamps.size()

var stats_palms := 0
var road_palms := 0
var road_lamps := 0
var stats_lamps := 0
