extends Node
## g26 probe: CPU cost per part while driving (headless: no drawing, only the game's own work)
func _tm(f: Callable, n: int) -> float:
	var t := Time.get_ticks_usec()
	for i in n: f.call()
	return (Time.get_ticks_usec() - t) / 1000.0 / n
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
	var city: Dictionary = {}
	for e in main.net.edges:
		if e.type == "avenue3" and e.len > 500:
			city = e; break
	d.place(city, 40.0, float(city.off), 1, 60.0)
	Engine.max_fps = 0
	for i in 120:
		d.sim.v = 14.0
		await get_tree().process_frame
	main.prof.steps = 0.0; main.prof.visuals = 0.0; main.prof.n = 0
	var t0 := Time.get_ticks_usec()
	for i in 300:
		d.sim.v = 14.0
		await get_tree().process_frame
	var fr := (Time.get_ticks_usec() - t0) / 300000.0
	var pp := 0.0; var ph := 0.0
	for i in 60:
		await get_tree().process_frame
		pp += Performance.get_monitor(Performance.TIME_PROCESS); ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	print("CPU monitor process %.2f ms physics %.2f ms nodes %d objs %d" % [pp / 60.0 * 1000.0, ph / 60.0 * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)])
	var _ui_t := 0
	for k in ["ui", "ctl", "sui"]:
		var nn = main.get(k)
		if nn is Node: print("CPU node ", k, " procs ", (nn as Node).is_processing())
	print("CPU frame %.2f ms  steps %.2f  visuals %.2f  cars %d active %d" % [fr, main.prof.steps / main.prof.n, main.prof.visuals / main.prof.n, main.traffic.cars.size(), main.traffic.cars.filter(func(c): return c.active).size()])
	print("CPU traffic.update %.3f ms" % _tm(func(): main.traffic.update(1.0 / 60.0), 200))
	print("CPU tview.update %.3f ms" % _tm(func(): main.tview.update(1.0 / 60.0), 200))
	print("CPU _visuals %.3f ms" % _tm(func(): main._visuals(1.0 / 60.0), 200))
	print("CPU _step %.3f ms" % _tm(func(): main._step(1.0 / 60.0), 200))
	print("CPU lights %.3f ms" % _tm(func(): main.world.update_lights(d.rules, d.sim.pos if "pos" in d.sim else Vector2.ZERO), 200))
	get_tree().quit()
