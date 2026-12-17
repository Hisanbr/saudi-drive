extends Node3D
func _ready() -> void:
	var cam := Camera3D.new(); cam.position = Vector3(0, 8, 8); add_child(cam); cam.look_at(Vector3.ZERO)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); add_child(sun)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20, 20); g.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.8, 0.7, 0.5); g.material_override = gm; add_child(g)
	var mode: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "a"
	if "m" in mode: get_viewport().msaa_3d = Viewport.MSAA_4X
	if "e" in mode:
		var we := WorldEnvironment.new(); var env := Environment.new(); we.environment = env; add_child(we)
		if "t" in mode: env.tonemap_mode = Environment.TONE_MAPPER_AGX
		if "g" in mode: env.glow_enabled = true
		if "f" in mode: env.fog_enabled = true
		if "a" in mode: env.adjustment_enabled = true
	if "s" in mode: sun.shadow_enabled = true
	for i in 2:
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var o := Vector3(i * 2.0 - 1.0, 0.05, 0)
		for v in [Vector3(-2, 0, -2), Vector3(2, 0, -2), Vector3(2, 0, 2), Vector3(-2, 0, -2), Vector3(2, 0, 2), Vector3(-2, 0, 2)]:
			st.set_color(Color(0, 0, 0, 1)); st.add_vertex(v + o)
		var mi := MeshInstance3D.new(); mi.mesh = st.commit()
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/shade.gdshader"); m.set_shader_parameter("far", 400.0); if "g" in mode: m.set_shader_parameter("boost", 4.0)
		mi.material_override = m; add_child(mi)
	await get_tree().process_frame; await get_tree().process_frame; await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/probe_%s.png" % mode); get_tree().quit()
