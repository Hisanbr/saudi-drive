class_name TrafficView
extends Node3D
## v0.85: draws the traffic (Traffic is logic only). One template per car model (PlayerCar in traffic mode: light model,
## merged into body + lamps + glass draws, wheels one draw each); each traffic car is a copy that shares the meshes and
## materials — g6-b: except its own body + lamp material (colour / lamps), set only when they change. Taxis get a roof sign.

var tf: Traffic
var tpl := {}            # look key -> template PlayerCar (hidden)
var views := {}          # car id -> {root, body, wheels, look, spin}
var night := false
var dusk := false
var sign_mat: StandardMaterial3D

func setup(traffic: Traffic) -> void:
	tf = traffic
	for key in ["sedan", "pickup", "cls"]:
		var pc := PlayerCar.new()
		add_child(pc)
		pc.setup(G.car(key), Color.WHITE, "auto", true)
		pc.visible = false
		tpl[key] = pc
	sign_mat = StandardMaterial3D.new()
	sign_mat.albedo_color = Color(0.95, 0.85, 0.35); sign_mat.emission_enabled = true; sign_mat.emission = Color(1.0, 0.85, 0.3)
	sign_mat.emission_energy_multiplier = 0.0

## #21: the traffic's headlights on the road at night — one painted beam per car (one MultiMesh = one draw for all)
var beams: MultiMeshInstance3D
func _make_beams() -> void:
	var img := Image.create(48, 96, false, Image.FORMAT_RGBA8)
	for i in 48:
		for j in 96:
			var v := float(j) / 95.0   # 1 = at the car
			var half := lerpf(0.5, 0.18, v)
			var u := absf(i - 23.5) / 24.0 / 2.0 / half
			var k := clampf(1.0 - u, 0.0, 1.0) * clampf(1.0 - pow(1.0 - v, 1.5), 0.0, 1.0) * clampf(v * 5.0, 0.0, 1.0)
			img.set_pixel(i, j, Color(1, 1, 1, k * k))
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = ImageTexture.create_from_image(img); m.albedo_color = Color(0.95, 0.92, 0.82, 0.42); m.render_priority = 2
	var pm := PlaneMesh.new(); pm.size = Vector2(1, 1); pm.material = m
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = pm; mm.instance_count = 64
	mm.visible_instance_count = 0
	beams = MultiMeshInstance3D.new(); beams.multimesh = mm; beams.name = "TrafficBeams"
	beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beams.extra_cull_margin = 16384.0   # the cars move: never culled by the old bounds
	add_child(beams)

func set_time(t: String) -> void:
	night = t == "night"
	dusk = t == "sunset"
	if sign_mat:
		sign_mat.emission_energy_multiplier = 1.5 if night else 0.0

func _make(c) -> Dictionary:
	var key: String = "sedan" if c.look == "taxi" else c.look
	var src: PlayerCar = tpl.get(key, tpl["sedan"])
	var root: Node3D = src.duplicate(Node.DUPLICATE_GROUPS)
	root.visible = true
	add_child(root)
	var body: MeshInstance3D = root.get_node_or_null("Body/BodyMesh")
	var wheels: Array = []
	for k in 4:
		var piv: Node3D = root.get_node_or_null("W%d" % k)
		if piv == null:
			continue
		var r := 0.33
		for w in src.wheels:
			if (w.pivot as Node3D).name == piv.name:
				r = float(w.r)
		wheels.append({"pivot": piv, "spin": piv.get_node("S"), "front": k < 2, "r": r})
	var bm_mat: ShaderMaterial = null
	var lm_mat: ShaderMaterial = null
	if body and body.mesh:
		for si in body.mesh.get_surface_count():
			var sm := body.mesh.surface_get_material(si)
			if sm == CarFX.body():
				bm_mat = CarFX.car_body(); body.set_surface_override_material(si, bm_mat)
			elif sm == CarFX.lamp():
				lm_mat = CarFX.car_lamp(); body.set_surface_override_material(si, lm_mat)
	# g25 "Speed": the full model (~4k triangles, 4–6 draws) only up close; past FAR_AT one plain two-box shape in the car's
	# paint (one draw) carries it on into the haze (v0.90: kept cars ahead stay drawn to 720 m, no pop at 430 m)
	for gi in root.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).visibility_range_end = FAR_AT
		(gi as GeometryInstance3D).visibility_range_end_margin = 5.0
	for w in wheels:
		var wm: MeshInstance3D = (w.spin as Node3D).get_node_or_null("M")
		if wm:
			wm.visibility_range_end = 110.0
	var far := MeshInstance3D.new(); far.name = "Far"
	far.mesh = _far_mesh(key, src.size)
	var fmat := StandardMaterial3D.new(); fmat.roughness = 0.45; fmat.vertex_color_use_as_albedo = true; fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	far.material_override = fmat
	far.visibility_range_begin = FAR_AT; far.visibility_range_begin_margin = 5.0
	far.visibility_range_end = 720.0
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(far)
	if c.look == "taxi":
		var sg := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.55, 0.16, 0.24); sg.mesh = bm
		sg.material_override = sign_mat
		sg.position = Vector3(0, src.size.y + 0.06, 0.15)
		root.get_node("Body").add_child(sg)
	return {"root": root, "body": body, "wheels": wheels, "look": c.look, "spin": 0.0, "color": Color(0, 0, 0, 0),
		"bmat": bm_mat, "lmat": lm_mat, "lamps": Vector4(-1, -1, -1, -1), "fmat": fmat}

const FAR_AT := 130.0
var _far := {}
## g25: a far traffic car: lower body + glasshouse, 2 boxes (dark windows via vertex colour)
func _far_mesh(_key: String, sz: Vector3) -> ArrayMesh:
	return PlayerCar.box_shape(sz, _far)

func _drop(vw: Dictionary) -> void:
	if vw.bmat:
		CarFX.forget(vw.bmat)
	vw.root.queue_free()

func update(delta: float) -> void:
	if tf == null:
		return
	var blink_on := int(Time.get_ticks_msec() / 380) % 2 == 0
	if night and beams == null:
		_make_beams()
	var nb := 0
	for c in tf.cars:
		var vw: Dictionary = views.get(c.id, {})
		if not c.active:
			if not vw.is_empty():
				vw.root.visible = false
			continue
		if vw.is_empty() or vw.look != c.look:
			if not vw.is_empty():
				_drop(vw)
			vw = _make(c)
			views[c.id] = vw
		var root: Node3D = vw.root
		root.visible = true
		root.position = G.v3(c.x, c.y, float(c.z))
		# H1: nose up / down on a ramp (eased like the heading)
		var pt := atan(Net.slope_at(c.e, c.s) * c.dir) if c.mode == "edge" else 0.0
		vw.pt = lerpf(float(vw.get("pt", pt)), pt, 1.0 - exp(-6.0 * delta))
		root.rotation.x = float(vw.pt)
		# M3 (owner: "traffic cars turn laggy / steppy"): the logic's heading is the heading of the path piece the car is
		# on (1.5 m pieces through a junction, map polyline pieces on curved roads) = small jumps every piece. The picture
		# eases towards it (~70 ms); a big jump (new spawn) snaps.
		# chat #12 (owner: "traffic movement looks laggy"): the eased heading lagged behind the path (cars slid sideways
		# through turns and lane changes, 5 % of frames had a kink). Now the body is steered like a real car: its rear
		# axle is dragged along behind the centre (tractrix), so the heading is always smooth, turns in with the path and
		# yaws into lane changes. A jump (spawn, crash push) snaps.
		var cp := Vector2(c.x, c.y)
		var wb := float(c.len) * 0.62
		var rear = vw.get("rear")
		if rear == null or (rear as Vector2).distance_to(cp) > wb * 1.6 or (rear as Vector2).distance_to(cp) < 0.001:
			rear = cp - G.F(float(c.a)) * wb
		else:
			var dv: Vector2 = cp - (rear as Vector2)
			rear = cp - dv.normalized() * wb
			# never steer more than ~a full lock against the logic's heading (a car stopped across its own path)
			var dh := G.wrapA(atan2(dv.x, dv.y) - float(c.a))
			if absf(dh) > 0.7:
				rear = cp - G.F(float(c.a) + clampf(dh, -0.7, 0.7)) * wb
		vw.rear = rear
		var dvv: Vector2 = cp - (rear as Vector2)
		vw.ya = -atan2(dvv.x, dvv.y)
		root.rotation.y = vw.ya
		var body: MeshInstance3D = vw.body
		if body:
			# g6-b (owner: "most cars still flashing"): own materials per car, plain uniforms, set only on a change
			if vw.color != c.color and vw.bmat:
				vw.color = c.color
				(vw.bmat as ShaderMaterial).set_shader_parameter("paint", c.color)
				if vw.get("fmat"):
					(vw.fmat as StandardMaterial3D).albedo_color = c.color
			var sig: int = tf.signal_of(c)
			var il := 0.0; var ir := 0.0
			if blink_on:
				if sig == 2 or c.crash_t > 0.0:
					il = 4.0; ir = 4.0
				elif sig == -1:
					il = 4.0
				elif sig == 1:
					ir = 4.0
			var head := 2.2 if (night or dusk) else 0.0
			var tail := 3.5 if (c.acc < -0.8 or c.v < 0.3) else (1.0 if (night or dusk) else 0.0)
			var L := Vector4(head, tail, il, ir)
			if L != vw.lamps and vw.lmat:
				vw.lamps = L
				(vw.lmat as ShaderMaterial).set_shader_parameter("lamps", L)
		vw.spin = float(vw.spin) + c.v * delta
		for w in vw.wheels:
			(w.spin as Node3D).rotation.x = -float(vw.spin) / maxf(float(w.r), 0.2)
		if night and nb < 64:
			var fwd: Vector3 = -root.global_transform.basis.z; fwd.y = 0.0; fwd = fwd.normalized()
			var bt := Transform3D(Basis(Vector3.UP, root.rotation.y).scaled(Vector3(float(c.width) * 3.0, 1.0, 22.0)), root.position + fwd * (float(c.len) * 0.5 + 10.4) + Vector3(0, 0.08, 0))
			beams.multimesh.set_instance_transform(nb, bt); nb += 1
	if beams:
		beams.visible = night and nb > 0
		beams.multimesh.visible_instance_count = nb
