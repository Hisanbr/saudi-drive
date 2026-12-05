class_name TrafficView
extends Node3D
## v0.85: draws the traffic (Traffic is logic only). One template per car model (PlayerCar in traffic mode: light model,
## merged into body + lamps + glass draws, wheels one draw each); each traffic car is a copy that shares the meshes and
## materials — its colour and lamps are instance uniforms. Taxis get a roof sign.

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
	if body:
		body.visibility_range_end = 720.0   # v0.90: kept cars ahead stay drawn into the haze (no pop at 430 m)
	for w in wheels:
		var wm: MeshInstance3D = (w.spin as Node3D).get_node_or_null("M")
		if wm:
			wm.visibility_range_end = 140.0
	if c.look == "taxi":
		var sg := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.55, 0.16, 0.24); sg.mesh = bm
		sg.material_override = sign_mat
		sg.position = Vector3(0, src.size.y + 0.06, 0.15)
		root.get_node("Body").add_child(sg)
	return {"root": root, "body": body, "wheels": wheels, "look": c.look, "spin": 0.0, "color": Color(0, 0, 0, 0)}

func update(delta: float) -> void:
	if tf == null:
		return
	var blink_on := int(Time.get_ticks_msec() / 380) % 2 == 0
	for c in tf.cars:
		var vw: Dictionary = views.get(c.id, {})
		if not c.active:
			if not vw.is_empty():
				vw.root.visible = false
			continue
		if vw.is_empty() or vw.look != c.look:
			if not vw.is_empty():
				vw.root.queue_free()
			vw = _make(c)
			views[c.id] = vw
		var root: Node3D = vw.root
		root.visible = true
		root.position = G.v3(c.x, c.y)
		root.rotation.y = -c.a
		var body: MeshInstance3D = vw.body
		if body:
			# v0.95 (owner, g5-b: "the whole car blinks and changes colour"): the phone's GL driver can drop an instance
			# uniform when the view is hidden / shown or re-batched — the paint is set again every frame (one call per car)
			vw.color = c.color
			body.set_instance_shader_parameter("paint", c.color)
			var sig: int = tf.signal_of(c)
			var il := 0.0; var ir := 0.0
			if blink_on:
				if sig == 2:
					il = 4.0; ir = 4.0
				elif sig == -1:
					il = 4.0
				elif sig == 1:
					ir = 4.0
			var head := 2.2 if (night or dusk) else 0.0
			var tail := 3.5 if (c.acc < -0.8 or c.v < 0.3) else (1.0 if (night or dusk) else 0.0)
			body.set_instance_shader_parameter("lamps", Vector4(head, tail, il, ir))
		vw.spin = float(vw.spin) + c.v * delta
		for w in vw.wheels:
			(w.spin as Node3D).rotation.x = -float(vw.spin) / maxf(float(w.r), 0.2)
