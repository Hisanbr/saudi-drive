class_name PlayerCar
extends Node3D
## Your car's 3D model — the web's heroMesh() / kenneyMesh() (js/src/02-models.js): sized to the garage length,
## front turned to -Z, four wheels found by material + corner and put on pivots (spin + steer), paint recoloured,
## glass see-through, head / brake / indicator lamps. Body lean (roll / pitch) comes from the physics feel.

var C: Dictionary
var body := Node3D.new()        # leans
var wheels: Array = []          # {pivot: Node3D, spin: Node3D, front: bool, r: float}
var paint_mats: Array = []
var lamp_mats := {}             # head, tail, ind_l, ind_r, reverse
var beam_mi: MeshInstance3D
var size := Vector3(1.8, 1.45, 4.8)
var seat := Vector3(-0.37, 1.15, 0.2)   # driver's eye, car-local (left-hand drive)
var bonnet_eye = null                     # v0.90: cockpit camera position (car-local), from the car's own bonnet
var lean := true                          # v0.90: body roll / pitch shown (off in the cockpit view: the bonnet must not shake)
var hero := false
var lamp_box := {}               # where the model's lamps are: "headL", "tailR", ... -> AABB
var bonnet: MeshInstance3D
var spin_a := 0.0
var traffic := false            # v0.85: a traffic template (light model, merged into 3 draws, no bonnet / beam)
var body_mi: MeshInstance3D
var cabin: PlayerCar = null     # g10: another car's model seen from the driver's seat (cars.js hero cabinFrom), e.g. the
                                # Family sedan (its model has no inside) uses the Mercedes cabin, seat on seat

func setup(car: Dictionary, color: Color, detail := "auto", for_traffic := false) -> void:
	C = car
	traffic = for_traffic
	body.name = "Body"
	add_child(body)
	var H: Dictionary = C.get("hero", {})
	var ok := false
	if not H.is_empty():
		var file: String = H.get("file", "")
		var phone := OS.has_feature("mobile")
		if (detail == "light" or (detail == "auto" and phone)) and H.has("lo"):
			file = H["lo"]
		if traffic and H.has("traffic"):
			file = H["traffic"]
		var path := "res://models/" + file
		if ResourceLoader.exists(path):
			ok = _hero(load(path).instantiate(), H, color)
	if not ok:
		var mp := "res://models/%s.glb" % C.get("model", "sedan")
		if ResourceLoader.exists(mp):
			_kenney(load(mp).instantiate(), color)
	_lamps()
	_shadow_proxy()
	if traffic:
		_merge_traffic(); return
	if bonnet == null:
		make_bonnet(color)   # no model: the generic crowned panel
	seat = Vector3(-size.x * 0.21, float(C.get("seat", 1.2)), -size.z * 0.02)
	var se: Array = H.get("seatEye", [])   # g10: driver's-eye fine tune (the pickup's eye touched its headliner)
	if se.size() >= 2:
		seat += Vector3(0.0, float(se[0]), float(se[1]))
	var donor: String = H.get("cabinFrom", "")
	if donor != "" and not traffic and (G.data["cars"]["cars"] as Dictionary).has(donor):
		cabin = PlayerCar.new(); cabin.name = "Cabin"
		cabin.setup(G.car(donor), color, detail)
		add_child(cabin)
		cabin.position = seat - cabin.seat   # the donor's seat sits exactly on ours
		var css := cabin.body.get_node_or_null("ShadowShape")   # g25: our own shape throws the shadow
		if css:
			css.free()
		for w in cabin.wheels:
			w.pivot.visible = false
		for ch in cabin.get_children():   # no second beam / contact shadow
			if ch is MeshInstance3D:
				ch.visible = false
		cabin.visible = false

## g25 "Speed": the sun's shadow of a car comes from a plain two-box shape (~20 triangles) instead of the model itself:
## the hero model (~150k triangles on PC) was drawn three times a frame (screen + two shadow cascades) — most of the
## frame's triangles. The shape is sized from the model, so the shadow on the road looks the same.
func _shadow_proxy() -> void:
	for gi in find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := MeshInstance3D.new(); sp.name = "ShadowShape"
	sp.mesh = box_shape(size, _box_cache)
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	body.add_child(sp)

static var _box_cache := {}
static func box_shape(sz: Vector3, memo: Dictionary, win := Color(0.12, 0.13, 0.15)) -> ArrayMesh:
	var key := "%.2f/%.2f/%.2f" % [sz.x, sz.y, sz.z]
	if memo.has(key):
		return memo[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := sz.x * 0.5; var L := sz.z * 0.5; var h := sz.y
	var put := func(c: Vector3, e: Vector3, col: Color) -> void:
		var x := Vector3(e.x, 0, 0); var y := Vector3(0, e.y, 0); var z := Vector3(0, 0, e.z)
		for f in [[x, y, z], [-x, y, -z], [z, y, -x], [-z, y, x], [y, -z, x]]:
			var a: Vector3 = c + f[0] - f[1] - f[2]; var b: Vector3 = c + f[0] - f[1] + f[2]
			var d: Vector3 = c + f[0] + f[1] - f[2]; var ee: Vector3 = c + f[0] + f[1] + f[2]
			for v in [a, b, ee, a, ee, d]:
				st.set_color(col); st.set_normal((f[0] as Vector3).normalized()); st.add_vertex(v)
	put.call(Vector3(0, h * 0.36, 0), Vector3(w * 0.97, h * 0.26, L * 0.98), Color.WHITE)
	put.call(Vector3(0, h * 0.8, L * 0.05), Vector3(w * 0.84, h * 0.19, L * 0.48), win)
	var m := st.commit()
	memo[key] = m
	return m

## transform of node n in the space of `to` (an ancestor), from the local transforms — works before the car is in the
## scene tree too (v0.75: global_transform needs the tree; the headless tests built the models with wrong sizes)
func _rel(n: Node, to: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != to:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

# ---------------------------------------------------------------- hero (detailed glTF)
func _collect(n: Node, out: Array) -> void:
	if n is MeshInstance3D and n.mesh:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)

func _hero(src: Node3D, H: Dictionary, color: Color) -> bool:
	add_child(src)   # temporarily, for global transforms
	var mis: Array = []
	_collect(src, mis)
	if mis.is_empty():
		src.queue_free(); return false
	# bounding box in our space
	var bb := AABB()
	var first := true
	for mi in mis:
		var tr: Transform3D = _rel(mi, self)
		var ab: AABB = tr * mi.mesh.get_aabb()
		bb = ab if first else bb.merge(ab)
		first = false
	var flip: bool = H.get("front", "-z") == "+z"
	var s := float(C.len) / bb.size.z
	var c0 := bb.get_center()
	# our space: centred on x/z, wheels on the ground (y = 0 at the bottom), front = -Z
	var fix := Transform3D(Basis(Vector3.UP, PI if flip else 0.0).scaled(Vector3.ONE * s), Vector3.ZERO)
	fix = fix * Transform3D(Basis(), -Vector3(c0.x, bb.position.y, c0.z))
	size = bb.size * s
	var re_w := RegEx.create_from_string(H.get("wheels", "WHEEL"))
	var re_t := RegEx.create_from_string(H.get("tyre", "TIRE"))
	var re_p := RegEx.create_from_string(H.get("paint", "PAINT"))
	var re_g := RegEx.create_from_string(H.get("glass", "GLASS"))
	var re_l := RegEx.create_from_string(H.get("lights", "^LIGHTS$"))
	var re_hl: RegEx = RegEx.create_from_string(H["headLamps"]) if H.has("headLamps") else null
	var re_tl: RegEx = RegEx.create_from_string(H["tailLamps"]) if H.has("tailLamps") else null
	var re_il: RegEx = RegEx.create_from_string(H["indLamps"]) if H.has("indLamps") else null
	lamp_mats.head = _lamp_mat(Color(1.0, 0.97, 0.85)); lamp_mats.tail = _lamp_mat(Color(1.0, 0.06, 0.04))
	lamp_mats.ind_l = _lamp_mat(Color(1.0, 0.55, 0.05)); lamp_mats.ind_r = _lamp_mat(Color(1.0, 0.55, 0.05))
	for k in ["head", "tail", "ind_l", "ind_r"]:
		(lamp_mats[k] as StandardMaterial3D).albedo_color = Color(0.9, 0.88, 0.85) if k == "head" else (Color(0.55, 0.05, 0.04) if k == "tail" else Color(0.75, 0.42, 0.08))
	# v0.90 (owner note 12): the outer part of each head / tail lamp is its own material, so it can blink amber on cars whose
	# model has no amber indicator glass at that end (CLS; US-style red rear lamps): exact shape, nothing floating
	for k in ["head_o_l", "head_o_r", "tail_o_l", "tail_o_r"]:
		var base: StandardMaterial3D = lamp_mats["head" if k.begins_with("head") else "tail"]
		lamp_mats[k] = base.duplicate()
	var body_parts := {}     # material -> SurfaceTool-like arrays
	var ws_z := INF          # windscreen bottom (z), see below
	lamp_box = {}
	var wheel_parts := [{}, {}, {}, {}]   # per corner: material -> arrays
	var tyre_box := [null, null, null, null]
	for mi in mis:
		var tr: Transform3D = fix * _rel(mi, self)
		var nb := tr.basis.inverse().transposed()
		var mesh: Mesh = mi.mesh
		for si in mesh.get_surface_count():
			var mat: Material = mi.get_active_material(si)
			var mname := mat.resource_name if mat else ""
			var arr := mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms = arr[Mesh.ARRAY_NORMAL]
			var uvs = arr[Mesh.ARRAY_TEX_UV]
			var idx = arr[Mesh.ARRAY_INDEX]
			if idx == null or (idx as PackedInt32Array).is_empty():
				idx = PackedInt32Array(range(verts.size()))
			var V := PackedVector3Array(); V.resize(verts.size())
			var N := PackedVector3Array(); N.resize(verts.size())
			for i in verts.size():
				V[i] = tr * verts[i]
				N[i] = (nb * (norms[i] if norms != null and i < norms.size() else Vector3.UP)).normalized()
			var is_wheel := re_w.search(mname) != null
			if re_g.search(mname) != null:
				# windscreen = forward-facing glass in the front half, high up; its lowest (most forward) point is where the
				# bonnet ends (v0.75: the cockpit view shows the car's own bonnet, cut from the model in front of it)
				for t in range(0, idx.size(), 3):
					var a3: Vector3 = V[idx[t]]; var b3: Vector3 = V[idx[t + 1]]; var c3: Vector3 = V[idx[t + 2]]
					var cen3 := (a3 + b3 + c3) / 3.0
					var nn := (b3 - a3).cross(c3 - a3).normalized()
					if cen3.z < 0.0 and cen3.y > bb.size.y * s * 0.55 and absf(nn.z) > 0.25 and nn.y * nn.z < 0.0 and absf(cen3.x) < bb.size.x * s * 0.3:
						ws_z = minf(ws_z, minf(a3.z, minf(b3.z, c3.z)))
			# the model's own lamp glass: lit by the game (head white, tail red + brake, indicators blink)
			var kind := ""
			if re_il and re_il.search(mname) != null:
				kind = "ind"
			elif re_hl and re_hl.search(mname) != null:
				kind = "head"
			elif re_tl and re_tl.search(mname) != null:
				kind = "tail"
			elif re_hl == null and re_l.search(mname) != null:
				kind = "split"   # one lamp material for both ends: front half = head, back half = tail
			if kind != "" and not is_wheel:
				for t in range(0, idx.size(), 3):
					var cen2: Vector3 = (V[idx[t]] + V[idx[t + 1]] + V[idx[t + 2]]) / 3.0
					var k2 := kind
					if kind == "split":
						k2 = "head" if cen2.z < 0.0 else "tail"
					elif kind == "ind":
						k2 = "ind_l" if cen2.x < 0.0 else "ind_r"
					var lm: Material = lamp_mats[k2]
					if (k2 == "head" or k2 == "tail") and absf(cen2.x) > size.x * 0.5 * 0.64:
						lm = lamp_mats[k2 + ("_o_l" if cen2.x < 0.0 else "_o_r")]
					_add_tri(body_parts, lm, V, N, uvs, idx, t)
					var ck := k2 + ("L" if cen2.x < 0.0 else "R")
					# v0.90: only the lamp clusters at the very ends count (the same glass is also used for 3rd brake / cab lights)
					var Lh := float(C.len) / 2.0
					var at_end: bool = (k2 == "tail" and cen2.z > Lh - 0.55) or (k2 == "head" and cen2.z < -Lh + 0.65) or k2.begins_with("ind")
					if at_end and absf(cen2.x) > 0.3:
						lamp_box[ck] = AABB(cen2, Vector3.ZERO) if not lamp_box.has(ck) else lamp_box[ck].expand(cen2)
					if kind == "ind":   # v0.90: which ends have their own indicator glass (front = -z)
						lamp_box["ind_" + ("F" if cen2.z < 0.0 else "B")] = true
				continue
			if is_wheel:
				var is_tyre := re_t.search(mname) != null
				for t in range(0, idx.size(), 3):
					var cen: Vector3 = (V[idx[t]] + V[idx[t + 1]] + V[idx[t + 2]]) / 3.0
					if cen.y > 1.0 or absf(cen.x) < size.x * 0.18:
						# v0.90 (owner note 13): the pickup's spare wheel in the bed / under the middle is not a road wheel:
						# it stays on the body (it made the rear wheels spin around a point far off their centre)
						_add_tri(body_parts, mat, V, N, uvs, idx, t)
						continue
					var k := (1 if cen.x > 0 else 0) + (2 if cen.z > 0 else 0)   # 0 FL 1 FR 2 RL 3 RR (front = -z)
					_add_tri(wheel_parts[k], mat, V, N, uvs, idx, t)
					if is_tyre:
						for j in 3:
							var p: Vector3 = V[idx[t + j]]
							tyre_box[k] = AABB(p, Vector3.ZERO) if tyre_box[k] == null else tyre_box[k].expand(p)
			else:
				for t in range(0, idx.size(), 3):
					_add_tri(body_parts, mat, V, N, uvs, idx, t)
	remove_child(src); src.queue_free()
	# body
	var am := ArrayMesh.new()
	var styled := {}
	for mat in body_parts:
		var m2: Material = mat if lamp_mats.values().has(mat) else _style(mat, re_p, re_g, re_l, color)
		styled[mat] = m2
		_commit(am, body_parts[mat], m2)
	var bmi := MeshInstance3D.new(); bmi.mesh = am; bmi.name = "BodyMesh"; body.add_child(bmi)
	body_mi = bmi
	# own bonnet: every body triangle in front of the windscreen (paint, grille, lamps, wings) with the same materials
	if ws_z == INF or ws_z > 0.0:
		ws_z = -size.z * 0.18
	var bon := {}
	for mat in (body_parts if not traffic else {}):
		var P: Array = body_parts[mat]
		var V3: PackedVector3Array = P[0]
		for t in range(0, V3.size(), 3):
			if maxf(V3[t].z, maxf(V3[t + 1].z, V3[t + 2].z)) <= ws_z + 0.03:
				_add_tri(bon, styled[mat], V3, P[1], P[2], range(t, t + 3), 0)
	_own_bonnet(bon)
	# wheels on pivots
	for k in 4:
		if tyre_box[k] == null:
			continue
		var tb: AABB = tyre_box[k]
		var cen := tb.get_center()
		var piv := Node3D.new(); piv.position = cen; piv.name = "W%d" % k; add_child(piv)
		var sp := Node3D.new(); sp.name = "S"; piv.add_child(sp)
		var wm := ArrayMesh.new()
		for mat in wheel_parts[k]:
			var P: Array = wheel_parts[k][mat]
			var V2: PackedVector3Array = P[0]
			for i in V2.size():
				V2[i] -= cen
			P[0] = V2
			_commit(wm, P, _style(mat, re_p, re_g, re_l, color))
		var wmi := MeshInstance3D.new(); wmi.mesh = wm; wmi.name = "M"; sp.add_child(wmi)
		wheels.append({"pivot": piv, "spin": sp, "front": k < 2, "r": maxf(tb.size.y / 2.0, 0.2)})
	hero = true
	return true

func _add_tri(parts: Dictionary, mat, V: PackedVector3Array, N: PackedVector3Array, uvs, idx, t: int) -> void:
	if not parts.has(mat):
		parts[mat] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
	var P: Array = parts[mat]
	for j in 3:
		var i: int = idx[t + j]
		P[0].append(V[i]); P[1].append(N[i]); P[2].append(uvs[i] if uvs != null and i < uvs.size() else Vector2.ZERO)

func _commit(am: ArrayMesh, P: Array, mat: Material) -> void:
	if P[0].is_empty():
		return
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P[0]; arr[Mesh.ARRAY_NORMAL] = P[1]; arr[Mesh.ARRAY_TEX_UV] = P[2]
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(am.get_surface_count() - 1, mat)

func _style(mat, re_p: RegEx, re_g: RegEx, re_l: RegEx, color: Color) -> Material:
	if mat == null:
		return StandardMaterial3D.new()
	var nm: String = mat.resource_name
	if re_p.search(nm) != null and mat is BaseMaterial3D:
		# v0.85: satin car paint (shared shader, numbers in data), lit per pixel also on phones (per-vertex light smeared
		# the shine over big triangles and the panels looked dented)
		if paint_mats.size() > 0 and paint_mats[0] is ShaderMaterial:
			return paint_mats[0]
		var m := CarFX.paint(color)
		paint_mats.append(m)
		return m
	if re_g.search(nm) != null and mat is BaseMaterial3D:
		var g: BaseMaterial3D = mat.duplicate()
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.albedo_color = Color(0.08, 0.1, 0.11, 0.5); g.metallic = 0.25; g.roughness = 0.04   # chat #11: Saudi-style tint
		glass_mats.append(g)
		return g
	if re_l.search(nm) != null and mat is BaseMaterial3D:
		var l: BaseMaterial3D = mat.duplicate()
		l.emission_enabled = true; l.emission = Color(1, 0.95, 0.8); l.emission_energy_multiplier = 0.0
		lamp_mats["model"] = l
		return l
	if mat is BaseMaterial3D:
		(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED   # v0.85: car parts lit per pixel (no lite_mat)
	return mat

# ---------------------------------------------------------------- Kenney model (fallback / traffic look)
func _kenney(src: Node3D, color: Color) -> void:
	add_child(src)
	var mis: Array = []
	_collect(src, mis)
	var bb := AABB(); var first := true
	for mi in mis:
		var ab: AABB = _rel(mi, self) * mi.mesh.get_aabb()
		bb = ab if first else bb.merge(ab); first = false
	var s := float(C.len) / bb.size.z
	remove_child(src)
	var inner := Node3D.new(); body.add_child(inner)
	inner.add_child(src)
	src.scale = Vector3.ONE * s
	src.rotation.y = PI   # Kenney cars face +z; ours face -z
	var c0 := bb.get_center()
	src.position = Vector3(c0.x * s, -bb.position.y * s, c0.z * s)
	size = bb.size * s
	_recolor_kenney(mis, color)
	# own bonnet: the front ~30 % of the model above the wheel arches (Kenney models have no separate glass)
	var zc := -size.z / 2.0 + size.z * 0.3
	var ytop := float(C.get("seat", 1.2)) - 0.22   # nothing at eye height (Kenney windows are opaque paint)
	var cand: Array = []   # [mat, V, N, uv, idx, t, height]
	for mi in mis:
		if String(mi.name).begins_with("wheel") or String(mi.get_parent().name).begins_with("wheel"):
			continue
		var tr: Transform3D = _rel(mi, body)
		var nb := tr.basis.inverse().transposed()
		var mesh: Mesh = mi.mesh
		for si in mesh.get_surface_count():
			var mat: Material = mi.material_override if mi.material_override else mi.get_active_material(si)
			var arr := mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms = arr[Mesh.ARRAY_NORMAL]
			var idx = arr[Mesh.ARRAY_INDEX]
			if idx == null or (idx as PackedInt32Array).is_empty():
				idx = PackedInt32Array(range(verts.size()))
			var V := PackedVector3Array(); V.resize(verts.size())
			var N := PackedVector3Array(); N.resize(verts.size())
			for i in verts.size():
				V[i] = tr * verts[i]
				N[i] = (nb * (norms[i] if norms != null and i < norms.size() else Vector3.UP)).normalized()
			for t in range(0, idx.size(), 3):
				var cz: float = (V[idx[t]].z + V[idx[t + 1]].z + V[idx[t + 2]].z) / 3.0
				var cy: float = (V[idx[t]].y + V[idx[t + 1]].y + V[idx[t + 2]].y) / 3.0
				var tn := (V[idx[t + 1]] - V[idx[t]]).cross(V[idx[t + 2]] - V[idx[t]]).normalized()
				# only surfaces that face up (bonnet + wing tops): the lamps / grille on the front face would show through
				if cz < zc and cy > size.y * 0.3 and cy < ytop and absf(tn.y) > 0.45:
					cand.append([mat, V, N, arr[Mesh.ARRAY_TEX_UV], idx, t, cy])
	# drop parts that stick up above the bonnet line (bull bars, light bars): > 12 cm over the 70th percentile height
	var hs: Array = cand.map(func(c): return c[6])
	hs.sort()
	var lim: float = (hs[int(hs.size() * 0.7)] + 0.12) if not hs.is_empty() else ytop
	# Kenney models are very low-poly (their own bonnet triangles hardly show from the seat): measure the model's bonnet
	# (width, nose, windscreen end, height at the back and at the nose) and build a smooth crowned bonnet in its paint
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	var yb: Array = []
	var yf: Array = []
	for c in cand:
		if c[6] > lim:
			continue
		var V: PackedVector3Array = c[1]
		for j in 3:
			var q: Vector3 = V[c[4][c[5] + j]]
			mn = mn.min(q); mx = mx.max(q)
	for c in cand:
		if c[6] > lim:
			continue
		var V: PackedVector3Array = c[1]
		var cz: float = (V[c[4][c[5]]].z + V[c[4][c[5] + 1]].z + V[c[4][c[5] + 2]].z) / 3.0
		if cz > mx.z - 0.35:
			yb.append(c[6])
		elif cz < mn.z + 0.35:
			yf.append(c[6])
	if not cand.is_empty() and mx.z > mn.z + 0.4:
		yb.sort(); yf.sort()
		var y_back: float = yb[yb.size() / 2] if not yb.is_empty() else mx.y
		# the nose rows of these models are mostly the bumper: the bonnet line itself drops at most ~18 cm to the front
		var y_front: float = maxf(yf[yf.size() / 2] if not yf.is_empty() else y_back - 0.15, y_back - 0.18)
		make_bonnet(color, {"hw": minf(mx.x - mn.x, size.x) / 2.0 - 0.06, "z0": mx.z, "z1": mn.z + 0.05, "y0": y_back + 0.02, "y1": minf(y_front, y_back) + 0.02})
		bonnet.set_meta("own", true); bonnet.set_meta("tris", cand.size())
	for mi in mis:
		var nm: String = mi.get_parent().name if mi.get_parent() != src else mi.name
		for nn in [mi.name, nm]:
			if String(nn).begins_with("wheel-") and String(nn) != "wheel-back":
				var piv: Node3D = mi if String(mi.name).begins_with("wheel") else mi.get_parent()
				wheels.append({"pivot": piv, "spin": piv, "front": String(nn).contains("front"), "r": 0.3 * s, "kenney": true, "y0": piv.rotation.y})
				break

func _recolor_kenney(mis: Array, color: Color) -> void:
	## the body paint = the most-used saturated colour cell of the colour-map texture, replaced by the chosen colour
	for mi in mis:
		var mat: Material = mi.get_active_material(0)
		if not (mat is BaseMaterial3D) or (mat as BaseMaterial3D).albedo_texture == null:
			continue
		var tex: Texture2D = (mat as BaseMaterial3D).albedo_texture
		var img := tex.get_image()
		if img == null:
			return
		if img.is_compressed():
			img.decompress()
		var counts := {}
		var arr: Array = mi.mesh.surface_get_arrays(0)
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		for uv in uvs:
			var px := img.get_pixel(clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1), clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1))
			if px.s > 0.35 and px.v > 0.25:
				counts[px.to_html(false)] = counts.get(px.to_html(false), 0) + 1
		if counts.is_empty():
			continue
		var best: String = counts.keys()[0]
		for k in counts:
			if counts[k] > counts[best]:
				best = k
		var bc := Color.html(best)
		var out := img.duplicate()
		for i in out.get_width():
			for j in out.get_height():
				var p: Color = out.get_pixel(i, j)
				if absf(p.r - bc.r) + absf(p.g - bc.g) + absf(p.b - bc.b) < 0.02:
					out.set_pixel(i, j, color)
		var m2: BaseMaterial3D = mat.duplicate()
		m2.albedo_texture = ImageTexture.create_from_image(out)
		for m in mis:
			m.material_override = m2
		paint_mats.append(m2)
		return

# ---------------------------------------------------------------- lamps
const AMBER := Color(1.0, 0.55, 0.05)
func _lamp_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c.darkened(0.5); m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 0.0
	return m

func _lamps() -> void:
	if hero:
		_hero_extras(); return
	var H: Dictionary = C.get("hero", {})
	var lf: Array = H.get("lamps", {}).get("front", [0.34, 0.5])
	var lr: Array = H.get("lamps", {}).get("rear", [0.36, 0.6])
	var W := size.x; var Ht := size.y; var L := size.z
	lamp_mats.head = _lamp_mat(Color(1.0, 0.97, 0.85))
	lamp_mats.tail = _lamp_mat(Color(1.0, 0.08, 0.05))
	lamp_mats.ind_l = _lamp_mat(Color(1.0, 0.55, 0.05))
	lamp_mats.ind_r = _lamp_mat(Color(1.0, 0.55, 0.05))
	lamp_mats.rev = _lamp_mat(Color(1, 1, 1))
	var mk := func(mat: Material, pos: Vector3, sz: Vector3) -> void:
		var q := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = sz; q.mesh = bm; q.material_override = mat
		q.position = pos; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; body.add_child(q)
	for sd in [-1.0, 1.0]:
		mk.call(lamp_mats.head, Vector3(sd * float(lf[0]) * W, float(lf[1]) * Ht, -L / 2 + 0.06), Vector3(0.3, 0.09, 0.04))
		mk.call(lamp_mats.tail, Vector3(sd * float(lr[0]) * W, float(lr[1]) * Ht, L / 2 - 0.06), Vector3(0.32, 0.1, 0.04))
		mk.call(lamp_mats.ind_l if sd < 0 else lamp_mats.ind_r, Vector3(sd * (W / 2 - 0.08), float(lf[1]) * Ht - 0.06, -L / 2 + 0.2), Vector3(0.06, 0.06, 0.18))
		mk.call(lamp_mats.ind_l if sd < 0 else lamp_mats.ind_r, Vector3(sd * (W / 2 - 0.08), float(lr[1]) * Ht, L / 2 - 0.22), Vector3(0.06, 0.06, 0.18))
	mk.call(lamp_mats.rev, Vector3(0.15, float(lr[1]) * Ht - 0.08, L / 2 - 0.05), Vector3(0.12, 0.06, 0.03))
	# headlights: a painted beam on the road (a real spotlight makes this renderer draw everything near the car twice)
	beam_mi = MeshInstance3D.new(); var bm2 := PlaneMesh.new(); bm2.size = Vector2(1, 1); beam_mi.mesh = bm2
	var bmat := StandardMaterial3D.new(); bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_texture = _beam_tex(); bmat.albedo_color = Color(1.0, 0.93, 0.78, 0.7); bmat.render_priority = 2
	beam_mi.material_override = bmat; beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam_mi.visible = false
	add_child(beam_mi)
	# soft contact shadow under the car
	var sh := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(W * 1.22, L * 1.1); sh.mesh = pm
	var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0, 0, 0, 0.62); sm.albedo_texture = _soft_tex()
	sh.material_override = sm; sh.position.y = 0.05; sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sh)

func _hero_extras() -> void:
	## indicators on the model's own lamp clusters when it has no indicator glass, a reverse lamp, the beam, the shadow
	lamp_mats.rev = _lamp_mat(Color(1, 1, 1))
	var dot_rev := func(pos: Vector3, r: float) -> void:
		var q := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = r; sm.height = r * 2; sm.radial_segments = 8; sm.rings = 4
		q.mesh = sm; q.material_override = lamp_mats.rev; q.position = pos; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; body.add_child(q)
	for side in ["L", "R"]:
		var b = lamp_box.get("tail" + side)
		if b != null and side == "R":
			var bb: AABB = b
			dot_rev.call(Vector3(bb.position.x + 0.03, bb.get_center().y - 0.03, bb.end.z), 0.035)
	beam_mi = MeshInstance3D.new(); var bm2 := PlaneMesh.new(); bm2.size = Vector2(1, 1); beam_mi.mesh = bm2
	var bmat := StandardMaterial3D.new(); bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_texture = _beam_tex(); bmat.albedo_color = Color(1.0, 0.93, 0.78, 0.7); bmat.render_priority = 2
	beam_mi.material_override = bmat; beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; beam_mi.visible = false
	add_child(beam_mi)
	var sh := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(size.x * 1.22, size.z * 1.1); sh.mesh = pm
	var sm2 := StandardMaterial3D.new(); sm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm2.albedo_color = Color(0, 0, 0, 0.62); sm2.albedo_texture = _soft_tex()
	sh.material_override = sm2; sh.position.y = 0.05; sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sh)

## v0.75: the cockpit view shows the car's OWN bonnet (shape + paint of its model), cut out in front of the windscreen
func _own_bonnet(parts: Dictionary) -> void:
	var am := ArrayMesh.new()
	var tris := 0
	for mat in parts:
		tris += (parts[mat][0] as PackedVector3Array).size() / 3
		_commit(am, parts[mat], mat)
	if tris < 40:
		return
	bonnet = MeshInstance3D.new(); bonnet.mesh = am; bonnet.visible = false
	bonnet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bonnet.set_meta("own", true); bonnet.set_meta("tris", tris)
	body.add_child(bonnet)
	# v0.90 (owner note 17): the cockpit eye of this car — centred, just behind the windscreen base, a little above the bonnet
	var ab := am.get_aabb()
	bonnet_eye = Vector3(0.0, maxf(float(C.get("seat", 1.2)) - 0.1, ab.end.y + 0.3), ab.end.z + 0.3)
	# g10: a model whose bonnet drops away steeply (Camry) moves the eye back / down so the bonnet shows (cars.js hero eye)
	var ey: Array = C.get("hero", {}).get("eye", [])
	if ey.size() >= 2:
		bonnet_eye += Vector3(0.0, float(ey[0]), float(ey[1]))

## the bonnet you see from the cockpit view (the body itself is hidden there): a crowned panel in your paint colour
## with raised wing edges, from the windscreen to the nose
## dims (v0.75, Kenney cars): measured from the model — hw half width, z0 windscreen end, z1 nose, y0 / y1 heights there
func make_bonnet(color: Color, dims := {}) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seat_y := float(C.get("seat", 1.2))
	var hw: float = dims.get("hw", size.x / 2 - 0.12)
	var z0: float = dims.get("z0", -0.75)
	var z1: float = dims.get("z1", -size.z / 2 + 0.12)
	var y0: float = dims.get("y0", seat_y - 0.3)
	var y1: float = dims.get("y1", seat_y - 0.62)
	var NX := 10; var NZ := 8
	var P := func(i: int, j: int) -> Vector3:
		var u := float(i) / NX * 2.0 - 1.0
		var t := float(j) / NZ
		var y := lerpf(y0, y1, t * t * 0.6 + t * 0.4) + 0.05 * (1.0 - u * u)
		if absf(u) > 0.86:
			y += 0.06 * (absf(u) - 0.86) / 0.14   # raised wing edges
		return Vector3(u * hw * lerpf(1.0, 0.94, t), y, lerpf(z0, z1, t))
	for i in NX:
		for j in NZ:
			var a: Vector3 = P.call(i, j); var b: Vector3 = P.call(i + 1, j); var c: Vector3 = P.call(i + 1, j + 1); var d: Vector3 = P.call(i, j + 1)
			var n := (b - a).cross(d - a).normalized()
			if n.y < 0:
				n = -n
			for v in [a, b, c, a, c, d]:
				st.set_normal(n); st.add_vertex(v)
	var m := CarFX.paint(color)
	paint_mats.append(m)
	bonnet = MeshInstance3D.new(); bonnet.mesh = st.commit(); bonnet.material_override = m; bonnet.visible = false
	bonnet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(bonnet)

func _beam_tex() -> ImageTexture:
	## a widening, fading cone seen from above: near end (v = 1) bright and narrow, far end (v = 0) wide and faint
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for i in 64:
		for j in 128:
			var v := float(j) / 127.0            # 1 = near the car
			var half := lerpf(0.5, 0.16, v)     # cone half-width (share of the texture)
			var u := absf(i - 31.5) / 32.0 / 2.0 / half
			var k := clampf(1.0 - u, 0.0, 1.0) * clampf(1.0 - pow(1.0 - v, 1.6) * 1.05, 0.0, 1.0) * clampf(v * 6.0, 0.0, 1.0)
			img.set_pixel(i, j, Color(1, 1, 1, k * k))
	return ImageTexture.create_from_image(img)

func _soft_tex() -> ImageTexture:
	# chat #11: a rounded-rectangle shadow with a smooth falloff (darkest under the middle of the car)
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for i in 64:
		for j in 128:
			var dx := absf(i - 31.5) / 32.0; var dy := absf(j - 63.5) / 64.0
			var d := pow(pow(dx, 4.0) + pow(dy, 4.0), 0.25)   # superellipse: a car-shaped rounded box
			var k := clampf((1.0 - d) / 0.45, 0.0, 1.0)
			img.set_pixel(i, j, Color(1, 1, 1, k * k * (3.0 - 2.0 * k)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## per frame: lamps (beam 0/1/2, brake, reverse, indicators blinking), wheels (spin + steer), body lean
func update_visual(sim: CarSim, dt: float, beam: int, ind_on_l: bool, ind_on_r: bool, night: bool) -> void:
	lamp_mats.head.emission_energy_multiplier = (2.5 if beam > 0 else 0.0)
	lamp_mats.tail.emission_energy_multiplier = (4.0 if sim.braking and sim.engine else (1.0 if beam > 0 else 0.0))
	lamp_mats.ind_l.emission_energy_multiplier = 6.0 if ind_on_l else 0.0
	lamp_mats.ind_r.emission_energy_multiplier = 6.0 if ind_on_r else 0.0
	for k in ["head_o_l", "head_o_r", "tail_o_l", "tail_o_r"]:
		if not lamp_mats.has(k):
			continue
		var m: StandardMaterial3D = lamp_mats[k]
		var base: StandardMaterial3D = lamp_mats["head" if k.begins_with("head") else "tail"]
		var own: bool = lamp_box.has("ind_F") and k.begins_with("head")   # rear: always (model rear amber glass hides inside the red lens)
		var on: bool = not own and (ind_on_l if k.ends_with("_l") else ind_on_r)
		m.emission = AMBER if on else base.emission
		m.albedo_color = AMBER.darkened(0.3) if on else base.albedo_color
		m.emission_energy_multiplier = 5.0 if on else base.emission_energy_multiplier
	lamp_mats.rev.emission_energy_multiplier = 3.0 if sim.gear < 0 and sim.engine else 0.0
	if lamp_mats.has("model"):
		lamp_mats.model.emission_energy_multiplier = 1.5 if beam > 0 else 0.0
	beam_mi.visible = false   # #21: the beam is real light now (nightlight.gdshaderinc, set by main._night_globals)
	if beam_mi.visible:
		var bl := 24.0 if beam == 1 else 46.0
		beam_mi.scale = Vector3(size.x * (3.2 if beam == 1 else 3.8), 1, bl)
		beam_mi.position = Vector3(0, 0.07, -size.z / 2 - bl / 2 + 0.6)
		(beam_mi.material_override as StandardMaterial3D).albedo_color.a = 0.7 if beam == 1 else 0.85
	var r := 0.33
	if not wheels.is_empty():
		r = wheels[0].r
	spin_a += sim.v / maxf(r, 0.2) * dt
	var steer_ang: float = sim.steer * 0.62
	for w in wheels:
		if w.get("kenney", false):
			w.pivot.rotation = Vector3(-spin_a if absf(w.y0) < 1.5 else spin_a, w.y0 + (-steer_ang if w.front else 0.0), 0)
		else:
			w.pivot.rotation.y = -steer_ang if w.front else 0.0
			w.spin.rotation.x = -spin_a
	# g5-b (owner note 7): lean from js/tuning.js view.lean* (was 0.011 / 0.006: about 2–3× a real saloon)
	var lm := float(G.tune("view.leanMax", 0.04))
	var roll := clampf(sim.feel_lat * float(G.tune("view.leanRoll", 0.0045)) * float(C.get("roll", 1.0)), -lm, lm)
	var pitch := clampf(sim.feel_lon * float(G.tune("view.leanPitch", 0.003)) * float(C.get("roll", 1.0)), -lm * 0.7, lm * 0.7)
	body.rotation = Vector3(-pitch, 0, -roll) if lean else Vector3.ZERO

## chat #12: from the driver's seat the glass is clear (a faint tint, no sky reflection); outside it stays dark
var glass_mats: Array = []
var _inside := false
func set_inside(on: bool) -> void:
	if cabin:
		cabin.set_inside(on)
	if on == _inside:
		return
	_inside = on
	for g in glass_mats:
		(g as BaseMaterial3D).albedo_color = Color(0.5, 0.55, 0.55, 0.06) if on else Color(0.08, 0.1, 0.11, 0.5)
		(g as BaseMaterial3D).metallic = 0.0 if on else 0.25
		(g as BaseMaterial3D).roughness = 0.6 if on else 0.04
		(g as BaseMaterial3D).specular_mode = BaseMaterial3D.SPECULAR_DISABLED if on else BaseMaterial3D.SPECULAR_SCHLICK_GGX

func set_color(c: Color) -> void:
	if cabin:
		cabin.set_color(c)
	for m in paint_mats:
		if m is ShaderMaterial or ((m is BaseMaterial3D) and (m as BaseMaterial3D).albedo_texture == null):
			CarFX.set_paint(m, c)

# ---------------------------------------------------------------- v0.85 traffic template
## a traffic car is drawn in a few draws: body (all opaque parts + paint, vertex colours), lamps (all lamp glass, which
## lamp in the vertex alpha), glass (dark tint); each wheel one draw. Colours / lamps per car are instance uniforms.
static var _avg_cache := {}
static func _tex_avg(t: Texture2D) -> Color:
	if _avg_cache.has(t):
		return _avg_cache[t]
	var c := Color(0.5, 0.5, 0.5)
	var img := t.get_image() if t else null
	if img:
		if img.is_compressed():
			img.decompress()
		img.resize(4, 4, Image.INTERPOLATE_BILINEAR)
		var acc := Color(0, 0, 0, 0)
		for i in 4:
			for j in 4:
				acc += img.get_pixel(i, j)
		c = acc / 16.0
	_avg_cache[t] = c
	return c

static func _mat_col(m: Material) -> Color:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		var c := b.albedo_color
		if b.albedo_texture:
			c = c * _tex_avg(b.albedo_texture)
		return Color(c.r, c.g, c.b, 0.0)
	return Color(0.4, 0.4, 0.4, 0.0)

func _merge_traffic() -> void:
	var lamp_kind := {}
	var LC := {"head": [Color(1.0, 0.97, 0.85), 0.0], "tail": [Color(1.0, 0.06, 0.04), 0.33], "ind_l": [Color(1.0, 0.55, 0.05), 0.66], "ind_r": [Color(1.0, 0.55, 0.05), 1.0], "model": [Color(1.0, 0.97, 0.85), 0.0]}
	for k in lamp_mats:
		if LC.has(k):
			lamp_kind[lamp_mats[k]] = LC[k]
	var O := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var Lm := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var Gl := [PackedVector3Array(), PackedVector3Array()]
	var add := func(dst: Array, arr: Array, tr: Transform3D, col) -> void:
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var N = arr[Mesh.ARRAY_NORMAL]
		var I = arr[Mesh.ARRAY_INDEX]
		var nb := tr.basis.inverse().transposed()
		var cnt: int = (I as PackedInt32Array).size() if I != null and not (I as PackedInt32Array).is_empty() else V.size()
		for q in cnt:
			var i: int = I[q] if I != null and not (I as PackedInt32Array).is_empty() else q
			dst[0].append(tr * V[i]); dst[1].append((nb * (N[i] if N != null else Vector3.UP)).normalized())
			if col != null:
				dst[2].append(col)
	if body_mi:
		var am: ArrayMesh = body_mi.mesh
		for si in am.get_surface_count():
			var m := am.surface_get_material(si)
			var arr := am.surface_get_arrays(si)
			if lamp_kind.has(m):
				var lk: Array = lamp_kind[m]
				var c: Color = lk[0]
				add.call(Lm, arr, Transform3D.IDENTITY, Color(c.r, c.g, c.b, lk[1]))
			elif paint_mats.has(m):
				add.call(O, arr, Transform3D.IDENTITY, Color(1, 1, 1, 1))
			elif m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				add.call(Gl, arr, Transform3D.IDENTITY, null)
			else:
				add.call(O, arr, Transform3D.IDENTITY, _mat_col(m))
	# the indicator / reverse dots made for the model: lamps too (reverse lamp dropped)
	for ch in body.get_children():
		if ch is MeshInstance3D and ch != body_mi and ch != bonnet:
			var mi := ch as MeshInstance3D
			if lamp_kind.has(mi.material_override):
				var lk2: Array = lamp_kind[mi.material_override]
				var c2: Color = lk2[0]
				for si in mi.mesh.get_surface_count():
					add.call(Lm, mi.mesh.surface_get_arrays(si), mi.transform, Color(c2.r, c2.g, c2.b, lk2[1]))
			mi.queue_free()
	var nm := ArrayMesh.new()
	for pr in [[O, CarFX.body()], [Lm, CarFX.lamp()], [Gl, CarFX.glass()]]:
		var P: Array = pr[0]
		if (P[0] as PackedVector3Array).is_empty():
			continue
		var a2 := []; a2.resize(Mesh.ARRAY_MAX)
		a2[Mesh.ARRAY_VERTEX] = P[0]; a2[Mesh.ARRAY_NORMAL] = P[1]
		if P.size() > 2:
			a2[Mesh.ARRAY_COLOR] = P[2]
		nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
		nm.surface_set_material(nm.get_surface_count() - 1, pr[1])
	if body_mi:
		body_mi.mesh = nm
	if bonnet:
		bonnet.queue_free(); bonnet = null
	# wheels: one draw each
	for w in wheels:
		var sp: Node3D = w.spin
		var wmi: MeshInstance3D = sp.get_node_or_null("M")
		if wmi == null:
			continue
		var W := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		for si in wmi.mesh.get_surface_count():
			add.call(W, wmi.mesh.surface_get_arrays(si), Transform3D.IDENTITY, _mat_col(wmi.mesh.surface_get_material(si)))
		var wm := ArrayMesh.new()
		var a3 := []; a3.resize(Mesh.ARRAY_MAX)
		a3[Mesh.ARRAY_VERTEX] = W[0]; a3[Mesh.ARRAY_NORMAL] = W[1]; a3[Mesh.ARRAY_COLOR] = W[2]
		wm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a3)
		wm.surface_set_material(0, CarFX.body())
		wmi.mesh = wm
	if beam_mi:
		beam_mi.queue_free(); beam_mi = null
