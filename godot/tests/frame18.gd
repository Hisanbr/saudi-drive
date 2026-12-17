extends Node
## #18 probe: headless frame time with world groups taken out of the tree (scene cull / node cost)
func _fr(main: Node, d: Drive, n := 240) -> float:
	for i in 30:
		d.sim.v = 14.0; await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for i in n:
		d.sim.v = 14.0; await get_tree().process_frame
	return (Time.get_ticks_usec() - t0) / 1000.0 / n
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.quality = "high"
	G.SET.cam = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "chase"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 20000:
		await get_tree().process_frame; g += 1
	main._start()
	var d: Drive = main.drive
	d.sim.ready_to_drive()
	var city: Dictionary = {}
	for e in main.net.edges:
		if e.type == "avenue3" and e.len > 500:
			city = e; break
	d.place(city, 40.0, float(city.off), 1, 60.0)
	Engine.max_fps = 0
	print("FRAME all %.2f ms" % await _fr(main, d))
	for grp in [["Palms", "Lamps", "LampPools", "PalaceRoadPalms", "PalaceRoadLamps", "PalaceRoadPools", "PalacePalms", "PalaceLamps", "PalaceLampPools"], ["Signs"], ["Roads", "Buildings", "Mall", "Ground", "Xway", "RingFeatures"]]:
		for nm in grp:
			var n: Node = main.world.get_node_or_null(nm)
			if n: main.world.remove_child(n)
		print("FRAME without %s %.2f ms" % [grp[0], await _fr(main, d)])
	main.set_process(false)
	print("FRAME main off %.2f ms" % await _fr(main, d))
	get_tree().quit()
