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
	for cm in ["chase", "cockpit", "driver"]:
		G.SET.cam = cm
		for i in 25:
			await get_tree().process_frame
		await _shot("drive-" + cm)
	G.SET.cam = "chase"
	print("ctl size ", main.ctl.size, " touch ", main.ctl.show_touch, " visible ", main.ctl.visible, " rects ", main.ctl.rects.size())
	print("speed km/h ", roundi(d.sim.v * 3.6), " road ", d.NP.name, " limit ", d.NP.lim, " rpm ", roundi(d.sim.rpm), " gear ", d.sim.gi)
	get_tree().quit()

func _shot(nm: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + nm + ".png")
	print("shot ", nm, " fps ", Engine.get_frames_per_second(), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
