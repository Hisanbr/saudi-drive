extends Node
## Plays the real game scene for a few seconds and saves screenshots (needs a screen: xvfb). Args: [time] [touch]
var out := "/tmp/sdz-shots/"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	G.load_all()
	G.SET.time = args[0] if args.size() > 0 else "day"
	G.SET.quality = "high"; G.SET.fps = true
	if not args.has("disclaimer"):
		G.SET.disc = 99   # g6-b: screenshots skip the first-start disclaimer (shot on its own with "disclaimer")
	for a in args:
		if a.begins_with("car="):
			G.SET.car = a.substr(4)
	if args.has("district"):
		G.SET.map = "district"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	if main.get_script() == null or not ("_ready_done" in main):
		print("SCRIPT FAILED"); get_tree().quit(1); return
	var guard0 := 0
	while not main._ready_done and guard0 < 3000:
		await get_tree().process_frame; guard0 += 1
	await _shot("menu")
	if args.has("access"):   # M1: the password screen (waiting, switched off, no internet)
		DirAccess.make_dir_recursive_absolute("user://shot/")
		var c := Cloud.new("user://shot/"); c.st = {"pid": "K7Q2M9", "uid": "u", "pid_ok": true}; add_child(c)
		main.ui.show_access(c)
		for i in 20:
			await get_tree().process_frame
		await _shot("access-wait")
		c.st.ok = true; c.st.off = true; c._access_test_emit()
		for i in 20:
			await get_tree().process_frame
		await _shot("access-off")
		main.ui._access_redraw("new", "No connection. Connect to the internet once to get your Phone ID.")
		for i in 20:
			await get_tree().process_frame
		await _shot("access-offline")
		get_tree().quit(); return
	if args.has("disclaimer"):
		for i in 30:
			await get_tree().process_frame
		await _shot("disclaimer-en")
		main.ui.show_disclaimer(true, "ar")
		for i in 30:
			await get_tree().process_frame
		await _shot("disclaimer-ar")
		main.ui.show_disclaimer(false)
		main._on_action("menu-settings", null)
		for i in 20:
			await get_tree().process_frame
		await _shot("menu-settings")
		main.ui.disc_box.visible = false
		main.ui.show_tab("graphics")
		main.ui._opt_choices("Quality", "quality")
		for i in 10:
			await get_tree().process_frame
		await _shot("settings-choices")
		main.ui.root.get_child(main.ui.root.get_child_count() - 1).queue_free()
		main.ui.pending["tex"] = "low"; main.ui._save_state(); main.ui.show_tab("graphics")
		main.ui.save_pending()
		for i in 10:
			await get_tree().process_frame
		await _shot("settings-reload-ask")
		main._on_action("resume", null)
		for i in 30:
			await get_tree().process_frame
		await _shot("menu-back")
		get_tree().quit(); return
	if args.has("pad"):   # chat #09: PS4-style controller — triggers, shoulder buttons, sticks, buttons
		var res := []
		Controls.test_dev = 0
		main._start()
		for i in 60:
			await get_tree().process_frame
		var sim: CarSim = main.drive.sim
		var ctl: Controls = main.ctl
		var ax := func(a: int, v: float):
			var e := InputEventJoypadMotion.new(); e.device = 0; e.axis = a; e.axis_value = v; Input.parse_input_event(e); Input.flush_buffered_events()
		var bt := func(b: int, on: bool):
			var e := InputEventJoypadButton.new(); e.device = 0; e.button_index = b; e.pressed = on; Input.parse_input_event(e); Input.flush_buffered_events()
		# engine: hold L2 (brake) + Cross
		ax.call(JOY_AXIS_TRIGGER_LEFT, 1.0)
		for i in 10:
			await get_tree().process_frame
		res.append(["L2 fully pressed = full brake (%.2f)" % ctl.brake(), ctl.brake() > 0.9])
		ax.call(JOY_AXIS_TRIGGER_LEFT, 0.4)
		for i in 6:
			await get_tree().process_frame
		res.append(["L2 at 40 %% = progressive brake (%.2f)" % ctl.brake(), ctl.brake() > 0.25 and ctl.brake() < 0.45])
		ax.call(JOY_AXIS_TRIGGER_LEFT, 1.0)
		if not sim.engine:
			bt.call(JOY_BUTTON_A, true); await get_tree().process_frame; bt.call(JOY_BUTTON_A, false)
			for i in 90:
				await get_tree().process_frame
		res.append(["Cross starts the engine (with brake held)", sim.engine])
		var seen := []
		for k in 3:   # g24: △ = next gear along the lever, P → R → N → D
			bt.call(JOY_BUTTON_Y, true); await get_tree().process_frame; bt.call(JOY_BUTTON_Y, false)
			for i in 4:
				await get_tree().process_frame
			seen.append(sim.sel)
		res.append(["Triangle steps P → R → N → D (%s)" % str(seen), seen == ["R", "N", "D"]])
		ax.call(JOY_AXIS_TRIGGER_LEFT, 0.0)
		for i in 4:
			await get_tree().process_frame
		res.append(["let go of L2 = no brake", ctl.brake() < 0.01])
		# R1: builds up while held
		bt.call(JOY_BUTTON_RIGHT_SHOULDER, true)
		for i in 6:
			await get_tree().process_frame
		var g1 := ctl.gas()
		for i in 40:
			await get_tree().process_frame
		var g2 := ctl.gas()
		res.append(["R1 builds up gas (%.2f -> %.2f)" % [g1, g2], g1 > 0.0 and g1 < 0.9 and g2 > g1 + 0.2])
		bt.call(JOY_BUTTON_RIGHT_SHOULDER, false)
		for i in 3:
			await get_tree().process_frame
		res.append(["let go of R1 = no gas", ctl.gas() < 0.01])
		ax.call(JOY_AXIS_TRIGGER_RIGHT, 0.7)
		for i in 120:
			await get_tree().process_frame
		res.append(["R2 drives the car (%.1f m/s, %s, gas %.2f)" % [sim.v, sim.sel, ctl.gas()], sim.v > 1.0])
		ax.call(JOY_AXIS_LEFT_X, -0.8)
		for i in 30:   # g24: the wheel follows the stick at its Wheel speed (not instantly)
			await get_tree().process_frame
		res.append(["left stick turns the wheel (%.2f)" % ctl.wheel_v, ctl.wheel_v < -0.5])
		ax.call(JOY_AXIS_LEFT_X, 0.05)   # inside the dead zone: drift is ignored
		for i in 60:
			await get_tree().process_frame
		res.append(["stick let go: wheel returns (%.2f)" % ctl.wheel_v, absf(ctl.wheel_v) < 0.3])
		ax.call(JOY_AXIS_RIGHT_X, 1.0)
		for i in 30:
			await get_tree().process_frame
		res.append(["right stick looks round (%.2f)" % main.look_yaw, main.look_yaw > 1.5])
		await _shot("pad-look")
		ax.call(JOY_AXIS_RIGHT_X, 0.0)
		for i in 60:
			await get_tree().process_frame
		res.append(["right stick let go: eyes front (%.2f)" % main.look_yaw, absf(main.look_yaw) < 0.3])
		bt.call(JOY_BUTTON_DPAD_LEFT, true); await get_tree().process_frame; bt.call(JOY_BUTTON_DPAD_LEFT, false)
		await get_tree().process_frame
		res.append(["D-pad left = left signal", main.ind == -1])
		bt.call(JOY_BUTTON_X, true)
		for i in 3:
			await get_tree().process_frame
		res.append(["Square = horn while held", ctl.hold("horn")])
		bt.call(JOY_BUTTON_X, false)
		for i in 3:
			await get_tree().process_frame
		res.append(["Square let go = horn off", not ctl.hold("horn")])
		await _shot("pad-drive")
		bt.call(JOY_BUTTON_START, true); await get_tree().process_frame; bt.call(JOY_BUTTON_START, false)
		await get_tree().process_frame
		res.append(["Options = pause", main.state == "pause"])
		bt.call(JOY_BUTTON_START, true); await get_tree().process_frame; bt.call(JOY_BUTTON_START, false)
		await get_tree().process_frame
		res.append(["Options again = back to driving", main.state == "play"])
		ax.call(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		for r in res:
			print(("PASS  " if r[1] else "FAIL  ") + str(r[0]))
		get_tree().quit(); return
	if args.has("antihang"):   # chat #08 (owner: "total hang"): every way the game was seen to lock up
		var res := []
		# 1. the first-start disclaimer: tick, Continue, gone, and the menu takes taps again
		main.ui.show_disclaimer(true)
		for i in 20:
			await get_tree().process_frame
		await _shot("ah-disclaimer")
		var box: Control = main.ui.disc_box
		var cb: CheckBox = _find(box, "CheckBox")
		var go: Button = null
		for b in _all(box, "Button"):
			if (b as Button).text == "Continue":
				go = b
		var vr := get_viewport().get_visible_rect()
		res.append(["tick + Continue are on screen (%s / %s in %s)" % [cb.get_global_rect(), go.get_global_rect(), vr.size], vr.encloses(go.get_global_rect()) and vr.encloses(cb.get_global_rect())])
		main.ui.show_disclaimer(true, "ar")
		for i in 20:
			await get_tree().process_frame
		await _shot("ah-disclaimer-ar")
		var ab: Array = _all(main.ui.disc_box, "Button")
		var all_in := not ab.is_empty()
		for b in ab:
			all_in = all_in and vr.encloses((b as Control).get_global_rect())
		res.append(["Arabic: every button is on screen", all_in])
		main.ui.show_disclaimer(true, "en")
		for i in 20:
			await get_tree().process_frame
		box = main.ui.disc_box
		cb = _find(box, "CheckBox")
		for b in _all(box, "Button"):
			if (b as Button).text == "Continue":
				go = b
		res.append(["Continue is locked until the tick", go != null and go.disabled])
		cb.button_pressed = true
		res.append(["the tick opens Continue", not go.disabled])
		go.pressed.emit()
		for i in 30:
			await get_tree().process_frame
		res.append(["the disclaimer is gone after Continue", not is_instance_valid(box) and main.ui.disc_box == null])
		res.append(["the setting is saved (no disclaimer at the next start)", not main.ui.disclaimer_needed()])
		await _shot("ah-menu-after")
		# 2. the slow-loading box (shown when loading takes too long), then "Keep waiting"
		main._ready_done = false; main._load_t = main.LOAD_WARN + 1.0
		main._process(0.016)
		for i in 10:
			await get_tree().process_frame
		await _shot("ah-loadwatch")
		var lb: Control = main._load_box
		res.append(["slow loading shows the Start again box", lb != null and is_instance_valid(lb)])
		for b in _all(lb, "Button"):
			if (b as Button).text == "Keep waiting":
				b.pressed.emit()
		main._ready_done = true
		for i in 5:
			await get_tree().process_frame
		res.append(["Keep waiting closes it", main._load_box == null])
		# 3. long frames while driving: a 4 s frame (phone woke up) costs one normal step, not 4 s of catch-up work
		main._start()
		for i in 60:
			await get_tree().process_frame
		var tf: Traffic = main.traffic
		var t_before: float = tf.t if tf else 0.0
		var us := Time.get_ticks_usec()
		for k in 5:
			main._process(4.0)
		var ms := (Time.get_ticks_usec() - us) / 1000.0
		res.append(["5 frames of 4 s each: %.0f ms of work, traffic moved %.2f s" % [ms, (tf.t - t_before) if tf else 0.0], (tf == null or tf.t - t_before <= 0.51) and ms < 3000.0])
		for i in 30:
			await get_tree().process_frame
		await _shot("ah-drive-after")
		for r in res:
			print(("PASS  " if r[1] else "FAIL  ") + str(r[0]))
		get_tree().quit(); return
	main._start()
	print("map ", G.SET.map, " roads ", main.net.edges.size(), " city build ms ", main.city_ms, " parts ", main.load_parts)
	var d: Drive = main.drive
	if args.has("gfx"):   # g27 graphics: fixed views without HUD (roundabout low + high, street, buildings, sand, palace)
		main.ui.hud.visible = false; main.ctl.visible = false
		print("sun shadow ", main.atmos.sun.shadow_enabled, " dist ", main.atmos.sun.directional_shadow_max_distance, " mode ", main.atmos.sun.directional_shadow_mode, " energy ", main.atmos.sun.light_energy, " phone ", G.is_phone(), " lite ", G.lite(), " q ", main.q_level)
		var camg := Camera3D.new(); camg.fov = 62.0; camg.far = 1500.0
		main.add_child(camg)
		var rings: Array = main.net.nodes.filter(func(n): return n.kind == "ring")
		var views := []
		if not rings.is_empty():
			var r0: Dictionary = rings[0]
			for rr in rings:   # a city roundabout with 4 arms (not a dead-end ring in the sand)
				if rr.edges.size() >= 4 and rr.edges.all(func(e): return Net.urban(e.type)):
					r0 = rr; break
			views.append(["ring-low", Vector3(r0.x + 34.0, 7.0, -r0.y - 30.0), Vector3(r0.x, 0.0, -r0.y)])
			views.append(["ring-high", Vector3(r0.x + 10.0, 48.0, -r0.y - 40.0), Vector3(r0.x, 0.0, -r0.y)])
			for rr in rings:   # g27: the brass dallah centre piece (same pick as World._ring_features)
				if absi(int(roundf(rr.x * 7.0 + rr.y * 13.0))) % 3 == 0:
					views.append(["ring-dallah", Vector3(rr.x + 16.0, 4.0, -rr.y - 12.0), Vector3(rr.x, 3.5, -rr.y)])
					break
		var av: Array = main.net.edges.filter(func(e): return e.type == "avenue" and e.len > 200)
		if not av.is_empty():
			var e0: Dictionary = av[0]
			var p0: Vector2 = main.net.at(e0, 30.0); var p1: Vector2 = main.net.at(e0, 160.0)
			views.append(["street", Vector3(p0.x, 2.2, -p0.y), Vector3(p1.x, 1.2, -p1.y)])
			var sd := (p1 - p0).normalized(); var nrm := Vector2(sd.y, -sd.x)
			var pb := p0.lerp(p1, 0.5)
			views.append(["buildings", Vector3(pb.x + nrm.x * 4.0, 3.0, -(pb.y + nrm.y * 4.0)), Vector3(pb.x + nrm.x * 40.0 + sd.x * 30.0, 8.0, -(pb.y + nrm.y * 40.0 + sd.y * 30.0))])
			views.append(["shadow-top", Vector3(pb.x, 30.0, -pb.y + 0.01), Vector3(pb.x, 0.0, -pb.y)])
			views.append(["city-air", Vector3(pb.x - sd.x * 120.0, 70.0, -(pb.y - sd.y * 120.0)), Vector3(pb.x + sd.x * 60.0, 0.0, -(pb.y + sd.y * 60.0))])
		var dz: Array = main.net.edges.filter(func(e): return e.type == "highway" or e.type == "rural")
		if not dz.is_empty():
			var e1: Dictionary = dz[dz.size() / 2]
			var q0: Vector2 = main.net.at(e1, minf(60.0, e1.len * 0.3)); var q1: Vector2 = main.net.at(e1, minf(260.0, e1.len * 0.9))
			views.append(["sand", Vector3(q0.x, 2.4, -q0.y), Vector3(q1.x, 1.0, -q1.y)])
			var qn := (q1 - q0).normalized()
			views.append(["sand-side", Vector3(q0.x, 3.0, -q0.y), Vector3(q0.x + qn.y * 80.0 + qn.x * 40.0, 0.0, -(q0.y - qn.x * 80.0 + qn.y * 40.0))])
		if args.has("shprobe") and views.size() > 4:
			var pc: Vector3 = views[4][2]
			var pl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(8, 8); pl.mesh = pm
			pl.position = pc + Vector3(6, 0.4, 0); main.add_child(pl)
			var bx := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(1.5, 6, 1.5); bx.mesh = bm
			bx.position = pc + Vector3(6, 3.4, 0); main.add_child(bx)
			views = [views[4]]
		for v in views:
			var ne3: Dictionary = main.net.nearest_edge(v[1].x, -v[1].z, 300.0)
			if not ne3.is_empty():
				d.place(ne3.e, ne3.s, float(ne3.e.off), 1, 0.0)
			for k in 20:
				camg.make_current()
				camg.position = v[1]; camg.look_at(v[2], Vector3.UP)
				await get_tree().process_frame
			await _shot("gfx-" + v[0])
		G.SET.cam = "chase"
		main.get_viewport().get_camera_3d().current = false
		camg.queue_free()
		var pk2: Dictionary = av[0] if not av.is_empty() else main.net.edges[0]
		d.place(pk2, 40.0, float(pk2.off), 1, 0.0)
		for i in 40:
			await get_tree().process_frame
		await _shot("gfx-chase")
		get_tree().quit(); return
	if args.has("g5b"):
		# g5-b: start view (facing the city), reverse camera (chase + cockpit), compass instead of the mini-map
		G.SET.cam = "chase"
		for i in 30:
			await get_tree().process_frame
		await _shot("g5b-start")
		d.sim.ready_to_drive(); d.sim.sel = "R"; d.sim.gear = -1; d.sim.park = false
		for i in 20:
			await get_tree().process_frame
		await _shot("g5b-reverse-chase")
		G.SET.cam = "cockpit"
		for i in 20:
			await get_tree().process_frame
		await _shot("g5b-reverse-cockpit")
		d.sim.sel = "D"; d.sim.gear = 1
		for i in 10:
			await get_tree().process_frame
		await _shot("g5b-cockpit-gt")
		G.SET.mini = false; G.SET.cam = "chase"
		for i in 10:
			await get_tree().process_frame
		await _shot("g5b-compass")
		G.SET.mini = true
		main.ctl.look_target = 2.2
		for i in 40:
			await get_tree().process_frame
		await _shot("g5b-look-side")
		get_tree().quit(); return
	if args.has("nodes"):
		# g6-b pavement audit: aerial pictures of every roundabout and a spread of junctions ("nodes [rings|junctions] [max]")
		var kind: String = "ring" if args.has("rings") else "junction"
		var mx := 40
		var cam2 := Camera3D.new(); cam2.fov = 60.0; cam2.far = 600.0
		main.add_child(cam2)
		var list: Array = main.net.nodes.filter(func(n): return n.kind == kind and (kind == "ring" or n.edges.size() >= 3))
		var stride := maxi(1, list.size() / mx)
		print("nodes: %d %s, shooting every %d" % [list.size(), kind, stride])
		for j in range(0, list.size(), stride):
			var nd: Dictionary = list[j]
			var ne2: Dictionary = main.net.nearest_edge(nd.x, nd.y, 200.0)
			if not ne2.is_empty():
				d.place(ne2.e, ne2.s, float(ne2.e.off), 1, 0.0)
			for k in 12:
				cam2.make_current()
				cam2.position = Vector3(nd.x, 62.0, -nd.y); cam2.rotation = Vector3(-PI / 2, 0, 0)
				await get_tree().process_frame
			await _shot("%s_%03d_%d_%d" % [kind, j, roundi(nd.x), roundi(nd.y)])
		get_tree().quit(); return
	if args.has("g29"):   # #18 speed feel: driver's eye standing, cruising 100 km/h, hard braking, in a turn
		print("warm_count ", main.warm_count)
		main._start()
		var dd: Drive = main.drive
		dd.sim.ready_to_drive()
		var pk2: Dictionary = main.net.edges.filter(func(e): return e.type == "avenue3" and e.len > 500)[0]
		dd.place(pk2, 40.0, float(pk2.off), 1, 0.0)
		G.SET.cam = "driver"
		for i in 30:
			await get_tree().process_frame
		await _shot("g29-1-standing")
		for i in 40:
			dd.sim.v = minf(28.0, dd.sim.v + 1.2); dd.sim.feel_lon = 4.0
			await get_tree().process_frame
		await _shot("g29-2-speeding-up")
		for i in 30:
			dd.sim.v = 28.0; dd.sim.feel_lon = 0.0
			await get_tree().process_frame
		await _shot("g29-3-cruise-100")
		for i in 20:
			dd.sim.v = maxf(8.0, dd.sim.v - 0.25); dd.sim.feel_lon = -9.0
			await get_tree().process_frame
		await _shot("g29-4-hard-brake")
		for i in 30:
			dd.sim.v = 12.0; dd.sim.feel_lon = 0.0; dd.sim.feel_lat = 5.0; dd.sim.yaw_rate = 0.4
			await get_tree().process_frame
		await _shot("g29-5-right-turn")
		print("head ", main.head.pos, " yaw ", main.head.yaw, " fov ", main.cam.fov)
		get_tree().quit(); return
	if args.has("drivercam"):   # g8: the driver's-eye / cockpit view of the car chosen with car=<key>
		var pk: Dictionary = main.net.edges.filter(func(e): return e.type == "avenue" and e.len > 150)[0]
		d.place(pk, 40.0, float(pk.off), 1, 0.0)
		for cm in ["driver", "cockpit", "chase"]:
			G.SET.cam = cm
			for i in 30:
				await get_tree().process_frame
			await _shot("cam-%s-%s" % [G.SET.car, cm])
		print("seat ", main.car.seat, " size ", main.car.size, " eye ", main.car.bonnet_eye)
		get_tree().quit(); return
	if args.has("menuset"):   # g8: Settings from the main menu
		main._menu()
		for i in 10:
			await get_tree().process_frame
		await _shot("menu")
		var btn: Button = null
		for b in main.ui.find_children("*", "Button", true, false):
			if b.text == "SETTINGS" and b.is_visible_in_tree():
				btn = b
		print("settings button ", btn, " rect ", btn.get_global_rect() if btn else Rect2())
		if btn:
			var c: Vector2 = btn.get_global_transform_with_canvas() * (btn.size / 2)
			print("screen point ", c, " vis rect ", get_viewport().get_visible_rect())
			for ty in [true, false]:
				var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = ty; ev.position = c; ev.global_position = c
				Input.parse_input_event(ev)
				await get_tree().process_frame
		for i in 10:
			await get_tree().process_frame
		print("state ", main.state, " pause vis ", main.ui.pause.visible)
		if main.state == "menu":
			btn.pressed.emit()
			for i in 6:
				await get_tree().process_frame
			print("after emit: state ", main.state, " pause vis ", main.ui.pause.visible, " pause in tree ", main.ui.pause.is_visible_in_tree(), " menu vis ", main.ui.menu.visible if "menu" in main.ui else "?")
		await _shot("menu-settings")
		get_tree().quit(); return
	if args.has("first"):
		# First Hour: guest room + door, outside with the map + gold arrow, the reception board + key pop-up, the car
		# nose-out in bay 1 with the arrow, the green START zone and the STOP zone, jet-black cards
		var P = main.world.palace
		main._story_start()
		for i in 30:
			await get_tree().process_frame
		await _shot("first-1-wake")
		main.sui.close_card()
		for i in 10:
			await get_tree().process_frame
		await _shot("first-2-door")
		main.walker.yaw = 0.0; main.walker.pitch = -0.2
		for i in 8:
			await get_tree().process_frame
		await _shot("first-3-room")
		main.walker.yaw = -1.6
		for i in 8:
			await get_tree().process_frame
		await _shot("first-3b-room-bed")
		main._go_outside(P.L(92, 19.5), -1.9)
		for i in 20:
			await get_tree().process_frame
		await _shot("first-4-outside-map")
		main._enter_room("reception"); main.walker.place(P.L(40, 23.2), 0.0)
		for i in 10:
			await get_tree().process_frame
		await _shot("first-5-reception")
		main._spot = {"id": "desk"}; main._walk_act()
		for i in 25:
			await get_tree().process_frame
		await _shot("first-6-board-key")
		main.sui.close_card()
		main._spot = {"id": "desk"}; main._walk_act()
		for i in 60:
			await get_tree().process_frame
		await _shot("first-6b-board")
		main.sui.close_card()
		main._go_outside(P.L(30, -45.0), -0.3)
		main.walker.pitch = -0.12
		for i in 20:
			await get_tree().process_frame
		await _shot("first-7-car-arrow")
		main._seat()
		G.SET.cam = "chase"
		var dd = main.drive
		for i in 30:
			await get_tree().process_frame
		await _shot("first-8-seated")
		main.story.start("m1")
		var bx: Vector2 = P.L(90, -46.0)
		dd.sim.x = bx.x; dd.sim.y = bx.y; dd.sim.a = PI; dd.locate()
		for i in 30:
			await get_tree().process_frame
		await _shot("first-9-start-zone")
		var sx: Vector2 = P.L(90, -84.0)
		dd.sim.x = sx.x; dd.sim.y = sx.y; dd.sim.a = PI; dd.locate()
		main.ui.card("mistake", "Example mistake card", "Jet black with an amber gradient edge.", null, 6.0)
		main.ui.card("fine", "Example fine", "Jet black with a red gradient edge.", null, 6.0)
		for i in 30:
			await get_tree().process_frame
		await _shot("first-10-stop-zone")
		get_tree().quit(); return
	if args.has("g28"):
		# #17: chase camera in bay 1 (garage wall behind), the briefing card, the report card, the folded objective
		var P = main.world.palace
		main._story_start()
		for i in 20:
			await get_tree().process_frame
		main.sui.close_card()
		main.story.S.key = true
		main._go_outside(P.L(30, -45.0), -0.3)
		for i in 10:
			await get_tree().process_frame
		G.SET.cam = "chase"
		main._seat()
		for i in 40:
			await get_tree().process_frame
		await _shot("g28-1-seated-brief")
		main.sui.close_card()
		for i in 10:
			await get_tree().process_frame
		await _shot("g28-2-chase-in-bay")
		main.story.start("m1")
		for i in 6:
			await get_tree().process_frame
		await _shot("g28-3-objective-full")
		main.sui._obj_t = 0.01
		for i in 6:
			await get_tree().process_frame
		await _shot("g28-4-objective-folded")
		main.story.last_res = {"ok": true, "fines": 0, "mistakes": 1, "secs": 254, "paid": 500, "quote": main.story.mentor("f02")}
		main.story.result.emit("m1", "Mission 1 · The Invitation — Passed", ["✓ Smooth start, bumper 0.4 m from the line.", "✓ No fine on the whole mission.", "To improve: hard braking (1 mistake).", "Reward: SAR 500 added to your savings.", main.story.mentor("f02")], true)
		for i in 20:
			await get_tree().process_frame
		await _shot("g28-5-report-pass")
		main.story.last_res = {"ok": false, "fines": 1, "mistakes": 3, "secs": 412, "paid": 0, "quote": main.story.mentor("f03")}
		main.story.result.emit("m3", "Mission 3 · Beyond the Gate — Not passed yet", ["✗ 3 mistakes (at most 2 allowed): Late signal, Hard braking, Rolling stop.", "✗ Fine: Speeding 72 in a 60 zone.", "Try again whenever you like: no penalty for a retry.", main.story.mentor("f03")], false)
		for i in 20:
			await get_tree().process_frame
		await _shot("g28-6-report-fail")
		get_tree().quit(); return
	if args.has("story"):
		# M3: the first playable slice — rooms, walking outdoors, the car in its bay, the lesson lane, the press, the gate
		var P = main.world.palace
		main._story_start()
		for i in 30:
			await get_tree().process_frame
		await _shot("story-1-guestroom")
		main.walker.yaw = 0.6; main.walker.pitch = -0.25
		for i in 6:
			await get_tree().process_frame
		await _shot("story-2-guestroom-desk")
		main.sui.close_card()
		main._enter_room("reception"); main.walker.place(P.L(40, 18.5), 0.0)
		for i in 10:
			await get_tree().process_frame
		await _shot("story-3-reception")
		main._spot = {"id": "desk"}; main._walk_act()
		for i in 10:
			await get_tree().process_frame
		await _shot("story-3b-reception-desk")
		main.sui.close_card()
		main._go_outside(P.L(40, 9.0), PI * 0.62)
		for i in 20:
			await get_tree().process_frame
		await _shot("story-4-outside-reception")
		main.story.desk()
		main._go_outside(P.L(31, -40.5), -0.55)
		main.walker.pitch = -0.15
		for i in 20:
			await get_tree().process_frame
		await _shot("story-5-car-in-bay")
		main._seat()
		var dd = main.drive
		for i in 30:
			await get_tree().process_frame
		await _shot("story-6-seated")
		var bx: Vector2 = P.L(90, -55.5)
		dd.sim.x = bx.x; dd.sim.y = bx.y; dd.sim.a = PI; dd.locate()
		for i in 30:
			await get_tree().process_frame
		await _shot("story-7-lesson-lane")
		print("desert ", main.world.desert)
		var camp := Camera3D.new(); camp.fov = 60.0; camp.far = 1500.0; main.add_child(camp)
		var PR = main.world.press
		var views := [["press-street", PR.W(-4.5, -28.0), 1.6, PR.W(7.0, 2.0), 3.0], ["press-aerial", PR.W(-30.0, -40.0), 26.0, PR.W(6.0, 0.0), 0.0],
			["sand", P.L(-40, 70), 2.2, P.L(400, 380), 0.0], ["dunes", P.L(650, 150), 9.0, P.L(1000, 0), 0.0], ["marker", P.marker_at + Vector2(6, 5), 1.8, P.marker_at, 1.4]]
		for vw in views:
			for k in 16:
				camp.make_current()
				camp.position = G.v3(vw[1].x, vw[1].y, vw[2]); camp.look_at(G.v3(vw[3].x, vw[3].y, vw[4]), Vector3.UP)
				await get_tree().process_frame
			await _shot("story-8-" + vw[0])
		camp.current = false
		# the gate: stopped at the outside line -> lamps amber, the card + bar, STOP painted
		var g0: Vector2 = P.L(P.STOP_OUT - 3.5, -2.0)
		dd.sim.x = g0.x; dd.sim.y = g0.y; dd.sim.a = PI / 2; dd.sim.v = 0.0; dd.locate()
		G.SET.cam = "chase"
		P.gate.f = 0.0; P.gate.target = 0.0
		for i in 40:
			await get_tree().process_frame
		await _shot("story-9-gate-stop")
		P.gate.target = 1.0; P.gate.f = 0.35
		for i in 20:
			await get_tree().process_frame
		await _shot("story-10-gate-opening")
		get_tree().quit(); return
	if args.has("quick"):
		# chat #06: the story starts in your car (briefing + Missions / Get out); walking has Reception desk / My car
		main._story_start()
		for i in 10:
			await get_tree().process_frame
		main.story.desk(); main.sui.close_card()
		main.story.S.m.m1 = {"pass": true, "tries": 1, "paid": true}
		main.story.S.sel = "m2"
		main._story_start()
		for i in 20:
			await get_tree().process_frame
		await _shot("q-1-start-in-car")
		main.sui.close_card(); main.story.phase = ""
		for i in 6:
			await get_tree().process_frame
		await _shot("q-2-car-shortcuts")
		main._leave_car()
		for i in 10:
			await get_tree().process_frame
		await _shot("q-3-walking-shortcuts")
		main._quick_desk()
		for i in 40:
			await get_tree().process_frame
		await _shot("q-4-desk")
		get_tree().quit(); return
	if args.has("scroll"):   # g21-d: lists scroll by finger; a press that ends a scroll does nothing
		var res := []
		main._on_action("menu-settings", null)
		main.ui.show_tab("controls")
		for i in 10:
			await get_tree().process_frame
		var sc: ScrollContainer = null
		for n in _all(main.ui.pause, "ScrollContainer"):
			if (n as ScrollContainer).is_visible_in_tree():
				sc = n; break
		var rows: Array = []
		for b in _all(sc, "Button"):
			if (b as Control).is_visible_in_tree():
				rows.append(b)
		var row: Button = rows[0]
		res.append(["list has a finger dead zone (%d px)" % sc.scroll_deadzone, sc.scroll_deadzone >= 10])
		res.append(["row buttons let a swipe through (mouse_filter PASS)", row.mouse_filter == Control.MOUSE_FILTER_PASS])
		var n0: int = main.ui.root.get_child_count()
		sc.scroll_started.emit()
		row.pressed.emit()
		for i in 3:
			await get_tree().process_frame
		res.append(["release after a scroll does not press the row", main.ui.root.get_child_count() == n0])
		sc.scroll_ended.emit()
		await get_tree().create_timer(0.3).timeout
		row.pressed.emit()
		for i in 3:
			await get_tree().process_frame
		res.append(["a plain tap still opens the row's choices", main.ui.root.get_child_count() > n0])
		await _shot("scroll-choices")
		for r in res:
			print(("PASS  " if r[1] else "FAIL  ") + str(r[0]))
		get_tree().quit(); return
	if args.has("c07"):
		# chat #07: settings, the exam, situation pictures, a practice answer
		main._on_action("menu-settings", null)
		main.ui.show_tab("controls")
		for i in 10:
			await get_tree().process_frame
		await _shot("c7-0-settings")
		main.ui.pending["tex"] = "low"; main.ui._save_state(); main.ui.show_tab("graphics")
		for i in 6:
			await get_tree().process_frame
		await _shot("c7-1-settings-changed")
		main.ui._opt_choices("Quality", "quality")
		for i in 6:
			await get_tree().process_frame
		await _shot("c7-2-choices")
		main.ui.root.get_child(main.ui.root.get_child_count() - 1).queue_free()
		main.ui.save_pending()
		for i in 6:
			await get_tree().process_frame
		await _shot("c7-3-ask")
		main.ui.root.get_child(main.ui.root.get_child_count() - 1).queue_free()
		main.ui.pending.clear(); main.ui._save_state()
		main._on_action("resume", null)
		for i in 10:
			await get_tree().process_frame
		main._on_action("theory", null)
		for i in 6:
			await get_tree().process_frame
		await _shot("c7-4-centre")
		var pq: Array = (G.data.theory.bank as Array).filter(func(q): return str(q.get("pic", "")) != "")
		var seen := {}
		var n := 0
		for q0 in pq:
			if seen.has(str(q0.pic)):
				continue
			seen[str(q0.pic)] = true
			var q: Dictionary = main.story._rule_q(q0, RandomNumberGenerator.new())
			main.sui.show_quiz("Exam · %d / 35" % (n + 1), str(q.q), main._quiz_pic(q), q.a, func(_i): pass, Callable(), {"clock": Time.get_ticks_msec(), "skip": func(): pass})
			for i in 6:
				await get_tree().process_frame
			await _shot("c7-pic-%02d-%s" % [n, str(q0.pic)])
			n += 1
		var q2: Dictionary = main.story._rule_q(pq[0], RandomNumberGenerator.new())
		main.sui.show_answer(false, str(q2.a[(int(q2.ok) + 1) % 4]), str(q2.a[int(q2.ok)]), str(q2.why), main._quiz_pic(q2, true), [["Stop", Callable()], ["Next", Callable()]])
		for i in 6:
			await get_tree().process_frame
		await _shot("c7-5-answer")
		main._exam_start()
		for i in 6:
			await get_tree().process_frame
		await _shot("c7-6-exam-intro")
		get_tree().quit(); return
	if args.has("theory"):
		# chat #06: the Theory centre, a practice question with its explanation
		main._on_action("theory", null)
		for i in 6:
			await get_tree().process_frame
		await _shot("th-0-from-menu")
		main._theory_topics()
		for i in 6:
			await get_tree().process_frame
		await _shot("th-0b-topics-menu")
		main._story_start()
		for i in 20:
			await get_tree().process_frame
		main.story.desk(); main.sui.close_card()
		main._theory_centre()
		for i in 6:
			await get_tree().process_frame
		await _shot("th-1-centre")
		main._practice("signs")
		for i in 6:
			await get_tree().process_frame
		await _shot("th-2-practice-q")
		var q: Dictionary = main._prq[0]
		main.sui.close_card()
		main.story.theory_mark(q, false)
		main._pri = 1
		main.sui.show_card("Not quite", "You: %s\nRight: %s\n\n%s" % [str(q.a[(int(q.ok) + 1) % 4]), str(q.a[int(q.ok)]), str(q.why)], [["Stop", Callable()], ["Next", main._practice_q]], Color(1.0, 0.72, 0.3))
		for i in 6:
			await get_tree().process_frame
		await _shot("th-3-feedback")
		main._theory_topics()
		for i in 6:
			await get_tree().process_frame
		await _shot("th-4-topics")
		get_tree().quit(); return
	if args.has("m10"):
		# M10: the fund in the apply card, the graduation card, the Fund tab, the overview; chat #06 walking stick + JOG
		main._story_start()
		for i in 20:
			await get_tree().process_frame
		var st: Story = main.story
		st.desk(); main.sui.close_card()
		for i in 15:
			st.S.m["m%d" % (i + 1)] = {"pass": true, "tries": 1, "paid": true, "at": 1796600000}
		st.S.log.append({"what": "m15", "ok": true, "at": 1796600000, "fines": 0, "mistakes": 1, "secs": 700})
		st.S.theory = {"pass": true, "best": 18, "tries": 2, "log": []}
		st.S.prac.m = 52000.0
		st.S.stat.m = {"City streets": 180000.0, "Highways": 60000.0}
		st.S.stat.hits = 4; st.S.stat.hard = 9; st.S.stat.crashes = 1
		for i in 10:
			st.S.drives.append({"at": 1796600000 + i * 4000, "km": 7.5, "secs": 1000, "fines": 1 if i == 6 else 0, "mistakes": 2, "sar": 0})
		for f in [["redlight", "Ran a red light", 3000, 1500], ["speed", "Speeding", 300, 0], ["signal", "No signal", 300, 150]]:
			st.S.fines.append({"n": st.S.fines.size() + 1, "key": f[0], "en": f[1], "sar": f[2], "at": 1796500000, "where": "Tahlia St", "m": "", "rel": f[3], "pk": 0.0})
		if st.arena:
			st.arena.A.test = {"pass": true}
		main._enter_room("reception")
		main.walker.pitch = -0.12
		main.sui.pad.move = Vector2(0.05, 0.92)
		main.sui.pad.stick.id = 0
		for i in 30:
			await get_tree().process_frame
		await _shot("m10-0-walk-jog")
		main.sui.pad.release()
		main._licence_card()
		for i in 6:
			await get_tree().process_frame
		await _shot("m10-1-apply-fund")
		st.licence_applied("Ahmad Khan")
		st.licence_from_server({"state": "approved", "name": "Ahmad Khan", "no": "MR-SA-000001", "dec_at": 1796700000, "merit": 1000})
		main.sui.show_book("Learner record", st.record_book(), st.record_book().size() - 1)
		for i in 6:
			await get_tree().process_frame
		await _shot("m10-2-fund-tab")
		st.graduate()
		var lv := func() -> Control:
			return main.sui.licence_view("Ahmad Khan", "MR-SA-000001", Story._date(1796700000), str(st.LD().get("note", "")))
		main._fund_card(lv)
		for i in 6:
			await get_tree().process_frame
		await _shot("m10-3-graduation-fund")
		main.sui.show_book("Learner record", st.record_book(), 0)
		for i in 6:
			await get_tree().process_frame
		await _shot("m10-4-overview")
		get_tree().quit(); return
	if args.has("m9"):
		# M9: the reception with Act IV, a theory question (sign), the result, the application, the graduation + licence
		main._story_start()
		for i in 20:
			await get_tree().process_frame
		var st: Story = main.story
		st.desk(); main.sui.close_card()
		for i in 14:
			st.S.m["m%d" % (i + 1)] = {"pass": true, "tries": 1, "paid": true, "at": 1796600000}
		if st.arena:
			st.arena.A.test = {"pass": true}
		st.S.prac.m = 52000.0; st.S.sel = "m15"
		main._enter_room("reception")
		main.walker.pitch = -0.12
		for i in 10:
			await get_tree().process_frame
		main._reception_desk()
		for i in 6:
			await get_tree().process_frame
		await _shot("m9-1-reception-act4")
		main._thq = st.theory_new(main._quiz_pool(), 4); main._tha = []
		var si := 0
		for q in main._thq:
			if str(q.sign) != "":
				break
			si += 1
		for i in si:
			main._tha.append(int(main._thq[i].ok))
		main._theory_q()
		for i in 6:
			await get_tree().process_frame
		await _shot("m9-2-theory-sign")
		while main._tha.size() < main._thq.size():
			var q: Dictionary = main._thq[main._tha.size()]
			if str(q.sign) == "" and main._tha.size() > 15:
				break
			main._tha.append(int(q.ok))
		main._theory_q()
		for i in 6:
			await get_tree().process_frame
		await _shot("m9-3-theory-rule")
		while main._tha.size() < main._thq.size():
			main._tha.append((int(main._thq[main._tha.size()].ok) + (1 if main._tha.size() < 2 else 0)) % 4)
		main._theory_done()
		for i in 6:
			await get_tree().process_frame
		await _shot("m9-4-theory-result")
		st.S.m.m15 = {"pass": true, "tries": 1, "paid": true, "at": 1796600000}
		main._licence_card()
		for i in 6:
			await get_tree().process_frame
		await _shot("m9-5-apply")
		st.licence_applied("Ahmad Khan")
		st.licence_from_server({"state": "approved", "name": "Ahmad Khan", "no": "MR-SA-000001", "dec_at": 1796700000})
		main._licence_card()
		for i in 6:
			await get_tree().process_frame
		await _shot("m9-6-graduation")
		main.sui.show_book("Learner record", st.record_book(), 5)
		for i in 6:
			await get_tree().process_frame
		await _shot("m9-7-record-licence")
		get_tree().quit(); return
	if args.has("m7"):
		# M7: the record book, the Fine Relief Office, the key board + parked cars, the held gate, the menu without Garage
		var P = main.world.palace
		await _shot("m7-0-menu")
		main._story_start()
		for i in 20:
			await get_tree().process_frame
		var st: Story = main.story
		st.desk(); main.sui.close_card()
		for m in ["m1", "m2", "m3", "m4"]:
			st.S.m[m] = {"pass": true, "tries": 1, "paid": true, "at": 1796600000}
		var dd = main.drive
		var pt := st.press_target()
		dd.place(pt.e, float(pt.s) - 30.0 * int(pt.dir), 0.0, int(pt.dir), 0.0)
		st.live = true
		st._hook()
		dd.rules.fine("redlight", {"once": "s1"}); dd.rules.fine("signal", {"once": "s2"}); dd.rules.fine("stop", {"once": "s3"})
		st.S.stat.m = {"City streets": 18400.0, "Avenues": 6200.0, "Palace grounds": 2300.0}
		st.S.stat.secs = 5400.0; st.S.stat.hard = 2; st.S.stat.chk = {"signals": [14, 1], "speed": [6, 0], "stops": [9, 2]}
		for i in 4:
			st.drive_done({"secs": 900.0, "m": 6500.0, "fines": 1 if i == 0 else 0, "mistakes": i % 2, "sar": 0})
		main._story_start()
		for i in 10:
			await get_tree().process_frame
		main.walker.yaw = 0.6; main.walker.pitch = -0.25
		main._spot = {"id": "desk"}; main._walk_act()
		for i in 8:
			await get_tree().process_frame
		await _shot("m7-1-record-overview")
		main.sui.show_book("Learner record", st.record_book(), 1)
		for i in 6:
			await get_tree().process_frame
		await _shot("m7-2-record-fines")
		main.sui.show_book("Learner record", st.record_book(), 2)
		for i in 6:
			await get_tree().process_frame
		await _shot("m7-3-record-habits")
		main.sui.close_card()
		main._enter_room("office")
		main.walker.pitch = -0.12
		for i in 10:
			await get_tree().process_frame
		await _shot("m7-4-office")
		main._office_card()
		for i in 6:
			await get_tree().process_frame
		await _shot("m7-5-office-list")
		main._office_fine(1)
		for i in 6:
			await get_tree().process_frame
		await _shot("m7-6-office-fine")
		main.sui.close_card()
		main.gview.refresh(str(G.SET.car))
		main._go_outside(P.L(44, -38.5), -0.35)
		main.walker.pitch = -0.1
		for i in 20:
			await get_tree().process_frame
		await _shot("m7-7-garage")
		main._garage_card()
		for i in 6:
			await get_tree().process_frame
		await _shot("m7-8-key-board")
		main.sui.close_card()
		main._take_car("pickup")
		for i in 40:
			await get_tree().process_frame
		main._go_outside(P.L(30, -44.0), -0.2)
		for i in 10:
			await get_tree().process_frame
		await _shot("m7-9-took-pickup")
		main._seat(); main.sui.close_card()
		var g0: Vector2 = P.L(P.STOP_IN + 3.5, 2.0)
		dd = main.drive
		dd.sim.x = g0.x; dd.sim.y = g0.y; dd.sim.a = -PI / 2; dd.sim.v = 0.0; dd.locate()
		G.SET.cam = "chase"
		for i in 14:
			await get_tree().process_frame
		await _shot("m7-10-gate-held")
		get_tree().quit(); return
	if args.has("h1"):
		# H1: the Jeddah–Makkah Expressway — exit signs, the fork, on the bridge, the ramp down, the roundabout under the
		# bridge, an aerial view of an interchange, the map
		main._story_start()
		for i in 10:
			await get_tree().process_frame
		main.story.desk(); main.sui.close_card()
		main._go_outside(main.world.palace.L(31, -40.5), -0.55)
		main._seat()
		main.sui.close_card()
		G.SET.cam = "chase"
		var dx = main.drive
		dx.sim.ready_to_drive(); dx.sim.select_gear("D", true); main.belt = true
		var N: Net = main.net
		var first: Dictionary = N.edges.filter(func(e): return e.type == "carriage" and str(e.n0.id) == "hw_ring")[0]
		var bridge: Dictionary = N.edges.filter(func(e): return e.type == "carriage" and str(e.n0.id) == "x1_ds")[0]
		var exr: Dictionary = N.edges.filter(func(e): return e.type == "ramp" and str(e.n0.id) == "x1_ds")[0]
		var shots := [["h1-1-gantry-1km", first, float(first.len) - 1060.0, 0, "chase"], ["h1-2-fork", first, float(first.len) - 50.0, 0, "chase"],
			["h1-3-cockpit-fork", first, float(first.len) - 520.0, 0, "cockpit"], ["h1-4-ramp-up", bridge, 230.0, 1, "chase"],
			["h1-5-on-bridge", bridge, 520.0, 0, "chase"], ["h1-6-exit-ramp", exr, 140.0, 0, "chase"],
			["h1-7-exit-cockpit", exr, float(exr.len) - 150.0, 0, "cockpit"]]
		for sh in shots:
			G.SET.cam = sh[4]
			dx.place(sh[1], sh[2], Traffic.lane_off(sh[1], sh[3]) if sh[1].type == "carriage" else 0.0, 1, 60.0)
			for i in 30:
				dx.sim.v = 0.0
				await get_tree().process_frame
			await _shot(sh[0])
		G.SET.cam = "chase"
		var camx := Camera3D.new(); camx.fov = 60.0; camx.far = 1500.0
		main.add_child(camx)
		var rg: Dictionary = N.by_id["x1_ring"]
		var ds: Dictionary = N.by_id["x1_ds"]
		for vw in [["h1-8-aerial", Vector2(rg.x - 230, rg.y - 170), 85.0, Vector2(rg.x - 20, rg.y), 0.0], ["h1-9-under-bridge", Vector2(rg.x - 30, rg.y - 40), 2.0, Vector2(rg.x + 10, rg.y + 30), 3.0],
				["h1-10-fork-aerial", Vector2(ds.x - 40, ds.y - 45), 18.0, Vector2(ds.x + 70, ds.y - 10), 0.0], ["h1-11-gantry", Vector2(ds.x - 535, ds.y - 3), 3.0, Vector2(ds.x - 500, ds.y + 1), 5.6],
				["h1-12-interchange", Vector2(rg.x - 160, rg.y - 120), 45.0, Vector2(rg.x - 10, rg.y), 2.0]]:
			for k in 12:
				camx.make_current()
				camx.position = G.v3(vw[1].x, vw[1].y, vw[2]); camx.look_at(G.v3(vw[3].x, vw[3].y, vw[4]), Vector3.UP)
				await get_tree().process_frame
			await _shot(vw[0])
		camx.current = false
		print("h1 fines: ", dx.rules.RUN.fines.map(func(f): return [f.key, f.where]), " mistakes ", dx.rules.RUN.mistakes.map(func(m): return m.key))
		get_tree().quit(); return
	if args.has("act3"):
		# M8: Act III — road works on Ash Shibsey, the truck on Makkah Road (mission 10), dusk + night (mission 12)
		main._story_start()
		for i in 10:
			await get_tree().process_frame
		var st: Story = main.story
		st.desk(); main.sui.close_card()
		for m in ["m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8", "m9"]:
			st.S.m[m] = {"pass": true, "tries": 1, "paid": true}
		main._go_outside(main.world.palace.L(31, -40.5), -0.55)
		main._seat()
		main.sui.close_card()
		G.SET.cam = "chase"
		var dd = main.drive
		dd.sim.ready_to_drive(); dd.sim.select_gear("D", true); main.belt = true
		var ash: Dictionary = main.net.edges.filter(func(e): return str(e.name) == "Ash Shibsey" and not (e.works as Array).is_empty())[0]
		dd.place(ash, float(ash.works[0].s0) - 60.0, Traffic.lane_off(ash, 0), 1, 0.0)
		for i in 40:
			await get_tree().process_frame
		await _shot("act3-1-works")
		var mk: Dictionary = main.net.edges.filter(func(e): return str(e.name) == "Makkah Road")[0]
		st.start("m10")
		dd.place(mk, 700.0, Traffic.lane_off(mk, 0), 1, 70.0)
		for i in 50:
			dd.sim.v = 70.0 / 3.6
			await get_tree().process_frame
		await _shot("act3-2-truck")
		st.time_to("sunset"); main.beam = 1
		for i in 30:
			dd.sim.v = 70.0 / 3.6
			await get_tree().process_frame
		await _shot("act3-3-dusk")
		st.time_to("night"); main.beam = 2
		for i in 30:
			dd.sim.v = 70.0 / 3.6
			await get_tree().process_frame
		await _shot("act3-4-night-highbeam")
		st.M = {}; st.phase = ""; st.watch.stop()
		for i in 10:
			await get_tree().process_frame
		main._story_start()
		for i in 10:
			await get_tree().process_frame
		var r := st.desk()
		main.sui.show_card(str(r.title), str(r.text), [["Close", func(): pass]])
		for i in 10:
			await get_tree().process_frame
		await _shot("act3-5-desk")
		get_tree().quit(); return
	if args.has("act2"):
		# M6: Act II — the mall car park (aerial, from the avenue, parked in the yellow bay), people crossing at the mosque
		main._story_start()
		for i in 10:
			await get_tree().process_frame
		main.story.desk(); main.sui.close_card()
		main._go_outside(main.world.palace.L(31, -40.5), -0.55)
		main._seat()
		main.sui.close_card()
		var dd = main.drive
		var ML: Mall = main.world.mall
		var camp := Camera3D.new(); camp.fov = 60.0; camp.far = 1500.0; main.add_child(camp)
		var views := [["mall-aerial", ML.W(-35.0, -75.0), 40.0, ML.W(30.0, 0.0), 0.0], ["mall-street", ML.W(-8.0, -70.0), 1.6, ML.W(20.0, -10.0), 4.0],
			["mall-bays", ML.W(14.0, -12.0), 3.0, ML.W(37.0, 6.0), 0.5]]
		for vw in views:
			for k in 30:
				camp.make_current()
				camp.position = G.v3(vw[1].x, vw[1].y, vw[2]); camp.look_at(G.v3(vw[3].x, vw[3].y, vw[4]), Vector3.UP)
				await get_tree().process_frame
			await _shot("act2-" + vw[0])
		camp.current = false
		var tb := ML.target_bay()
		dd.sim.x = tb.c.x; dd.sim.y = tb.c.y; dd.sim.a = tb.a; dd.sim.v = 0.0; dd.locate()
		dd.sim.ready_to_drive(); dd.sim.select_gear("P", true)
		G.SET.cam = "chase"
		for i in 40:
			await get_tree().process_frame
		await _shot("act2-parked-bay")
		# mission 9: people crossing to the mosque
		var st: Story = main.story
		for m in ["m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8"]:
			st.S.m[m] = {"pass": true, "tries": 1, "paid": true}
		st.start("m9")
		var ev: Dictionary = st.watch.X.peds[1]
		dd.sim.select_gear("D", true)
		dd.place(ev.e, maxf(float(ev.s) - 30.0, 1.0), float(ev.e.off), 1, 15.0)
		for i in 30:
			dd.sim.v = 4.0
			await get_tree().process_frame
		dd.sim.v = 0.0
		for i in 25:
			dd.sim.v = 0.0
			await get_tree().process_frame
		print("walkers ", st.watch.walkers().size(), " state ", ev.state)
		await _shot("act2-mosque-crossing")
		get_tree().quit(); return
	if args.has("c22"):
		# chat #22: ruby name stone, half-open gate, the arena with only the running exercise in gold + the gold arrow,
		# a full board-menu card (no hidden text), the held-key card with "Start the lesson now", the mission box on tap
		var P = main.world.palace
		main._story_start()
		for i in 10:
			await get_tree().process_frame
		main.story.desk(); main.sui.close_card()
		main._go_outside(P.L(31, -40.5), -0.55)
		main._seat()
		main.sui.close_card()
		var dd = main.drive
		var AR: Arena = main.arena
		var put := func(x: float, y: float, a: float) -> void:
			var w: Vector2 = P.L(x, y)
			dd.sim.x = w.x; dd.sim.y = w.y; dd.sim.a = a; dd.sim.v = 0.0
			dd._safe_q.clear(); dd.safe = {"x": w.x, "y": w.y, "a": a}; dd.locate()
		var camp := Camera3D.new(); camp.fov = 60.0; camp.far = 1500.0; main.add_child(camp)
		if P.marker_at != Vector2.INF:
			var mk: Vector2 = P.marker_at
			var ring: Dictionary = main.net.nodes.filter(func(n): return n.name == "Makkah Road roundabout")[0]
			var dv := (Vector2(ring.x, ring.y) - mk).normalized()
			for k in 12:
				camp.make_current()
				var cp: Vector2 = mk + dv * 8.0 + dv.orthogonal() * 2.5
				camp.position = G.v3(cp.x, cp.y, 1.7); camp.look_at(G.v3(mk.x, mk.y, 1.3), Vector3.UP)
				await get_tree().process_frame
			await _shot("c22-1-stone")
		P.gate.f = 0.5; P.gate.target = 0.5; P._gate_solids()
		for k in 10:
			camp.make_current()
			var cf: Vector2 = P.L(-20, -2.5); var ct: Vector2 = P.L(4, 0)
			camp.position = G.v3(cf.x, cf.y, 3.2); camp.look_at(G.v3(ct.x, ct.y, 3.0), Vector3.UP)
			await get_tree().process_frame
		await _shot("c22-2-gate-half")
		P.gate.f = 0.0; P.gate.target = 0.0; P._gate_solids()
		# idle arena from above: plain white stations, no green zone
		for k in 14:
			camp.make_current()
			var cf: Vector2 = P.L(132, -30); var ct: Vector2 = P.L(132, -92)
			camp.position = G.v3(cf.x, cf.y, 60); camp.look_at(G.v3(ct.x, ct.y, 0), Vector3.UP)
			await get_tree().process_frame
		await _shot("c22-3-arena-idle")
		camp.current = false
		main.cam.make_current()
		# slalom chosen from far away: the arrow over its entry
		put.call(31, -36, PI / 2)
		dd.sim.ready_to_drive()
		main._begin_practice("slalom")
		G.SET.cam = "chase"
		for i in 50:
			await get_tree().process_frame
		await _shot("c22-4-slalom-from-afar")
		put.call(116, -38, PI)
		dd.sim.ready_to_drive()
		for i in 40:
			await get_tree().process_frame
		await _shot("c22-5-slalom-entry")
		# drive into the row: the live cone hint
		dd.sim.v = 3.0
		for i in 90:
			dd.sim.v = 3.0
			await get_tree().process_frame
		main.sui.set_objective(main.story.objective())
		await _shot("c22-6-slalom-run")
		AR.cancel(false)
		dd.sim.v = 0.0
		main._arena_menu()
		for i in 6:
			await get_tree().process_frame
		await _shot("c22-7-board-menu")
		main.sui.close_card()
		main.story.S.hold = {"at": 0, "why": "3 fines in 20 minutes"}
		main._reception_desk()
		for i in 6:
			await get_tree().process_frame
		await _shot("c22-8-held-card")
		main.sui.close_card()
		main.story.S.hold = {}
		# tap the objective line: the mission box opens
		main.sui.set_objective(main.story.objective())
		for i in 4:
			await get_tree().process_frame
		var ob: Control = main.sui.obj
		var c: Vector2 = ob.get_global_transform_with_canvas() * (ob.size * 0.5)
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true; ev.position = c; ev.global_position = c
		var mm := InputEventMouseMotion.new(); mm.position = c; mm.global_position = c
		get_viewport().push_input(mm, true)
		await get_tree().process_frame
		var hc = get_viewport().gui_get_hovered_control()
		print("C22 hovered: ", hc.get_path() if hc else "none", " obj rect ", ob.get_global_rect(), " visible ", ob.is_visible_in_tree())
		get_viewport().push_input(ev, true)
		var ev2 := ev.duplicate(); ev2.pressed = false
		get_viewport().push_input(ev2, true)
		for i in 6:
			await get_tree().process_frame
		print("C22 mission box open: ", main.sui.card_open())
		await _shot("c22-9-mission-box")
		get_tree().quit(); return
	if args.has("arena"):
		# M5: the courtyard arena — aerial, stations up close, the board menu, a group card, the little street
		var P = main.world.palace
		main._story_start()
		for i in 10:
			await get_tree().process_frame
		main.story.desk(); main.sui.close_card()
		main._go_outside(P.L(31, -40.5), -0.55)
		main._seat()
		main.sui.close_card()
		var dd = main.drive
		var AR: Arena = main.arena
		var put := func(x: float, y: float, a: float) -> void:
			var w: Vector2 = P.L(x, y)
			dd.sim.x = w.x; dd.sim.y = w.y; dd.sim.a = a; dd.sim.v = 0.0
			dd._safe_q.clear(); dd.safe = {"x": w.x, "y": w.y, "a": a}; dd.locate()
		put.call(78, -48, PI)
		dd.sim.ready_to_drive(); dd.sim.select_gear("P", true)
		for i in 60:
			await get_tree().process_frame
		await _shot("arena-1-board-menu")
		main._arena_group("challenge")
		for i in 6:
			await get_tree().process_frame
		await _shot("arena-2-challenges")
		main.sui.close_card()
		AR.begin("zebra")
		AR.ped_on = true; AR.ped.x = 158.0
		AR.light = "red"
		AR.pull.on = true; AR.pull.s = 6.0; AR._street_tick(0.0)
		var camp := Camera3D.new(); camp.fov = 60.0; camp.far = 1500.0; main.add_child(camp)
		var views := [["aerial", 132, -30, 60, 132, -92, 0], ["lanes", 96, -46, 4.5, 104, -90, 0], ["slalom-narrow", 124, -44, 5, 124, -84, 0],
			["bays", 110, -112, 5, 120, -136, 0], ["turn-angled", 140, -95, 6, 160, -132, 0], ["parallel", 184, -60, 3.2, 178, -84, 0.5],
			["street", 159.5, -60, 2.2, 159.5, -95, 1.0], ["board", 77, -40, 1.6, 85, -45, 1.6]]
		for vw in views:
			for k in 14:
				camp.make_current()
				var cf: Vector2 = P.L(vw[1], vw[2]); var ct: Vector2 = P.L(vw[4], vw[5])
				camp.position = G.v3(cf.x, cf.y, vw[3]); camp.look_at(G.v3(ct.x, ct.y, vw[6]), Vector3.UP)
				await get_tree().process_frame
			await _shot("arena-3-" + vw[0])
		camp.current = false
		main.cam.make_current()
		AR.cancel(false)
		AR.begin("parallel")
		var pp: Dictionary = AR.par()
		put.call(float(pp.kx) + 3.4, float(pp.yc) + 13.0, PI)
		G.SET.cam = "chase"
		for i in 40:
			await get_tree().process_frame
		await _shot("arena-4-parallel-chase")
		AR.begin("slalom")
		put.call(116, -44, PI)
		G.SET.cam = "cockpit"
		for i in 40:
			await get_tree().process_frame
		await _shot("arena-5-slalom-cockpit")
		get_tree().quit(); return
	if args.has("solids"):   # g30-b audit (owner: "I hit things before I reach them"): every collision shape in red, top down
		main.ui.hud.visible = false; main.ctl.visible = false
		var im := ImmediateMesh.new(); var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; lm.albedo_color = Color(1, 0, 0); lm.no_depth_test = true; lm.render_priority = 120
		var lines := MeshInstance3D.new(); lines.mesh = im; lines.material_override = lm; main.add_child(lines)
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		var seg := func(a: Vector2, b: Vector2) -> void:
			im.surface_add_vertex(G.v3(a.x, a.y, 4.0)); im.surface_add_vertex(G.v3(b.x, b.y, 4.0))
		for s2 in main.world.solids:
			var c := Vector2(s2.x, s2.y)
			if s2.has("r"):
				for k in 24:
					seg.call(c + Vector2(cos(TAU * k / 24.0), sin(TAU * k / 24.0)) * float(s2.r), c + Vector2(cos(TAU * (k + 1) / 24.0), sin(TAU * (k + 1) / 24.0)) * float(s2.r))
			else:
				var f := G.F(float(s2.get("a", 0.0))) * float(s2.d) / 2.0; var r := G.RT(float(s2.get("a", 0.0))) * float(s2.w) / 2.0
				var q := [c + f + r, c + f - r, c - f - r, c - f + r]
				for k in 4:
					seg.call(q[k], q[(k + 1) % 4])
		for nd in main.net.nodes:   # roundabouts: island stop line for the car's CENTRE (Ri + 0.95) and the outer wall polygon
			if nd.kind == "ring":
				var C := Vector2(nd.x, nd.y)
				for k in 48:
					seg.call(C + Vector2(cos(TAU * k / 48.0), sin(TAU * k / 48.0)) * (Net.RING.Ri + 0.95), C + Vector2(cos(TAU * (k + 1) / 48.0), sin(TAU * (k + 1) / 48.0)) * (Net.RING.Ri + 0.95))
				if main.world.ring_wall.has(int(nd.nid)):
					var P: PackedVector2Array = main.world.ring_wall[int(nd.nid)]
					for k in P.size():
						seg.call(P[k], P[(k + 1) % P.size()])
		im.surface_end()
		var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.far = 600.0; main.add_child(cam)
		var Pl = main.world.palace
		var areas := []
		if Pl:
			areas.append(["palace-all", Pl.L(100, 0), 240.0])
			areas.append(["palace-forecourt", Pl.L(20, 0), 50.0])
			areas.append(["palace-arena", Pl.L(130, -90), 110.0])
			areas.append(["palace-garage", Pl.L(50, -30), 45.0])
		if main.world.mall:
			areas.append(["mall", main.world.mall.bounds.get_center(), maxf(main.world.mall.bounds.size.x, main.world.mall.bounds.size.y) + 20.0])
		if main.world.press:
			areas.append(["press", main.world.press.bounds.get_center(), maxf(main.world.press.bounds.size.x, main.world.press.bounds.size.y) + 30.0])
		for rr in main.net.nodes.filter(func(n): return n.kind == "ring").slice(0, 2):
			areas.append(["ring-%s" % str(rr.id), Vector2(rr.x, rr.y), 70.0])
		for A in areas:
			cam.size = A[2]; cam.make_current()
			cam.position = G.v3(A[1].x, A[1].y, 300.0); cam.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
			for k in 6:
				await get_tree().process_frame
			await _shot("solids-" + A[0])
		get_tree().quit()
		return
	if args.has("palace"):
		# M2: Zone A of Qasr al-Hisan — aerial, the Grand Gate, the forecourt, the arena, then the game's own view
		var P = main.world.palace
		var camp := Camera3D.new(); camp.fov = 62.0; camp.far = 1500.0
		main.add_child(camp)
		var views := [["aerial", 100, 0, 300, 140, 0, 0], ["gate-out", -55, -14, 9, 20, 2, 7], ["forecourt", 14, -3, 2.2, 190, 0, 9],
			["arena", 70, -20, 22, 150, -100, 0], ["garden", 112, 0, 14, 160, 80, 2], ["reception", 75, -9, 3, 40, 22, 4]]
		for vw in views:
			var from: Vector2 = P.L(vw[1], vw[2]); var to: Vector2 = P.L(vw[4], vw[5])
			d.place(main.net.edges.filter(func(e): return e.name == "Palace Drive")[0], 60.0, 0.0, 1, 0.0)
			for k in 14:
				camp.make_current()
				camp.position = G.v3(from.x, from.y, vw[3])
				camp.look_at(G.v3(to.x, to.y, vw[6]), Vector3.UP)
				await get_tree().process_frame
			await _shot("palace-" + vw[0])
		# g10: the Grand Gate up close — shut (monogram whole), half open (it parts), open
		for gf in [0.0, 0.5, 1.0]:
			P.gate.f = gf; P.gate.target = gf
			for k in 10:
				camp.make_current()
				var cf: Vector2 = P.L(-24, -2.5); var ct: Vector2 = P.L(4, 0)
				camp.position = G.v3(cf.x, cf.y, 3.2); camp.look_at(G.v3(ct.x, ct.y, 4.2), Vector3.UP)
				await get_tree().process_frame
			await _shot("palace-gate-%d" % roundi(gf * 100))
		P.gate.f = 0.0; P.gate.target = 0.0
		if P.marker_at != Vector2.INF:
			var mk: Vector2 = P.marker_at
			var ring: Dictionary = main.net.nodes.filter(func(n): return n.name == "Makkah Road roundabout")[0]
			var dv := (Vector2(ring.x, ring.y) - mk).normalized()
			for k in 10:
				camp.make_current()
				var cp: Vector2 = mk + dv * 9.0
				camp.position = G.v3(cp.x, cp.y, 1.8); camp.look_at(G.v3(mk.x, mk.y, 1.4), Vector3.UP)
				await get_tree().process_frame
			await _shot("palace-marker")
		camp.current = false
		var p0: Vector2 = P.L(-30, -2.0)
		d.sim.x = p0.x; d.sim.y = p0.y; d.sim.a = PI / 2; d.sim.v = 0.0; d.locate()
		for i in 60:
			await get_tree().process_frame
		await _shot("palace-chase")
		get_tree().quit(); return
	if args.has("spots"):
		# v0.95 map check: aerial pictures of given spots (x,y pairs after "spots")
		var i0 := args.find("spots") + 1
		var cam := Camera3D.new(); cam.fov = 60.0; cam.far = 600.0
		main.add_child(cam)
		while i0 + 1 < args.size() and args[i0].is_valid_float():
			var x := float(args[i0]); var y := float(args[i0 + 1]); i0 += 2
			var ne: Dictionary = main.net.nearest_edge(x, y, 200.0)
			if not ne.is_empty():
				d.place(ne.e, ne.s, float(ne.e.off), 1, 0.0)
			for k in 20:
				cam.make_current()
				cam.position = Vector3(x, 95.0, -y); cam.rotation = Vector3(-PI / 2, 0, 0)
				await get_tree().process_frame
			await _shot("spot_%d_%d" % [roundi(x), roundi(y)])
		get_tree().quit(); return
	d.sim.ready_to_drive(); main.belt = false
	# an avenue leading into a light junction
	var pick: Dictionary = {}
	for e in main.net.edges:
		if e.type == "avenue" and e.n1.kind == "junction" and e.n1.light and e.len > 150:
			pick = e; break
	d.place(pick, pick.len - 75.0, float(pick.off), 1, 30.0)
	for i in 50:
		main.ctl.kb.gas = i < 20
		await get_tree().process_frame
	main.ctl.kb.gas = false
	await _shot("drive-fine")
	# GPS to Tahlia Mall
	for p in main.route.places():
		if p.id == "mall" or p.get("kind", "") == "mall":   # v0.80 real map: ids are mall1, ...
			main._on_map_go(p.t, p.name); break
	for i in 20:
		await get_tree().process_frame
	await _shot("drive-gps")
	print("state before map ", main.state)
	main._on_action("map-open", null)
	print("map vis ", main.ui.mapper.visible, " size ", main.ui.mapper.size, " root ", main.ui.root.size, " state ", main.state)
	for i in 5:
		await get_tree().process_frame
	await _shot("map")
	main.ui.mapper._btn("close")
	# a fine + a sign card in the toast column (layout check)
	main._on_fine({"en": "Ran a red light", "ar": "قطع الإشارة الحمراء", "min": 3000, "max": 6000, "sign": "", "key": "redlight"})
	main._on_mistake({"en": "Too fast over the speed bump", "tip": "Slow to about 20 km/h for bumps.", "ar": "سرعة عالية فوق المطب", "tipAr": "خفف السرعة إلى نحو 20 كم/س عند المطبات.", "key": "bump"})
	main.ui.pill("Motorway begins", main.world.signs.card_tex("i_motorway") if main.world.signs.has_method("card_tex") else null, 6.0)
	for cm in ["cockpit", "driver"]:
		G.SET.cam = cm
		for i in 25:
			await get_tree().process_frame
		await _shot("drive-" + cm)
	if args.has("nightlook"):   # #21: street lamps + headlights (low / high beam), chase + driver's eye, a city view from above
		main.ui.hud.visible = false; main.ctl.visible = false
		var d2: Drive = main.drive
		var av2: Array = main.net.edges.filter(func(e): return e.type == "avenue" and e.len > 300)
		var e2: Dictionary = av2[0] if not av2.is_empty() else main.net.edges[0]
		print("lamps ", (main.world.shade_src.l as Array).size(), " map ", main.world.night_tex.get_size() if main.world.night_tex else Vector2i.ZERO)
		for v in [["chase", 0], ["chase", 1], ["chase", 2], ["cockpit", 1], ["cockpit", 2]]:
			G.SET.cam = v[0]; main.beam = v[1]
			d2.place(e2, 60.0, float(e2.off), 1, 0.0)
			for i in 30:
				await get_tree().process_frame
			await _shot("night-%s-beam%d" % [v[0], v[1]])
		var camn := Camera3D.new(); camn.fov = 62.0; camn.far = 1500.0; main.add_child(camn)
		var p0: Vector2 = main.net.at(e2, 30.0); var p1: Vector2 = main.net.at(e2, 200.0)
		var sdn := (p1 - p0).normalized()
		for vv in [["street", Vector3(p0.x, 2.0, -p0.y), Vector3(p1.x, 1.0, -p1.y)],
				["air", Vector3(p0.x - sdn.x * 100.0, 60.0, -(p0.y - sdn.y * 100.0)), Vector3(p1.x, 0.0, -p1.y)]]:
			for k in 20:
				camn.make_current(); camn.position = vv[1]; camn.look_at(vv[2], Vector3.UP)
				await get_tree().process_frame
			await _shot("night-" + vv[0])
		get_tree().quit(); return
	if args.has("clean"):   # v0.95 redesign mock-ups: the 3D view without HUD + controls
		main.ui.hud.visible = false; main.ctl.visible = false
		for cm in ["chase", "cockpit"]:
			G.SET.cam = cm
			for i in 25:
				await get_tree().process_frame
			await _shot("clean-" + cm)
		main.ui.hud.visible = true; main.ctl.visible = true
	if args.has("v075"):
		# v0.75: dash styles, Arabic cards, each car's own bonnet
		G.SET.cam = "cockpit"
		for st in ["twin", "bar", "hidden"]:
			G.SET.dash = st
			for i in 6:
				await get_tree().process_frame
			await _shot("dash-" + st)
		G.SET.dash = "round"
		G.SET.cardLang = "ar"
		main._on_fine({"en": "Ran a red light", "ar": "قطع الإشارة الحمراء", "min": 3000, "max": 6000, "sign": "w_lights", "key": "redlight"})
		main._on_mistake({"en": "Too fast over the speed bump", "tip": "Slow to about 20 km/h for bumps.", "ar": "سرعة عالية فوق المطب", "tipAr": "خفف السرعة إلى نحو 20 كم/س عند المطبات.", "key": "bump"})
		for i in 15:
			await get_tree().process_frame
		await _shot("cards-arabic")
		G.SET.cardLang = "en"
		for ck in ["sedan", "pickup", "hatch", "suv"]:
			G.SET.car = ck; main._make_car(); main.state = "play"
			main.drive.place(pick, 60.0, float(pick.off), 1, 0.0); main.drive.sim.ready_to_drive()
			for i in 12:
				await get_tree().process_frame
			await _shot("bonnet-" + ck)
		G.SET.car = "cls"
		main._on_action("edit", null)
		for i in 4:
			await get_tree().process_frame
		await _shot("editor-dash")
		get_tree().quit(); return
	G.SET.cam = "chase"
	for i in 10:
		await get_tree().process_frame
	await _shot("drive-chase2")
	if args.has("g24"):   # chat #13: keyboard + controller map, gear cycle, gear in R, menus by pad / keys, tips
		var res := []
		var touch := args.has("touch")
		if not touch:
			Controls.test_dev = 0
		main._start()
		var sim: CarSim = main.drive.sim
		var ctl: Controls = main.ctl
		var key := func(k: int, on: bool):
			var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = on; Input.parse_input_event(e); Input.flush_buffered_events()
		var bt := func(b: int, on: bool):
			var e := InputEventJoypadButton.new(); e.device = 0; e.button_index = b; e.pressed = on; Input.parse_input_event(e); Input.flush_buffered_events()
		var frames := func(n: int):
			for i in n:
				await get_tree().process_frame
		await frames.call(40)
		if not touch:
			# engine + gear cycle by keyboard (brake held with Space)
			key.call(KEY_SPACE, true); await frames.call(4)
			res.append(["Space = brake (%.2f)" % ctl.brake(), ctl.brake() > 0.04])
			if not sim.engine:
				key.call(KEY_I, true); key.call(KEY_I, false); await frames.call(90)
			var seen := []
			for k in 4:
				key.call(KEY_R, true); key.call(KEY_R, false); await frames.call(3); seen.append(sim.sel)
			res.append(["R key: P → R → N → D → P (%s)" % str(seen), seen == ["R", "N", "D", "P"]])
			key.call(KEY_S, true); key.call(KEY_SPACE, false); await frames.call(2)
			res.append(["S still brakes after Space is let go", ctl.brake() > 0.04])
			key.call(KEY_S, false); await frames.call(2)
			main.ui.pad_on = false
			await frames.call(10)
			await _shot("g24-1-tips-keys")
			res.append(["keyboard tips card shown", main.ui.tips_box != null and main.ui.tips_box.visible])
			key.call(KEY_TAB, true); key.call(KEY_TAB, false); await frames.call(4)
			res.append(["Tab hides the tips", not main.ui.tips_box.visible and not G.SET.tips])
			key.call(KEY_TAB, true); key.call(KEY_TAB, false); await frames.call(4)
			# △: tap = next gear, hold = P
			bt.call(JOY_BUTTON_LEFT_SHOULDER, true); await frames.call(30)
			bt.call(JOY_BUTTON_Y, true); await frames.call(2); bt.call(JOY_BUTTON_Y, false); await frames.call(3)
			res.append(["△ tap from P = R (%s)" % sim.sel, sim.sel == "R"])
			bt.call(JOY_BUTTON_Y, true); await frames.call(50); bt.call(JOY_BUTTON_Y, false); await frames.call(3)
			res.append(["△ held = P (%s)" % sim.sel, sim.sel == "P"])
			bt.call(JOY_BUTTON_Y, true); await frames.call(2); bt.call(JOY_BUTTON_Y, false); await frames.call(3)
			bt.call(JOY_BUTTON_LEFT_SHOULDER, false); await frames.call(3)
			# rolling in D: the cycle skips P and R
			sim.select_gear("D", true); sim.park = false
			for i in 3:
				sim.v = 8.0; await get_tree().process_frame
			main.gear_next(); 
			res.append(["rolling: next gear skips P / R -> N (%s)" % sim.sel, sim.sel == "N"])
			sim.v = 0.0; sim.select_gear("D", true)
			# look back on R3
			bt.call(JOY_BUTTON_RIGHT_STICK, true); await frames.call(40)
			res.append(["R3 held = look back (%.2f)" % main.look_yaw, main.look_yaw > 2.5])
			bt.call(JOY_BUTTON_RIGHT_STICK, false); await frames.call(60)
			res.append(["R3 let go = eyes front (%.2f)" % main.look_yaw, absf(main.look_yaw) < 0.4])
			main.ui.pad_on = true
			await frames.call(6)
			await _shot("g24-2-tips-pad")
		# reverse: the gear stays on screen, the camera sits clear of it
		sim.v = 0.0
		if not sim.engine:
			sim.ready_to_drive()
		sim.select_gear("R", true); sim.park = false
		for i in 30:
			sim.v = -1.2; await get_tree().process_frame
		var cam_r: Rect2 = main.ui.rear_cam.get_global_rect(); var dash_r: Rect2 = main.ui.dash.get_global_rect()
		res.append(["in R the gear readout stays (dash %s)" % str(dash_r), main.ui.dash.visible])
		res.append(["reverse camera clear of it", main.ui.rear_cam.visible and not cam_r.intersects(dash_r)])
		await _shot("g24-3-reverse")
		sim.v = 0.0; sim.select_gear("P", true)
		await frames.call(4)
		if not touch:
			# V = seat panel from the road and back; M = map open / close
			key.call(KEY_V, true); key.call(KEY_V, false); await frames.call(4)
			res.append(["V opens Seat & camera angle", main.state == "seat"])
			key.call(KEY_V, true); key.call(KEY_V, false); await frames.call(4)
			res.append(["V again = back on the road", main.state == "play"])
			key.call(KEY_M, true); key.call(KEY_M, false); await frames.call(4)
			res.append(["M opens the map", main.state == "map"])
			await frames.call(4)
			bt.call(JOY_BUTTON_B, true); bt.call(JOY_BUTTON_B, false); await frames.call(4)
			res.append(["○ closes the map", main.state == "play"])
			# menus by controller: Options, D-pad gives the ring, R1 next tab, ○ back to the road
			bt.call(JOY_BUTTON_START, true); bt.call(JOY_BUTTON_START, false); await frames.call(4)
			bt.call(JOY_BUTTON_DPAD_DOWN, true); bt.call(JOY_BUTTON_DPAD_DOWN, false); await frames.call(4)
			var fo := get_viewport().gui_get_focus_owner()
			res.append(["pause: the controller has a focus (%s)" % (fo.name if fo else "none"), fo != null and main.ui.pause.is_ancestor_of(fo)])
			var t0: String = main.ui.cur_tab
			bt.call(JOY_BUTTON_RIGHT_SHOULDER, true); bt.call(JOY_BUTTON_RIGHT_SHOULDER, false); await frames.call(4)
			res.append(["R1 = next tab (%s -> %s)" % [t0, main.ui.cur_tab], main.ui.cur_tab != t0])
			main.ui.show_tab("pad"); await frames.call(6)
			bt.call(JOY_BUTTON_DPAD_RIGHT, true); bt.call(JOY_BUTTON_DPAD_RIGHT, false); await frames.call(3)
			for i in 2:
				bt.call(JOY_BUTTON_DPAD_DOWN, true); bt.call(JOY_BUTTON_DPAD_DOWN, false); await frames.call(3)
			var fr = get_viewport().gui_get_focus_owner()
			res.append(["D-pad ▶ goes from the tabs into the rows (%s)" % (fr.get_parent().name if fr else "none"), fr != null and main.ui.tab_box.is_ancestor_of(fr)])
			await _shot("g24-4-controller-tab")
			var a0 = get_viewport().gui_get_focus_owner()
			bt.call(JOY_BUTTON_A, true); bt.call(JOY_BUTTON_A, false); await frames.call(6)
			res.append(["✕ opens the focused option's choices", main._nav_modal()])
			await _shot("g24-5-choices")
			bt.call(JOY_BUTTON_B, true); bt.call(JOY_BUTTON_B, false); await frames.call(6)
			res.append(["○ closes the choices (still paused)", not main._nav_modal() and main.state == "pause"])
			bt.call(JOY_BUTTON_B, true); bt.call(JOY_BUTTON_B, false); await frames.call(6)
			res.append(["○ again = back on the road", main.state == "play"])
			res.append(["no focus while driving (Space brakes, no button)", get_viewport().gui_get_focus_owner() == null])
			# main menu by keyboard
			main._on_action("menu", null); await frames.call(30)
			key.call(KEY_DOWN, true); key.call(KEY_DOWN, false); await frames.call(4)
			var fm := get_viewport().gui_get_focus_owner()
			res.append(["main menu: arrows give a focus (%s)" % (fm.text if fm is Button else "none"), fm != null])
			await _shot("g24-6-menu-focus")
		for r in res:
			print(("PASS  " if r[1] else "FAIL  ") + str(r[0]))
		get_tree().quit(); return
	if args.has("g23"):   # chat #12: laptop pause button, Controller settings, Driver's seat panel, clear glass
		var res := []
		Controls.test_dev = 0
		main._start()
		var sim: CarSim = main.drive.sim
		sim.ready_to_drive()
		for i in 40:
			sim.v = 12.0; await get_tree().process_frame
		res.append(["PC: pause button shown top-right", main.ui.pause_btn.visible and main.ui.pause_btn.position.x > main.ui.root.size.x - 80])
		await _shot("g23-0-pause-btn")
		main.ui.pause_btn.pressed.emit()
		await get_tree().process_frame
		res.append(["pause button pauses", main.state == "pause"])
		main.ui.show_tab("pad")
		for i in 8:
			await get_tree().process_frame
		res.append(["Controller tab lists the buttons", main.ui.tab_box.get_child_count() >= 5])
		await _shot("g23-1-controller")
		res.append(["rail fits the screen", main.ui.seat_rail_btn.get_global_rect().end.y <= main.ui.root.size.y + 1 and main.ui.seat_rail_btn.get_global_rect().end.x <= main.ui.root.size.x + 1])
		main.ui.show_tab("view")
		for i in 4:
			await get_tree().process_frame
		res.append(["rail button shown while driving", main.ui.seat_rail_btn.visible])
		main._on_action("seat", null)
		for i in 4:
			await get_tree().process_frame
		var cz: float = main.cam.global_position.y
		main._on_action("seat-nudge", ["h", 1]); main._on_action("seat-nudge", ["tilt", 2])
		for i in 30:
			await get_tree().process_frame
		res.append(["chase camera raised by the panel (%.2f)" % (main.cam.global_position.y - cz), main.cam.global_position.y - cz > 0.05])
		await _shot("g23-2a-chase")
		main._on_action("seat-reset", null)
		main._on_action("seat-view", "driver")
		for i in 10:
			await get_tree().process_frame
		res.append(["seat panel open over the driver's eye", main.state == "seat" and main.ui.seat_bar.visible and G.SET.cam == "driver"])
		res.append(["glass clear from inside", main.car._inside])
		var y0: float = main.cam.global_position.y
		for i in 5:
			main._on_action("seat-nudge", ["h", 1])
		main._on_action("seat-nudge", ["fov", 1]); main._on_action("seat-nudge", ["tilt", -1])
		for i in 6:
			await get_tree().process_frame
		res.append(["seat higher by 10 cm (%.3f)" % (main.cam.global_position.y - y0), absf(main.cam.global_position.y - y0 - 0.10) < 0.02])
		await _shot("g23-2-seat")
		main._on_action("seat-reset", null)
		await get_tree().process_frame
		res.append(["reset", float(main.seat_off().h) == 0.0])
		main._on_action("seat-done", null)
		await get_tree().process_frame
		res.append(["done -> back to pause", main.state == "pause" and not main.ui.seat_bar.visible])
		G.SET.padSens = 0.6
		res.append(["pad sens fine curve", Controls.pad_sens() == 0.6])
		for r in res:
			print(("PASS  " if r[1] else "FAIL  ") + str(r[0]))
		get_tree().quit(); return
	if args.has("g31"):   # go 2: the design system on every screen + About + palace garage in Free drive
		var res := []
		if not args.has("touch"):
			Controls.test_dev = 0
		await _shot("g31-menu")
		main._on_action("about", null)
		for i in 20:
			await get_tree().process_frame
		await _shot("g31-about")
		res.append(["About opens", main.ui.disc_box != null and main.ui.disc_box.name == "about"])
		main.ui.disc_box.queue_free(); main.ui.disc_box = null
		main._on_action("menu-settings", null)
		for i in 15:
			await get_tree().process_frame
		await _shot("g31-settings")
		main.ui.pause.visible = false; main.ui.from_menu = false
		main._start()
		for i in 60:
			await get_tree().process_frame
		var sim: CarSim = main.drive.sim
		sim.engine = true; sim.sel = "D"; sim.park = false
		main.ind = 1
		for i in 30:
			sim.v = 16.0; main.drive.sim.rpm = 4200.0
			await get_tree().process_frame
		main.ui.card("mistake", "Signal before you change lanes", "Use the indicator 3 s before", null, 20.0)
		main.ui.toast("Clean kilometre: −50 SAR off your fines", 20.0, "good")
		for i in 8:
			sim.v = 16.0; main.drive.sim.rpm = 4200.0; await get_tree().process_frame
		await _shot("g31-hud")
		G.SET.cam = "cockpit"
		for i in 30:
			sim.v = 16.0; main.drive.sim.rpm = 6600.0; await get_tree().process_frame
		await _shot("g31-hud-cockpit")
		G.SET.cam = "chase"
		main._toggle_pause()
		for i in 15:
			await get_tree().process_frame
		await _shot("g31-pause")
		res.append(["pause menu offers the palace garage in Free drive", main.ui.tab_box.find_children("*", "Button", true, false).any(func(b): return (b as Button).text.begins_with("Palace garage"))])
		main._on_action("free-garage", null)
		for i in 60:
			await get_tree().process_frame
		res.append(["Free drive: in the garage bay (%s)" % str(main.story.in_bay()), main.story.in_bay()])
		res.append(["Free drive: the garage card is open", main.sui.card_open()])
		await _shot("g31-garage")
		for r in res:
			print(("PASS  " if r[1] else "FAIL  ") + str(r[0]))
		get_tree().quit(); return
	if args.has("hud"):   # chat #11: the new HUD in its layouts (PC gauge / PC centre / phone), with a route + signal
		var res := []
		if not args.has("touch"):
			Controls.test_dev = 0
		main._start()
		for i in 60:
			await get_tree().process_frame
		var sim: CarSim = main.drive.sim
		sim.engine = false
		for i in 20:
			await get_tree().process_frame
		await _shot("hud-a-engineoff")
		if not args.has("touch"):
			res.append(["PC: controller hint shown while the engine is off", main.ui.hints.visible and main.ui.pc])
			res.append(["PC: map bottom-left", main.ui.mini.position.x < 100 and main.ui.mini.position.y > 300])
		var pl: Array = main.route.places()
		var tg: Dictionary = pl[mini(3, pl.size() - 1)]
		main._on_map_go(tg.t, str(tg.get("name", "Destination")))
		sim.engine = true; sim.sel = "D"; sim.park = false
		main.ind = -1
		for i in 40:
			sim.v = 15.5; main.drive.sim.rpm = 2300.0
			await get_tree().process_frame
		res.append(["route on: turn card shows (%s)" % main.ui.gps_main.text, main.ui.gps_icon.visible and main.ui.gps.visible])
		res.append(["hint gone while driving", not main.ui.hints.visible])
		main.ui.card("mistake", "Signal before you change lanes", "Use the indicator 3 s before", null, 20.0)
		for i in 6:
			sim.v = 15.5; await get_tree().process_frame
		await _shot("hud-a-route")
		if not args.has("touch"):
			G.SET.hudpc = "centre"
			for i in 8:
				sim.v = 15.5; await get_tree().process_frame
			await _shot("hud-b-route")
			G.SET.hudpc = "gauge"
			G.SET.cam = "cockpit"
			for i in 30:
				sim.v = 15.5; await get_tree().process_frame
			await _shot("hud-a-cockpit")
			G.SET.cam = "chase"
			sim.v = 22.0
			for i in 8:
				sim.v = 22.0; await get_tree().process_frame
			await _shot("hud-a-over")
		for r in res:
			print(("PASS  " if r[1] else "FAIL  ") + str(r[0]))
		get_tree().quit(); return
	if args.has("nobench"):
		get_tree().quit(); return
	# speed test runs to the end and gives its line
	main._bench_start()
	var guard := 0
	while main.state == "bench" and guard < 4000:
		await get_tree().process_frame; guard += 1
	await _shot("speedtest-result")
	print("ctl size ", main.ctl.size, " touch ", main.ctl.show_touch, " visible ", main.ctl.visible, " rects ", main.ctl.rects.size())
	print("speed km/h ", roundi(d.sim.v * 3.6), " road ", d.NP.name, " limit ", d.NP.lim, " rpm ", roundi(d.sim.rpm), " gear ", d.sim.gi)
	get_tree().quit()

func _all(n: Node, cls: String) -> Array:
	var out := []
	if n == null or not is_instance_valid(n):
		return out
	for c in n.get_children():
		if c.is_class(cls):
			out.append(c)
		out.append_array(_all(c, cls))
	return out

func _find(n: Node, cls: String) -> Node:
	var a := _all(n, cls)
	return a[0] if not a.is_empty() else null

func _shot(nm: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + nm + ".png")
	print("shot ", nm, " fps ", Engine.get_frames_per_second(), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
