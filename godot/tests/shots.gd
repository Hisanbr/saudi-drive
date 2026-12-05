extends Node3D
## Visual check (run with a screen, e.g. xvfb): builds the world and saves screenshots to user:// (/tmp/sdz-shots if set).
## godot --path godot res://tests/shots.tscn -- <time>
var out := "/tmp/sdz-shots/"

func _ready() -> void:
	G.load_all()
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	var curves := args.size() > 0 and args[0] == "curves"   # v0.70: the curved test map from above + along a bend
	var rings := args.size() > 0 and args[0] == "rings"     # v0.90: real-map roundabouts from above (entries) + palace area
	if curves or rings:
		args = ["day", "medium"]
	var net := Net.new().build(JSON.parse_string(FileAccess.get_file_as_string("res://tests/curve-map.json")) if curves else (G.data["map-real"] if rings else G.data["map-jeddah"]))
	var t0 := Time.get_ticks_msec()
	var w := World.new(); add_child(w); w.build(net, args[1] if args.size() > 1 else "medium")
	print("world built in ", Time.get_ticks_msec() - t0, " ms: ", w.stats)
	var at := Atmos.new(); add_child(at)
	var tm: String = args[0] if args.size() > 0 else "day"
	at.set_time(tm); w.set_night(tm == "night")
	var cam := Camera3D.new(); add_child(cam); cam.current = true; cam.fov = 60; cam.far = 900
	var spots := []
	if rings:
		var n_r := 0
		for n in net.nodes:
			if n.kind == "ring" and (n_r < 5 or str(n.id) in ["o163", "hw_ring"]):
				n_r += 1
				cam.position = G.v3(n.x, n.y - 1.0, 70.0); cam.look_at(G.v3(n.x, n.y, 0.0))
				at.follow(cam.position)
				for i in 4:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png(out + "ring-%s.png" % n.id)
		for n in net.nodes:
			if str(n.id) in ["pal_gate", "pr0"]:
				cam.position = G.v3(n.x, n.y - 40.0, 260.0); cam.look_at(G.v3(n.x, n.y + 60.0, 0.0))
				at.follow(cam.position)
				for i in 4:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png(out + "area-%s.png" % n.id)
		get_tree().quit()
		return
	if curves:
		for v in [["curves-y", Vector2(0, 0), Vector3(0, 95, 0)], ["curves-ring", Vector2(330, 280), Vector3(0, 95, 0)], ["curves-bend", Vector2(-60, -150), Vector3(1, 4, 0)]]:
			var c: Vector2 = v[1]
			if v[2].x > 0:   # driver's height along Bend Street, looking ahead into the bend
				var e: Dictionary = net.edges[0]
				var p := Net.at(e, 120.0, float(e.off))
				cam.position = G.v3(p.x, p.y, 4.0); var lk := Net.at(e, 175.0, float(e.off)); cam.look_at(G.v3(lk.x, lk.y, 0.0))
			else:
				cam.position = G.v3(c.x, c.y - 30.0, v[2].y); cam.look_at(G.v3(c.x, c.y, 0.0))
			at.follow(cam.position)
			for i in 4:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(out + "%s.png" % v[0])
		get_tree().quit()
		return
	for n in net.nodes:
		if n.kind == "junction" and n.light and spots.size() < 1:
			spots.append(["junction", Vector2(n.x, n.y)])
	for n in net.nodes:
		if n.kind == "junction" and not n.light and n.type == "city":
			spots.append(["city", Vector2(n.x, n.y)]); break
	for n in net.nodes:
		if n.kind == "ring":
			spots.append(["ring", Vector2(n.x, n.y)]); break
	for e in net.edges:
		if e.type == "freeway":
			spots.append(["freeway", Vector2(e.x0, e.y0).lerp(Vector2(e.x1, e.y1), 0.3)]); break
	if tm == "night":
		var e0: Dictionary = net.edges[3]
		spots = [["lamp", Vector2(e0.x0, e0.y0).lerp(Vector2(e0.x1, e0.y1), 0.5)]]
	for sp in spots:
		var c: Vector2 = sp[1]
		var nd := net.node_at(c.x, c.y)
		var from := c + Vector2(-38, -30)
		var look := c
		if sp[0] == "lamp":
			var e1: Dictionary = net.edges[3]
			from = c - G.F(e1.a) * 30.0 + G.RT(e1.a) * 3.0; look = c
		elif not nd.is_empty():
			var e: Dictionary = nd.edges[0]
			var E := net.edge_end(e, nd)
			var f := G.F(E.hIn); var r := G.RT(E.hIn)
			from = E.p - f * 40.0 + r * float(e.off)
			look = E.p + f * 10.0
		else:
			for e in net.edges:
				if e.type == "freeway":
					from = Vector2(e.x0, e.y0).lerp(Vector2(e.x1, e.y1), 0.3) + G.RT(e.a) * float(e.off); look = from + G.F(e.a) * 60.0; break
		cam.position = G.v3(from.x, from.y, 5.0)
		cam.look_at(G.v3(look.x, look.y, 0.0))
		at.follow(cam.position)
		for i in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out + "%s-%s.png" % [sp[0], tm])
		print("shot ", sp[0], " draw calls: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " objects: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME), " prims: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
