extends Node
## chat #12: driver's-eye steadiness probe (headless). Drives a straight avenue on the autopilot route-free (gas only)
## and through a turn; per frame at 60 fps measures the camera's yaw-rate change, pitch / roll wobble and up-down
## jitter, plus how far the cabin (body) moves against the eye. Usage: godot --headless res://tests/eyelag.tscn
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.traffic = "off"; G.SET.cam = "driver"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 5000:
		await get_tree().process_frame; g += 1
	main._start()
	G.SET.cam = "driver"
	var d: Drive = main.drive
	d.sim.ready_to_drive()
	var city: Dictionary = {}
	for e in main.net.edges:
		if e.type == "avenue3" and e.len > 500:
			city = e; break
	d.place(city, 40.0, float(city.off), 1, 0.0)
	main.belt = true; d.sim.v = 16.0
	var cam: Camera3D = main.cam
	var prev := {}
	var kinks := 0; var n := 0; var wob := 0.0; var jit := 0.0; var body := 0.0
	for f in 900:
		main.ctl.IN.gas = 1.0 if f < 400 else 0.3
		main.ctl.IN.right = 1.0 if (f > 500 and f < 560) else 0.0
		main._step(1.0 / 60.0); main._visuals(1.0 / 60.0)
		var b := cam.global_transform.basis
		var fw := -b.z
		var ya := atan2(fw.x, -fw.z)
		var pt := asin(clampf(fw.y, -1, 1))
		var rl := atan2(b.x.y, b.y.y)
		var bd: float = (main.car.body.global_transform.origin - main.car.global_transform.origin).length() + main.car.body.rotation.length()
		if prev.has("ya") and d.shake <= 0.0:
			var yr := wrapf(ya - float(prev.ya), -PI, PI) * 60.0
			if prev.has("yr"):
				n += 1
				if rad_to_deg(absf(yr - float(prev.yr))) > 4.0:
					kinks += 1
			prev.yr = yr
			wob = maxf(wob, rad_to_deg(absf(pt - float(prev.pt))) + rad_to_deg(absf(rl - float(prev.rl))))
			jit = maxf(jit, absf(cam.global_position.y - float(prev.y)))
		body = maxf(body, bd)
		prev.ya = ya; prev.pt = pt; prev.rl = rl; prev.y = cam.global_position.y
	print("EYE frames %d  yaw kinks %d  max pitch+roll change %.3f deg/frame  max up-down %.4f m/frame  cabin lean %.4f  speed %.0f km/h" % [n, kinks, wob, jit, body, absf(d.sim.v) * 3.6])
	get_tree().quit()
