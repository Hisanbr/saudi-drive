class_name World
extends Node3D
## Builds the Jeddah map in 3D from the road network — a port of js/src/01-world.js (roads, junction boxes with
## rounded kerb corners, roundabouts, medians, pavements, kerbs, markings) plus simple city scenery (buildings with
## windows, palms, street lamps). Everything is merged per 250 m cell and per material, so cells off screen or
## past the fog are not drawn.

const CHUNK := 250.0
var net: Net
var corners_clipped := 0   # v0.90: fillets shrunk so they stay off every arm's lanes
var sides: Array = []      # g6-b: straight junction sides with a kerb {a, b, n outward, W}
var ring_segs := 0         # g6-b: outer ring kerb pieces drawn
var sides_walked := 0      # g6-b: straight junction-side pavement pieces drawn
var corners: Array = []      # rounded junction corners {c: Vector2, R, W} (the kerb physics uses them)
var solids: Array = []       # walls at dead ends {x, y, a, w, d}
var reserved: Array = []     # Rect2 areas kept free of ordinary buildings (palace grounds, practice lot)
var palace: Palace = null    # M2: Zone A of Qasr al-Hisan (real map only)
var press: Press = null      # M3: Al-Habib Press (real map only)
var mall: Mall = null        # M6: Al Basateen Mall's car park (mission 8, real map only)
var mats := {}
var rng := RandomNumberGenerator.new()
var lamp_heads: Array = []   # MeshInstance3D / MultiMeshInstance3D shown lit at night
var light_pools: Array = []
var tex_level := "medium"    # low (colours only) | medium (1k) | high (2k)
var stats := {"cells": 0, "meshes": 0, "buildings": 0, "palms": 0, "lamps": 0, "signs": 0}
var signs := Signs.new()
var lights: Array = []        # traffic lights {kind: "junction"|"cross", n, e (approach), cs, dir, lamps: [red, amber, green] MeshInstance3D}
var cones: Array = []         # road-works cones {x, y, hit}
var cone_mm: MultiMeshInstance3D
var walkers: Array = []       # pedestrian figures (pool) {node}
var crossings: Array = []     # {e, cs, p (centre), a}

class MB:
	## mesh builder: quads into per-cell arrays (x, y map coords -> Vector3(x, h, -y)); uv = world metres
	## g26 "Speed 2": indexed — a quad is 4 corners + 6 indices (was 6 corners): a third fewer vertices to build, store,
	## load and send to the graphics chip; the same triangles in the same order (same look).
	var cells := {}
	var colored := false
	var csz := 250.0   # g26: cell size; pieces with no view range (asphalt, pavement, sand) use bigger cells = fewer draws
	static var off := false
	func _cell(x: float, y: float) -> Array:
		var k := Vector2i(floori(x / csz), floori(y / csz))
		if not cells.has(k):
			cells[k] = [PackedVector3Array(), PackedVector2Array(), PackedColorArray(), PackedVector3Array(), PackedInt32Array()]
		return cells[k]
	static func _q(m: Array, i0: int, i1: int, i2: int, i3: int, i4: int, i5: int) -> void:
		var n: int = m[0].size() - 4
		m[4].append(n + i0); m[4].append(n + i1); m[4].append(n + i2); m[4].append(n + i3); m[4].append(n + i4); m[4].append(n + i5)
	func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, h: float, col := Color.WHITE) -> void:
		if off: return
		var m := _cell(a.x, a.y)
		for q in [a, b, c, d]:
			m[0].append(Vector3(q.x, h, -q.y)); m[1].append(Vector2(q.x, -q.y)); m[2].append(col); m[3].append(Vector3.UP)
		if (b - a).cross(c - a) + (c - a).cross(d - a) < 0.0:   # keep every flat face wound the same way (faces up)
			_q(m, 0, 3, 2, 0, 2, 1)
		else:
			_q(m, 0, 1, 2, 0, 2, 3)
	func vquad(a: Vector2, b: Vector2, h0: float, h1: float, col := Color.WHITE) -> void:
		if off: return
		## vertical face from a to b, heights h0..h1
		var m := _cell(a.x, a.y)
		var n := Vector3(b.y - a.y, 0, b.x - a.x).normalized()
		var P := [Vector3(a.x, h0, -a.y), Vector3(b.x, h0, -b.y), Vector3(b.x, h1, -b.y), Vector3(a.x, h1, -a.y)]
		for i in 4:
			m[0].append(P[i]); m[1].append(Vector2(P[i].x + P[i].z, P[i].y)); m[2].append(col); m[3].append(n)
		_q(m, 0, 1, 2, 0, 2, 3)
	func vquad_uv(a: Vector2, b: Vector2, h0: float, h1: float, uv: Rect2, n2: Vector2) -> void:
		if off: return
		## vertical textured face a -> b (a = viewer's left), uv = atlas cell
		var m := _cell(a.x, a.y)
		var n := Vector3(n2.x, 0, -n2.y)
		var P := [Vector3(a.x, h0, -a.y), Vector3(b.x, h0, -b.y), Vector3(b.x, h1, -b.y), Vector3(a.x, h1, -a.y)]
		var U := [Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y), Vector2(uv.end.x, uv.position.y), uv.position]
		for i in 4:
			m[0].append(P[i]); m[1].append(U[i]); m[2].append(Color.WHITE); m[3].append(n)
		_q(m, 0, 1, 2, 0, 2, 3)
	## H1: a face with its own height at each corner (bridge decks, ramps); n = its normal
	func quad_h(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ha: float, hb: float, hc: float, hd: float, col := Color.WHITE) -> void:
		if off: return
		var m := _cell(a.x, a.y)
		var P: Array[Vector3] = [Vector3(a.x, ha, -a.y), Vector3(b.x, hb, -b.y), Vector3(c.x, hc, -c.y), Vector3(d.x, hd, -d.y)]
		var n: Vector3 = (P[1] - P[0]).cross(P[2] - P[0]).normalized()
		var flip := n.y < 0.0
		if flip:
			n = -n
		for i in 4:
			m[0].append(P[i]); m[1].append(Vector2(P[i].x, P[i].z)); m[2].append(col); m[3].append(n)
		if flip:
			_q(m, 0, 3, 2, 0, 2, 1)
		else:
			_q(m, 0, 1, 2, 0, 2, 3)
	## H1: a vertical-ish face a -> b, bottom heights a0 / b0, top heights a1 / b1 (bridge sides, barriers)
	func wall_h(a: Vector2, b: Vector2, a0: float, b0: float, a1: float, b1: float, col := Color.WHITE) -> void:
		if off: return
		var m := _cell(a.x, a.y)
		var n := Vector3(b.y - a.y, 0, b.x - a.x).normalized()
		var P := [Vector3(a.x, a0, -a.y), Vector3(b.x, b0, -b.y), Vector3(b.x, b1, -b.y), Vector3(a.x, a1, -a.y)]
		for i in 4:
			m[0].append(P[i]); m[1].append(Vector2(P[i].x + P[i].z, P[i].y)); m[2].append(col); m[3].append(n)
		_q(m, 0, 1, 2, 0, 2, 3)
	## g27: any 3D quad with its own corner normals (monuments: lathe + tube shapes). Wound so the outside (the side the
	## normals point to) is counter-clockwise like every face above (build() turns them into front faces).
	func quad3(P: Array, N: Array, col := Color.WHITE) -> void:
		if off: return
		var m := _cell(P[0].x, -P[0].z)
		var nn: Vector3 = N[0] + N[1] + N[2] + N[3]
		var flip: bool = ((P[2] - P[0]) as Vector3).cross(P[3] - P[1]).dot(nn) < 0.0   # diagonals: fine when 2 corners meet (cone tips)
		for i in 4:
			m[0].append(P[i]); m[1].append(Vector2(P[i].x + P[i].z, P[i].y)); m[2].append(col); m[3].append(N[i])
		if flip:
			_q(m, 0, 3, 2, 0, 2, 1)
		else:
			_q(m, 0, 1, 2, 0, 2, 3)
	func tri(a: Vector2, b: Vector2, c: Vector2, h: float, col := Color.WHITE) -> void:
		if off: return
		var m := _cell(a.x, a.y)
		var Q := [a, b, c] if (b - a).cross(c - a) >= 0.0 else [a, c, b]
		var n0: int = m[0].size()
		for q in Q:
			m[0].append(Vector3(q.x, h, -q.y)); m[1].append(Vector2(q.x, -q.y)); m[2].append(col); m[3].append(Vector3.UP)
		m[4].append(n0); m[4].append(n0 + 1); m[4].append(n0 + 2)
	## g27 (the "cheap Vice City" look): every face above is wound counter-clockwise seen from its normal, but Godot's
	## front faces are CLOCKWISE. With cull_disabled the back face was drawn with its normal turned round, so per-pixel
	## lighting saw the ground facing DOWN: no sun on roads / pavement / sand at all (only the sky's ambient) and no
	## shadows on them. Turning each triangle round here makes the faces front faces (normals unchanged).
	static func front_faces(ix: PackedInt32Array) -> PackedInt32Array:
		var o := ix.duplicate()
		for t in range(0, o.size() - 2, 3):
			var b := o[t + 1]; o[t + 1] = o[t + 2]; o[t + 2] = b
		return o
	func build(parent: Node3D, mat: Material, vis_end: float, stats: Dictionary) -> void:
		for k in cells:
			var m: Array = cells[k]
			if m[0].is_empty():
				continue
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = m[0]; arr[Mesh.ARRAY_TEX_UV] = m[1]; arr[Mesh.ARRAY_NORMAL] = m[3]; arr[Mesh.ARRAY_INDEX] = front_faces(m[4])
			if colored:
				arr[Mesh.ARRAY_COLOR] = m[2]
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(0, mat)
			var mi := MeshInstance3D.new()
			mi.mesh = am
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_end > 0.0:
				mi.visibility_range_end = vis_end
			parent.add_child(mi)
			stats.meshes += 1

# ---------------------------------------------------------------- g24 light pass: buildings lit per pixel on PC High
## (phones keep the cheap per-corner lighting): sun shadows fall on walls properly and the walls shade smoothly
var _bld_vtx: Shader = null
var _bld_px: Shader = null
var _glow := false
func set_pc_light(on: bool) -> void:
	_glow = on
	if not mats.has("bld"):
		return
	var m: ShaderMaterial = mats.bld
	if _bld_vtx == null:
		_bld_vtx = m.shader
	if on and _bld_px == null:
		_bld_px = Shader.new(); _bld_px.code = _bld_vtx.code.replace(", vertex_lighting;", ";")
	m.shader = _bld_px if on else _bld_vtx

# ---------------------------------------------------------------- materials
func _tex_mat(key: String, tint: Color, low_col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	var A: Dictionary = G.data.get("assets", {}).get("textures", {}).get(key, {})
	if tex_level != "low" and not A.is_empty():
		var dir := "res://%s/%s/" % [A["dir"], "2k" if tex_level == "high" else "1k"]
		if not ResourceLoader.exists(dir + "color.jpg"):
			dir = "res://%s/1k/" % A["dir"]   # the phone app ships 1K only
		if ResourceLoader.exists(dir + "color.jpg"):
			m.albedo_texture = load(dir + "color.jpg")
			m.albedo_color = tint
			if ResourceLoader.exists(dir + "normal.jpg") and not G.lite():
				m.normal_enabled = true; m.normal_texture = load(dir + "normal.jpg"); m.normal_scale = 0.6
			if ResourceLoader.exists(dir + "roughness.jpg") and not G.lite():
				m.roughness_texture = load(dir + "roughness.jpg"); m.roughness = 1.0
			var tile := float(A.get("tile", 4))
			m.uv1_scale = Vector3(1.0 / tile, 1.0 / tile, 1)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			G.lite_mat(m)
			return m
	m.albedo_color = low_col
	G.lite_mat(m)
	return m

func _make_mats() -> void:
	if logic_only:
		return
	mats.asphalt = _road_mat(_tex_mat("asphalt", Color8(118, 118, 122), Color8(56, 58, 62)))   # dark like the web; chat #11 shader
	mats.walk = _tex_mat("pavement", Color8(242, 234, 216), Color8(205, 196, 178))
	mats.sand = _sand_mat(_tex_mat("sand", Color8(243, 217, 166), Color8(222, 196, 150)))
	var paint := ShaderMaterial.new()   # chat #11: worn markings + paver aprons (shaders/paint.gdshader)
	paint.shader = _lite_shader("res://shaders/paint.gdshader")
	paint.set_shader_parameter("noise", _sand_noise())
	mats.paint = paint
	var bld := ShaderMaterial.new()
	bld.shader = load("res://scripts/building.gdshader")
	# g30: the owner's shop-front + apartment wall sheets (textures/city); "low" textures keep the drawn facades
	if tex_level != "low" and ResourceLoader.exists("res://textures/city/shops.jpg") and ResourceLoader.exists("res://textures/city/walls.jpg"):
		bld.set_shader_parameter("shops", load("res://textures/city/shops.jpg"))
		bld.set_shader_parameter("walls", load("res://textures/city/walls.jpg"))
		bld.set_shader_parameter("use_tex", 1.0)
	mats.bld = bld
	var veg := StandardMaterial3D.new()
	veg.vertex_color_use_as_albedo = true; veg.roughness = 0.85; veg.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats.veg = veg
	G.lite_mat(veg)
	var brass := StandardMaterial3D.new()   # g27: roundabout sculptures
	brass.vertex_color_use_as_albedo = true; brass.metallic = 0.55; brass.roughness = 0.32; brass.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats.brass = brass
	G.lite_mat(brass)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color8(110, 112, 116); lamp.metallic = 0.4; lamp.roughness = 0.5
	mats.lamp = lamp
	G.lite_mat(lamp)
	var head := StandardMaterial3D.new()
	head.albedo_color = Color8(235, 235, 220); head.emission_enabled = true; head.emission = Color(1.0, 0.85, 0.55); head.emission_energy_multiplier = 0.0
	mats.head = head
	# g33 "Realism": palm bark + fronds (textured; textures/veg)
	var bark := ShaderMaterial.new(); bark.shader = _lite_shader("res://shaders/bark.gdshader")
	if ResourceLoader.exists("res://textures/veg/bark.jpg"):
		bark.set_shader_parameter("tex", load("res://textures/veg/bark.jpg"))
	mats.bark = bark
	var frond := ShaderMaterial.new(); frond.shader = _lite_shader("res://shaders/frond.gdshader")
	if ResourceLoader.exists("res://textures/veg/frond.png"):
		frond.set_shader_parameter("tex", load("res://textures/veg/frond.png"))
	mats.frond = frond
	# #21: the plain materials become the night-lit shader (street lamps + headlights reach them)
	for k in ["walk", "veg", "brass", "lamp"]:
		mats[k] = _std_night(mats[k])
	var pool := StandardMaterial3D.new()
	pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; pool.albedo_texture = _pool_tex(); pool.albedo_color = Color(1.0, 0.78, 0.45, 0.55)
	pool.no_depth_test = false; pool.render_priority = 1
	mats.pool = pool
	for k in mats:   # v0.90: the cached city finds its live materials again by these names
		(mats[k] as Material).resource_name = "w:" + k

func _pool_tex() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for i in 64:
		for j in 64:
			var d := Vector2(i - 31.5, j - 31.5).length() / 32.0
			var k := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(i, j, Color(1, 1, 1, k * k))
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- helpers (same as the web)
static func off2(p: Vector2, a: float, d: float) -> Vector2:
	var r := G.RT(a)
	return p + r * d

static func box2(cx: float, cy: float, a: float, du0: float, du1: float, dv0: float, dv1: float) -> Array:
	var f := G.F(a); var r := G.RT(a); var c := Vector2(cx, cy)
	return [c + r * du0 + f * dv0, c + r * du1 + f * dv0, c + r * du1 + f * dv1, c + r * du0 + f * dv1]

## straight ribbon from p0 to p1 (heading a), between right-offsets l..r, at height h; dash = [period, on] metres
func ribbon(mb: MB, p0: Vector2, p1: Vector2, a: float, l: float, r: float, h: float, col := Color.WHITE, dash := [], seg := 25.0) -> void:
	var L := p0.distance_to(p1)
	if L < 0.01:
		return
	var f := (p1 - p0) / L
	if dash.is_empty():
		var n := maxi(1, ceili(L / seg))
		for i in n:
			var A := p0 + f * (L * i / n)
			var B := p0 + f * (L * (i + 1) / n)
			mb.quad(off2(A, a, l), off2(A, a, r), off2(B, a, r), off2(B, a, l), h, col)
	else:
		var s := 0.0
		while s < L:
			var e := minf(s + float(dash[1]), L)
			var A := p0 + f * s
			var B := p0 + f * e
			mb.quad(off2(A, a, l), off2(A, a, r), off2(B, a, r), off2(B, a, l), h, col)
			s += float(dash[0])

## ribbon along edge e from s0 to s1 (any shape): offsets l..r to the right of the edge direction. Straight edges use the
## plain ribbon; curved ones join quads at the edge's drawing stations (knots) so there are no gaps on the outside of a bend.
func ribbon_e(mb: MB, e: Dictionary, s0: float, s1: float, l: float, r: float, h: float, col := Color.WHITE, dash := []) -> void:
	if s1 - s0 < 0.01:
		return
	if e.has("zs"):   # H1: a road with a height profile (bridge, ramp up): every piece follows the deck
		_ribbon_z(mb, e, s0, s1, l, r, h, col, dash)
		return
	if e.straight:
		ribbon(mb, Net.at(e, s0), Net.at(e, s1), e.a, l, r, h, col, dash)
		return
	var V := func(s: float, o: float) -> Vector2: return Net.at(e, s, o)
	if dash.is_empty():
		var st: Array = [s0]
		for k in e.knots:
			if k > s0 + 0.05 and k < s1 - 0.05:
				st.append(k)
		st.append(s1)
		for i in st.size() - 1:
			var a: float = st[i]; var b: float = st[i + 1]
			mb.quad(V.call(a, l), V.call(a, r), V.call(b, r), V.call(b, l), h, col)
	else:
		var s := s0
		while s < s1:
			var se := minf(s + float(dash[1]), s1)
			var m := (s + se) / 2.0
			mb.quad(V.call(s, l), V.call(s, r), V.call(m, r), V.call(m, l), h, col)
			mb.quad(V.call(m, l), V.call(m, r), V.call(se, r), V.call(se, l), h, col)
			s += float(dash[0])

## H1: ribbon on a road with a height profile: pieces ≤ 8 m (5 m where it climbs), each corner at its own height
func _ribbon_z(mb: MB, e: Dictionary, s0: float, s1: float, l: float, r: float, h: float, col: Color, dash: Array) -> void:
	var V := func(s: float, o: float) -> Vector2: return Net.at(e, s, o)
	var Z := func(s: float) -> float: return Net.z_at(e, s) + h
	var pieces: Array = []
	if dash.is_empty():
		var s := s0
		while s < s1 - 0.01:
			var stp := 8.0 if absf(Net.slope_at(e, s)) < 0.005 and e.straight else 5.0
			var se := minf(s + stp, s1)
			pieces.append([s, se]); s = se
	else:
		var s2 := s0
		while s2 < s1:
			pieces.append([s2, minf(s2 + float(dash[1]), s1)])
			s2 += float(dash[0])
	for pc in pieces:
		var a: float = pc[0]; var b: float = pc[1]
		var za: float = Z.call(a); var zb: float = Z.call(b)
		mb.quad_h(V.call(a, l), V.call(a, r), V.call(b, r), V.call(b, l), za, za, zb, zb, col)

## red-white kerb along edge e (1 m blocks), vertical face towards the road
func kerb_e(mb: MB, e: Dictionary, s0: float, s1: float, l: float, r: float, h: float, face_l: bool) -> void:
	if e.straight:
		kerb(mb, Net.at(e, s0), Net.at(e, s1), e.a, l, r, h, face_l)
		return
	var n := maxi(1, roundi(s1 - s0))
	for i in n:
		var a := s0 + (s1 - s0) * i / n
		var b := s0 + (s1 - s0) * (i + 1) / n
		var col := KERB_R if i % 2 == 0 else KERB_W
		mb.quad(Net.at(e, a, l), Net.at(e, a, r), Net.at(e, b, r), Net.at(e, b, l), h, col)
		var o := l if face_l else r
		mb.vquad(Net.at(e, a, o), Net.at(e, b, o), 0.0, h, col)

const WHITE := Color(0.93, 0.93, 0.9)
const YELLOW := Color(0.95, 0.78, 0.2)
const KERB_R := Color(0.72, 0.16, 0.14)
const KERB_W := Color(0.92, 0.92, 0.9)
const GREEN := Color(0.33, 0.5, 0.22)

func kerb(mb: MB, p0: Vector2, p1: Vector2, a: float, l: float, r: float, h: float, face_l: bool) -> void:
	## red-white kerb, 1 m blocks, with its vertical face towards the road
	var L := p0.distance_to(p1)
	var f := (p1 - p0) / maxf(L, 0.01)
	var n := maxi(1, roundi(L))
	for i in n:
		var A := p0 + f * (L * i / n)
		var B := p0 + f * (L * (i + 1) / n)
		var col := KERB_R if i % 2 == 0 else KERB_W
		mb.quad(off2(A, a, l), off2(A, a, r), off2(B, a, r), off2(B, a, l), h, col)
		var o := l if face_l else r
		mb.vquad(off2(A, a, o), off2(B, a, o), 0.0, h, col)

# ---------------------------------------------------------------- build
# ---------------------------------------------------------------- v0.90 city cache
## The meshes of roads, signs, buildings, palms and lamps are saved once (user://cache) and loaded the next time:
## the road logic (corners, kerbs, signs list, lights) is still worked out every start, only the drawing is skipped.
const CACHE_V := 9   # g33: textured palms (bark + frond cards);  g31-b: splitter solids are not drawn as wall boxes (7 drew beige 3 m cubes on every splitter); 7: solid splitters; 6: painted shadows   # g30: painted shadows need the footprints (shade_src) in the saved city
#  # g25: near / far palms + lamps; g26: junction results saved with the city, indexed meshes
var _restore: Node = null     # the cached city meshes (set by cache_try before stage 0)
var _static_from := 0
var cache_path := ""

func cache_try(key: String) -> bool:
	DirAccess.make_dir_recursive_absolute("user://cache")
	cache_path = "user://cache/world-%s.scn" % key
	if not FileAccess.file_exists(cache_path):
		return false
	var ps = ResourceLoader.load(cache_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if ps is PackedScene:
		_restore = (ps as PackedScene).instantiate()
		if _restore and _restore.get_child_count() < 3:   # broken / empty cache: build as usual
			_restore.free(); _restore = null
	_logic = _restore.get_meta("logic", {}) if _restore else {}
	return _restore != null

## g25 "Speed": the city drawn at build time (tests/bake.tscn in CI) and shipped inside the laptop and browser game, so
## their first start (the browser: every start, it keeps no saved city) skips drawing the roads and the scenery.
## Phones keep their own saved city (a shipped one would make every content update ~18 MB bigger).
func baked_try(variant: String, dk: int) -> bool:
	var bp := "res://baked/city-%s.scn" % variant
	if not ResourceLoader.exists(bp):
		return false
	var ps = ResourceLoader.load(bp, "", ResourceLoader.CACHE_MODE_IGNORE)
	if ps is PackedScene:
		_restore = (ps as PackedScene).instantiate()
		if _restore and (_restore.get_child_count() < 3 or int(_restore.get_meta("dk", 0)) != dk):   # made from other map data
			_restore.free(); _restore = null
	baked = _restore != null
	_logic = _restore.get_meta("logic", {}) if _restore else {}
	return baked

var baked := false   # this start uses the shipped city
## g26 "Speed 2": what the junction + roundabout drawing works out for the car (kerb corners, straight kerb sides, the ring
## walls) is saved with the city. A start from the saved / shipped city takes it from there instead of working through
## every junction again only to throw the drawing away (~1.3 s of the start). Same numbers, so the car behaves the same.
var _logic := {}
const LOGIC_KEYS := ["corners", "sides", "ring_wall", "corners_clipped", "sides_walked", "ring_segs", "ring_merged", "road_solids", "pillars", "desert", "shade_src"]
const BIG_CELL := 500.0      # g26: asphalt + pavement mesh cells (were 250 m: 4x the draws for the same picture)
var road_solids: Array = []   # walls that drawing the roads makes (H1 bridge pillars)
func logic_snapshot() -> Dictionary:
	var o := {}
	for k in LOGIC_KEYS:
		o[k] = get(k)
	return o
func _logic_restore(L: Dictionary) -> void:
	for k in LOGIC_KEYS:
		if k == "road_solids" or k == "pillars" or k == "desert":   # set with the roads / the scenery
			continue
		if L.has(k):
			var v = L[k]
			set(k, v.duplicate(true) if (v is Array or v is Dictionary) else v)
var bake_dk := 0     # set when baking: the map data the city was made from

func _cache_restore() -> void:
	var by := {}
	for k in mats:
		by["w:" + k] = mats[k]
	if signs.mat:
		by["s:plate"] = signs.mat; by["s:back"] = signs.back_mat
	rng.state = int(_restore.get_meta("rng", rng.state))
	stats = _restore.get_meta("stats", stats)
	for c in _restore.get_children():
		_own(c, null); c.owner = null
		_restore.remove_child(c); add_child(c)
		_remap(c, by)
	var lp := get_node_or_null("LampPools")
	if lp:
		for c in lp.get_children():
			light_pools.append(c)
	_restore.free(); _restore = null

static func _remap(n: Node, by: Dictionary) -> void:
	var mesh: Mesh = null
	if n is MeshInstance3D:
		mesh = (n as MeshInstance3D).mesh
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
		mesh = (n as MultiMeshInstance3D).multimesh.mesh
	if n is GeometryInstance3D and (n as GeometryInstance3D).material_override and by.has((n as GeometryInstance3D).material_override.resource_name):
		(n as GeometryInstance3D).material_override = by[(n as GeometryInstance3D).material_override.resource_name]
	if mesh:
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			if m and by.has(m.resource_name):
				mesh.surface_set_material(i, by[m.resource_name])
	for c in n.get_children():
		_remap(c, by)

## after stage 2: save the meshes made in stages 1–2 (one time, ~1 s)
func _cache_save() -> void:
	if cache_path == "" or logic_only:
		return
	var holder := Node3D.new()
	var kids: Array = []
	for i in range(_static_from, get_child_count()):
		kids.append(get_child(i))
	for c in kids:
		remove_child(c); holder.add_child(c)
		c.owner = holder
		_own(c, holder)
	holder.set_meta("rng", rng.state); holder.set_meta("stats", stats); holder.set_meta("logic", logic_snapshot())
	if bake_dk != 0:
		holder.set_meta("dk", bake_dk)
	var ps := PackedScene.new()
	var ok := ps.pack(holder) == OK and ResourceSaver.save(ps, cache_path, ResourceSaver.FLAG_COMPRESS) == OK
	if bake_dk != 0:
		print("BAKED ", cache_path, " ", ok)
	for c in kids:
		_own(c, null); c.owner = null
		holder.remove_child(c); add_child(c)
	holder.free()
	for f in DirAccess.get_files_at("user://cache") if bake_dk == 0 else []:   # old versions of the city
		if f.begins_with("world-") and "user://cache/" + f != cache_path:
			DirAccess.remove_absolute("user://cache/" + f)
	if not ok:
		DirAccess.remove_absolute(cache_path)

static func _own(n: Node, o: Node) -> void:
	for c in n.get_children():
		c.owner = o
		_own(c, o)

var logic_only := false   # headless tests: the road geometry the rules need (corners, walls), no meshes

func build(n: Net, quality_tex := "medium") -> void:
	for st in 4:
		build_stage(n, quality_tex, st)

var _B := {}
## the build in 4 stages (the game shows its menu first and builds the city behind it, one stage per frame)
func build_stage(n: Net, quality_tex: String, st: int) -> void:
	match st:
		0:
			net = n
			MB.off = _restore != null
			tex_level = quality_tex
			rng.seed = 20261203
			_make_mats()
			reserved = [Rect2(500, 195, 280, 585), Rect2(2000, -1360, 560, 360)]   # Qasr Hisan al-Mamu grounds, practice ground
			if not net.reserved.is_empty():   # v0.80 real map: the map says where its plots are
				reserved = net.reserved.map(func(r): return Rect2(float(r.x), float(r.y), float(r.w), float(r.h)))
			open_ground = reserved.duplicate()
			for r in net.reserved:   # M2: the palace estate, Zone A (walls + buildings are solids even in headless tests)
				if str(r.get("kind", "")) == "palace" and palace == null:
					palace = Palace.new(); palace.name = "Palace"; add_child(palace)
					palace.setup(self, Rect2(float(r.x), float(r.y), float(r.w), float(r.h)))
			for pl in net.places:   # M3: Al-Habib Press (landmark + mission 4's kerb parking); its plot stays free
				if str(pl.get("id", "")) == "alhabib" and press == null:
					press = Press.new(); press.name = "Press"; add_child(press)
					press.setup(self, pl)
					if press.bounds.size != Vector2.ZERO:
						reserved.append(press.bounds)
				var MD: Dictionary = G.data.get("missions", {}).get("mall", {})
				if not MD.is_empty() and str(pl.get("id", "")) == str(MD.get("place", "")) and mall == null:
					mall = Mall.new(); mall.name = "Mall"; add_child(mall)
					mall.setup(self, pl, MD)
					if mall.bounds.size != Vector2.ZERO:
						reserved.append(mall.bounds)
						solids.append_array(mall.solids)
			_B ={"asphalt": MB.new(), "paint": MB.new(), "walk": MB.new()}
			_B.paint.colored = true
			_B.asphalt.csz = BIG_CELL; _B.walk.csz = BIG_CELL
			var fast := _restore != null and not _logic.is_empty()   # g26: the saved city carries the junction results
			if _restore == null:   # roads are only drawing (the cached city has them)
				var s0 := solids.size()
				for e in net.edges:
					draw_road(_B, e)
				road_solids = solids.slice(s0)
			elif fast:
				# g26 fix: the bridge pillars' walls come from drawing the roads, so a start from the saved city had none
				road_solids = (_logic.get("road_solids", []) as Array).duplicate(true)
				pillars = int(_logic.get("pillars", 0))
				solids.append_array(road_solids)
			if fast:
				_logic_restore(_logic)
			for nd in net.nodes:
				if nd.kind == "junction":
					if not fast:
						draw_junction(_B, nd)
				elif nd.kind == "ring":
					if not fast:
						draw_ring(_B, nd)
				elif nd.kind == "end" and nd.wall:
					var e: Dictionary = nd.edges[0]
					var E := net.edge_end(e, nd)
					var f := G.F(E.hIn)
					solids.append({"x": E.p.x + f.x * 4, "y": E.p.y + f.y * 4, "a": E.hIn, "w": 2 * e.hw + 10, "d": 6.0})
			_street_features(_B)
		1:
			if logic_only:
				return
			draw_lane_arrows(_B)
			signs.place_all(net)
			for k in G.data["rules"]["fines"]:
				var sg = G.data["rules"]["fines"][k].sign
				if sg != null and sg != "" and sg != "speed":
					signs.cell_of(str(sg))
			for e in net.edges:
				for i in range(0, e.n + 1, 10):
					signs.cell_of("speed:%d" % int(e.lim[i]))
			var plates := MB.new()
			var poles := MB.new(); poles.colored = true
			signs.build_meshes(plates, poles)
			stats.signs = signs.list.size()
			_static_from = get_child_count()
			if _restore:
				signs.make_material()
				return
			var roads := Node3D.new(); roads.name = "Roads"; add_child(roads)
			_B.asphalt.build(roads, mats.asphalt, 0.0, stats)
			_B.paint.build(roads, mats.paint, 420.0, stats)
			_B.walk.build(roads, mats.walk, 0.0, stats)
			stats.cells = _B.asphalt.cells.size()
			var sn := Node3D.new(); sn.name = "Signs"; add_child(sn)
			plates.build(sn, signs.make_material(), 330.0, stats)
			signs.back_mb.build(sn, signs.back_mat, 330.0, stats)
			poles.build(sn, mats.paint, 330.0, stats)
			_ground()
			_walls()
		2:
			if logic_only:
				return
			if _restore:
				_cache_restore()
				if _logic.has("desert"):
					desert = (_logic.desert as Dictionary).duplicate()
				else:
					_desert()   # a saved city from before g26
			else:
				_scenery()
				_desert()   # g26: the dunes + scrub are saved with the city too (~0.1 s of every start)
				_cache_save()
			MB.off = false
		3:
			if logic_only:
				return
			_lights_build()
			_cones_build()
			_walkers_build()
			if palace:
				palace.build_meshes()
			if press:
				press.build_meshes()
			if mall:
				mall.build_meshes()
			_xway_furniture()
			_B = {}

func draw_road(B: Dictionary, e: Dictionary) -> void:
	if e.type == "carriage" or e.type == "ramp":
		_draw_xway(B, e)
		return
	var typ: String = e.type
	var hw: float = e.hw
	var med: float = e.med
	var L: float = e.len
	var city := Net.urban(typ)
	var ave := Net.median(typ)
	var hwy := typ == "highway" or ave
	# g10: Palace Drive is asphalt only up to the Grand Gate (inside: the palace's sandstone pavers, no road paint)
	var La := L
	if palace and e.get("private", false) and e.name == "Palace Drive" and e.straight:
		La = clampf((palace.O - Net.at(e, 0.0)).dot(G.F(e.a)) - 0.6, 0.0, L)
	var rib := func(mb: MB, l: float, r: float, h: float, col := Color.WHITE, dash := []) -> void: ribbon_e(mb, e, 0.0, La, l, r, h, col, dash)
	rib.call(B.asphalt, -hw, hw, 0.02)
	if ave:
		# raised planted median, open where a U-turn opening is (uo)
		var runs := _runs(e)
		for rr in runs:
			var s0: float = rr[0] * L; var s1: float = rr[1] * L
			kerb_e(B.paint, e, s0, s1, -med / 2, -med / 2 + 0.25, 0.17, true)
			kerb_e(B.paint, e, s0, s1, med / 2 - 0.25, med / 2, 0.17, false)
			ribbon_e(B.paint, e, s0, s1, -med / 2 + 0.25, med / 2 - 0.25, 0.19, GREEN if typ != "freeway" else Color(0.76, 0.66, 0.48))
	elif e.center == "double":
		rib.call(B.paint, -0.28, -0.12, 0.04, WHITE); rib.call(B.paint, 0.12, 0.28, 0.04, WHITE)
	elif e.center == "solid":
		rib.call(B.paint, -0.08, 0.08, 0.04, WHITE)
	else:
		rib.call(B.paint, -0.08, 0.08, 0.04, WHITE, [9, 4])
	if hwy:
		var lanes: int = maxi(2, e.lanes)
		for k in range(1, lanes):
			for sd in [-1.0, 1.0]:
				var u: float = sd * (med / 2 + k * Net.LANE)
				rib.call(B.paint, u - 0.07, u + 0.07, 0.04, WHITE, [9, 4])
		if not ave:
			rib.call(B.paint, -hw + 0.2, -hw + 0.35, 0.04, YELLOW); rib.call(B.paint, hw - 0.35, hw - 0.2, 0.04, YELLOW)
		elif typ == "freeway":
			var sh: float = Net.TYPES.freeway.edge
			for sd in [-1.0, 1.0]:
				var u2: float = sd * (hw - sh)
				rib.call(B.paint, u2 - 0.1, u2 + 0.1, 0.04, WHITE)
				rib.call(B.paint, sd * (med / 2 + 0.35) - 0.08, sd * (med / 2 + 0.35) + 0.08, 0.04, YELLOW)
	elif not city:
		rib.call(B.paint, -hw + 0.15, -hw + 0.3, 0.04, WHITE); rib.call(B.paint, hw - 0.3, hw - 0.15, 0.04, WHITE)
	var W := Net.walk_w(typ)
	if typ == "city":
		var ed: float = Net.TYPES.city.edge
		for sd in [-1.0, 1.0]:
			var u3: float = sd * (hw - ed)
			rib.call(B.paint, u3 - 0.06, u3 + 0.06, 0.04, WHITE, [6, 3])
	if city:
		# v0.95: no pavement / kerb where it would lie on another road (a street running close by, a roundabout mouth)
		for sd in [1.0, -1.0]:
			for rr in _walk_runs(e, sd, W):
				if sd > 0:
					ribbon_e(B.walk, e, rr[0], rr[1], hw + 0.25, hw + W, 0.15)
					kerb_e(B.paint, e, rr[0], rr[1], hw, hw + 0.25, 0.16, true)
				else:
					ribbon_e(B.walk, e, rr[0], rr[1], -hw - W, -hw - 0.25, 0.15)
					kerb_e(B.paint, e, rr[0], rr[1], -hw - 0.25, -hw, 0.16, false)

# ---------------------------------------------------------------- H1: the expressway (carriageways, ramps, bridges)
const CONCRETE := Color(0.78, 0.76, 0.72)
const CONCRETE_D := Color(0.6, 0.58, 0.55)
var pillars := 0
## parts [s0, s1] of e where the strip at offsets l..r is clear of every other road on its level (where a ramp leaves or
## joins a carriageway, the ramp's paint and barriers stop: the other road's asphalt goes on)
func _clear_runs(e: Dictionary, offs: Array, STEP := 3.0) -> Array:
	var L: float = e.len
	var out := []
	var start := -1.0
	var s := 0.0
	while true:
		var sc := minf(s, L)
		var z := Net.z_at(e, sc)
		var clear := true
		for o in offs:
			if net.on_carriage(Net.at(e, sc, float(o)), e, 0.05, z):
				clear = false; break
		if clear and start < 0.0:
			start = maxf(sc - STEP * 0.5, 0.0) if sc > 0.0 else 0.0
		elif not clear and start >= 0.0:
			out.append([start, maxf(start, sc - STEP * 0.5)]); start = -1.0
		if sc >= L:
			break
		s += STEP
	if start >= 0.0:
		out.append([start, L])
	return out.filter(func(r): return r[1] - r[0] > 0.5)

func _draw_xway(B: Dictionary, e: Dictionary) -> void:
	var hw: float = e.hw
	var L: float = e.len
	var half: float = Net.LANE * float(e.lanes) / 2.0   # lanes are centred on the centre line
	var ramp: bool = e.type == "ramp"
	# asphalt: a ramp lies a little above the carriageway it leaves (no flicker where they overlap at the fork)
	ribbon_e(B.asphalt, e, 0.0, L, -hw, hw, 0.035 if ramp else 0.02)
	var paint := func(l: float, r: float, col: Color, dash := []) -> void:
		for rr in _clear_runs(e, [(l + r) / 2.0]):
			ribbon_e(B.paint, e, rr[0], rr[1], l, r, 0.045, col, dash)
	for k in range(1, int(e.lanes)):   # lane lines
		var u: float = -half + k * Net.LANE
		paint.call(u - 0.08, u + 0.08, WHITE, [9, 4])
	paint.call(half + 0.05, half + 0.25, WHITE)        # right edge: solid white
	paint.call(-half - 0.25, -half - 0.05, YELLOW)     # left edge: solid yellow (Saudi)
	# crash barriers (concrete, 0.85 m) on both sides, open where another road joins on this level
	for sd in [-1.0, 1.0]:
		var o: float = sd * (hw - 0.05)
		for rr in _clear_runs(e, [o, sd * (hw - 1.0)]):
			_barrier(B.paint, e, rr[0], rr[1], o, sd)
	if e.has("zs"):
		_bridge(B, e)

## concrete barrier along e from s0 to s1 at offset o (sd = which side: its face looks into the road)
func _barrier(mb: MB, e: Dictionary, s0: float, s1: float, o: float, sd: float) -> void:
	var s := s0
	while s < s1 - 0.01:
		var se := minf(s + (5.0 if e.has("zs") or not e.straight else 12.0), s1)
		var za := Net.z_at(e, s); var zb := Net.z_at(e, se)
		var ai := Net.at(e, s, o - sd * 0.45); var bi := Net.at(e, se, o - sd * 0.45)
		var ao := Net.at(e, s, o); var bo := Net.at(e, se, o)
		mb.wall_h(ai, bi, za, zb, za + 0.85, zb + 0.85, CONCRETE)               # face towards the road
		mb.quad_h(ai, bi, bo, ao, za + 0.85, zb + 0.85, zb + 0.85, za + 0.85, CONCRETE)   # top
		mb.wall_h(ao, bo, za, zb, za + 0.85, zb + 0.85, CONCRETE_D)              # back
		s = se

## the bridge under a raised road: side faces (a retaining wall down to the ground where it is low, a deck edge where it
## is high), the deck's underside, pillars (solids: you can hit them from the road below)
func _bridge(B: Dictionary, e: Dictionary) -> void:
	var hw: float = e.hw
	var L: float = e.len
	var s := 0.0
	var next_pillar := 16.0
	while s < L - 0.01:
		var se := minf(s + 5.0, L)
		var za := Net.z_at(e, s); var zb := Net.z_at(e, se)
		if za > 0.05 or zb > 0.05:
			var deep := za > 3.0 and zb > 3.0
			for sd in [-1.0, 1.0]:
				var a := Net.at(e, s, sd * hw); var b := Net.at(e, se, sd * hw)
				var ba := maxf(0.0, za - 1.4) if deep else -0.2
				var bb := maxf(0.0, zb - 1.4) if deep else -0.2
				B.paint.wall_h(a, b, ba, bb, za + 0.02, zb + 0.02, CONCRETE if sd > 0 else CONCRETE_D)
			if deep:
				B.paint.quad_h(Net.at(e, s, -hw), Net.at(e, s, hw), Net.at(e, se, hw), Net.at(e, se, -hw), za - 1.4, za - 1.4, zb - 1.4, zb - 1.4, CONCRETE_D)
		if s >= next_pillar:
			var zp := Net.z_at(e, s)
			if zp > 4.0:
				for o in [-hw + 2.0, 0.0, hw - 2.0]:
					var c := Net.at(e, s, o)
					if net.on_carriage(c, null, -2.0, 0.0) or _near_ring(c, 4.0):
						continue   # never on a road below (the roundabout under the bridge)
					var f := G.F(Net.hd(e, s)); var r := G.RT(Net.hd(e, s))
					var q := [c - r * 0.8 - f * 0.6, c + r * 0.8 - f * 0.6, c + r * 0.8 + f * 0.6, c - r * 0.8 + f * 0.6]
					for k in 4:
						B.paint.vquad(q[k], q[(k + 1) % 4], 0.0, zp - 1.4, CONCRETE if k % 2 == 0 else CONCRETE_D)
					solids.append({"x": c.x, "y": c.y, "r": 0.9, "pal": true, "low": true, "what": "You hit a bridge pillar"})
					pillars += 1
			next_pillar += 30.0
		s = se

## H1: overhead exit signs (green, like the real road: "EXIT 2 · Camel market road · 1 km" over the right lanes, the
## city straight on over the left lanes) and Saher speed cameras at the roadside
const SIGN_GREEN := Color(0.05, 0.42, 0.2)
const STEEL := Color(0.52, 0.55, 0.58)
var gantry_n := 0
func _xway_furniture() -> void:
	if net.gantries.is_empty() and net.cameras.is_empty():
		return
	var root := Node3D.new(); root.name = "Xway"; add_child(root)
	var mb := MB.new(); mb.colored = true
	var arb: Font = null
	if ResourceLoader.exists("res://fonts/NotoSansArabic-Bold.woff2"):
		var fv := FontVariation.new(); fv.base_font = load("res://fonts/NotoSansArabic-Bold.woff2"); fv.fallbacks = [ThemeDB.fallback_font]
		arb = fv
	var box := func(c: Vector2, f: Vector2, r: Vector2, wl: float, wf: float, h0: float, h1: float, col: Color) -> void:
		var q := [c - r * wl - f * wf, c + r * wl - f * wf, c + r * wl + f * wf, c - r * wl + f * wf]
		for k in 4:
			mb.vquad(q[k], q[(k + 1) % 4], h0, h1, col)
		mb.quad(q[0], q[1], q[2], q[3], h1, col)
	var label := func(txt: String, pos: Vector3, yaw: float, size: int) -> void:
		var l := Label3D.new(); l.text = txt; l.font_size = size; l.pixel_size = 0.01
		if arb:
			l.font = arb
		l.modulate = Color(0.97, 0.97, 0.95); l.outline_size = 0; l.shaded = false; l.double_sided = false
		l.position = pos; l.rotation.y = yaw; l.visibility_range_end = 520.0
		root.add_child(l)
	for g in net.gantries:
		var e: Dictionary = net.edges[int(g.road)]
		var s: float = float(g.at)
		var hd := Net.hd(e, s)
		var f := G.F(hd); var r := G.RT(hd)
		var c := Net.at(e, s)
		var z := Net.z_at(e, s)
		var hw: float = e.hw
		for sd in [-1.0, 1.0]:   # two posts just outside the barriers
			box.call(c + r * sd * (hw + 0.7), f, r, 0.22, 0.22, z, z + 7.4, STEEL)
		for hb in [6.75, 7.25]:   # the beam across (two tubes)
			var a0 := c - r * (hw + 0.7); var a1 := c + r * (hw + 0.7)
			mb.vquad(a0 - f * 0.12, a1 - f * 0.12, z + hb - 0.12, z + hb + 0.12, STEEL)
			mb.vquad(a1 + f * 0.12, a0 + f * 0.12, z + hb - 0.12, z + hb + 0.12, STEEL)
		var face := -f * 0.2   # plates hang on the side the drivers come from
		var toward_makkah := hd > 0.0 and hd < PI   # heading east
		var city_en := "Makkah" if toward_makkah else "Jeddah"
		var city_ar := "مكة" if toward_makkah else "جدة"
		var yaw := -hd
		var gore: bool = str(g.get("dist", "")) == ""
		# the exit plate over the right-hand lanes
		var pr := c + r * (3.75 if not gore else 6.3) + face
		var wr := 3.6 if not gore else 2.6
		mb.vquad(pr - r * wr, pr + r * wr, z + 4.4, z + 6.95, SIGN_GREEN)
		mb.vquad(pr + r * wr + f * 0.04, pr - r * wr + f * 0.04, z + 4.4, z + 6.95, Color(0.4, 0.42, 0.44))
		var ptx := G.v3(pr.x - f.x * 0.04, pr.y - f.y * 0.04, z + 5.68)
		if gore:
			label.call("EXIT %d ↗\n%s\nمخرج %d" % [int(g.k), str(g.en), int(g.k)], ptx, yaw, 58)
		else:
			label.call("EXIT %d  ·  %s\n%s  ·  مخرج %d\n%s" % [int(g.k), str(g.dist), str(g.ar), int(g.k), str(g.en)], ptx, yaw, 52)
		# the straight-on plate over the left lanes
		var pl := c - r * (3.75 if not gore else 2.6) + face
		var wl := 3.4 if not gore else 4.6
		mb.vquad(pl - r * wl, pl + r * wl, z + 4.7, z + 6.95, SIGN_GREEN)
		mb.vquad(pl + r * wl + f * 0.04, pl - r * wl + f * 0.04, z + 4.7, z + 6.95, Color(0.4, 0.42, 0.44))
		label.call("%s  ↑\n%s" % [city_en, city_ar], G.v3(pl.x - f.x * 0.04, pl.y - f.y * 0.04, z + 5.85), yaw, 70)
		gantry_n += 1
	for cm in net.cameras:   # Saher: a grey box with a dark lens on a pole at the right-hand roadside
		var e2: Dictionary = net.edges[int(cm.road)]
		var s2: float = float(cm.at)
		var h2 := Net.hd(e2, s2)
		var f2 := G.F(h2); var r2 := G.RT(h2)
		var z2 := Net.z_at(e2, s2)
		var pc := Net.at(e2, s2, float(e2.hw) + 1.6)
		box.call(pc, f2, r2, 0.09, 0.09, z2, z2 + 5.2, STEEL)
		box.call(pc - r2 * 0.4, f2, r2, 0.42, 0.32, z2 + 5.0, z2 + 5.75, Color(0.88, 0.88, 0.86))
		mb.vquad(pc - r2 * 0.65 - f2 * 0.33, pc - r2 * 0.25 - f2 * 0.33, z2 + 5.15, z2 + 5.55, Color(0.08, 0.09, 0.1))
	mb.build(root, mats.paint, 900.0, stats)

func _near_ring(p: Vector2, pad: float) -> bool:
	for nd in net.grid_n.get(Net._cell(p.x, p.y), []):
		if nd.kind == "ring" and Vector2(nd.x, nd.y).distance_to(p) < Net.RING.Ro + Net.RING.ST + pad:
			return true
	return false

## parts [s0, s1] of edge e where its pavement on side sd (+1 right, -1 left) is clear of every other road
func _walk_runs(e: Dictionary, sd: float, W: float) -> Array:
	var L: float = e.len
	var hw: float = e.hw
	var out := []
	var start := -1.0
	var s := 0.0
	var STEP := 2.0
	while true:
		var sc := minf(s, L)
		var clear := true
		for o in [hw + 0.4, hw + W * 0.5, hw + W - 0.3]:
			if net.on_carriage(Net.at(e, sc, sd * o), e):
				clear = false; break
		if clear and start < 0.0:
			start = maxf(sc - STEP * 0.5, 0.0) if sc > 0.0 else 0.0
		elif not clear and start >= 0.0:
			out.append([start, maxf(start, sc - STEP * 0.5)]); start = -1.0
		if sc >= L:
			break
		s += STEP
	if start >= 0.0:
		out.append([start, L])
	return out.filter(func(r): return r[1] - r[0] > 0.5)

## is a short pavement piece p0 -> p1 (heading a, offsets l..r) clear of every road? (junction corners, roundabout mouths)
func _walk_clear(p0: Vector2, p1: Vector2, a: float, l: float, r: float) -> bool:
	var m := (p0 + p1) / 2.0
	for o in [l, (l + r) / 2.0, r]:
		for q in [p0, m, p1]:
			if net.on_carriage(off2(q, a, o * 0.92), null, 0.15):
				return false
	return true

func _runs(e: Dictionary) -> Array:
	## [t0, t1] parts of the edge (0..1) where the median is NOT open
	var out := []
	var start := -1
	for i in e.n + 1:
		var open: bool = e.uo[i] == 1
		if not open and start < 0:
			start = i
		if (open or i == e.n) and start >= 0:
			var stop: int = i if open else e.n
			if stop - start > 3:
				out.append([float(start) / e.n, float(stop) / e.n])
			start = -1
	return out

func _approach(nd: Dictionary, e: Dictionary) -> Dictionary:
	var E := net.edge_end(e, nd)
	return {"E": E, "f": G.F(E.hIn), "r": G.RT(E.hIn), "x": E.p.x, "y": E.p.y, "hw": float(e.hw), "a": E.hIn, "e": e}

func draw_junction(B: Dictionary, nd: Dictionary) -> void:
	var P: Array = []
	var arms: Array = []
	for e in nd.edges:
		arms.append(_approach(nd, e))
	arms.sort_custom(func(p, q): return G.wrapA(p.a) < G.wrapA(q.a))
	for A in arms:
		P.append(Vector2(A.x, A.y) - A.r * A.hw); P.append(Vector2(A.x, A.y) + A.r * A.hw)
	var side_reqs: Array = []   # g6-b: junction sides with no rounded corner (drawn once the asphalt outline is known)
	for i in arms.size():
		var A: Dictionary = arms[i]
		var Bn: Dictionary = arms[(i + 1) % arms.size()]
		# the corner between two neighbouring arms: the gap between them (arms sorted by heading); a straight-through
		# pair (gap near 180°) or a reflex side has no corner. A pure 90° junction keeps the web's exact corners.
		var gap := fposmod(float(Bn.a) - float(A.a), TAU)
		if Bn == A or gap < 0.3:
			continue
		var kerbf := func(X: Dictionary, Y: Dictionary) -> Vector2:
			var px: Vector2 = Vector2(X.x, X.y) + X.r * X.hw
			var mx: Vector2 = Vector2(X.x, X.y) - X.r * X.hw
			return px if px.distance_to(Vector2(Y.x, Y.y)) < mx.distance_to(Vector2(Y.x, Y.y)) else mx
		var a0: Vector2 = kerbf.call(A, Bn)
		var b0: Vector2 = kerbf.call(Bn, A)
		# g6-b (owner: "pavements not connected at junctions"): a side with no rounded corner (the straight side of a T,
		# a near-straight bend, a corner too tight to round) still gets its kerb + pavement, straight from arm to arm
		if gap > 2.7:
			side_reqs.append([A, Bn]); continue
		var den: float = A.f.x * Bn.f.y - A.f.y * Bn.f.x
		if absf(den) < 0.2:
			side_reqs.append([A, Bn]); continue
		var t: float = ((b0.x - a0.x) * Bn.f.y - (b0.y - a0.y) * Bn.f.x) / den
		var q: Vector2 = a0 + A.f * t
		if q.distance_to(Vector2(nd.x, nd.y)) >= 2 * nd.B:
			side_reqs.append([A, Bn]); continue
		# fillet of radius R tangent to both kerb lines (any angle): th = angle between the two arms
		var th: float = acos(clampf(A.f.dot(Bn.f), -1.0, 1.0))
		var ht := tan(th / 2.0)
		var R := minf(Net.corner_r(nd.hw), (t - 0.5) * ht)
		if R < 1.0:
			P.append(q); side_reqs.append([a0, q, b0]); continue
		var dd := R / ht
		var TA: Vector2 = q - A.f * dd
		var TB: Vector2 = q - Bn.f * dd
		var c: Vector2 = q - (A.f + Bn.f).normalized() * (R / sin(th / 2.0))
		# v0.90: at skewed real-map junctions a fillet could reach into another arm's lanes (an invisible kerb in the right
		# lane at the mouth — the autopilot was fined there). A corner never overlaps any arm's road strip.
		var clip := false
		var ne := net.nearest_edge(c.x, c.y)   # any road (also a neighbouring junction's arm — a far fillet spilled into one)
		if not ne.is_empty():
			var room: float = absf(float(ne.d)) - float(ne.e.hw) - 0.05
			if room < R - 0.1:
				R = room; clip = true
		if clip:
			corners_clipped += 1
			if R < 1.0:
				P.append(q); side_reqs.append([a0, q, b0]); continue
		var path: Array = [{"p": a0, "a": atan2(A.f.x, A.f.y)}]
		var ga := (TA - c).angle()
		var sweep := angle_difference(ga, (TB - c).angle())
		for k in 10:
			var pp: Vector2 = c + Vector2.from_angle(ga + sweep * float(k) / 9.0) * R
			path.append({"p": pp, "a": 0.0}); P.append(pp)
		path.append({"p": b0, "a": atan2(-Bn.f.x, -Bn.f.y)})
		var W := Net.walk_w(nd.type)
		corners.append({"c": c, "R": R, "W": W, "n": str(nd.id)})
		if Net.urban(nd.type):
			var rt := G.RT(path[0].a)
			var side := 1.0 if rt.dot(-Bn.f) > 0 else -1.0
			for j in path.size() - 1:
				var p0: Vector2 = path[j].p
				var p1: Vector2 = path[j + 1].p
				var am := atan2(p1.x - p0.x, p1.y - p0.y)
				if p0.distance_to(p1) < 0.01:
					continue
				if not _walk_clear(p0, p1, am, 0.25 if side > 0 else -W, W if side > 0 else -0.25):
					continue
				ribbon(B.walk, p0, p1, am, 0.25 if side > 0 else -W, W if side > 0 else -0.25, 0.15)
				kerb(B.paint, p0, p1, am, 0.0 if side > 0 else -0.25, 0.25 if side > 0 else 0.0, 0.16, side > 0)
	var C := Vector2(nd.x, nd.y)
	P.sort_custom(func(p, q): return atan2(p.x - C.x, p.y - C.y) < atan2(q.x - C.x, q.y - C.y))
	for i in P.size():
		B.asphalt.tri(C, P[i], P[(i + 1) % P.size()], 0.02)
	var poly := PackedVector2Array(P)
	for rq in side_reqs:
		if rq[0] is Vector2:
			_side_walk(B, nd, rq, poly)
		else:
			_side_walk(B, nd, _side_pts(C, rq[0], rq[1]), poly)
	for e in nd.edges:
		var ctl: String = nd.ctl.get(e.id, "")
		var A := _approach(nd, e)
		if ctl == "stop" or ctl == "light":
			var q4 := box2(A.x, A.y, A.a, 0, A.hw, -0.55, -0.05)
			_poly(B.paint, q4, 0.045, WHITE)
		elif ctl == "none":
			var u := 0.2
			while u < A.hw:
				_poly(B.paint, box2(A.x, A.y, A.a, u, u + 0.55, -0.45, -0.1), 0.045, WHITE)
				u += 1.0

## g6-b: the kerb points a side joins: the one of arm A that comes next going round towards Bn, and the one of Bn that
## comes just after A — the same two points the asphalt outline joins (points sorted by angle round the centre)
static func _side_pts(C: Vector2, A: Dictionary, Bn: Dictionary) -> Array:
	var ang := func(p: Vector2) -> float: return atan2(p.x - C.x, p.y - C.y)
	var pa := [Vector2(A.x, A.y) + A.r * A.hw, Vector2(A.x, A.y) - A.r * A.hw]
	var pb := [Vector2(Bn.x, Bn.y) + Bn.r * Bn.hw, Vector2(Bn.x, Bn.y) - Bn.r * Bn.hw]
	var bm: float = ang.call(Vector2(Bn.x, Bn.y)); var am: float = ang.call(Vector2(A.x, A.y))
	var a0: Vector2 = pa[0] if fposmod(bm - float(ang.call(pa[0])), TAU) < fposmod(bm - float(ang.call(pa[1])), TAU) else pa[1]
	var b0: Vector2 = pb[0] if fposmod(float(ang.call(pb[0])) - am, TAU) < fposmod(float(ang.call(pb[1])) - am, TAU) else pb[1]
	return [a0, b0]

## g6-b: straight kerb + pavement along a junction side without a rounded corner (points pts, outward = away from the
## junction centre), in ~1 m pieces, each only where it is clear of every road
func _side_walk(B: Dictionary, nd: Dictionary, pts: Array, poly := PackedVector2Array()) -> void:
	if not Net.urban(nd.type):
		return
	var W := Net.walk_w(nd.type)
	var C := Vector2(nd.x, nd.y)
	for j in pts.size() - 1:
		var X0: Vector2 = pts[j]; var X1: Vector2 = pts[j + 1]
		var LL := X0.distance_to(X1)
		if LL < 0.3:
			continue
		var am := atan2(X1.x - X0.x, X1.y - X0.y)
		var out := 1.0 if G.RT(am).dot((X0 + X1) / 2.0 - C) > 0.0 else -1.0
		var l2 := 0.25 if out > 0.0 else -W; var r2 := W if out > 0.0 else -0.25
		var np := maxi(1, ceili(LL))
		var drawn := 0
		for k in np:
			var q0 := X0.lerp(X1, float(k) / np); var q1 := X0.lerp(X1, float(k + 1) / np)
			if not _walk_clear(q0, q1, am, l2, r2) or _in_poly(poly, q0, q1, am, l2, r2):
				continue
			sides_walked += 1; drawn += 1
			ribbon(B.walk, q0, q1, am, l2, r2, 0.15)
			kerb(B.paint, q0, q1, am, 0.0 if out > 0.0 else -0.25, 0.25 if out > 0.0 else 0.0, 0.16, out > 0.0)
		if drawn == np:   # the kerb physics (corner_depth) only where the whole side is drawn
			sides.append({"a": X0, "b": X1, "n": G.RT(am) * out, "W": W, "m": (X0 + X1) / 2.0})

## g6-b: does a pavement piece reach into the junction's own asphalt outline?
func _in_poly(poly: PackedVector2Array, p0: Vector2, p1: Vector2, a: float, l: float, r: float) -> bool:
	if poly.size() < 3:
		return false
	for o in [l, (l + r) / 2.0, r]:
		for q in [p0, (p0 + p1) / 2.0, p1]:
			if Geometry2D.is_point_in_polygon(off2(q, a, o * 0.9), poly):
				return true
	return false

## ring-mouth pavement piece: clear of every road strip (the ring's own asphalt is where it starts: not counted)
func _walk_clear_ring(p0: Vector2, p1: Vector2, a: float, l: float, r: float, nd: Dictionary) -> bool:
	var C := Vector2(nd.x, nd.y)
	for o in [l, (l + r) / 2.0, r]:
		for q in [p0, (p0 + p1) / 2.0, p1]:
			var x: Vector2 = off2(q, a, o * 0.92)
			if x.distance_to(C) < Net.RING.Ro - 0.6:   # g6-b: was −0.2 (the last piece at the ring was dropped: a sand gap)
				return false
			for e in net.grid_e.get(Net._cell(x.x, x.y), []):
				if (is_same(e.n0, nd) or is_same(e.n1, nd)):
					var ne := _proj_e(e, x, 1 if is_same(e.n0, nd) else -1)   # g10: only the end at this ring (fast)
					if ne.s > 0.3 and ne.s < float(e.len) - 0.3 and absf(ne.d) < float(e.hw) - 0.15:
						return false
				elif net.on_carriage(x, null, 0.15):
					return false
	return true

func _proj_e(e: Dictionary, X: Vector2, end := 0) -> Dictionary:
	var bd := INF; var best := {"s": -1.0, "d": 0.0}
	var pts: PackedVector2Array = e.pts
	var step: float = float(e.len) / e.n
	var i0 := 0; var i1: int = e.n
	if end != 0:   # only the 60 m at one end (end 1 = start, -1 = far end)
		var k := mini(e.n, ceili(60.0 / maxf(step, 0.01)))
		if end > 0:
			i1 = k
		else:
			i0 = e.n - k
	for i in range(i0, i1):
		var A: Vector2 = pts[i]; var D: Vector2 = pts[i + 1] - A
		var t := clampf((X - A).dot(D) / maxf(D.length_squared(), 1e-6), 0.0, 1.0)
		var q := A + D * t
		var dist := X.distance_squared_to(q)
		if dist < bd:
			bd = dist
			best = {"s": (i + t) * step, "d": (X - q).dot(G.RT(atan2(D.x, D.y)))}
	return best

func _poly(mb: MB, q: Array, h: float, col: Color) -> void:
	mb.quad(q[0], q[1], q[2], q[3], h, col)

## g10 (owner: "roundabouts — properly connected, drawn with intention"): the roundabout is built like a real one.
##  - raised green centre island with a red-white kerb, a ring of mountable paver APRON round it (trucks), low kerb at Ri
##  - every arm meets the ring through two kerb FILLETS (circles tangent to the road edge and to the ring), so the road
##    edge flows into the circle with no wedge, slab or overlap; the asphalt fills exactly the area they bound
##  - the outer kerb + pavement run as ONE line: road edge -> fillet -> ring -> next arm's fillet -> its road edge
##  - a raised SPLITTER island at every arm with a median (its nose stops short of the ring), a painted one on the others
##  - the car's kerb wall (drive.gd) follows the same outline (ring_wall), 4 m outside the asphalt as before
var ring_merged := 0    # g10: neighbouring ring mouths that overlap (drawn as one mouth)
var ring_wall := {}     # nid -> PackedVector2Array (asphalt outline grown by 4 m: the car centre stays inside)
const APRON := 2.2      # truck apron width inside Ri
const PAVER := Color(0.74, 0.7, 0.62)

func _ring_arms(nd: Dictionary) -> Array:
	var Ro: float = Net.RING.Ro
	var C := Vector2(nd.x, nd.y)
	var arms: Array = []
	for e in nd.edges:
		var E := net.edge_end(e, nd)
		var fw := G.F(E.hIn); var rv := G.RT(E.hIn)
		var o: Vector2 = E.p - C
		var bq := o.dot(fw); var cq := o.dot(o) - Ro * Ro
		var disc := bq * bq - cq
		var hitp: Vector2 = (E.p + fw * (-bq - sqrt(disc))) if disc >= 0.0 else C + o.normalized() * Ro
		arms.append({"e": e, "E": E, "fw": fw, "rv": rv, "p": E.p, "hw": float(e.hw), "th": (hitp - C).angle(), "sides": {}})
	arms.sort_custom(func(p, q): return float(p.th) < float(q.th))
	return arms

## fillet on side s (+1 right of driving in / -1 left) of an arm: circle of radius Rf tangent to the road edge and to the
## ring (outside both). Returns {} when it does not fit (then the edge runs straight to the ring).
func _fillet(C: Vector2, A: Dictionary, s: float, Rf: float) -> Dictionary:
	var Ro: float = Net.RING.Ro
	var u := -(A.fw as Vector2); var v: Vector2 = A.rv
	var Cl: Vector2 = C - (A.p as Vector2)
	var Cu := Cl.dot(u); var Cv := Cl.dot(v)
	var vF: float = s * (float(A.hw) + Rf)
	var disc := (Ro + Rf) * (Ro + Rf) - (vF - Cv) * (vF - Cv)
	if disc < 0.0:
		return {}
	var uF := Cu + sqrt(disc)
	if uF > 0.05:
		return {}
	var F: Vector2 = A.p + u * uF + v * vF
	var Te: Vector2 = A.p + u * uF + v * (s * float(A.hw))
	var Tc: Vector2 = C + (F - C) * (Ro / (Ro + Rf))
	return {"F": F, "Te": Te, "Tc": Tc, "R": Rf, "th": (Tc - C).angle()}

func draw_ring(B: Dictionary, nd: Dictionary) -> void:
	var Ro: float = Net.RING.Ro; var Ri: float = Net.RING.Ri
	var Rg := Ri - APRON
	var C := Vector2(nd.x, nd.y)
	var N := 64
	var loc := func(th: float, rad: float) -> Vector2: return C + Vector2(cos(th), sin(th)) * rad
	# circulating carriageway, apron, island
	for i in N:
		var t0 := float(i) / N * TAU; var t1 := float(i + 1) / N * TAU
		B.asphalt.quad(loc.call(t0, Ri), loc.call(t0, Ro), loc.call(t1, Ro), loc.call(t1, Ri), 0.02)
		B.paint.quad(loc.call(t0, Rg), loc.call(t0, Ri), loc.call(t1, Ri), loc.call(t1, Rg), 0.07, PAVER)
		B.paint.vquad(loc.call(t0, Ri), loc.call(t1, Ri), 0.0, 0.07, KERB_W)
		var col := KERB_R if i % 2 == 0 else KERB_W
		B.paint.quad(loc.call(t0, Rg - 0.35), loc.call(t0, Rg), loc.call(t1, Rg), loc.call(t1, Rg - 0.35), 0.22, col)
		B.paint.vquad(loc.call(t0, Rg), loc.call(t1, Rg), 0.07, 0.22, col)
		B.paint.tri(C, loc.call(t0, Rg - 0.35), loc.call(t1, Rg - 0.35), 0.2, GREEN)
	var arms := _ring_arms(nd)
	var n := arms.size()
	if n == 0:
		return
	# fillets: as big as fits (<= 14 m) without passing the half-way angle to the neighbouring arm
	for i in n:
		var A: Dictionary = arms[i]
		var nx: Dictionary = arms[(i + 1) % n]; var pv: Dictionary = arms[(i - 1 + n) % n]
		var g_ccw := fposmod(float(nx.th) - float(A.th), TAU) if n > 1 else TAU
		var g_cw := fposmod(float(A.th) - float(pv.th), TAU) if n > 1 else TAU
		for s in [1.0, -1.0]:
			var best := {}
			var Rf := 14.0
			while Rf >= 2.0:
				var f := _fillet(C, A, s, Rf)
				if not f.is_empty():
					var da := angle_difference(float(A.th), float(f.th))
					var room := (g_ccw if da > 0.0 else g_cw) / 2.0 - 1.2 / Ro
					if absf(da) < room:
						best = f; break
				Rf -= 1.0
			if best.is_empty():   # straight: the road edge meets the ring
				var q: Vector2 = A.p + A.rv * (s * float(A.hw))
				var o: Vector2 = q - C
				var bq := o.dot(A.fw); var cq := o.dot(o) - Ro * Ro
				var disc := bq * bq - cq
				var Tc: Vector2 = (q + A.fw * (-bq - sqrt(disc))) if disc >= 0.0 else C + o.normalized() * Ro
				best = {"F": Vector2.INF, "Te": q, "Tc": Tc, "R": 0.0, "th": (Tc - C).angle()}
			# outline from the road end inwards: [point, outward normal]
			var pts: Array = []
			var nrm: Vector2 = A.rv * s
			var q0: Vector2 = A.p + A.rv * (s * float(A.hw))
			pts.append([q0, nrm])
			if float(best.R) > 0.0:
				if q0.distance_to(best.Te) > 0.1:
					pts.append([best.Te, nrm])
				var F: Vector2 = best.F
				var a1: float = ((best.Te as Vector2) - F).angle(); var a2: float = ((best.Tc as Vector2) - F).angle()
				var sw: float = angle_difference(a1, a2)
				var k := maxi(4, ceili(absf(sw) * float(best.R) / 1.0))
				for j in range(1, k + 1):
					var pp: Vector2 = F + Vector2.from_angle(a1 + sw * float(j) / k) * float(best.R)
					pts.append([pp, (F - pp).normalized()])
			else:
				pts.append([best.Tc, nrm])
			best["pts"] = pts
			A.sides[s] = best
		# which side faces the next arm counter-clockwise
		var dp := angle_difference(float(A.th), float(A.sides[1.0].th))
		A["ccw"] = 1.0 if dp > 0.0 else -1.0
	var any_urban: bool = nd.edges.any(func(q): return Net.urban(q.type))
	# asphalt of each mouth: right outline in, ring arc across, left outline out
	for A in arms:
		var poly := PackedVector2Array()
		var R: Dictionary = A.sides[1.0]; var L: Dictionary = A.sides[-1.0]
		for pq in R.pts:
			poly.append(pq[0])
		var ta := float(R.th); var tb := float(L.th)
		var sp := angle_difference(ta, tb)
		var k2 := maxi(2, ceili(absf(sp) * Ro / 1.5))
		for j in range(1, k2):
			poly.append(loc.call(ta + sp * float(j) / k2, Ro - 0.05))
		var lp: Array = L.pts.duplicate(); lp.reverse()
		for pq in lp:
			poly.append(pq[0])
		var tri := Geometry2D.triangulate_polygon(poly)
		if tri.is_empty():
			var mc := Vector2.ZERO
			for p in poly: mc += p
			mc /= poly.size()
			for j in poly.size():
				B.asphalt.tri(mc, poly[j], poly[(j + 1) % poly.size()], 0.021)
		else:
			for j in range(0, tri.size(), 3):
				B.asphalt.tri(poly[tri[j]], poly[tri[j + 1]], poly[tri[j + 2]], 0.021)
		var e: Dictionary = A.e
		var hwe: float = A.hw
		var fw: Vector2 = A.fw; var rv: Vector2 = A.rv
		var da: float = float(A.E.hIn) + PI
		var med := float(e.get("med", 0.0))
		# distance from the road end to the ring along the centre line
		var o: Vector2 = A.p - C
		var bq := o.dot(fw); var cq := o.dot(o) - Ro * Ro
		var disc := bq * bq - cq
		var stub := (-bq - sqrt(disc)) if disc >= 0.0 else 0.0
		if Net.median(e.type) and med > 0.5:
			# raised splitter: carries the median on to 1.5 m short of the ring, tapering to a rounded nose
			var Ls := stub - 1.5
			if Ls > 1.0:
				var segs := maxi(2, ceili(Ls))
				var top := GREEN if e.type != "freeway" else Color(0.76, 0.66, 0.48)
				var wv := func(t: float) -> float: return lerpf(med / 2.0, maxf(0.55, med * 0.22), smoothstep(0.0, 1.0, t))
				for j in segs:
					var t0 := float(j) / segs; var t1 := float(j + 1) / segs
					var c0: Vector2 = A.p + fw * (Ls * t0); var c1: Vector2 = A.p + fw * (Ls * t1)
					var w0: float = wv.call(t0); var w1: float = wv.call(t1)
					B.paint.quad(c0 - rv * (w0 - 0.25), c0 + rv * (w0 - 0.25), c1 + rv * (w1 - 0.25), c1 - rv * (w1 - 0.25), 0.19, top)
					var colk := KERB_R if j % 2 == 0 else KERB_W
					for sd in [1.0, -1.0]:
						B.paint.quad(c0 + rv * (sd * (w0 - 0.25)), c0 + rv * (sd * w0), c1 + rv * (sd * w1), c1 + rv * (sd * (w1 - 0.25)), 0.17, colk)
						B.paint.vquad(c0 + rv * (sd * w0), c1 + rv * (sd * w1), 0.0, 0.17, colk)
				# g31: the raised splitter is solid (it was drawn only — you could drive over it): two turned boxes along
				# its taper + a round nose, saved with the city (road_solids)
				for hlf in 2:
					var t0b := hlf * 0.5; var t1b := t0b + 0.5
					var cc: Vector2 = A.p + fw * (Ls * (t0b + t1b) * 0.5)
					var wb := minf(wv.call(t0b), wv.call(t1b)) * 2.0 - 0.1
					var bx := {"x": cc.x, "y": cc.y, "a": atan2(fw.x, fw.y), "w": wb, "d": Ls * 0.5, "what": "You hit the splitter island", "draw": false}
					solids.append(bx); road_solids.append(bx)
				var tipc: Vector2 = A.p + fw * Ls
				var nose := {"x": tipc.x, "y": tipc.y, "r": maxf(0.5, wv.call(1.0) - 0.05), "what": "You hit the splitter island", "draw": false}
				solids.append(nose); road_solids.append(nose)
				var tip: Vector2 = A.p + fw * Ls
				var wt: float = wv.call(1.0)
				var hrv := atan2(rv.x, rv.y)
				for j in 8:   # the rounded nose (half circle from the right edge round the front to the left edge)
					var b0 := hrv - PI * float(j) / 8.0
					var b1 := hrv - PI * float(j + 1) / 8.0
					var e0 := tip + Vector2(sin(b0), cos(b0)) * wt
					var e1 := tip + Vector2(sin(b1), cos(b1)) * wt
					B.paint.tri(tip, e0, e1, 0.19, KERB_W)
					B.paint.vquad(e0, e1, 0.0, 0.19, KERB_R if j % 2 == 0 else KERB_W)
		elif hwe >= 4.5:
			# painted splitter: two white lines from the centre line opening to 1.2 m at the ring, hatched between
			var Ls2 := stub - 0.8
			if Ls2 > 2.0:
				var tip2: Vector2 = A.p - fw * 1.0
				var e2: Vector2 = A.p + fw * Ls2
				for sd in [1.0, -1.0]:
					var w: float = 0.6 * sd
					var p0: Vector2 = tip2; var p1: Vector2 = e2 + rv * w
					var am := atan2((p1 - p0).x, (p1 - p0).y)
					ribbon(B.paint, p0, p1, am, -0.07, 0.07, 0.045, WHITE)
				var hs := 1.6
				while hs < Ls2 + 1.0 - 0.6:
					var t := hs / (Ls2 + 1.0)
					var c := tip2.lerp(e2, t)
					var ww := 0.6 * t
					_poly(B.paint, [c - rv * ww, c - rv * ww + fw * 0.25, c + rv * ww + fw * 0.6, c + rv * ww + fw * 0.35], 0.045, WHITE)
					hs += 1.4
		# give-way line: across the entering half, following the ring
		var u := med / 2.0 + 0.3
		while u < hwe - 0.3:
			var q: Vector2 = A.p + rv * (u + 0.275)
			var oq: Vector2 = q - C
			var bq2 := oq.dot(fw); var cq2 := oq.dot(oq) - Ro * Ro
			var d2 := bq2 * bq2 - cq2
			if d2 >= 0.0:
				var gp: Vector2 = q + fw * (-bq2 - sqrt(d2) - 0.6)
				_poly(B.paint, box2(gp.x, gp.y, da, -0.275, 0.275, -0.2, 0.25), 0.045, WHITE)
			u += 1.0
	# outer kerb + pavement: one line from each arm round to the next
	var Wr := 3.45
	var outline := PackedVector2Array()
	for i in n:
		var A: Dictionary = arms[i]
		var Bn: Dictionary = arms[(i + 1) % n]
		var sa: Dictionary = A.sides[A.ccw]
		var sb: Dictionary = Bn.sides[-float(Bn.ccw)]
		var path: Array = sa.pts.duplicate()
		var t0 := float(sa.th); var t1 := float(sb.th)
		var span := fposmod(t1 - t0, TAU)
		if n == 1 and span < 0.01:
			span = TAU
		# two wide arms whose mouths overlap on a small ring (real-map roads meeting at a narrow angle): one shared mouth,
		# no kerb between them (it would lie on the other arm's lanes)
		var merged := n > 1 and span > fposmod(float(Bn.th) - float(A.th), TAU) + 0.3
		if merged:
			var bp0: Array = sb.pts.duplicate(); bp0.reverse()
			for pq in path + bp0:
				outline.append(pq[0])
			var fa: Vector2 = Bn.p - (Bn.fw as Vector2) * 3.0 + Bn.rv * (-float(Bn.ccw) * float(Bn.hw))
			var fb: Vector2 = Bn.p - (Bn.fw as Vector2) * 3.0 + Bn.rv * (float(Bn.ccw) * float(Bn.hw))
			outline.append(fa); outline.append(fb)
			ring_merged += 1
			continue
		var kk := maxi(1, ceili(span * Ro / 1.0))
		for j in range(1, kk):
			var pp: Vector2 = loc.call(t0 + span * float(j) / kk, Ro)
			path.append([pp, (pp - C).normalized()])
		var bp: Array = sb.pts.duplicate(); bp.reverse()
		path.append_array(bp)
		for j in path.size():
			outline.append(path[j][0])
		# the far end of B's mouth closes the outline (across the road, 3 m out)
		var far0: Vector2 = Bn.p - (Bn.fw as Vector2) * 3.0 + Bn.rv * (-float(Bn.ccw) * float(Bn.hw))
		var far1: Vector2 = Bn.p - (Bn.fw as Vector2) * 3.0 + Bn.rv * (float(Bn.ccw) * float(Bn.hw))
		outline.append(far0); outline.append(far1)
		for j in path.size() - 1:
			var p0: Vector2 = path[j][0]; var p1: Vector2 = path[j + 1][0]
			if p0.distance_to(p1) < 0.05:
				continue
			var am := atan2(p1.x - p0.x, p1.y - p0.y)
			var nn: Vector2 = path[j][1] + path[j + 1][1]
			var out := 1.0 if G.RT(am).dot(nn) > 0.0 else -1.0
			var l2 := 0.25 if out > 0.0 else -0.25 - Wr; var r2 := 0.25 + Wr if out > 0.0 else -0.25
			if not _walk_clear_ring(p0, p1, am, (0.0 if out > 0.0 else -0.25), (0.25 if out > 0.0 else 0.0), nd):
				continue
			ring_segs += 1
			kerb(B.paint, p0, p1, am, 0.0 if out > 0.0 else -0.25, 0.25 if out > 0.0 else 0.0, 0.16, out > 0.0)
			if any_urban and _walk_clear_ring(p0, p1, am, l2, r2, nd):
				ribbon(B.walk, p0, p1, am, l2, r2, 0.15)
	# the kerb wall for the car: the asphalt outline grown by 4 m (was the circle Ro + 4)
	var grown := Geometry2D.offset_polygon(outline, 4.0, Geometry2D.JOIN_ROUND)
	if grown.size() >= 1:
		var big: PackedVector2Array = grown[0]
		for g in grown:
			if Geometry2D.is_point_in_polygon(C, g):
				big = g
		ring_wall[int(nd.nid)] = big

func draw_lane_arrows(B: Dictionary) -> void:
	for nd in net.nodes:
		if nd.kind != "junction":
			continue
		for e in nd.edges:
			var E := net.edge_end(e, nd)
			if not Net.median(e.type) or e.len < 45.0:
				continue
			if e.oneway != 0 and e.oneway == E.away:
				continue
			var lanes: int = e.lanes
			var m2: float = e.med / 2
			var f := G.F(E.hIn); var r := G.RT(E.hIn)
			var turns := {}
			for o in nd.edges:
				if o == e:
					continue
				var Eo := net.edge_end(o, nd)
				if o.oneway != 0 and o.oneway != Eo.away:
					continue
				var t := G.wrapA(Eo.hIn + PI - E.hIn)
				turns["R" if t > 0.6 else ("L" if t < -0.6 else "S")] = true
			for k in range(1, lanes):
				var u := m2 + k * Net.LANE
				_poly(B.paint, box2(E.p.x, E.p.y, E.hIn, u - 0.08, u + 0.08, -30, -0.6), 0.046, WHITE)
			for k in lanes:
				var kinds: Array = (["L", "S" if lanes == 2 else ""] if k == 0 else (["R", "S"] if k == lanes - 1 else ["S"]))
				kinds = kinds.filter(func(t): return turns.has(t))
				if kinds.is_empty():
					kinds = turns.keys().filter(func(t): return t != "L" or k == 0).slice(0, 1)
				var u2 := m2 + Net.LANE * (k + 0.5)
				var c: Vector2 = E.p - f * 14 + r * u2
				if not kinds.is_empty():
					_arrow(B.paint, c, E.hIn, kinds)

func _arrow(mb: MB, c: Vector2, h: float, kinds: Array) -> void:
	var f := G.F(h); var r := G.RT(h)
	var L := func(u: float, v: float) -> Vector2: return c + r * u + f * v
	var q := func(p: Array) -> void: mb.quad(L.call(p[0], p[1]), L.call(p[2], p[3]), L.call(p[4], p[5]), L.call(p[6], p[7]), 0.045, WHITE)
	q.call([-0.15, -2.6, 0.15, -2.6, 0.15, 0.4, -0.15, 0.4])
	if "S" in kinds:
		q.call([-0.15, 0.4, 0.15, 0.4, 0.15, 1.2, -0.15, 1.2]); q.call([-0.6, 1.2, 0.6, 1.2, 0, 2.4, 0, 2.4])
	for ks in [["R", 1.0], ["L", -1.0]]:
		if ks[0] in kinds:
			var sd: float = ks[1]
			q.call([0, 0.1, 0, 0.4, sd * 0.9, 0.4, sd * 0.9, 0.1]); q.call([sd * 0.9, -0.35, sd * 0.9, 0.85, sd * 1.9, 0.25, sd * 1.9, 0.25])

# ---------------------------------------------------------------- ground, walls
func _ground() -> void:
	var b := net.bounds.grow(1200)
	var mb := MB.new()
	mb.csz = 2000.0   # g26: was one mesh per 500 m square (630 meshes, ~19 draws in view)
	var step := 500.0
	var x := b.position.x
	while x < b.end.x:
		var y := b.position.y
		while y < b.end.y:
			mb.quad(Vector2(x, y), Vector2(x + step, y), Vector2(x + step, y + step), Vector2(x, y + step), 0.0)
			y += step
		x += step
	var g := Node3D.new(); g.name = "Ground"; add_child(g)
	mb.build(g, mats.sand, 0.0, stats)

## chat #11: a shader from a file, with per-vertex light (+ LITE) on phones like G.lite_mat does for the standard ones
static var _lite_sh := {}
static func _lite_shader(path: String) -> Shader:
	if not G.lite():
		return load(path)
	if not _lite_sh.has(path):
		var src: Shader = load(path)
		var sh := Shader.new()
		sh.code = src.code.replace("render_mode cull_disabled;", "render_mode cull_disabled, vertex_lighting;\n#define LITE")
		_lite_sh[path] = sh
	return _lite_sh[path]

## #21: a StandardMaterial3D as shaders/std_night.gdshader (same look; takes the night light)
func _std_night(src: StandardMaterial3D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _lite_shader("res://shaders/std_night.gdshader")
	m.set_shader_parameter("tint", src.albedo_color)
	m.set_shader_parameter("use_vc", 1.0 if src.vertex_color_use_as_albedo else 0.0)
	m.set_shader_parameter("rough", src.roughness)
	m.set_shader_parameter("metal", src.metallic)
	if src.albedo_texture:
		m.set_shader_parameter("tex", src.albedo_texture); m.set_shader_parameter("has_tex", 1.0)
		m.set_shader_parameter("uv_scale", src.uv1_scale.x)
	if src.normal_enabled and src.normal_texture:
		m.set_shader_parameter("nrm", src.normal_texture); m.set_shader_parameter("has_nrm", 1.0)
		m.set_shader_parameter("normal_scale", src.normal_scale)
	if src.roughness_texture:
		m.set_shader_parameter("rgh", src.roughness_texture); m.set_shader_parameter("has_rgh", 1.0)
	return m

func _road_mat(src: StandardMaterial3D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _lite_shader("res://shaders/asphalt.gdshader")
	m.set_shader_parameter("has_tex", 1.0 if src.albedo_texture else 0.0)
	if src.albedo_texture:
		m.set_shader_parameter("tex", src.albedo_texture)
		m.set_shader_parameter("tint", Color(src.albedo_color.r, src.albedo_color.g, src.albedo_color.b))
		m.set_shader_parameter("tile", 1.0 / maxf(src.uv1_scale.x, 0.0001))
	m.set_shader_parameter("base", Color8(56, 58, 62))
	m.set_shader_parameter("noise", _sand_noise())
	return m

## M3 (owner: "the sand looks ugly"): the desert ground drawn by shaders/sand.gdshader (two scales, patches, ripples)
func _sand_mat(src: StandardMaterial3D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sand.gdshader")
	m.set_shader_parameter("has_tex", 1.0 if src.albedo_texture else 0.0)
	if src.albedo_texture:
		m.set_shader_parameter("tex", src.albedo_texture)
		m.set_shader_parameter("tint", Color(src.albedo_color.r, src.albedo_color.g, src.albedo_color.b))
		m.set_shader_parameter("tile", 1.0 / maxf(src.uv1_scale.x, 0.0001))
	m.set_shader_parameter("base", Color8(222, 196, 150))
	m.set_shader_parameter("noise", _sand_noise())
	return m

static var _noise_tex: ImageTexture
static func _sand_noise() -> ImageTexture:
	if _noise_tex:
		return _noise_tex
	var fn := FastNoiseLite.new(); fn.seed = 7; fn.frequency = 1.0 / 32.0; fn.fractal_octaves = 3
	var img := Image.create(128, 128, false, Image.FORMAT_L8)
	for y in 128:
		for x in 128:   # tileable: blend the 4 wrapped copies
			var u := float(x) / 128.0; var v := float(y) / 128.0
			var a := fn.get_noise_2d(x, y) * (1 - u) * (1 - v) + fn.get_noise_2d(x - 128, y) * u * (1 - v) \
				+ fn.get_noise_2d(x, y - 128) * (1 - u) * v + fn.get_noise_2d(x - 128, y - 128) * u * v
			img.set_pixel(x, y, Color(clampf(a * 0.9 + 0.5, 0.0, 1.0), 0, 0))
	img.generate_mipmaps()
	_noise_tex = ImageTexture.create_from_image(img)
	return _noise_tex

## M3: the desert east of the city (Palace Road, the palace's surroundings, the Desert Highway): low dunes away from the
## roads + desert scrub (one multimesh per 600 m cell, drawn only near you). Built after the cache (stage 3).
var desert := {"dunes": 0, "scrub": 0}
func _desert() -> void:
	var r := RandomNumberGenerator.new(); r.seed = 20261207
	var clear := func(p: Vector2, pad: float) -> bool:
		for rr in reserved:
			if (rr as Rect2).grow(pad * 0.5).has_point(p):
				return false
		var ne := net.nearest_edge(p.x, p.y, pad + 20.0)
		return ne.is_empty() or float(ne.dist) > float(ne.e.hw) + pad
	var x0 := 1960.0
	var area := Rect2(x0, net.bounds.position.y - 400.0, net.bounds.end.x + 200.0 - x0, net.bounds.size.y + 800.0)
	var D := Palace.PB.new()
	var tries := 0
	while desert.dunes < 70 and tries < 900:
		tries += 1
		var p := Vector2(r.randf_range(area.position.x, area.end.x), r.randf_range(area.position.y, area.end.y))
		if p.x > 6000.0 and r.randf() < 0.7:   # most dunes near the city and the palace, fewer far out
			continue
		var rx := r.randf_range(30.0, 70.0); var ry := rx * r.randf_range(0.45, 0.8)
		if not clear.call(p, rx + 12.0):
			continue
		_dune(D, p, rx, ry, r.randf_range(4.0, 9.0), r.randf() * TAU)
		desert.dunes += 1
	if D.tris > 0:
		var dm := D.mesh(mats.sand); dm.name = "Dunes"; dm.visibility_range_end = 900.0
		dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dm)
	# scrub: small grey-green bushes in clumps
	var bush := _bush_mesh()
	var cells := {}
	for i in 2600:
		var c := Vector2(r.randf_range(area.position.x, minf(area.end.x, 7000.0)), r.randf_range(area.position.y, area.end.y))
		for k in r.randi_range(1, 4):
			var p := c + Vector2(r.randf_range(-6, 6), r.randf_range(-6, 6))
			if not clear.call(p, 5.0):
				continue
			var key := Vector2i(floori(p.x / 600.0), floori(p.y / 600.0))
			var s := r.randf_range(0.8, 1.8)
			cells.get_or_add(key, []).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.6, 1.0), s)), G.v3(p.x, p.y)))
	for key in cells:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = bush
		var L: Array = cells[key]
		mm.instance_count = L.size()
		for i in L.size():
			mm.set_instance_transform(i, L[i])
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.name = "Scrub"
		mi.visibility_range_end = 420.0; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		desert.scrub += L.size()

## a low dune: an ellipse (rx x ry) of height h, steeper on its lee side, turned by `rot`
func _dune(D: Palace.PB, c: Vector2, rx: float, ry: float, h: float, rot: float) -> void:
	var NR := 5; var NA := 14
	var hgt := func(u: float, ang: float) -> float:
		var lee := 1.0 + 0.35 * cos(ang)            # one side a little steeper
		var t := clampf(1.0 - u * u, 0.0, 1.0)
		return h * pow(t, 1.4 * lee)
	var P := func(u: float, ang: float) -> Vector3:
		var q := Vector2(cos(ang) * rx * u, sin(ang) * ry * u).rotated(rot) + c
		return Vector3(q.x, hgt.call(u, ang) - 0.05, -q.y)
	for j in NR:
		var u0 := float(j) / NR; var u1 := float(j + 1) / NR
		for i in NA:
			var a0 := TAU * i / NA; var a1 := TAU * (i + 1) / NA
			var A: Vector3 = P.call(u0, a0); var B: Vector3 = P.call(u1, a0); var C: Vector3 = P.call(u1, a1); var E: Vector3 = P.call(u0, a1)
			var nn := (B - A).cross(E - A).normalized()
			if nn.y < 0.0:
				nn = -nn
			if j == 0:
				D.tri3(A, B, C, nn, Color.WHITE)
			else:
				D.quad3(A, B, C, E, nn, Color.WHITE)

func _bush_mesh() -> ArrayMesh:
	var B := Palace.PB.new()
	var col := [Color8(118, 122, 84), Color8(104, 112, 72), Color8(132, 128, 92)]
	B.dome(0.0, 0.0, 0.7, 0.0, 6, 2, col[0], 0.75)
	B.dome(0.5, 0.3, 0.45, 0.0, 5, 2, col[1], 0.8)
	var mi := B.mesh(mats.veg)
	var m: ArrayMesh = mi.mesh
	mi.free()
	return m

func _walls() -> void:
	for s in solids:
		if not s.get("draw", true) or not s.has("w"):   # M9 fix: round solids (H1 bridge pillars) are drawn by _bridge
			continue
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(s.w, 3.0, s.d)
		mi.mesh = bm
		var m := StandardMaterial3D.new(); m.albedo_color = Color8(214, 198, 168)
		mi.material_override = m
		mi.position = G.v3(s.x, s.y, 1.5); mi.rotation.y = -s.a
		add_child(mi)

# ---------------------------------------------------------------- scenery: buildings, palms, lamps
var _grid := {}     # placed building rects by 50 m cell (fast overlap check)
func _grid_keys(rect: Rect2) -> Array:
	var out: Array = []
	for i in range(floori(rect.position.x / 50.0), floori(rect.end.x / 50.0) + 1):
		for j in range(floori(rect.position.y / 50.0), floori(rect.end.y / 50.0) + 1):
			out.append(Vector2i(i, j))
	return out

## is a building plot free? rect = its bounding box; poly = its real (turned) outline when it isn't north-aligned
func _free_spot(rect: Rect2, placed: Array, poly := PackedVector2Array()) -> bool:
	for r in reserved:
		if r.intersects(rect):
			return false
	for k in _grid_keys(rect):
		for r in _grid.get(k, []):
			if r.intersects(rect):
				return false
	# keep clear of every road corridor (incl. its pavement) and of junctions / roundabouts
	for e in net.edges:
		var pad: float = e.hw + (Net.walk_w(e.type) if Net.urban(e.type) else 6.0) + 0.5
		if not (e.bb as Rect2).grow(pad).intersects(rect):
			continue
		var kn: PackedFloat32Array = e.knots
		for i in kn.size() - 1:   # each straight-ish piece of the road
			var p0 := Net.at(e, kn[i]); var p1 := Net.at(e, kn[i + 1])
			if absf(p0.x - p1.x) < 0.01 or absf(p0.y - p1.y) < 0.01 or poly.is_empty():
				if Rect2(p0, Vector2.ZERO).expand(p1).grow(pad).intersects(rect):
					return false
			elif _seg_poly_dist(p0, p1, poly) < pad:
				return false
	for nd in net.nodes:
		var rr: float = (nd.B + 5.0) if nd.kind == "junction" else (Net.RING.Ro + Net.RING.ST + 6.0)
		if Rect2(Vector2(nd.x, nd.y) - Vector2(rr, rr), Vector2(rr, rr) * 2).intersects(rect):
			return false
	return true

static func _seg_poly_dist(p0: Vector2, p1: Vector2, poly: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(p0, poly) or Geometry2D.is_point_in_polygon(p1, poly):
		return 0.0
	var d := INF
	for i in poly.size():
		var a := poly[i]; var b := poly[(i + 1) % poly.size()]
		if Geometry2D.segment_intersects_segment(p0, p1, a, b) != null:
			return 0.0
		d = minf(d, a.distance_to(Geometry2D.get_closest_point_to_segment(a, p0, p1)))
		d = minf(d, p0.distance_to(Geometry2D.get_closest_point_to_segment(p0, a, b)))
		d = minf(d, p1.distance_to(Geometry2D.get_closest_point_to_segment(p1, a, b)))
	return d

## building with a turned footprint q (4 corners, any order around): walls h0..h1, roof
func _obox(mb: MB, q: Array, h0: float, h1: float, col: Color, roof: Color) -> void:
	mb.quad(q[0], q[1], q[2], q[3], h1, roof)
	for i in 4:
		mb.vquad(q[i], q[(i + 1) % 4], h0, h1, col)

func _scenery() -> void:
	var bmb := MB.new(); bmb.colored = true
	var placed: Array = []
	var palms: Array = []
	var lamps: Array = []
	# g27: Jeddah blocks are mostly white, cream and pale sand, a few grey or pale terracotta ones (the sun now reaches the
	# walls properly, so the old darker sand tones looked muddy)
	var pal := [Color8(226, 214, 192), Color8(236, 230, 216), Color8(214, 196, 166), Color8(232, 226, 214), Color8(204, 184, 154),
		Color8(222, 204, 178), Color8(196, 190, 182), Color8(214, 178, 150), Color8(240, 236, 228), Color8(208, 200, 186)]
	for e in net.edges:
		if not Net.urban(e.type) or e.get("private", false) or e.get("bare", false):
			continue
		var W := Net.walk_w(e.type)
		var big: bool = e.type != "city"
		for sd in [-1.0, 1.0]:
			var s := 6.0
			while s < e.len - 6.0:
				var front := rng.randf_range(12.0, 24.0)
				var depth := rng.randf_range(12.0, 20.0)
				var setback: float = e.hw + W + 1.0
				var hh := Net.hd(e, s + front / 2)
				var f := G.F(hh); var r := G.RT(hh)
				var c0: Vector2 = Net.at(e, s + front / 2, sd * (setback + depth / 2))
				var hx := absf(f.x) * front + absf(r.x) * depth
				var hy := absf(f.y) * front + absf(r.y) * depth
				var rect := Rect2(c0 - Vector2(hx, hy) / 2, Vector2(hx, hy))
				var turned := absf(f.x) > 1e-3 and absf(f.y) > 1e-3   # not north/east aligned: a turned footprint
				var poly := PackedVector2Array()
				if turned:
					for k in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
						poly.append(c0 + f * (k[0] * front / 2) + r * (k[1] * depth / 2))
				if s + front < e.len - 6.0 and _free_spot(rect, placed, poly):
					placed.append(rect)
					for k in _grid_keys(rect):
						if not _grid.has(k):
							_grid[k] = []
						_grid[k].append(rect)
					var floors := rng.randi_range(3, 8) if big else rng.randi_range(2, 4)
					var col: Color = pal[rng.randi() % pal.size()]
					col.a = [0.0, 0.5, 1.0][rng.randi() % 3]   # facade style for the shader: 0 standard, 0.5 wide windows, 1 tall + screens
					var hgt := floors * 3.3 + 0.6
					# g27: light roof slab + a parapet in a trim colour (r == b: the shader draws no windows on it)
					var tv := rng.randf_range(0.86, 0.94)
					var trim := Color(tv, tv * 0.985, tv, 0.0) if rng.randf() < 0.7 else Color(col.r * 0.86, col.g * 0.86, col.r * 0.86, 0.0)
					var roof := Color(0.7, 0.69, 0.7, 0.0)
					var foot: Array = Array(poly) if turned else [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
					_obox(bmb, foot, 0.0, hgt, col, roof)
					shade_src.b.append([foot[0].x, foot[0].y, foot[1].x, foot[1].y, foot[2].x, foot[2].y, foot[3].x, foot[3].y, hgt + 1.0])
					for k in 4:
						bmb.vquad(foot[k], foot[(k + 1) % 4], hgt, hgt + 1.0, trim)
					# roof: water tanks and AC boxes (Jeddah roofs)
					for k in rng.randi_range(1, 3):
						var sz := Vector2(rng.randf_range(1.2, 2.2), rng.randf_range(1.2, 2.2))
						var tank := Color(0.92, 0.92, 0.92, 0.0) if k == 0 else Color(0.62, 0.62, 0.62, 0.0)   # neutral grey = no windows (shader)
						var th := hgt + rng.randf_range(0.8, 1.6)
						if turned:
							var cu := c0 + f * rng.randf_range(-front / 2 + 1.5, front / 2 - 3.5) + r * rng.randf_range(-depth / 2 + 1.5, depth / 2 - 3.5)
							var tq: Array = [cu, cu + f * sz.x, cu + f * sz.x + r * sz.y, cu + r * sz.y]
							_obox(bmb, tq, hgt, th, tank, tank)
						else:
							var at := rect.position + Vector2(rng.randf_range(1.5, rect.size.x - 3.5), rng.randf_range(1.5, rect.size.y - 3.5))
							_box_at(bmb, Rect2(at, sz), hgt, th, tank)
				s += front + rng.randf_range(1.5, 4.0)
			# lamps + palms on the pavement
			var t := 15.0
			while t < e.len - 10.0:
				var p: Vector2 = Net.at(e, t, sd * (e.hw + 0.9))
				lamps.append({"p": p, "a": Net.hd(e, t) + (-PI / 2 if sd > 0 else PI / 2)})   # arm over the road
				t += 32.0
			var t2 := 23.0
			while t2 < e.len - 10.0:   # palms along every city pavement too (like the web)
				palms.append(Net.at(e, t2, sd * (e.hw + W - (1.2 if big else 1.0))))
				t2 += 16.0 if big else 19.0
		if Net.median(e.type) and e.type != "freeway":
			var t3 := 10.0
			while t3 < e.len - 10.0:
				if e.uo[net.idx_at(e, t3)] == 0:
					palms.append(Net.at(e, t3))
				t3 += 14.0
	stats.buildings = placed.size(); stats.palms = palms.size(); stats.lamps = lamps.size()
	shade_src.l = lamps.map(func(L): return [L.p.x, L.p.y, L.a])
	var bnode := Node3D.new(); bnode.name = "Buildings"; add_child(bnode)
	bmb.build(bnode, mats.bld, 650.0, stats)
	for mi in bnode.get_children():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_ring_features(palms)
	shade_src.p = palms.map(func(p): return [p.x, p.y])
	_multi("Palms", _palm_mesh(), palms.map(func(p): return {"p": p, "a": rng.randf() * TAU, "s": rng.randf_range(0.85, 1.15)}), 380.0, true, false, _palm_far_mesh(), PALM_NEAR)
	_multi("Lamps", _lamp_mesh(), lamps, 320.0, false, false, _lamp_far_mesh(), LAMP_NEAR)
	_multi("LampPools", _pool_mesh(), lamps, 260.0, false, true)

# ---------------------------------------------------------------- g27: roundabout centre pieces
## owner: "roundabouts still badly finished / ugly". Every Jeddah roundabout has a centre piece. Each island gets a stone
## plinth with a flower bed and one of three pieces (picked from its position, so it never changes): a giant brass
## dallah (Arabic coffee pot), a white lantern tower with a gold cap, or a palm grove. Palms join the shared palm cells;
## stone + brass go in two merged meshes per 250 m cell (a few draws for the whole city).
var ring_features := 0
func _ring_features(palms: Array) -> void:
	var stone := MB.new(); stone.colored = true
	var brass := MB.new(); brass.colored = true
	for nd in net.nodes:
		if nd.kind != "ring":
			continue
		var C := Vector2(nd.x, nd.y)
		var h := absi(int(roundf(nd.x * 7.0 + nd.y * 13.0))) % 3
		var R0 := Net.RING.Ri - APRON - 0.35   # grass edge
		# flower bed: a low ring wall filled with bougainvillea
		_lathe(stone, C, 0.0, [Vector2(R0 - 0.9, 0.2), Vector2(R0 - 0.9, 0.5), Vector2(R0 - 1.4, 0.5), Vector2(R0 - 1.4, 0.2)], 32, Color(0.62, 0.6, 0.56))
		_lathe(stone, C, 0.0, [Vector2(R0 - 1.4, 0.46), Vector2(R0 - 2.4, 0.56)], 32, Color(0.2, 0.34, 0.12))   # clipped hedge
		if h == 2:
			for k in 5:
				var a := TAU * k / 5.0 + 0.3
				palms.append(C + Vector2(cos(a), sin(a)) * 2.4)
			palms.append(C)
		else:
			# plinth: two octagonal steps of light stone with a dark granite band
			_lathe(stone, C, 0.2, [Vector2(2.7, 0.0), Vector2(2.7, 0.45), Vector2(2.2, 0.45), Vector2(2.2, 0.9), Vector2(1.75, 0.9), Vector2(1.75, 1.0)], 8, Color(0.88, 0.85, 0.78), true)
			_lathe(stone, C, 0.2, [Vector2(2.21, 0.6), Vector2(2.21, 0.78)], 8, Color(0.2, 0.2, 0.22), true)
			if h == 0:
				_dallah(brass, C, 1.2)
			else:
				_lathe(stone, C, 1.2, [Vector2(1.0, 0.0), Vector2(0.75, 0.5), Vector2(0.62, 7.0), Vector2(0.9, 7.3), Vector2(0.9, 7.6)], 4, Color(0.95, 0.94, 0.9), true)
				_lathe(brass, C, 8.8, [Vector2(0.95, 0.0), Vector2(0.95, 0.25), Vector2(0.5, 0.9), Vector2(0.12, 1.8), Vector2(0.0, 2.1)], 8, Color(0.86, 0.66, 0.26))
			for k in 3:   # behind the piece seen from the arms is impossible on a ring: keep them out at the hedge, off the spout axis
				var a := TAU * k / 3.0 + PI / 2.0
				palms.append(C + Vector2(cos(a), sin(a)) * 5.3)
		ring_features += 1
	var node := Node3D.new(); node.name = "RingFeatures"; add_child(node)
	stone.build(node, mats.veg, 420.0, stats)
	brass.build(node, mats.brass, 420.0, stats)
	for mi in node.get_children():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## a shape turned round a vertical axis at map point C from height h0: profile = (radius, height) points bottom to top.
## seg 4 / 8 + flat = a square / octagonal block with sharp faces (turned 45 / 22.5 degrees: faces square to the map)
func _lathe(mb: MB, C: Vector2, h0: float, prof: Array, seg: int, col: Color, flat := false) -> void:
	var a0 := (PI / seg) if flat else 0.0
	for j in prof.size() - 1:
		var p0: Vector2 = prof[j]; var p1: Vector2 = prof[j + 1]
		var d := p1 - p0
		var nr := Vector2(d.y, -d.x).normalized()   # outward (radius, up) normal of this band
		for i in seg:
			var t0 := a0 + TAU * i / seg; var t1 := a0 + TAU * (i + 1) / seg
			var P := []; var N := []
			for q in [[t0, p0], [t1, p0], [t1, p1], [t0, p1]]:
				var t: float = q[0] if not flat else (t0 + t1) / 2.0
				var pp: Vector2 = q[1]
				P.append(Vector3(C.x + cos(q[0]) * pp.x, h0 + pp.y, -(C.y + sin(q[0]) * pp.x)))
				N.append(Vector3(cos(t) * nr.x, nr.y, -sin(t) * nr.x).normalized())
			mb.quad3(P, N, col)

## a round tube along points (3D), radius per point (spout / handle of the dallah)
func _tube(mb: MB, pts: Array, rad: Array, col: Color, seg := 8) -> void:
	# rings along the path with a frame carried from ring to ring (no twist where the path turns upright)
	var rings := []
	var side := Vector3.ZERO
	for k in pts.size():
		var t: Vector3 = (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		if k == 0:
			side = t.cross(Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT).normalized()
		else:
			side = (side - t * side.dot(t)).normalized()
		var up := side.cross(t).normalized()
		var ring := []
		for i in seg + 1:
			var a := TAU * i / seg
			var n := side * cos(a) + up * sin(a)
			ring.append([pts[k] + n * float(rad[k]), n])
		rings.append(ring)
	for k in pts.size() - 1:
		for i in seg:
			mb.quad3([rings[k][i][0], rings[k][i + 1][0], rings[k + 1][i + 1][0], rings[k + 1][i][0]], [rings[k][i][1], rings[k][i + 1][1], rings[k + 1][i + 1][1], rings[k + 1][i][1]], col)

## the giant brass dallah (Jeddah's coffee-pot roundabout): body, waist, collar, domed lid with a finial, beak spout, handle
func _dallah(mb: MB, C: Vector2, h0: float) -> void:
	var gold := Color(0.84, 0.64, 0.25)
	_lathe(mb, C, h0, [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.25, 0.3), Vector2(1.32, 0.9), Vector2(1.12, 1.6), Vector2(0.58, 2.2),
		Vector2(0.46, 2.55), Vector2(0.82, 2.95), Vector2(0.92, 3.12), Vector2(0.62, 3.3), Vector2(0.68, 3.75), Vector2(0.34, 4.35),
		Vector2(0.13, 4.75), Vector2(0.24, 4.95), Vector2(0.0, 5.2)], 16, gold)
	var B := func(r: float, h: float) -> Vector3: return Vector3(C.x + r, h0 + h, -C.y)   # spout on the east side
	_tube(mb, [B.call(1.05, 1.15), B.call(1.55, 1.55), B.call(1.95, 2.25), B.call(2.25, 2.95), B.call(2.7, 3.35)], [0.34, 0.27, 0.2, 0.15, 0.12], gold)
	var H := func(r: float, h: float) -> Vector3: return Vector3(C.x - r, h0 + h, -C.y)   # handle on the west side
	_tube(mb, [H.call(0.95, 3.0), H.call(1.55, 2.95), H.call(1.9, 2.4), H.call(1.85, 1.6), H.call(1.4, 1.05), H.call(1.15, 0.9)], [0.11, 0.11, 0.11, 0.11, 0.11, 0.11], gold, 6)

func _box_at(mb: MB, rect: Rect2, h0: float, h1: float, col: Color) -> void:
	var a := rect.position; var b := Vector2(rect.end.x, rect.position.y); var c := rect.end; var d := Vector2(rect.position.x, rect.end.y)
	mb.quad(a, b, c, d, h1, col)
	for pr in [[a, b], [b, c], [c, d], [d, a]]:
		mb.vquad(pr[0], pr[1], h0, h1, col)

func _box(mb: MB, rect: Rect2, h: float, col: Color) -> void:
	var a := rect.position; var b := Vector2(rect.end.x, rect.position.y); var c := rect.end; var d := Vector2(rect.position.x, rect.end.y)
	var roof := col.darkened(0.15); roof.a = col.a
	mb.quad(a, b, c, d, h, roof)
	for pr in [[a, b], [b, c], [c, d], [d, a]]:
		mb.vquad(pr[0], pr[1], 0.0, h, col)

## g25 "Speed": palms and lamps have a near (full) and a far (few triangles, no shadow) look. Seen from a city street the
## frame had ~490k triangles, ~80 % of them palm fronds and lamp poles further than 100 m away.
const PALM_NEAR := 100.0
const LAMP_NEAR := 80.0
const LOD_CELL := 60.0

func _multi(nm: String, mesh: Mesh, items: Array, vis_end: float, shadows: bool, is_pool := false, far: Mesh = null, near_end := 0.0) -> void:
	# one MultiMesh per 250 m cell (g25: near / far pairs per LOD_CELL cell: a range is measured to the whole cell, so the
	# cells must be small for the near look to follow the camera)
	var cells := {}
	var csz := CHUNK if far == null else LOD_CELL
	for it in items:
		var p: Vector2 = it.p
		var k := Vector2i(floori(p.x / csz), floori(p.y / csz))
		if not cells.has(k):
			cells[k] = []
		cells[k].append(it)
	var root := Node3D.new(); root.name = nm; add_child(root)
	for k in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cells[k].size()
		for i in cells[k].size():
			var it: Dictionary = cells[k][i]
			var tr := Transform3D(Basis(Vector3.UP, -float(it.get("a", 0.0))).scaled(Vector3.ONE * float(it.get("s", 1.0))), G.v3(it.p.x, it.p.y))
			if is_pool:
				var fw := G.F(float(it.a))
				tr.origin = G.v3(it.p.x + fw.x * 2.6, it.p.y + fw.y * 2.6, 0.165)
			mm.set_instance_transform(i, tr)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = vis_end if far == null else near_end
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
		stats.meshes += 1
		if is_pool:
			light_pools.append(mmi)
		if far:
			mmi.visibility_range_end_margin = 6.0
			var fm := MultiMesh.new()
			fm.transform_format = MultiMesh.TRANSFORM_3D
			fm.mesh = far
			fm.instance_count = mm.instance_count
			for i in mm.instance_count:
				fm.set_instance_transform(i, mm.get_instance_transform(i))
			var fi := MultiMeshInstance3D.new(); fi.name = "Far"
			fi.multimesh = fm
			fi.visibility_range_begin = near_end; fi.visibility_range_begin_margin = 6.0
			fi.visibility_range_end = vis_end
			fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(fi)
			stats.meshes += 1

## chat #11: a date palm — a gently curving, ringed trunk; feathery fronds (saw-tooth leaflets) arching up and drooping,
## the lowest ones dry; date clusters under the crown. Phones get the same shape with fewer pieces.
var _mesh_memo := {}
func _palm_mesh() -> ArrayMesh:
	## g33 "Realism" (owner: "this 2D colour cartoon style is not working"): a bark-textured trunk (leaf-base diamonds)
	## and fronds as V-folded textured cards (leaflets with gaps, cut out by alpha) instead of flat coloured triangles.
	if _mesh_memo.has("palm"):
		return _mesh_memo.palm
	var full := not G.lite()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var H := 7.5
	var lean := Vector3(0.45, 0, 0.12)
	var off := func(h: float) -> Vector3: return lean * pow(h / H, 2.0) + Vector3(0, h, 0)
	var sides := 8 if full else 6
	var rings := 10 if full else 4
	for sgi in rings:
		var h0 := H * sgi / rings; var h1 := H * (sgi + 1) / rings
		var r0 := 0.3 - 0.08 * h0 / H; var r1 := 0.3 - 0.08 * h1 / H
		var o0: Vector3 = off.call(h0); var o1: Vector3 = off.call(h1)
		for i in sides:
			var a0 := TAU * i / sides; var a1 := TAU * (i + 1) / sides
			var n0 := Vector3(cos(a0), 0, sin(a0)); var n1 := Vector3(cos(a1), 0, sin(a1))
			var P := [o0 + n0 * r0, o0 + n1 * r0, o1 + n1 * r1, o1 + n0 * r1]
			var N := [n0, n1, n1, n0]
			var U := [Vector2(float(i) / sides, h0 / 1.3), Vector2(float(i + 1) / sides, h0 / 1.3), Vector2(float(i + 1) / sides, h1 / 1.3), Vector2(float(i) / sides, h1 / 1.3)]
			var shade := 0.8 + 0.2 * h0 / H   # darker low down (dust, ground shade)
			for j in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color(shade, shade, shade, 1.0)); st.set_normal(N[j]); st.set_uv(U[j]); st.add_vertex(P[j])
	var top: Vector3 = off.call(H)
	if full:   # date clusters (vertex colour only: alpha 0)
		for i in 3:
			var ang := TAU * i / 3.0 + 0.4
			var c := top + Vector3(cos(ang) * 0.42, -0.5, sin(ang) * 0.42)
			var dc := Color(0.55, 0.3, 0.1, 0.0)
			var R := 0.22
			var pts := [Vector3(R, 0, 0), Vector3(-R, 0, 0), Vector3(0, R * 0.8, 0), Vector3(0, -R * 1.4, 0), Vector3(0, 0, R), Vector3(0, 0, -R)]
			for f in [[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0], [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]]:
				var nn := ((pts[f[1]] - pts[f[0]]) as Vector3).cross(pts[f[2]] - pts[f[0]]).normalized()
				for idx in f:
					st.set_color(dc); st.set_normal(nn); st.set_uv(Vector2.ZERO); st.add_vertex(c + pts[idx])
	var m := st.commit()
	m.surface_set_material(0, mats.bark)
	# fronds
	var sf := SurfaceTool.new(); sf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_fr := 18 if full else 11
	var segs := 7 if full else 4
	var r := RandomNumberGenerator.new(); r.seed = 77
	for i in n_fr:
		var ang := TAU * i / n_fr + r.randf_range(-0.18, 0.18)
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := dir.cross(Vector3.UP).normalized()
		var tier := i % 3                       # 0 upper (upright), 1 middle, 2 lower (droops, some dry)
		var L := r.randf_range(3.2, 4.0)
		var rise: float = [2.6, 1.6, 0.5][tier]
		var droop: float = [2.0, 2.7, 3.3][tier]
		var g := r.randf_range(0.85, 1.08)
		var tint := Color(g, g * r.randf_range(0.97, 1.03), g * 0.95)
		if tier == 2 and r.randf() < 0.4:
			tint = Color(1.45, 1.15, 0.62)   # a dry frond
		var sp: Array = []
		for k in segs + 1:
			var t := float(k) / segs
			sp.append(top + Vector3(0, -0.1, 0) + dir * L * t + Vector3(0, rise * t - droop * t * t, 0))
		var hwid := 0.95
		for k in segs:
			var ta := float(k) / segs; var tb := float(k + 1) / segs
			var wa := hwid * (0.3 + 0.7 * sin(minf(1.0, ta * 1.2) * PI * 0.92)); var wb := hwid * (0.3 + 0.7 * sin(minf(1.0, tb * 1.2) * PI * 0.92))
			if k == 0:
				wa = 0.12
			var fa := 0.32 * wa; var fb := 0.32 * wb   # the V-fold: leaflets rise from the midrib
			for sd in [-1.0, 1.0]:
				var A: Vector3 = sp[k]; var B: Vector3 = sp[k + 1]
				var Ae: Vector3 = A + side * sd * wa + Vector3(0, fa, 0)
				var Be: Vector3 = B + side * sd * wb + Vector3(0, fb, 0)
				var ue: float = 0.5 + 0.5 * float(sd)
				var nrm := (B - A).cross(Ae - A).normalized()
				if nrm.y < 0.0:
					nrm = -nrm
				var V := [A, B, Be, A, Be, Ae]
				var UV := [Vector2(0.5, ta), Vector2(0.5, tb), Vector2(ue, tb), Vector2(0.5, ta), Vector2(ue, tb), Vector2(ue, ta)]
				for j in 6:
					sf.set_color(tint); sf.set_normal(nrm); sf.set_uv(UV[j]); sf.add_vertex(V[j])
	sf.commit(m)
	m.surface_set_material(1, mats.frond)
	_mesh_memo.palm = m
	return m

## g25: the palm seen from far away: a 4-sided trunk and 8 single-piece fronds (~30 triangles instead of ~400)
func _palm_far_mesh() -> ArrayMesh:
	if _mesh_memo.has("palm_far"):
		return _mesh_memo.palm_far
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color8(128, 102, 72)
	var H := 7.5
	var top := Vector3(0.45, H, 0.12)
	for i in 4:
		var a0 := TAU * i / 4.0 + 0.4; var a1 := TAU * (i + 1) / 4.0 + 0.4
		var n0 := Vector3(cos(a0), 0, sin(a0)); var n1 := Vector3(cos(a1), 0, sin(a1))
		var P := [n0 * 0.3, n1 * 0.3, top + n1 * 0.22, top + n0 * 0.22]
		var nn := (n0 + n1).normalized()
		for j in [0, 2, 1, 0, 3, 2]:
			st.set_color(trunk); st.set_normal(nn); st.add_vertex(P[j])
	for i in 8:
		var ang := TAU * i / 8.0 + 0.2
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := dir.cross(Vector3.UP).normalized()
		var leaf := Color8(58, 78, 34) if i % 3 != 2 else Color8(104, 96, 56)   # g33: the near fronds' olive greens
		var mid := top + dir * 1.9 + Vector3(0, 0.55 if i % 2 == 0 else 0.1, 0)
		var tip := top + dir * 3.5 + Vector3(0, -1.0 if i % 2 == 0 else -1.6, 0)
		var q := [top, mid + side * 0.75, tip, mid - side * 0.75]
		for j in [0, 1, 2, 0, 2, 3]:
			st.set_color(leaf); st.set_normal(Vector3.UP); st.add_vertex(q[j])
	var m := st.commit()
	m.surface_set_material(0, mats.veg)
	_mesh_memo.palm_far = m
	return m

## g25: the far street lamp: pole + arm + head as plain prisms, one draw (~20 triangles instead of ~100)
func _lamp_far_mesh() -> ArrayMesh:
	if _mesh_memo.has("lamp_far"):
		return _mesh_memo.lamp_far
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pc := Color(1, 1, 1)
	var bx := func(c: Vector3, h: Vector3, top := true) -> void:
		var x := Vector3(h.x, 0, 0); var y := Vector3(0, h.y, 0); var z := Vector3(0, 0, h.z)
		var faces := [[x, y, z], [-x, y, -z], [z, y, -x], [-z, y, x]]
		if top:
			faces.append([y, -z, x])
		for f in faces:
			var nrm: Vector3 = (f[0] as Vector3).normalized()
			var a: Vector3 = c + f[0] - f[1] - f[2]; var b: Vector3 = c + f[0] - f[1] + f[2]
			var d: Vector3 = c + f[0] + f[1] - f[2]; var e: Vector3 = c + f[0] + f[1] + f[2]
			for v in [a, b, e, a, e, d]:
				st.set_color(pc); st.set_normal(nrm); st.add_vertex(v)
	bx.call(Vector3(0, 4.0, 0), Vector3(0.08, 4.0, 0.08), false)
	bx.call(Vector3(0, 7.85, -1.25), Vector3(0.05, 0.05, 1.15))
	var m := st.commit()
	m.surface_set_material(0, mats.lamp)
	st.clear(); st.begin(Mesh.PRIMITIVE_TRIANGLES)   # the head keeps its own (night-glow) material
	bx.call(Vector3(0, 7.8, -2.1), Vector3(0.17, 0.07, 0.35))
	st.commit(m)
	m.surface_set_material(1, mats.head)
	_mesh_memo.lamp_far = m
	return m

func _lamp_mesh() -> ArrayMesh:
	if _mesh_memo.has("lamp"):
		return _mesh_memo.lamp
	var pole := CylinderMesh.new(); pole.top_radius = 0.07; pole.bottom_radius = 0.1; pole.height = 8.0; pole.radial_segments = 6
	var arm := BoxMesh.new(); arm.size = Vector3(0.08, 0.08, 2.2)
	var head := BoxMesh.new(); head.size = Vector3(0.35, 0.14, 0.7)
	var st := SurfaceTool.new()
	var am := ArrayMesh.new()
	st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 4, 0)))
	st.append_from(arm, 0, Transform3D(Basis(), Vector3(0, 7.9, -1.1)))
	st.commit(am)
	am.surface_set_material(0, mats.lamp)
	var st2 := SurfaceTool.new()
	st2.append_from(head, 0, Transform3D(Basis(), Vector3(0, 7.8, -2.1)))
	st2.commit(am)
	am.surface_set_material(1, mats.head)
	_mesh_memo.lamp = am
	return am

func _pool_mesh() -> ArrayMesh:
	var q := PlaneMesh.new(); q.size = Vector2(9, 9)
	var am := ArrayMesh.new()
	var st := SurfaceTool.new(); st.append_from(q, 0, Transform3D()); st.commit(am)
	am.surface_set_material(0, mats.pool)
	return am

## night: lamp heads glow (+ a soft halo), the street-lamp light map lights the city, lit windows, signs readable
func set_night(on: bool) -> void:
	mats.head.emission_energy_multiplier = 4.0 if on else 0.0
	for p in light_pools:   # #21: the old painted pools are replaced by the light map (nightlight.gdshaderinc)
		p.visible = false
	mats.bld.set_shader_parameter("night", 1.0 if on else 0.0)
	if palace:
		palace.set_night(on)
	if on:
		night_map()
		_halos()
	if _halo_root:
		_halo_root.visible = on
	RenderingServer.global_shader_parameter_set("nl_on", 1.0 if on and night_tex != null else 0.0)
	if signs and signs.mat:   # #21: sign faces stay readable at night (retro-reflective in real life)
		signs.mat.emission_enabled = on
		if on:
			signs.mat.emission = Color(1, 1, 1); signs.mat.emission_texture = signs.mat.albedo_texture
			signs.mat.emission_energy_multiplier = 0.32

# ---------------------------------------------------------------- #21 night: street-lamp light map + lamp halos
## Every lamp head (shade_src.l, saved with the city) is splatted as a soft pool, stretched along its road, onto a
## top-down map of the whole city (1 m a pixel, at most 2048 px a side). Image.blend_rect with white of alpha k gives
## 1 - (1 - k)(1 - dst): pools add up as 1 - exp(-sum) (no burn-out where they overlap), all in native code (~0.1 s).
## Made the first time night is switched on (day players never pay for it).
var night_tex: ImageTexture
var night_rect := Vector4.ZERO
const NL_R := 22.0         # pool radius kept (m)
const NL_ARM := 4.5        # pool centre: this far from the pole, out over the road
func night_map() -> void:
	if night_tex != null or logic_only:
		return
	var L: Array = shade_src.get("l", [])
	if L.is_empty():
		return
	var heads := []
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for l in L:
		var a := float(l[2])
		var h := Vector2(float(l[0]), float(l[1])) + G.F(a) * NL_ARM
		var q := Vector2(h.x, -h.y)   # 3D x, z
		heads.append([q, a]); lo = lo.min(q); hi = hi.max(q)
	lo -= Vector2.ONE * (NL_R + 4.0); hi += Vector2.ONE * (NL_R + 4.0)
	var res := maxf(1.0, maxf(hi.x - lo.x, hi.y - lo.y) / 2048.0)
	var w := ceili((hi.x - lo.x) / res); var h2 := ceili((hi.y - lo.y) / res)
	var img := Image.create(w, h2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	var K := ceili(2.0 * NL_R / res) | 1
	var kerns := []
	for o in 8:
		kerns.append(_nl_kernel(K, res, PI * float(o) / 8.0))
	for hd in heads:
		var q: Vector2 = hd[0]
		var o := posmod(roundi(fposmod(float(hd[1]), PI) / (PI / 8.0)), 8)
		img.blend_rect(kerns[o], Rect2i(0, 0, K, K), Vector2i(roundi((q.x - lo.x) / res) - K / 2, roundi((q.y - lo.y) / res) - K / 2))
	img.convert(Image.FORMAT_R8)
	night_tex = ImageTexture.create_from_image(img)
	night_rect = Vector4(lo.x, lo.y, 1.0 / (w * res), 1.0 / (h2 * res))
	RenderingServer.global_shader_parameter_set("nl_map", night_tex)
	RenderingServer.global_shader_parameter_set("nl_rect", night_rect)
	var NG: Dictionary = G.tune("night", {})
	RenderingServer.global_shader_parameter_set("nl_gain", Vector4(float(NG.get("street", 1.5)), float(NG.get("head", 2.1)), 0, 0))

## one pool: white, alpha = 1 - exp(-c f), f falling off like a cut-off street lantern 8 m up (stretched 1.4x along the road)
func _nl_kernel(K: int, res: float, a: float) -> Image:
	var img := Image.create(K, K, false, Image.FORMAT_RGBA8)
	var arm := G.F(a)
	var c := K / 2
	for j in K:
		for i in K:
			var d := Vector2(float(i - c) * res, -float(j - c) * res)   # 2D metres (y north)
			var across := d.dot(arm); var along := d.x * arm.y - d.y * arm.x
			var r := sqrt(pow(along / 1.45, 2.0) + pow(across / 1.15, 2.0))
			var f := 1.0 / pow(1.0 + (r / 7.0) * (r / 7.0), 1.5) * clampf((NL_R - d.length()) / 4.0, 0.0, 1.0)
			img.set_pixel(i, j, Color(1, 1, 1, 1.0 - exp(-1.5 * f)))
	return img

## a soft glow round every lamp head (one quad each, facing the camera; 500 m cells so far ones are culled)
var _halo_root: Node3D
func _halos() -> void:
	if _halo_root != null or logic_only:
		return
	var L: Array = shade_src.get("l", [])
	_halo_root = Node3D.new(); _halo_root.name = "LampHalos"; add_child(_halo_root)
	var qm := QuadMesh.new(); qm.size = Vector2(3.2, 3.2)
	var hm := ShaderMaterial.new(); hm.shader = load("res://shaders/halo.gdshader")
	qm.material = hm
	var cells := {}
	for l in L:
		var a := float(l[2])
		var h := Vector2(float(l[0]), float(l[1])) + G.F(a) * 2.1
		var k := Vector2i(floori(h.x / 500.0), floori(h.y / 500.0))
		if not cells.has(k):
			cells[k] = []
		cells[k].append(h)
	for k in cells:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = qm
		mm.instance_count = cells[k].size()
		for i in cells[k].size():
			var h: Vector2 = cells[k][i]
			mm.set_instance_transform(i, Transform3D(Basis(), G.v3(h.x, h.y, 7.6)))
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 420.0
		mi.extra_cull_margin = 4.0
		_halo_root.add_child(mi)

## where the car's centre is up on a rounded corner pavement: depth (m) and pavement width there
func corner_depth(x: float, y: float) -> Vector2:
	var d := 0.0; var W := 3.5
	for c in corners:
		if absf(c.c.x - x) > 25.0 or absf(c.c.y - y) > 25.0:
			continue
		var k: float = c.R - Vector2(x, y).distance_to(c.c)
		if k > d:
			d = k; W = c.W
	for sd in sides:   # g6-b: straight junction sides: how far past the kerb line (into the pavement) you are
		if absf(sd.m.x - x) > 30.0 or absf(sd.m.y - y) > 30.0:
			continue
		var sa: Vector2 = sd.a
		var ab: Vector2 = sd.b - sa
		var tt: float = (Vector2(x, y) - sa).dot(ab) / maxf(ab.length_squared(), 1e-6)
		if tt < 0.0 or tt > 1.0:
			continue
		var k2: float = (Vector2(x, y) - sa).dot(sd.n)
		if k2 > d:
			d = k2; W = sd.W
	return Vector2(d, W)

const OPEN := [Rect2(500, 195, 280, 585), Rect2(2030, -1330, 500, 300)]   # palace grounds (PAL), practice lot (PRACT_LOT)
var open_ground: Array = OPEN   # v0.80: from the map when it has plots
func in_open_ground(x: float, y: float) -> bool:
	for r in open_ground:
		if r.has_point(Vector2(x, y)):
			return true
	return mall != null and mall.in_lot(x, y)

# ---------------------------------------------------------------- street features: zebra crossings, bumps, works (cones)
func _street_features(B: Dictionary) -> void:
	for e in net.edges:
		var hw: float = e.hw
		for cs in e.crossings:
			var p := Net.at(e, float(cs))
			var ca := Net.hd(e, float(cs))
			crossings.append({"e": e, "cs": float(cs), "p": p, "a": ca})
			var u := -hw + 0.3
			while u < hw - 0.3:
				_poly(B.paint, box2(p.x, p.y, ca, u, u + 0.55, -1.5, 1.5), 0.045, WHITE)
				u += 1.1
			# stop lines 3 m before the zebra, both ways
			for dir in [1, -1]:
				if e.oneway != 0 and e.oneway != dir:
					continue
				var h: float = ca + (0.0 if dir > 0 else PI)
				var lp := p - G.F(h) * 3.0
				_poly(B.paint, box2(lp.x, lp.y, h, 0.0, hw, -0.25, 0.25), 0.046, WHITE)
		for b in e.bumps:
			var q := Net.at(e, float(b))
			var ba := Net.hd(e, float(b))
			var k := -hw
			var i := 0
			while k < hw:
				_poly(B.paint, box2(q.x, q.y, ba, k, minf(k + 0.6, hw), -0.45, 0.45), 0.09, YELLOW if i % 2 == 0 else Color(0.08, 0.08, 0.08))
				k += 0.6; i += 1
		for w in e.works:
			# cones close the right lane of the works' direction (like the web)
			var dir2: int = w.dir
			var line: float = hw - Net.TYPES.get(e.type, {}).get("edge", 0.0) - Net.LANE
			var s := float(w.s0)
			var n := 0
			while s <= float(w.s1):
				var taper := clampf(float(n) / 6.0, 0.0, 1.0)
				var off: float = lerpf(hw - 0.5, line, taper)
				var cp: Vector2 = Net.at_dir(e, s, dir2, off)
				cones.append({"x": cp.x, "y": cp.y, "hit": false})
				s += 5.0 * dir2 if dir2 > 0 else 5.0
				n += 1

func _cones_build() -> void:
	if cones.is_empty():
		return
	var cm := CylinderMesh.new(); cm.top_radius = 0.04; cm.bottom_radius = 0.2; cm.height = 0.7; cm.radial_segments = 8
	var m := StandardMaterial3D.new(); m.albedo_color = Color(1.0, 0.45, 0.05); G.lite_mat(m); cm.material = m
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = cm; mm.instance_count = cones.size()
	for i in cones.size():
		mm.set_instance_transform(i, Transform3D(Basis(), G.v3(cones[i].x, cones[i].y, 0.35)))
	cone_mm = MultiMeshInstance3D.new(); cone_mm.multimesh = mm; cone_mm.visibility_range_end = 300.0
	add_child(cone_mm)

func knock_cone(i: int) -> void:
	cones[i].hit = true
	if cone_mm:
		cone_mm.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, PI / 2), G.v3(cones[i].x + 0.6, cones[i].y, 0.2)))

# ---------------------------------------------------------------- traffic lights (junctions) + pedestrian-crossing lights
var _lamp_mats := {}
func _lamp(col: Color, on: bool) -> StandardMaterial3D:
	var k := col.to_html() + str(on)
	if not _lamp_mats.has(k):
		var m := StandardMaterial3D.new(); m.albedo_color = col if on else col.darkened(0.82)
		m.emission_enabled = on; m.emission = col; m.emission_energy_multiplier = 2.5 if on else 0.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if on else BaseMaterial3D.SHADING_MODE_PER_VERTEX
		_lamp_mats[k] = m
	return _lamp_mats[k]

const LAMP_COLS := [Color(1.0, 0.12, 0.08), Color(1.0, 0.65, 0.05), Color(0.15, 1.0, 0.35)]
func _pole(p: Vector2, face: float) -> Array:
	## a signal pole beside the road, its 3 lamps facing the drivers that come along `face`
	var root := Node3D.new(); add_child(root)
	root.position = G.v3(p.x, p.y); root.rotation.y = -face
	var pm := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.07; cy.bottom_radius = 0.08; cy.height = 3.6; cy.radial_segments = 6
	pm.mesh = cy; pm.position.y = 1.8; pm.material_override = mats.lamp; root.add_child(pm)
	var hb := MeshInstance3D.new(); var bx := BoxMesh.new(); bx.size = Vector3(0.36, 1.0, 0.25); hb.mesh = bx
	var hm := StandardMaterial3D.new(); hm.albedo_color = Color(0.08, 0.08, 0.09); G.lite_mat(hm); hb.material_override = hm
	hb.position = Vector3(0, 3.6, 0); root.add_child(hb)
	var lamps: Array = []
	for i in 3:
		var l := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.11; sm.height = 0.12; sm.radial_segments = 10; sm.rings = 4
		l.mesh = sm; l.position = Vector3(0, 3.92 - i * 0.31, 0.13); l.material_override = _lamp(LAMP_COLS[i], false)
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(l); lamps.append(l)
	root.visible = true
	return [root, lamps]

func _lights_build() -> void:
	for nd in net.nodes:
		if nd.kind != "junction":
			continue
		for e in nd.edges:
			if nd.ctl.get(e.id, "") != "light":
				continue
			var E := net.edge_end(e, nd)
			var f := G.F(E.hIn); var r := G.RT(E.hIn)
			var sp: Vector2 = E.p - f * 1.0 + r * (float(e.hw) + 1.3)
			var pr := _pole(sp, E.hIn)
			lights.append({"kind": "junction", "n": nd, "e": e, "root": pr[0], "lamps": pr[1], "on": -1, "p": sp})
	for c in crossings:
		var e2: Dictionary = c.e
		for dir in [1, -1]:
			if e2.oneway != 0 and e2.oneway != dir:
				continue
			var h: float = float(c.a) + (0.0 if dir > 0 else PI)
			var sp2: Vector2 = c.p - G.F(h) * 3.5 + G.RT(h) * (float(e2.hw) + 1.2)
			var pr2 := _pole(sp2, h)
			lights.append({"kind": "cross", "e": e2, "cs": c.cs, "root": pr2[0], "lamps": pr2[1], "on": -1, "p": sp2})

## set the lamps from the rules' light states (only poles near the camera, ~4 times a second)
func update_lights(rules: Rules, near: Vector2) -> void:
	for L in lights:
		var vis: bool = near.distance_to(L.p) < 260.0
		L.root.visible = vis
		if not vis:
			continue
		var st: String = rules.cycle_st(L.n, L.e) if L.kind == "junction" else rules.crossing_cycle(L.e, L.cs).st
		var on: int = {"red": 0, "amber": 1, "green": 2}[st]
		if on != L.on:
			L.on = on
			for i in 3:
				L.lamps[i].material_override = _lamp(LAMP_COLS[i], i == on)

# ---------------------------------------------------------------- pedestrians on the crossings (walk on their green)
func _walkers_build() -> void:
	var body := CapsuleMesh.new(); body.radius = 0.2; body.height = 1.25
	var head := SphereMesh.new(); head.radius = 0.13; head.height = 0.26
	var cols := [Color(0.95, 0.95, 0.93), Color(0.12, 0.12, 0.14), Color(0.25, 0.4, 0.7), Color(0.6, 0.25, 0.2)]
	for i in 6:
		var n := Node3D.new(); add_child(n)
		var b := MeshInstance3D.new(); b.mesh = body; b.position.y = 0.72
		var bm := StandardMaterial3D.new(); bm.albedo_color = cols[i % cols.size()]; G.lite_mat(bm); b.material_override = bm
		var h := MeshInstance3D.new(); h.mesh = head; h.position.y = 1.5
		var hm := StandardMaterial3D.new(); hm.albedo_color = Color(0.55, 0.38, 0.27); G.lite_mat(hm); h.material_override = hm
		n.add_child(b); n.add_child(h); n.visible = false
		walkers.append(n)

func update_walkers(rules: Rules, near: Vector2) -> void:
	var used := 0
	for c in crossings:
		if used >= walkers.size():
			break
		if near.distance_to(c.p) > 220.0:
			continue
		var x = rules.walker_at(c.e, c.cs)
		if x == null:
			continue
		var r := G.RT(float(c.a))
		var wp: Vector2 = c.p + r * float(x) + G.F(float(c.a)) * 0.4
		var w: Node3D = walkers[used]
		w.visible = true
		w.position = G.v3(wp.x, wp.y, 0.0) + Vector3(0, absf(sin(float(x) * 4.0)) * 0.04, 0)
		w.rotation.y = -(float(c.a) + PI / 2.0)
		used += 1
	for i in range(used, walkers.size()):
		walkers[i].visible = false

# ---------------------------------------------------------------- g30 "Look": painted-in light
## Sun shadows of buildings, palms and lamps are drawn onto the ground as flat shapes (projected along the sun for the
## time of day) instead of coming from a shadow map: phones (no live shadows) get them at ~no cost, PC keeps live
## shadows only for the cars near you. Plus soft darkening along every wall base (contact shade / "AO").
var shade_src := {"b": [], "p": [], "l": []}   # footprints [x0,y0..x3,y3,h], palms [x,y], lamps [x,y,a]; saved with the city
var shade_node: Node3D = null
var shade_ms := 0     # how long the last paint took (tests)
const SHADE_Y := 0.17          # just above the pavement (0.15): one flat sheet over road and pavement alike
func paint_shade(elev: float, az: float, night: bool, fog_far: float) -> void:
	if shade_node:
		shade_node.queue_free(); shade_node = null
	if logic_only or mats.is_empty():
		return
	shade_node = Node3D.new(); shade_node.name = "Shade"; add_child(shade_node)
	if not (shade_src.get("b", []) as Array).is_empty():
		for nm in ["Buildings", "Palms", "Lamps"]:   # their shade is painted now: out of the live shadow map
			var g := get_node_or_null(nm)
			if g:
				for c in g.find_children("*", "GeometryInstance3D", true, false):
					(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var B: Array = shade_src.get("b", [])
	# contact shade: a 1.6 m band out from every wall, dark at the wall, gone at the far edge (day and night)
	var ao := MB.new(); ao.colored = true; ao.csz = BIG_CELL   # few, big pieces: ~a quarter of the draws
	for b in B:
		var q := [Vector2(b[0], b[1]), Vector2(b[2], b[3]), Vector2(b[4], b[5]), Vector2(b[6], b[7])]
		var c: Vector2 = (q[0] + q[1] + q[2] + q[3]) / 4.0
		for i in 4:
			var a: Vector2 = q[i]; var bb: Vector2 = q[(i + 1) % 4]
			var n := (bb - a).orthogonal().normalized()
			if n.dot((a + bb) / 2.0 - c) < 0.0:
				n = -n
			var w := 1.6
			_shade_quad(ao, a, bb, bb + n * w + (bb - a).normalized() * w * 0.6, a + n * w - (bb - a).normalized() * w * 0.6, 0.55, 0.0)
	var t0 := Time.get_ticks_msec()
	ao.build(shade_node, _shade_mat("ao", night, fog_far), fog_far + 200.0, {"meshes": 0})
	if night:
		return
	var L := Basis.from_euler(Vector3(deg_to_rad(-elev), deg_to_rad(az), 0.0))
	var d3 := -L.z   # where the light travels
	var dir := Vector2(d3.x, -d3.z).normalized()   # on the map (x, y = -z)
	var per_m := 1.0 / tan(deg_to_rad(maxf(elev, 6.0)))   # shadow length per metre of height
	var mb := MB.new(); mb.colored = true; mb.csz = BIG_CELL
	for b in B:
		var h: float = b[8]
		var off := dir * minf(h * per_m, 70.0)
		var pts := PackedVector2Array()
		for i in 4:
			var p := Vector2(b[i * 2], b[i * 2 + 1])
			pts.append(p); pts.append(p + off)
		var hull := Geometry2D.convex_hull(pts)
		for i in range(1, hull.size() - 2):
			mb.tri(hull[0], hull[i], hull[i + 1], SHADE_Y, Color(0, 0, 0, 1))
	var poff := dir * minf(7.3 * per_m, 45.0)
	for p in shade_src.get("p", []):
		var base := Vector2(p[0], p[1])
		var crown := base + poff
		_shade_quad(mb, base - dir.orthogonal() * 0.2, base + dir.orthogonal() * 0.2, crown + dir.orthogonal() * 0.15, crown - dir.orthogonal() * 0.15, 0.85, 0.85)
		var k := 12
		var ax := dir * (1.0 + 0.6 * per_m)   # the crown's shade stretches along the light
		for i in k:
			var a0 := TAU * i / k; var a1 := TAU * (i + 1) / k
			var r0 := 2.4 + 0.5 * sin(a0 * 5.0); var r1 := 2.4 + 0.5 * sin(a1 * 5.0)   # frond tips
			mb.tri(crown, crown + Vector2(cos(a0), sin(a0)) * r0 + ax * cos(a0 - dir.angle()) * 0.5, crown + Vector2(cos(a1), sin(a1)) * r1 + ax * cos(a1 - dir.angle()) * 0.5, SHADE_Y, Color(0, 0, 0, 0.8))
	var loff := dir * minf(8.0 * per_m, 50.0)
	for l in shade_src.get("l", []):
		var base := Vector2(l[0], l[1])
		var top := base + loff
		var fw := G.F(float(l[2]))
		var n := dir.orthogonal() * 0.09
		_shade_quad(mb, base - n, base + n, top + n, top - n, 0.8, 0.8)
		var arm := top + fw * 2.4
		var na := fw.orthogonal() * 0.2
		_shade_quad(mb, top - na, top + na, arm + na, arm - na, 0.8, 0.8)
	mb.build(shade_node, _shade_mat("sun", night, fog_far), fog_far + 200.0, {"meshes": 0})
	shade_ms = Time.get_ticks_msec() - t0
	for mi in shade_node.get_children():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _shade_quad(mb: MB, a: Vector2, b: Vector2, c: Vector2, d: Vector2, ka: float, kc: float) -> void:
	## a, b = inner edge (alpha ka), c, d = outer edge (alpha kc); drawn both sides (the material culls nothing)
	var m: Array = mb._cell(a.x, a.y)
	var n0: int = m[0].size()
	var al := [ka, ka, kc, kc]
	var P := [a, b, c, d]
	for i in 4:
		m[0].append(Vector3(P[i].x, SHADE_Y, -P[i].y)); m[1].append(Vector2(P[i].x, -P[i].y)); m[2].append(Color(0, 0, 0, al[i])); m[3].append(Vector3.UP)
	for k in [0, 1, 2, 0, 2, 3]:
		m[4].append(n0 + k)

var _shade_mats := {}
func _shade_mat(kind: String, night: bool, fog_far: float) -> ShaderMaterial:
	if not _shade_mats.has(kind):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/shade.gdshader" if kind == "sun" else "res://shaders/shade_ao.gdshader")
		m.render_priority = -10 if kind == "sun" else -11
		_shade_mats[kind] = m
	var sm: ShaderMaterial = _shade_mats[kind]
	sm.set_shader_parameter("far", fog_far)
	if kind == "sun":
		sm.set_shader_parameter("tint", Color(0.56, 0.6, 0.72))
	else:
		sm.set_shader_parameter("tint", Color(0.62, 0.62, 0.66) if not night else Color(0.5, 0.5, 0.55))
	return sm
