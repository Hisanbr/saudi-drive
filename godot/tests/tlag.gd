extends Node
## chat #12: traffic smoothness probe (headless). For every visible traffic car, per frame at 60 fps: the change of its
## drawn yaw rate (deg/s per frame = "kinks") and of its drawn speed (jerks). Prints the worst + the share of bad frames.
## Usage: godot --headless res://tests/tlag.tscn
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.traffic = "busy"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 5000:
		await get_tree().process_frame; g += 1
	main._start()
	main.drive.sim.ready_to_drive()
	var tf: Traffic = main.traffic
	var tv = main.tview
	# let traffic settle
	for i in 600:
		tf.update(1.0 / 60.0); tv.update(1.0 / 60.0)
	var prev := {}
	var bad_yaw := 0; var bad_v := 0; var n := 0
	var worst_yaw := 0.0; var worst_v := 0.0
	var us := 0
	for f in 1800:
		var t0 := Time.get_ticks_usec()
		tf.update(1.0 / 60.0)
		us += Time.get_ticks_usec() - t0
		tv.update(1.0 / 60.0)
		for c in tf.cars:
			if not c.active:
				prev.erase(c.id); continue
			var vw: Dictionary = tv.views.get(c.id, {})
			if vw.is_empty():
				continue
			var r: Node3D = vw.root
			var p := Vector2(r.position.x, r.position.z)
			var ya := r.rotation.y
			var pv = prev.get(c.id)
			if pv != null:
				var sp := p.distance_to(pv.p) * 60.0
				var yr := wrapf(ya - float(pv.ya), -PI, PI) * 60.0
				if pv.has("sp"):
					var dy := rad_to_deg(absf(yr - float(pv.yr)))
					var dv := absf(sp - float(pv.sp))
					n += 1
					if sp > 1.0:
						if dy > 6.0: bad_yaw += 1
						if dv > 0.25: bad_v += 1   # > 15 m/s² for one frame
						worst_yaw = maxf(worst_yaw, dy); worst_v = maxf(worst_v, dv)
				prev[c.id] = {"p": p, "ya": ya, "sp": sp, "yr": yr}
			else:
				prev[c.id] = {"p": p, "ya": ya}
	print("TLAG frames-cars %d  yaw kinks %.2f%% (worst %.1f deg/s/frame)  speed jerks %.2f%% (worst %.2f m/s/frame)  traffic %.2f ms/frame (%d cars)" % [n, 100.0 * bad_yaw / maxf(n, 1), worst_yaw, 100.0 * bad_v / maxf(n, 1), worst_v, us / 1800.0 / 1000.0, tf.active_count()])
	get_tree().quit()
