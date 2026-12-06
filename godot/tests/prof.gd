extends Node
## g9 CPU profile (headless): frame time with parts of the frame switched off. Usage: godot --headless res://tests/prof.tscn
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.quality = "high"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 5000:
		await get_tree().process_frame; g += 1
	print("load parts ", main.load_parts)
	main._start()
	var ui = main.ui
	var acc := {"mini": 0, "n": 0, "max": 0}
	var t := {"s": 0}
	ui.mini.draw.disconnect(ui._draw_mini)
	ui.mini.draw.connect(func(): t.s = Time.get_ticks_usec())
	ui.mini.draw.connect(ui._draw_mini)
	ui.mini.draw.connect(func():
		var dd := Time.get_ticks_usec() - int(t.s); acc.mini += dd; acc.n += 1; acc.max = maxi(acc.max, dd))
	var stp := {"us": 0, "n": 0, "max": 0}
	var d: Drive = main.drive
	d.sim.ready_to_drive()
	var city: Dictionary = {}
	for e in main.net.edges:
		if e.type == "avenue3" and e.len > 500:
			city = e; break
	for mode in ["all", "nohud", "nomini", "noctl", "noprox", "nodash", "notext", "no3d", "all2"]:
		d.place(city, 40.0, float(city.off), 1, 60.0)
		main.ui.hud.visible = mode != "nohud"
		main.ui.mini.visible = mode != "nomini"
		main.ctl.visible = mode != "noctl"
		main.ui.prox.visible = mode != "noprox"
		main.ui.dash.visible = mode != "nodash"
		for nm in [main.ui.status, main.ui.gps, main.ui.toasts, main.ui.fps_lbl]:
			nm.visible = mode != "notext"
		get_viewport().disable_3d = mode == "no3d"
		if main.traffic:
			main.traffic.on = mode != "notraffic"
		Engine.max_fps = 0; OS.low_processor_usage_mode = false
		for i in 20:
			await get_tree().process_frame
		var ts: Array = []
		var t0 := Time.get_ticks_usec()
		for i in 8:
			Input.action_press("ui_up") if false else null
			d.sim.v = 16.7
			await get_tree().process_frame
			var t1 := Time.get_ticks_usec(); ts.append(t1 - t0); t0 = t1
		ts.sort()
		print("   draws %d  prims %d  objs %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
		print("   mini draws %d avg %.2f ms max %.2f" % [acc.n, acc.mini / maxf(acc.n, 1) / 1000.0, acc.max / 1000.0]); acc.mini = 0; acc.n = 0; acc.max = 0
		var u0 := Time.get_ticks_usec()
		for k in 200:
			d.step(1.0 / 90.0, 0.2, 0.0, 0.0)
		print("   drive.step avg %.3f ms" % ((Time.get_ticks_usec() - u0) / 200000.0))
		var s := 0
		for x in ts: s += x
		print("%-10s proc %.2f ms  avg %.2f ms  p90 %.2f  max %.2f" % [mode, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, s / 8000.0, ts[6] / 1000.0, ts[7] / 1000.0])
	get_tree().quit()
