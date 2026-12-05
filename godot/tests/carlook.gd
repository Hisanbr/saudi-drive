extends Node3D
## v0.85: the car look check — your three cars (player version) and their traffic versions in daylight, screenshots in
## /tmp/sdz-shots/carlook-*.png (needs a screen: xvfb). godot --path godot res://tests/carlook.tscn -- [day|sunset|night] [phone]
func _ready() -> void:
	G.load_all()
	var args := OS.get_cmdline_user_args()
	var t: String = args[0] if args.size() > 0 else "day"
	var at := Atmos.new(); add_child(at); at.set_time(t); CarFX.set_time(t)
	var gnd := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(80, 80); gnd.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.22, 0.22, 0.23); gnd.material_override = gm; add_child(gnd)
	var cols := [Color.html("#f2f2f0"), Color.html("#7a1f1d"), Color.html("#2b4a7c")]
	var keys := ["cls", "sedan", "pickup"]
	var pcs: Array = []
	var tm0 := Time.get_ticks_msec()
	for i in 3:
		var pc := PlayerCar.new(); add_child(pc); pc.setup(G.car(keys[i]), cols[i], "full")
		pc.position = Vector3(-7.0 + i * 7.0, 0, -4.0); pc.rotation.y = 0.6
		pcs.append(pc)
		var tc := PlayerCar.new(); add_child(tc); tc.setup(G.car(keys[i]), cols[i], "auto", true)
		var cl: Node3D = tc.duplicate(Node.DUPLICATE_GROUPS)
		add_child(cl); tc.visible = false
		cl.position = Vector3(-7.0 + i * 7.0, 0, 5.0); cl.rotation.y = 0.6
		var bm: MeshInstance3D = cl.get_node("Body/BodyMesh")
		bm.set_instance_shader_parameter("paint", cols[i])
		bm.set_instance_shader_parameter("lamps", Vector4(0, 3.0, 4.0, 0))
		var n := 0
		for si in bm.mesh.get_surface_count():
			n += bm.mesh.surface_get_array_len(si) / 3
		print(keys[i], " traffic body tris ", n, " surfaces ", bm.mesh.get_surface_count())
	print("built in ", Time.get_ticks_msec() - tm0, " ms")
	var cam := Camera3D.new(); add_child(cam); cam.fov = 50
	DirAccess.make_dir_recursive_absolute("/tmp/sdz-shots")
	for v in [["front", Vector3(0, 4.2, 17), Vector3(0, 0.6, 0)], ["close", Vector3(-1.5, 2.2, 3.2), Vector3(-7, 0.8, -4)], ["closeT", Vector3(-1.5, 2.2, 12.2), Vector3(-7, 0.8, 5)]]:
		cam.position = v[1]; cam.look_at(v[2])
		for k in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/sdz-shots/carlook-%s-%s.png" % [t, v[0]])
	# v0.90 (owner note 12): every hero car's indicators seen from behind and from the front, both on
	var sim := CarSim.new(G.car("cls"))
	for pc in pcs:
		pc.update_visual(sim, 0.0, 0, true, true, false)
	for v in [["rear", Vector3(0, 3.0, -17), PI + 0.0], ["frontind", Vector3(0, 3.0, 9.0), 0.0]]:
		for i in pcs.size():
			pcs[i].position = Vector3(-6.0 + i * 6.0, 0, -4.0); pcs[i].rotation.y = v[2]
		cam.position = v[1]; cam.look_at(Vector3(0, 0.7, -4.0))
		for k in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/sdz-shots/carlook-%s-%s.png" % [t, v[0]])
	get_tree().quit()
