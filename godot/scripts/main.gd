extends Node3D
## Road to KSA: Rukhsa — Godot main scene (G1: map, your car, controls, cameras, sound, settings).
## The loop runs like the web game's v0.35: each frame n = ceil(frameDt / STEP) equal physics steps (each <= 1/90 s),
## so every frame shows the true state (no judder).

const BUILD := "g1-b"
const STEP := 1.0 / 90.0
const QUALITY := [   # 3D picture height in pixels (the screen's own size at most), fog / view distance, sun shadows (PC only)
	{"name": "high", "h": 1080, "fog": 700.0, "shadow": true, "sd": 90.0},
	{"name": "medium", "h": 900, "fog": 560.0, "shadow": true, "sd": 60.0},
	{"name": "low", "h": 720, "fog": 460.0, "shadow": false, "sd": 0.0},
	{"name": "lowest", "h": 540, "fog": 380.0, "shadow": false, "sd": 0.0},
]

var net: Net
var world: World
var atmos: Atmos
var car: PlayerCar
var drive: Drive
var ctl: Controls
var ui: UI
var snd: EngineAudio
var cam := Camera3D.new()
var state := "menu"
var beam := 0
var belt := false
var ind := 0
var haz := false
var blink := false
var look_yaw := 0.0
var look_q := false
var look_last := {"L": -99.0, "R": -99.0}
var cam_a = null          # chase camera's smoothed heading (CAMA)
var cam_b = null          # cockpit camera's smoothed heading (CAMB)
var cam_pos := Vector3.ZERO
var stb := {"t": 0.0, "d": 0}
var tilt := {"a0": null, "v": 0.0}
var q_level := 1
var q_start := 1
var q_acc := {"t": 0.0, "n": 0, "slow": 0.0, "good": 0}
var fps_info := {"t": 0.0, "n": 0, "slow": 0.0, "fps": 0, "slowest": 0}
var mirrors := {}
var aids: MeshInstance3D
var aids_mesh := ImmediateMesh.new()
var beep_t := 0.0
var test_x4 := false
var _ready_done := false
var load_ms := 0
var bench := {}            # one-tap speed test state

func _ready() -> void:
	G.load_all()
	if G.SET.get("cam") == "bonnet":
		G.SET.cam = "cockpit"
	net = Net.new().build(G.data["map-jeddah"])
	var tex: String = G.SET.get("tex", "auto")
	if tex == "auto":
		tex = "medium" if OS.has_feature("mobile") else "high"
	world = World.new(); world.name = "World"; add_child(world)
	world.build(net, tex)
	atmos = Atmos.new(); add_child(atmos)
	cam.near = 0.3; cam.far = 760.0
	add_child(cam); cam.current = true
	snd = EngineAudio.new(); add_child(snd)
	ctl = Controls.new()
	var cl := CanvasLayer.new(); cl.layer = 4; add_child(cl); cl.add_child(ctl)
	ctl.tapped.connect(_on_tap)
	ui = UI.new(); ui.build_label = BUILD; add_child(ui)
	ui.action.connect(_on_action)
	aids = MeshInstance3D.new(); aids.mesh = aids_mesh
	var am := StandardMaterial3D.new(); am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; am.vertex_color_use_as_albedo = true
	am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; am.no_depth_test = false
	aids.material_override = am; aids.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aids)
	_make_car()
	_setup_mirrors()
	q_start = 2 if G.is_phone() else 0
	_apply_quality(true)
	_apply_time()
	snd.on = G.SET.get("snd", true)
	if G.SET.get("_autostart", false):
		G.SET.erase("_autostart"); _start()
	else:
		_menu()
	_ready_done = true
	load_ms = Time.get_ticks_msec()

func _make_car() -> void:
	if car:
		car.queue_free()
	var cdata := G.car()
	var cols: Array = G.data["cars"]["colors"]
	var col := Color.html(cols[clampi(int(G.SET.get("color", 0)), 0, cols.size() - 1)])
	car = PlayerCar.new(); add_child(car)
	car.setup(cdata, col, G.SET.get("carDetail", "auto"))
	var keep := drive
	drive = Drive.new(net, world, cdata)
	drive.toast.connect(func(t, s, k): ui.toast(t, s, k))
	drive.accident.connect(func(w):
		ui.toast("Accident! " + w + ".", 2.6, "bad"); snd.play("impact", -3.0))
	drive.vib.connect(_vibrate)
	drive.sim.message.connect(func(t, s): ui.toast(t, s, "hint"))
	snd.queue_free(); snd = EngineAudio.new(); add_child(snd); snd.setup(cdata); snd.on = G.SET.get("snd", true)
	ctl.sim = drive.sim
	ui.car_name = str(cdata.get("name", ""))
	if keep:
		drive.sim.x = keep.sim.x; drive.sim.y = keep.sim.y; drive.sim.a = keep.sim.a
	else:
		drive.start_at_spawn()

func _menu() -> void:
	state = "menu"
	ctl.visible = false
	ctl.release_all()
	ui.show_menu(str(G.car().get("name", "")), int(G.SET.get("color", 0)), G.SET.get("time", "day"))

func _start() -> void:
	state = "play"
	ui.show_play()
	ctl.visible = true
	drive.start_at_spawn()
	drive.sim.engine = false; drive.sim.park = true; drive.sim.sel = "P"; drive.sim.gear = 0
	belt = false; ind = 0; haz = false
	beam = 1 if G.SET.get("time", "day") == "night" else 0
	cam_a = null; cam_b = null; cam_pos = Vector3.ZERO
	_tilt_zero()
	ui.toast("Seat belt on, hold the brake and tap KEY to start.", 4.0, "hint")

# ---------------------------------------------------------------- loop
var prof := {"steps": 0.0, "visuals": 0.0, "n": 0}
var prof_last_ms := 0.0
func _process(delta: float) -> void:
	_fps(delta)
	var t0 := Time.get_ticks_usec()
	if state == "bench":
		_bench_step(delta)
	elif state == "play":
		var d := delta * (4.0 if test_x4 else 1.0)
		var n := maxi(1, ceili(d / STEP - 1e-6))
		var dt := d / n
		for i in n:
			_step(dt)
	var t1 := Time.get_ticks_usec()
	_visuals(delta)
	var t2 := Time.get_ticks_usec()
	prof.steps += (t1 - t0) / 1000.0; prof.visuals += (t2 - t1) / 1000.0; prof.n += 1
	prof_last_ms = (t2 - t0) / 1000.0

func _step(dt: float) -> void:
	ctl.step_keys(dt)
	var sim := drive.sim
	# steering (web physics(): wheel return, tilt, buttons that build up)
	if G.SET.get("ctl", "wheel") == "tilt":
		_tilt_read()
		ctl.wheel_v = tilt.v
	elif ctl.wheel_id < 0 and ctl.wheel_v != 0.0:
		var k := (1.6 + absf(sim.v) * 0.2) * float(G.SET.get("ret", 1.0))
		ctl.wheel_v *= exp(-k * dt)
		if absf(ctl.wheel_v) < 0.004:
			ctl.wheel_v = 0.0
	var digital := ctl.digital() * float(G.SET.get("steer", 1.0))
	stb.t = (stb.t + dt if signf(digital) == stb.d else 0.0) if digital != 0.0 else 0.0
	stb.d = int(signf(digital))
	var d_gain := minf(1.0, 0.35 + stb.t * (3.2 if absf(sim.v) < 6.0 else 1.6)) if digital != 0.0 else 0.0
	var steer := digital * d_gain if digital != 0.0 else ctl.wheel_v * float(G.SET.get("steer", 1.0))
	drive.step(dt, ctl.gas(), ctl.brake(), steer)
	if sim.hard_brake_vib and G.SET.get("vib", "light") == "strong":
		_vibrate(35)

func _visuals(delta: float) -> void:
	var sim := drive.sim
	car.position = G.v3(sim.x, sim.y)
	car.rotation.y = -sim.a
	var bl := int(Time.get_ticks_msec() / 380) % 2 == 0
	if (ind != 0 or haz) and state == "play" and bl != blink:
		snd.play("tick" if bl else "tock", -8.0)
	blink = bl
	var eff_beam := 2 if ctl.hold("flash") else beam
	car.update_visual(sim, delta if state == "play" else 0.0, eff_beam, (ind == -1 or haz) and blink, (ind == 1 or haz) and blink, atmos.time == "night")
	_camera(delta)
	atmos.follow(car.global_position + Vector3(0, 0, 0))
	var cabin: bool = G.SET.get("cam", "chase") != "chase"
	snd.update(sim, delta, cabin, ctl.hold("horn"), drive.sand, state == "play")
	ctl.lamps = {"ind": ind, "haz": haz, "belt": belt, "beam": beam, "blink": blink}
	if state == "play" or state == "bench":
		var road: String = drive.NP.name if not drive.NP.e.is_empty() and drive.NP.node.is_empty() else ""
		ui.set_hud(absf(sim.v) * 3.6, sim.sel, sim.engine, int(drive.NP.lim) if not drive.NP.e.is_empty() else 0, road)
		ui.chip.visible = drive.offroad
		ctl.fade = 0.45 if G.SET.get("cam") == "cockpit" else 1.0
		ui.dash_span = ctl.free_span()
		ui.set_cockpit(G.SET.get("cam") == "cockpit", {"kmh": absf(sim.v) * 3.6, "rpm": sim.rpm, "red": float(G.car().sound.redline), "sel": sim.sel if sim.engine else "OFF",
			"ind": ind, "blink": blink, "beam": eff_beam, "belt": belt, "haz": haz, "park": sim.park and sim.engine})
		_mirrors_update()
		_aids(delta)
		if state == "play":
			_quality_auto(delta)

# ---------------------------------------------------------------- camera (web 14-camera)
func _vfov(h: float) -> float:
	var vp := get_viewport().get_visible_rect().size
	var asp := vp.x / maxf(vp.y, 1.0)
	return clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(h) / 2.0) / asp)), 40.0, 80.0)

func _camera(dt: float) -> void:
	var sim := drive.sim
	var C := G.car()
	var mode: String = G.SET.get("cam", "chase")
	if state == "menu":
		# the car turns slowly in front of you
		var gt := Time.get_ticks_msec() / 1000.0 * 0.35
		var a := sim.a + 2.2 + gt
		var R := float(C.len) * 1.35 + 2.2
		var off := float(C.len) * 0.32
		cam.position = G.v3(sim.x + sin(a) * R, sim.y + cos(a) * R, 1.6 + float(C.seat) * 0.35)
		cam.look_at(G.v3(sim.x + cos(a) * off, sim.y - sin(a) * off, 0.7))
		cam.fov = _vfov(70); cam.near = 0.3
		_cockpit_body(false)
		_wheels_visible(true)
		return
	# quick look buttons hold the head turned; swipe look otherwise
	var q := (1 if ctl.hold("lookR") else 0) - (1 if ctl.hold("lookL") else 0)
	var target := ctl.look_target
	if q != 0:
		target = float(G.tune("view.quickLook", 1.0)) * q; look_q = true
		look_last["L" if q < 0 else "R"] = drive.t
	elif look_q:
		look_q = false
	look_yaw += (target - look_yaw) * (1.0 - exp(-(14.0 if q != 0 or ctl._look_id >= 0 else 5.0) * dt))
	var hfov := 92.0 if mode == "driver" else (86.0 if mode == "cockpit" else 78.0)
	var fov_w := _vfov(hfov) + clampf(absf(sim.v) * 0.26, 0.0, 11.0)
	cam.fov += (fov_w - cam.fov) * (1.0 - exp(-3.0 * dt))
	_cockpit_body(mode == "cockpit")
	_wheels_visible(mode != "cockpit")
	if mode != "chase":
		cam_a = null
	if mode != "cockpit":
		cam_b = null
	if mode == "cockpit":
		cam.near = 0.05
		var r := G.RT(sim.a)
		cam_b = sim.a if cam_b == null else cam_b + G.wrapA(sim.a - cam_b) * (1.0 - exp(-16.0 * dt))
		var f := G.F(sim.a)
		var fl := G.F(cam_b + look_yaw)
		var h := float(C.seat) + 0.06 + clampf(sim.feel_lon * 0.0025, -0.03, 0.03)
		var cx := sim.x + f.x * 0.25 - r.x * 0.12
		var cy := sim.y + f.y * 0.25 - r.y * 0.12
		cam.position = G.v3(cx, cy, h)
		cam.look_at(G.v3(cx + fl.x * 20.0, cy + fl.y * 20.0, 0.35 + (h - float(C.seat) - 0.06)))
	elif mode == "driver":
		cam.near = 0.05
		var eye := car.global_transform * car.seat
		cam.position = eye
		var tgt := car.global_transform * Vector3(car.seat.x + sin(look_yaw) * 20.0, 0.85, car.seat.z - cos(look_yaw) * 20.0)
		cam.look_at(tgt)
	else:
		cam.near = 0.3
		var back := -1.0 if sim.gear < 0 else 1.0
		cam_a = sim.a if cam_a == null else cam_a + G.wrapA(sim.a - cam_a) * (1.0 - exp(-7.0 * dt))
		var fb := G.F(cam_a + look_yaw)
		var dist := 4.9 + float(C.len) * 0.42
		var want := G.v3(sim.x - fb.x * dist * back, sim.y - fb.y * dist * back, 2.55 + float(C.seat) * 0.38)
		if cam_pos == Vector3.ZERO:
			cam_pos = want
		cam_pos = cam_pos.lerp(want, 1.0 - exp(-11.0 * dt))
		cam.position = cam_pos
		cam.look_at(G.v3(sim.x + fb.x * 7.0 * back, sim.y + fb.y * 7.0 * back, 0.2))
	if drive.shake > 0.0:
		drive.shake -= dt
		var sh := drive.shake * 0.4
		cam.position += Vector3(randf_range(-0.5, 0.5) * sh, randf_range(-0.5, 0.5) * sh, 0)
	var rv := minf(1.0, absf(sim.v) / 35.0) * (0.006 if mode == "chase" else 0.004)
	var tt := Time.get_ticks_msec() / 1000.0
	cam.position.y += sin(tt * 37.0) * rv + sin(tt * 23.7) * rv * 0.6
	cam.rotate_object_local(Vector3.FORWARD, -clampf(sim.feel_lat * (0.004 if mode == "chase" else 0.0025), -0.04, 0.04))
	var qd: Dictionary = QUALITY[q_level]
	cam.far = qd.fog + 60.0

## cockpit view: hide the body, show only the bonnet in front of you
func _cockpit_body(on: bool) -> void:
	for c in car.body.get_children():
		c.visible = (c == car.bonnet) if on else (c != car.bonnet)

func _wheels_visible(on: bool) -> void:
	for w in car.wheels:
		w.pivot.visible = on

# ---------------------------------------------------------------- mirrors (web: rear-view in driver / cockpit, side mirrors)
func _setup_mirrors() -> void:
	var phone := OS.has_feature("mobile")
	for k in ["rear", "left", "right"]:
		var vp := SubViewport.new()
		vp.size = Vector2i(256, 64) if phone else (Vector2i(384, 96) if k == "rear" else Vector2i(160, 96))
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var c := Camera3D.new(); c.fov = 28.0 if k == "rear" else 34.0; c.near = 2.9 if k == "rear" else 0.3; c.far = 260.0   # rear: start past the boot
		vp.add_child(c)
		add_child(vp)
		mirrors[k] = {"vp": vp, "cam": c, "n": 0}
	ui.mirror_rect.texture = mirrors.rear.vp.get_texture()
	ui.side_l.texture = mirrors.left.vp.get_texture()
	ui.side_r.texture = mirrors.right.vp.get_texture()

func _mirrors_update() -> void:
	var mode: String = G.SET.get("cam", "chase")
	var rear_on: bool = mode != "chase" and G.SET.get("mirror", true)
	var side_on: bool = mode != "chase" and G.SET.get("sidemir", true)
	ui.place_mirrors(rear_on, side_on)
	var phone := OS.has_feature("mobile")
	var sim := drive.sim
	var C := G.car()
	var spec := {"rear": [rear_on, Vector3(0, float(C.seat) + 0.15, 0.1), 0.0, 2 if phone else 1],
		"left": [side_on, Vector3(-car.size.x / 2 - 0.12, float(C.seat) - 0.1, -0.6), -0.22, 4 if phone else 2],
		"right": [side_on, Vector3(car.size.x / 2 + 0.12, float(C.seat) - 0.1, -0.6), 0.22, 4 if phone else 2]}
	for k in spec:
		var m: Dictionary = mirrors[k]
		var s: Array = spec[k]
		if not s[0]:
			m.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; continue
		m.n += 1
		var c: Camera3D = m.cam
		c.global_transform = car.global_transform * Transform3D(Basis(Vector3.UP, PI + float(s[2])), s[1])
		m.vp.render_target_update_mode = SubViewport.UPDATE_ONCE if m.n % int(s[3]) == 0 else SubViewport.UPDATE_DISABLED

# ---------------------------------------------------------------- driving aids (web 13-aids): wheel paths + parking sensor
func _kerb_dist(p: Vector2) -> float:
	var ne := net.nearest_edge(p.x, p.y)
	var nd := net.node_at(p.x, p.y)
	var best := 99.0
	if not ne.is_empty() and nd.is_empty() and Net.urban(ne.e.type):
		best = ne.e.hw - absf(ne.d)
	var cd := world.corner_depth(p.x, p.y)
	if cd.x > 0.0:
		best = minf(best, -cd.x)
	for c in world.corners:
		if absf(c.c.x - p.x) < 20 and absf(c.c.y - p.y) < 20:
			best = minf(best, p.distance_to(c.c) - c.R)
	return best

func _aids(dt: float) -> void:
	aids_mesh.clear_surfaces()
	ui.prox.color.a = 0.0
	if not G.SET.get("aids", true) or world.in_open_ground(drive.sim.x, drive.sim.y) and false:
		return
	var sim := drive.sim
	var C := G.car()
	if absf(sim.v) * 3.6 > 30.0 or not sim.engine:
		return
	var rev := sim.gear < 0
	var k := sim.preview_k() * (-1.0 if rev else 1.0)
	var L := float(C.len); var W := float(C.width)
	# corner distances (parking sensor)
	var f := G.F(sim.a); var r := G.RT(sim.a)
	var P := Vector2(sim.x, sim.y)
	var near := 99.0
	for cc in [[1, 1], [1, -1], [-1, 1], [-1, -1]]:
		if (cc[0] > 0) == rev:
			continue
		var cp: Vector2 = P + f * (L / 2 * cc[0]) + r * (W / 2 * cc[1])
		near = minf(near, _kerb_dist(cp))
	var col := Color(0.2, 0.9, 0.4, 0.75)
	if near < 0.35:
		col = Color(1, 0.15, 0.1, 0.9)
	elif near < 0.8:
		col = Color(1, 0.7, 0.1, 0.85)
	if near < 0.35:
		ui.prox.color = Color(1, 0, 0, 0.18)
	if near < 1.2 and absf(sim.v) > 0.05:
		beep_t -= dt
		if beep_t <= 0.0:
			snd.play("tick", -4.0, 1.6); beep_t = clampf(near / 1.2 * 0.5, 0.06, 0.5)
	# wheel paths from the bumper you drive towards
	aids_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var pos: Vector2 = P + f * (L / 2 * (-1.0 if rev else 1.0)) + r * (W / 2 * side)
		var hd := sim.a + (PI if rev else 0.0)
		for i in 16:
			var ds := 0.5
			var nh := hd + (k * ds * (1.0 if not rev else -1.0)) * (1.0 if not rev else 1.0)
			var np := pos + G.F(hd) * ds
			var rr := G.RT(hd) * 0.06
			var a1 := G.v3(pos.x - rr.x, pos.y - rr.y, 0.06); var a2 := G.v3(pos.x + rr.x, pos.y + rr.y, 0.06)
			var b1 := G.v3(np.x - rr.x, np.y - rr.y, 0.06); var b2 := G.v3(np.x + rr.x, np.y + rr.y, 0.06)
			var cl := Color(col.r, col.g, col.b, col.a * (1.0 - i / 16.0))
			for v in [a1, b1, b2, a1, b2, a2]:
				aids_mesh.surface_set_color(cl); aids_mesh.surface_add_vertex(v)
			pos = np; hd = nh
	aids_mesh.surface_end()

# ---------------------------------------------------------------- quality + FPS
func _apply_quality(first := false) -> void:
	var qs: String = G.SET.get("quality", "auto")
	if qs != "auto":
		for i in QUALITY.size():
			if QUALITY[i].name == qs:
				q_level = i
	elif first:
		q_level = q_start
	var q: Dictionary = QUALITY[q_level]
	get_viewport().scaling_3d_scale = render_scale()
	atmos.set_fog(q.fog)
	atmos.set_shadows(q.shadow and not G.is_phone(), q.sd)

## share of the screen's pixels drawn in 3D (then stretched): the level's picture height / the screen's real height
func render_scale() -> float:
	var sh := float(DisplayServer.window_get_size().y)
	return clampf(float(QUALITY[q_level].h) / maxf(sh, 1.0), 0.3, 1.0)

func _quality_auto(dt: float) -> void:
	if G.SET.get("quality", "auto") != "auto":
		return
	q_acc.t += dt; q_acc.n += 1
	if q_acc.t >= 2.5:
		var fps: float = q_acc.n / q_acc.t
		if fps < 50.0 and q_level < QUALITY.size() - 1:
			q_level += 1; q_acc.good = 0; _apply_quality()
		elif fps > 58.0 and q_level > q_start:
			q_acc.good += 1
			if q_acc.good >= 2:
				q_level -= 1; q_acc.good = 0; _apply_quality()
		q_acc.t = 0.0; q_acc.n = 0

func _fps(delta: float) -> void:
	fps_info.t += delta; fps_info.n += 1; fps_info.slow = maxf(fps_info.slow, delta)
	if fps_info.t >= 1.0:
		fps_info.fps = roundi(fps_info.n / fps_info.t); fps_info.slowest = roundi(fps_info.slow * 1000.0)
		fps_info.t = 0.0; fps_info.n = 0; fps_info.slow = 0.0
		var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var ws := DisplayServer.window_get_size()
		ui.set_fps(G.SET.get("fps", false) and state == "play", "%d fps · slowest %d ms · %s %dp · %d draws" % [fps_info.fps, fps_info.slowest, QUALITY[q_level].name, roundi(ws.y * render_scale()), draws])

# ---------------------------------------------------------------- time, tilt, vibration
func _apply_time() -> void:
	var t: String = G.SET.get("time", "day")
	atmos.set_time(t)
	world.set_night(t == "night")

func _tilt_read() -> void:
	var acc := Input.get_accelerometer()
	if acc.length() < 1.0:
		return
	var ang := atan2(acc.y, acc.x)
	if tilt.a0 == null:
		tilt.a0 = ang
	var d := G.wrapA(ang - tilt.a0) * (-1.0 if G.SET.get("tiltInv", false) else 1.0)
	tilt.v = clampf(d / deg_to_rad(40.0), -1.0, 1.0)

func _tilt_zero() -> void:
	tilt.a0 = null

func _vibrate(ms: int) -> void:
	var v: String = G.SET.get("vib", "light")
	if v == "off":
		return
	Input.vibrate_handheld(int(ms * (0.6 if v == "light" else 1.0)))

# ---------------------------------------------------------------- input
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey:
		if state == "play" or ev.keycode == KEY_ESCAPE or ev.keycode == KEY_P:
			ctl.key_event(ev)

func _on_tap(what: String, arg) -> void:
	var sim := drive.sim
	match what:
		"shift":
			if arg == "K":
				sim.ignition(ctl.brake_held())
			else:
				sim.select_gear(arg, ctl.brake_held())
		"gearRD": sim.toggle_gear(ctl.brake_held())
		"indL": ind = 0 if ind == -1 else -1; snd.play("tick", -8.0)
		"indR": ind = 0 if ind == 1 else 1; snd.play("tick", -8.0)
		"haz": haz = not haz
		"belt":
			belt = not belt; ui.toast("Seat belt on ✓" if belt else "Seat belt off", 1.4, "good" if belt else "hint")
		"lights": beam = (beam + 1) % 3
		"cam":
			var L := ["chase", "cockpit"] if (OS.has_feature("mobile") and G.SET.get("cam") != "driver") else ["chase", "cockpit", "driver"]
			var i := L.find(G.SET.get("cam", "chase"))
			G.SET.cam = L[(i + 1) % L.size()]; G.save_settings()
		"reset":
			if state == "play":
				var c: Dictionary = drive.crumb if not drive.crumb.is_empty() else {"e": net.spawn.e, "s": net.spawn.s, "dir": net.spawn.dir}
				drive.place(c.e, c.s, float(c.e.off), c.dir, 0.0)
		"pause": _toggle_pause()
		"test":
			G.SET.fps = not G.SET.get("fps", false); test_x4 = false
			ui.toast("Test mode: FPS shown. Key F4 = x4 speed." if G.SET.fps else "Test mode off", 2.0)

func _toggle_pause() -> void:
	if state == "play":
		state = "pause"; ctl.release_all(); ui.show_pause(BUILD)
	elif state == "pause":
		state = "play"; ui.show_play(); _tilt_zero(); G.save_settings()

func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_F4 and G.SET.get("fps", false):
		test_x4 = not test_x4

func _on_action(name: String, arg) -> void:
	match name:
		"drive": _start()
		"car":
			var keys: Array = G.data["cars"]["cars"].keys()
			var i := keys.find(G.SET.get("car", "cls"))
			G.SET.car = keys[(i + int(arg) + keys.size()) % keys.size()]
			G.save_settings(); _make_car(); _menu()
		"color":
			G.SET.color = int(arg); G.save_settings()
			var cols: Array = G.data["cars"]["colors"]
			car.set_color(Color.html(cols[int(arg)]))
			if car.paint_mats.is_empty() or not car.hero:
				_make_car()
			_menu()
		"time-cycle":
			var T := ["day", "sunset", "night"]
			G.SET.time = T[(T.find(G.SET.get("time", "day")) + 1) % 3]; G.save_settings(); _apply_time(); _menu()
		"resume": _toggle_pause()
		"reset": _toggle_pause(); _on_tap("reset", null)
		"restart": _start()
		"speedtest": _bench_start()
		"menu": _menu()
		"edit":
			state = "edit"; ui.pause.visible = false; ui.edit_bar.visible = true; ctl.visible = true; ctl.editing = true
		"edit-done":
			ctl.editing = false; ui.edit_bar.visible = false; G.save_settings(); state = "pause"; ui.show_pause(BUILD)
		"btn+", "btn-":
			G.SET.btnSize = clampf(float(G.SET.get("btnSize", 1.0)) + (0.1 if name == "btn+" else -0.1), 0.6, 1.6)
		"alpha+", "alpha-":
			G.SET.btnAlpha = clampf(float(G.SET.get("btnAlpha", 0.85)) + (0.1 if name == "alpha+" else -0.1), 0.2, 1.0)
		"layout-reset":
			G.SET.layout = {}; G.SET.btnSize = 1.0; G.SET.btnAlpha = 0.85
		"set":
			var key: String = arg[0]
			G.SET[key] = arg[1]
			G.save_settings()
			match key:
				"time": _apply_time()
				"quality": _apply_quality(true)
				"snd": snd.on = arg[1]
				"tex", "carDetail":
					G.SET["_autostart"] = true
					get_tree().reload_current_scene()
				"ctl": _tilt_zero()

# ---------------------------------------------------------------- one-tap speed test (pause -> Drive -> Speed test)
## The car drives itself along fixed stretches (no input needed) while each phase is timed. Result: one line to send.
## Phases: city at your quality · city at "lowest" · city with only the roads (scenery hidden) · desert highway.
const BENCH := [["City", -1, true, 9.0], ["City lowest", 3, true, 7.0], ["Roads only", 3, false, 6.0], ["Highway", -1, true, 8.0]]
func _bench_start() -> void:
	if state == "pause":
		_toggle_pause()
	state = "bench"
	ctl.release_all(); ctl.visible = false
	var city: Dictionary = {}
	var fw: Dictionary = {}
	for e in net.edges:
		if e.type == "avenue3" and e.len > 500 and city.is_empty():
			city = e
		if e.type == "freeway":
			fw = e
	bench = {"i": -1, "t": 0.0, "res": [], "city": city, "fw": fw, "q0": q_level, "cam0": G.SET.get("cam", "chase"), "rid": get_viewport().get_viewport_rid()}
	RenderingServer.viewport_set_measure_render_time(bench.rid, true)
	G.SET.cam = "chase"
	drive.sim.ready_to_drive()
	_bench_next()

func _bench_next() -> void:
	if bench.i >= 0:
		var b: Dictionary = bench.cur
		bench.res.append("%s %d fps (slowest %d ms)" % [b.name, roundi(b.n / maxf(b.t, 0.01)), roundi(b.slow * 1000.0)])
	bench.i += 1
	if bench.i >= BENCH.size():
		_bench_end(); return
	var ph: Array = BENCH[bench.i]
	q_level = bench.q0 if int(ph[1]) < 0 else int(ph[1])
	_apply_quality()
	for nm in ["Buildings", "Palms", "Lamps", "LampPools"]:
		var nd := world.get_node_or_null(nm)
		if nd:
			nd.visible = bool(ph[2]) and (nm != "LampPools" or atmos.time == "night")
	var e: Dictionary = bench.fw if ph[0] == "Highway" else bench.city
	drive.place(e, 40.0, float(e.off), 1, 110.0 if ph[0] == "Highway" else 60.0)
	cam_a = null; cam_pos = Vector3.ZERO
	bench.cur = {"name": ph[0], "t": -0.8, "n": 0, "slow": 0.0, "dur": float(ph[3]), "cpu": 0.0, "gpu": 0.0}

func _bench_step(delta: float) -> void:
	var b: Dictionary = bench.cur
	var sim := drive.sim
	# drive straight along the road at a steady speed (kinematic: the test is about drawing, not driving)
	var f := G.F(sim.a)
	sim.x += f.x * sim.v * delta; sim.y += f.y * sim.v * delta
	drive.locate()
	b.t += delta
	if b.t > 0.0:   # skip the first 0.8 s after each jump (loading of what came into view)
		b.n += 1; b.slow = maxf(b.slow, delta)
		bench.cpu = bench.get("cpu", 0.0) + RenderingServer.viewport_get_measured_render_time_cpu(bench.rid) + prof_last_ms
		bench.gpu = bench.get("gpu", 0.0) + RenderingServer.viewport_get_measured_render_time_gpu(bench.rid)
		bench.frames = bench.get("frames", 0) + 1
	if b.t >= b.dur:
		_bench_next()

func _bench_end() -> void:
	for nm in ["Buildings", "Palms", "Lamps", "LampPools"]:
		var nd := world.get_node_or_null(nm)
		if nd:
			nd.visible = nm != "LampPools" or atmos.time == "night"
	q_level = bench.q0; _apply_quality()
	G.SET.cam = bench.cam0
	var fr := maxf(float(bench.get("frames", 1)), 1.0)
	var ws := DisplayServer.window_get_size()
	var line := "%s · CPU %.1f ms · GPU %.1f ms · screen %dx%d · load %.1f s · %s" % [" · ".join(bench.res), bench.get("cpu", 0.0) / fr, bench.get("gpu", 0.0) / fr, ws.x, ws.y, load_ms / 1000.0, BUILD]
	bench.line = line
	print("SPEEDTEST ", line)
	state = "play"; ctl.visible = true; ui.show_play()
	drive.start_at_spawn()
	ui.show_result("Speed test result — please send me this line:", line)
