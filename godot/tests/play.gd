extends Node
## Plays the real game scene for a few seconds and saves screenshots (needs a screen: xvfb). Args: [time] [touch]
var out := "/tmp/sdz-shots/"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	G.load_all()
	G.SET.time = args[0] if args.size() > 0 else "day"
	G.SET.quality = "high"; G.SET.fps = true
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	await _shot("menu")
	main._start()
	var d: Drive = main.drive
	d.sim.ready_to_drive(); main.belt = true
	# an avenue leading into a light junction
	var pick: Dictionary = {}
	for e in main.net.edges:
		if e.type == "avenue" and e.n1.kind == "junction" and e.n1.light and e.len > 150:
			pick = e; break
	d.place(pick, pick.len - 110.0, float(pick.off), 1, 40.0)
	for i in 60:
		main.ctl.kb.gas = i < 40
		await get_tree().process_frame
	main.ctl.kb.gas = false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	main.prof.steps = 0.0; main.prof.visuals = 0.0; main.prof.n = 0
	var acc := 0.0; var accr := 0.0; var accg := 0.0
	for i in 40:
		await get_tree().process_frame
		acc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		accr += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())
		accg += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	print("steps ms/frame ", main.prof.steps / main.prof.n, " visuals ms/frame ", main.prof.visuals / main.prof.n)
	print("avg process ms ", acc / 40.0, " render cpu ms ", accr / 40.0, " gpu ms ", accg / 40.0, " objects ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	for cm in ["chase", "cockpit", "driver"]:
		G.SET.cam = cm
		for i in 25:
			await get_tree().process_frame
		await _shot("drive-" + cm)
	G.SET.cam = "chase"
	# speed test runs to the end and gives its line
	main._bench_start()
	var guard := 0
	while main.state == "bench" and guard < 4000:
		await get_tree().process_frame; guard += 1
	await _shot("speedtest-result")
	print("ctl size ", main.ctl.size, " touch ", main.ctl.show_touch, " visible ", main.ctl.visible, " rects ", main.ctl.rects.size())
	print("speed km/h ", roundi(d.sim.v * 3.6), " road ", d.NP.name, " limit ", d.NP.lim, " rpm ", roundi(d.sim.rpm), " gear ", d.sim.gi)
	get_tree().quit()

func _shot(nm: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + nm + ".png")
	print("shot ", nm, " fps ", Engine.get_frames_per_second(), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
