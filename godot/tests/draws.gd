extends Node
## g26 probe: draw calls per world group from a city street (hide one group, count what goes away)
func _info() -> Vector2i:
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.quality = "high"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 20000:
		await get_tree().process_frame; g += 1
	main._start()
	var d: Drive = main.drive
	d.sim.ready_to_drive()
	var spots := []
	for e in main.net.edges:
		if e.type == "avenue3" and e.len > 500 and spots.size() < 2:
			spots.append(e)
	for e in main.net.edges:
		if e.type == "city" and e.len > 150 and spots.size() < 3:
			spots.append(e)
	for sp in spots:
		d.place(sp, 40.0, float(sp.off), 1, 60.0)
		for i in 10: await get_tree().process_frame
		var base := _info()
		print("DRAWS spot %s base draws %d prims %d" % [sp.type, base.x, base.y])
		var groups := {}
		for c in main.world.get_children():
			var k := str(c.name)
			if k.begins_with("@"): k = c.get_class()
			if not groups.has(k): groups[k] = []
			groups[k].append(c)
		groups["Car"] = [main.car]
		if main.tview: groups["Traffic"] = [main.tview]
		for k in groups:
			for c in groups[k]: if c is Node3D: c.visible = false
			for i in 3: await get_tree().process_frame
			var x := _info()
			for c in groups[k]: if c is Node3D: c.visible = true
			if base.x - x.x > 0 or base.y - x.y > 3000:
				print("DRAWS   %-26s n %4d  draws %4d  prims %7d" % [k, groups[k].size(), base.x - x.x, base.y - x.y])
	get_tree().quit()
