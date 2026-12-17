extends Node3D
## g27 probe: is the sun reaching the city's ground (MB quads) and walls? left: PlaneMesh, middle: MB quad, right: MB box walls
func _ready() -> void:
	G.load_all()
	var at := Atmos.new(); add_child(at); at.set_time("day")
	at.set_fx(true); at.set_shadows(true, 144.0)
	var cam := Camera3D.new(); add_child(cam); cam.position = Vector3(0, 20, 22); cam.look_at(Vector3(0, 0, 0)); cam.current = true
	var m := StandardMaterial3D.new(); m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.albedo_color = Color(0.6, 0.6, 0.6)
	var pl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(9, 20); pl.mesh = pm; pl.material_override = m
	pl.position = Vector3(-10, 0, 0); add_child(pl)
	var mb := World.MB.new()
	mb.quad(Vector2(-4.5, -10), Vector2(4.5, -10), Vector2(4.5, 10), Vector2(-4.5, 10), 0.0)
	var nd := Node3D.new(); add_child(nd)
	mb.build(nd, m, 0.0, {"meshes": 0})
	var mb2 := World.MB.new()
	var a := Vector2(8, -3); var b := Vector2(12, -3); var c := Vector2(12, 3); var d := Vector2(8, 3)
	mb2.quad(Vector2(6, -10), Vector2(15, -10), Vector2(15, 10), Vector2(6, 10), 0.0)
	for pr in [[a, b], [b, c], [c, d], [d, a]]:
		mb2.vquad(pr[0], pr[1], 0.0, 5.0)
	var nd2 := Node3D.new(); add_child(nd2); mb2.build(nd2, m, 0.0, {"meshes": 0})
	for k in [-10.0, 0.0]:
		var bx := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(2, 6, 2); bx.mesh = bm
		bx.position = Vector3(k, 3, 0); add_child(bx)
	for k in 12:
		at.follow(Vector3.ZERO)
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/shtest.png")
	get_tree().quit()
