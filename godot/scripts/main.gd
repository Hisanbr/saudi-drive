extends Node3D
## Road to KSA: Rukhsa — Godot main scene (G1: map, your car, controls, cameras, sound, settings; G2: rules, signs, lights,
## GPS + map, fines HUD, End drive). Loading: the menu shows at once, the city is built behind it in stages.
## The loop runs like the web game's v0.35: each frame n = ceil(frameDt / STEP) equal physics steps (each <= 1/90 s),
## so every frame shows the true state (no judder).

const BUILD := "v1.0-rc7"
const STEP := 1.0 / 90.0
const QUALITY := [   # 3D picture height in pixels (the screen's own size at most), fog / view distance, sun shadows (PC only)
	{"name": "high", "h": 1080, "fog": 700.0, "shadow": true, "sd": 90.0},
	{"name": "medium", "h": 900, "fog": 560.0, "shadow": true, "sd": 60.0},
	{"name": "low", "h": 720, "fog": 460.0, "shadow": false, "sd": 0.0},
	{"name": "lowest", "h": 540, "fog": 380.0, "shadow": false, "sd": 0.0},
	{"name": "minimum", "h": 450, "fog": 340.0, "shadow": false, "sd": 0.0},   # v0.90: auto drops here only if "lowest" still misses 50 fps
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
var q_floor := -1            # g10: lowest level worth dropping to (a drop that gained nothing is undone)
var q_start := 1
var q_ceil := -1   # #18: best level allowed again after a drop that really helped (no High <-> Medium see-saw)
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

var route: Route
var traffic: Traffic           # v0.85
var tview: TrafficView
var pilot: Pilot
var pilot_on := false
var route_pts: Array = []
var reroute_t := 0.0
var nav_marker: MeshInstance3D
var fonts := {}
var city_ms := 0
var load_parts := {}   # v0.90: ms per loading stage (shown in the speed test line)
var _slow_t := 0.0
var _shown_signs := {}
var _over_t := 0.0
var _mini_t := 0.0
# M3: the story (first playable slice): walking, rooms, lesson, mission 4
var story: Story
var sui: StoryUI
var rooms: Rooms
var walker := Walker.new()
var in_story := false
var arena: Arena          # M5: the courtyard arena (practice) + its view
var mpeds: Array = []     # M6: people crossing in a mission (figures, pooled)
var aview: ArenaView
var gview: GarageView     # M7: the learner garage (parked cars + key board)
var _refused := 0         # M7: gate refusals already shown (city key held)
var room := ""                 # "" = outdoors, "guest" / "reception" = in that room
var pause_from := "play"
var _spot := {}
var _obj_t := 0.0

func _ready() -> void:
	G.load_all()
	_nav_setup()
	if G.SET.get("cam") == "bonnet":
		G.SET.cam = "cockpit"
	_fonts()
	apply_pace(G.SET.get("pace", "auto"))
	atmos = Atmos.new(); add_child(atmos)
	cam.near = 0.3; cam.far = 760.0
	add_child(cam); cam.current = true
	snd = EngineAudio.new(); add_child(snd)
	ctl = Controls.new()
	var cl := CanvasLayer.new(); cl.layer = 4; add_child(cl); cl.add_child(ctl)
	ctl.tapped.connect(_on_tap)
	ui = UI.new(); ui.build_label = BUILD; add_child(ui)
	ui.action.connect(_on_action)
	sui = StoryUI.new(); ui.root.add_child(sui); ui.root.move_child(sui, 1)   # over the HUD, under pause + menu
	sui.obj_pressed.connect(_mission_box)
	sui.pad.act.connect(_walk_act)
	sui.pad.paused.connect(_toggle_pause)
	_cloud_setup()
	aids = MeshInstance3D.new(); aids.mesh = aids_mesh
	var am := StandardMaterial3D.new(); am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; am.vertex_color_use_as_albedo = true
	am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; am.no_depth_test = false
	aids.material_override = am; aids.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aids)
	state = "menu"
	ctl.visible = false
	ui.show_menu(str(G.car().get("name", "")), int(G.SET.get("color", 0)), G.SET.get("time", "day"))
	if gate_on() and not cloud.unlocked() or cloud.status() == "off":   # M1: password per phone (shown under the disclaimer)
		ui.show_access(cloud)
	ui.set_loading(0.05)
	# First Hour: the logo intro over the loading (the app's own runs only: tests and the screenshot harness skip it)
	if not G.testing and OS.get_cmdline_user_args().is_empty():
		intro = Intro.new(); intro.name = "Intro"; ui.root.add_child(intro)
	load_ms = Time.get_ticks_msec()
	Input.set_ignore_joypad_on_unfocused_application(false)   # chat #09: the controller keeps working if the window loses focus
	_load_guard()
	_load()

## #18 (owner: "laggy, not smooth"): Godot compiles a material's shader the first time it is DRAWN. Nothing drew the
## palace, the mall, the far palms, a traffic model, the shadow pass ... before you drove up to them, so each new
## thing on screen froze a frame or several (worst on phones). Here every material of the world, the cars and the
## palace is drawn once — tiny, right in front of the camera, behind the loading screen — for both its plain and its
## many-copies (MultiMesh) form and with shadows on, then removed. warm_count = how many (tests).
var warm_count := 0
func _warm_shaders() -> void:
	if OS.get_cmdline_user_args().has("bake") or DisplayServer.get_name() == "headless":
		return
	var seen := {}
	var root := Node3D.new(); root.name = "ShaderWarm"
	var st: Array = [self]
	var i := 0
	while not st.is_empty():
		var n: Node = st.pop_back()
		for c in n.get_children():
			st.append(c)
		if n == root or not (n is GeometryInstance3D):
			continue
		var gi := n as GeometryInstance3D
		var mesh: Mesh = null
		var multi := false
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh; multi = true
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var key := ""
		for si in mesh.get_surface_count():
			var m: Material = gi.material_override
			if m == null and n is MeshInstance3D:
				m = (n as MeshInstance3D).get_active_material(si)
			if m == null:
				m = mesh.surface_get_material(si)
			var k := "%d|%d|%s|%s" % [m.get_rid().get_id() if m else 0, (mesh as ArrayMesh).surface_get_format(si) if mesh is ArrayMesh else 0, multi, gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF]
			if not seen.has(k):
				seen[k] = true; key = k
		if key == "":
			continue
		var ab := mesh.get_aabb()
		var sc := 0.25 / maxf(0.01, maxf(ab.size.x, maxf(ab.size.y, ab.size.z)))
		var tr := Transform3D(Basis().scaled(Vector3.ONE * sc), Vector3(-0.9 + float(i % 7) * 0.3, -0.45 + float(i / 7 % 4) * 0.3, -2.5) - ab.get_center() * sc)
		var g: GeometryInstance3D
		if multi:
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
			var src: MultiMesh = (n as MultiMeshInstance3D).multimesh
			mm.use_colors = src.use_colors; mm.use_custom_data = src.use_custom_data
			mm.mesh = mesh; mm.instance_count = 1; mm.set_instance_transform(0, Transform3D())
			var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; g = mmi
		else:
			var mi := MeshInstance3D.new(); mi.mesh = mesh; g = mi
			for si in mesh.get_surface_count():
				var om := (n as MeshInstance3D).get_surface_override_material(si)
				if om:
					mi.set_surface_override_material(si, om)
		g.material_override = gi.material_override
		g.cast_shadow = gi.cast_shadow
		g.transform = tr
		root.add_child(g)
		i += 1
	warm_count = i
	if i == 0:
		root.free(); return
	cam.add_child(root)
	for f in 3:   # the frames that draw them (+ the shadow pass) — then they go
		await get_tree().process_frame
	root.queue_free()

## the city, the car and the sign pictures, built behind the menu (one stage per frame so the screen stays alive)
func _load() -> void:
	await get_tree().process_frame
	var lt := {"t": Time.get_ticks_msec()}
	var lap := func(k: String) -> void:
		var t := Time.get_ticks_msec(); load_parts[k] = t - int(lt.t); lt.t = t
	net = Net.new().build(G.map_data())
	var tex: String = G.SET.get("tex", "auto")
	if tex == "auto":
		tex = "medium" if OS.has_feature("mobile") else "high"
	lap.call("net")
	world = World.new(); world.name = "World"; add_child(world)
	var ck := cache_key(tex)
	var bv := baked_variant(tex)
	if OS.get_cmdline_user_args().has("bake"):   # g25: tests/bake.tscn — draw the city and write it into res://baked
		DirAccess.make_dir_recursive_absolute("res://baked")
		world.cache_path = "res://baked/city-%s.scn" % bv
		world.bake_dk = baked_dk()
		Signs.bake_out = true
	else:
		if ck != "":
			world.cache_try(ck)
		if world._restore == null:
			world.baked_try(bv, baked_dk())
	for st in 4:
		world.build_stage(net, tex, st)
		ui.set_loading(0.15 + 0.17 * (st + 1))
		await get_tree().process_frame
		lap.call("w%d" % st)
	route = Route.new(net)
	_make_car()
	lap.call("car")
	_make_traffic()
	lap.call("traffic")
	_setup_mirrors()
	q_start = 2 if G.is_phone() else (1 if weak_gpu() else 0)
	_apply_quality(true)
	_apply_time()
	snd.on = G.SET.get("snd", true)
	lap.call("misc")
	await world.signs.bake(self, fonts.bold, fonts.ar_bold, cache_key("signs"))
	lap.call("signs")
	_nav_marker()
	ui.setup_map(net, route)
	ui.mapper.go.connect(_on_map_go)
	ui.mapper.closed.connect(func(): if state == "map": state = "play")
	ui.mapper.clear_route.connect(func(): _route_clear())
	lap.call("map")
	_story_setup()
	await _warm_shaders()
	lap.call("warm")
	city_ms = Time.get_ticks_msec()
	_ready_done = true
	_load_done()
	_updater()
	ui.set_loading(1.0)
	if intro and is_instance_valid(intro):
		intro.ready_to_go = true
		ui.root.move_child(intro, -1)
	# g9 (owner): the game loads first, then the disclaimer pops up over the ready menu (first start or new text)
	if ui.disclaimer_needed() and not G.testing:
		ui.show_disclaimer(true)
	if G.SET.get("_autostart", false):
		G.SET.erase("_autostart"); _start()

# ---------------------------------------------------------------- chat #08: no endless loading
## A start that never finishes loading (a broken saved city after an update, the app killed while saving it, a script
## error in a loading step) used to leave the logo / loading bar up for ever. Now:
## 1. a flag file is written when loading starts and removed when it is done; if the flag is still there at the next
##    start, the last start got stuck, so the saved city and sign pictures (user://cache) are thrown away and built new;
## 2. a watchdog: if loading takes longer than LOAD_WARN seconds, a box comes up over everything with
##    "Start again fresh" (clears the saved city and restarts the game) and "Keep waiting".
const MAX_DT := 0.1          # longest frame the world is moved by (see _process)
const LOAD_FLAG := "user://loading.flag"
const LOAD_WARN := 75.0
var _load_t := 0.0
var _load_box: Control = null
var fresh_start := false     # true when this start threw the saved city away (shown in the speed line)

func _load_guard() -> void:
	# web: no flag file — deleting a file while the browser copies the game's files to its storage spoils that copy
	# (settings lost); a stuck browser game is fixed by reloading the page, and the watchdog box still comes up
	if G.testing or OS.has_feature("web"):
		return
	if FileAccess.file_exists(LOAD_FLAG):
		fresh_start = true
		clear_cache()
	var f := FileAccess.open(LOAD_FLAG, FileAccess.WRITE)
	if f:
		f.store_string(str(Time.get_unix_time_from_system())); f.close()

func _load_done() -> void:
	if FileAccess.file_exists(LOAD_FLAG):
		DirAccess.remove_absolute(LOAD_FLAG)
	if _load_box and is_instance_valid(_load_box):
		_load_box.queue_free()
	_load_box = null

## every saved city / sign picture file (they are built again at the next start)
static func clear_cache() -> void:
	if not DirAccess.dir_exists_absolute("user://cache"):
		return
	for fn in DirAccess.get_files_at("user://cache"):
		DirAccess.remove_absolute("user://cache/" + fn)

func _load_watch(delta: float) -> void:
	if G.testing or ui == null:
		return
	_load_t += minf(delta, 1.0)
	if _load_t < LOAD_WARN or (_load_box and is_instance_valid(_load_box)):
		return
	var vw := get_viewport().get_visible_rect().size
	var kk := clampf(minf(vw.y / 390.0, vw.x / 844.0), 0.7, 2.2)
	var box := Control.new(); box.name = "LoadWatch"; box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.8); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(dim)
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(cc)
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", UI.kit_panel(UI.GOLD, kk, 18))
	pc.custom_minimum_size = Vector2(minf(vw.x * 0.7, 560 * kk), 0); cc.add_child(pc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(10 * kk)); pc.add_child(vb)
	var t := Label.new(); t.text = "Loading is taking too long"; t.add_theme_font_size_override("font_size", int(18 * kk))
	t.add_theme_color_override("font_color", UI.GOLD); vb.add_child(t)
	var l := Label.new(); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = "The city is still being built (%d s). On a slow phone the first start after an update can take a while. If nothing moves, start again fresh: the saved city is cleared and built new." % int(_load_t)
	l.add_theme_font_size_override("font_size", int(13 * kk)); vb.add_child(l)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", int(10 * kk)); vb.add_child(row)
	var wait := Button.new(); wait.text = "Keep waiting"; UI.kit_btn(wait, "quiet", kk, 13.5)
	var gap := Control.new(); gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var go := Button.new(); go.text = "Start again fresh"; UI.kit_btn(go, "primary", kk, 14.5); go.custom_minimum_size = Vector2(190 * kk, 40 * kk)
	row.add_child(wait); row.add_child(gap); row.add_child(go)
	wait.pressed.connect(func():
		_load_t = 0.0   # ask again after another LOAD_WARN seconds
		box.queue_free(); _load_box = null)
	go.pressed.connect(func():
		clear_cache()
		if FileAccess.file_exists(LOAD_FLAG):
			DirAccess.remove_absolute(LOAD_FLAG)
		get_tree().change_scene_to_file("res://boot.tscn"))
	_load_box = box
	ui.root.add_child(box)
	ui.root.move_child(box, -1)

## v0.90: what the cached city / sign atlas depend on: this build (and content update), the map, textures, phone lighting
## g25: which shipped city fits this start (map, texture level, phone look) and what map data it must have been made from
func baked_variant(tex: String) -> String:
	return "%s-%s-%d" % [G.SET.get("map", "real"), tex, int(G.lite())]

func baked_dk() -> int:
	return absi(str([World.CACHE_V, JSON.stringify(G.map_data()).hash(), FileAccess.get_md5("res://data/rules.json"), FileAccess.get_md5("res://data/tuning.json"), FileAccess.get_md5("res://data/assets.json"), FileAccess.get_md5("res://data/signs.json")]).hash()) + 1

func cache_key(tex: String) -> String:
	# chat #09: the browser game keeps no saved city: an 18 MB file made the browser's storage sync fail, and then the
	# settings were lost too (the disclaimer came back every visit). The sign pictures (small) are still kept.
	if OS.has_feature("web") and tex != "signs":
		return ""
	if G.testing or OS.get_cmdline_user_args().has("nocache") or not G.SET.get("cache", true):
		return ""
	# g9 (owner: "slow first start after every update"): the key no longer holds the build number — only what the city
	# is actually made from (the scripts that build it and the data files). An update that does not touch them keeps the
	# cached city, so the game starts quickly after most updates. (World.CACHE_V: bump it to force a rebuild anyway.)
	var parts := [G.SET.get("map", "real"), tex, G.lite(), World.CACHE_V, JSON.stringify(G.map_data()).hash()]
	for f in ["res://scripts/world.gd", "res://scripts/net.gd", "res://scripts/signs.gd", "res://data/signs.json", "res://data/rules.json", "res://data/assets.json", "res://data/tuning.json"]:
		var m := FileAccess.get_md5(f) if FileAccess.file_exists(f) else ""
		if m == "" and FileAccess.file_exists(f + "c"):
			m = FileAccess.get_md5(f + "c")
		parts.append(m)
	return str(parts).md5_text().substr(0, 12)

func _fonts() -> void:
	## Arabic (Noto Sans Arabic, OFL) as a fallback of the default font: fine cards, STOP / قف, Arabic digits
	var ar: Font = load("res://fonts/NotoSansArabic-Regular.woff2")
	var arb: Font = load("res://fonts/NotoSansArabic-Bold.woff2")
	DS.install()   # g31: the menus / HUD use the design-system font; the 3D world keeps the engine font
	var base: Font = DS.orig_font if DS.orig_font else ThemeDB.fallback_font
	base.fallbacks = [ar]
	var bold := FontVariation.new(); bold.base_font = base; bold.variation_embolden = 0.9
	fonts = {"base": base, "bold": bold, "ar": ar, "ar_bold": arb}

func _make_car() -> void:
	if car:
		car.queue_free()
	var cdata := G.car()
	var cols: Array = G.data["cars"]["colors"]
	var col := Color.html(cols[clampi(int(G.SET.get("color", 0)), 0, cols.size() - 1)])
	car = PlayerCar.new(); add_child(car)
	car.setup(cdata, col, G.SET.get("carDetail", "auto"))
	var keep := drive
	if keep:
		keep.rules.save_carry()
	drive = Drive.new(net, world, cdata)
	if story:
		story.d = drive   # M5: the story (and the arena) follow a new car
	drive.rules.persist = not G.testing and not OS.get_cmdline_user_args().has("nocareer")
	drive.rules.load_carry()
	drive.rules.cleaned.connect(func(sar): ui.toast("Clean kilometre: −%d SAR off your fines" % sar, 2.2, "good"))
	drive.toast.connect(func(t, s, k): ui.toast(t, s, k))
	drive.accident.connect(func(w):
		ui.toast("Accident! " + w + ".", 2.6, "bad"); snd.play("impact", -3.0))
	drive.vib.connect(_vibrate)
	drive.sim.message.connect(func(t, s): ui.toast(t, s, "hint"))
	drive.rules.fined.connect(_on_fine)
	drive.rules.mistaken.connect(_on_mistake)
	drive.rules.gooded.connect(_on_good)
	drive.rules.bumped.connect(func(amp): drive.shake = maxf(drive.shake, 0.25 * amp); snd.play("thump", -2.0 + amp * 3.0))
	snd.queue_free(); snd = EngineAudio.new(); add_child(snd); snd.setup(cdata); snd.on = G.SET.get("snd", true)
	ctl.sim = drive.sim
	drive.crashed.connect(func(kmh):
		if not drv.is_empty():
			drv.crashes += 1
		snd.play("thump", clampf(-8.0 + kmh / 4.0, -8.0, 2.0)); snd.play("impact", clampf(-14.0 + kmh / 3.0, -14.0, -2.0))
		_vibrate(120 if kmh > 8.0 else 40))
	if traffic:
		traffic.d = drive
		drive.traffic = traffic if traffic.on else null
	ui.car_name = str(cdata.get("name", ""))
	if keep:
		drive.sim.x = keep.sim.x; drive.sim.y = keep.sim.y; drive.sim.a = keep.sim.a
	else:
		drive.start_at_spawn()

## v0.85 traffic (setting Traffic: off / light / normal / busy) and its view
func _make_traffic() -> void:
	if tview:
		tview.queue_free(); tview = null
	traffic = Traffic.new(net, world, drive, str(G.SET.get("traffic", "normal")))
	drive.traffic = traffic if traffic.on else null
	traffic.honk.connect(_on_honk)
	traffic.banner.connect(func(txt, secs): ui.toast(txt, secs, "hint"))
	tview = TrafficView.new(); tview.name = "Traffic"; add_child(tview)
	if traffic.on:
		tview.setup(traffic)
	tview.set_time(time_override if time_override != "" else str(G.SET.get("time", "day")))

func _on_honk(x: float, y: float, kind: String) -> void:
	var dd := Vector2(x - drive.sim.x, y - drive.sim.y).length()
	if dd > 160.0:
		return
	snd.play("honk_long" if kind == "crash" else ("honk_truck" if randf() < 0.25 else "honk_car"), -4.0 - dd * 0.12, randf_range(0.94, 1.06))

var menu_pick := ""   # v0.85: a locked garage slot shown in the menu
func _menu(locked_name := "", silhouette := "") -> void:
	_story_stop()
	state = "menu"
	ctl.visible = false
	ctl.release_all()
	ui.menu_locked = silhouette if locked_name != "" else ""
	if locked_name == "":
		menu_pick = ""
	ui.show_menu(("Locked · " + locked_name) if locked_name != "" else str(G.car().get("name", "")), int(G.SET.get("color", 0)), G.SET.get("time", "day"))

func _start() -> void:
	if sui:
		sui.close_card(); ui.root.move_child(sui, 1)
	if gate_on() and not cloud.unlocked():
		ui.show_access(cloud); return
	_drive_end()
	_story_stop()
	# g31 (owner #18): Free drive has its own car — the one picked in the palace garage (only cars whose key the Story
	# has earned); the Story keeps the reception's car (storyCar)
	if not G.SET.has("storyCar"):
		G.SET.storyCar = str(G.SET.get("car", "cls"))
	var fw := free_car()
	if fw != str(G.SET.get("car", "cls")):
		G.SET.car = fw; G.save_settings(); _make_car()
	ui.free_drive = true
	state = "play"
	ui.show_play()
	ctl.visible = true
	drive.start_at_spawn()
	drive.rules.clear_run()
	drive.rules.relaxed = cloud.relaxed()
	drive.rules.roam = true   # chat #10: Free drive = no fines / mistakes / buzz
	if traffic and traffic.on:
		traffic.reset_all()
	_route_clear()
	pilot_on = false; drive.sim.auto = false
	_shown_signs.clear()
	drive.sim.engine = false; drive.sim.park = true; drive.sim.sel = "P"; drive.sim.gear = 0
	belt = false; ind = 0; haz = false
	beam = 1 if G.SET.get("time", "day") == "night" else 0
	cam_a = null; cam_b = null; cam_pos = Vector3.ZERO; cam_room = -1.0
	_tilt_zero()
	ui.toast("Seat belt on, hold the brake and press START.", 4.0, "hint")
	ui.toast("Free drive: no fines here — just drive. Lessons and fines live in the Story.", 4.0, "good")
	snd.play("door", -5.0)

# ---------------------------------------------------------------- loop
var prof := {"steps": 0.0, "visuals": 0.0, "n": 0}
var prof_last_ms := 0.0
var lon_s := 0.0   # smoothed speed-up / braking feel for the cockpit eye
func _process(delta: float) -> void:
	_fps(delta)
	if not _ready_done:
		_load_watch(delta)
		return
	# chat #08 (owner: "total hang"): a long frame (city piece loading, the phone waking up, a call) must never make the
	# next frames do the missed seconds all at once — that work makes the next frame long too, and the game locks up
	# ("spiral"). The world just runs a little slower for that one frame. The speed test keeps the real frame time.
	if state != "bench":
		delta = minf(delta, MAX_DT)
	_idle_pace()
	_pad_watch()
	_nav_tick()
	if state == "map":
		_map_pad(delta)
	var t0 := Time.get_ticks_usec()
	if aview and in_story:
		aview.update(delta)
	if state == "bench":
		_bench_step(delta)
	elif state == "play":
		var d := delta * (4.0 if test_x4 else 1.0)
		var n := maxi(1, ceili(d / STEP - 1e-6))
		var dt := d / n
		for i in n:
			_step(dt)
		if traffic and traffic.on:
			traffic.update(d)
		ui.modal_card = sui != null and sui.card_open() and sui.card.has_meta("center")
		if in_story and story and state == "play":
			story.tick(d)
			if arena:
				arena.tick(d)
			_drive_guides()
			_mpeds_update()
			_obj_t -= delta
			if _obj_t <= 0.0:
				_obj_t = 0.5; sui.set_objective(story.objective())
			_quick_update()
		elif story and state == "play" and sui:   # g31: Free drive — the palace-garage shortcut when stopped in the bay
			_obj_t -= delta
			if _obj_t <= 0.0:
				_obj_t = 0.3; _quick_update()
		_gate_card()
		if world.palace and world.palace.refused != _refused:
			_refused = world.palace.refused
			if in_story:
				ui.card("mistake", "The gate stays shut", "Reception keeps your city key: pass the courtyard lesson \"%s\" first." % story._ex_title(story.hold_lesson()), null, 5.0)
	elif state == "walk":
		_walk_step(delta)
		if traffic and traffic.on and room == "":
			traffic.update(delta)
	var t1 := Time.get_ticks_usec()
	_visuals(delta)
	if tview and traffic and traffic.on:
		tview.update(delta)
	var t2 := Time.get_ticks_usec()
	prof.steps += (t1 - t0) / 1000.0; prof.visuals += (t2 - t1) / 1000.0; prof.n += 1
	prof_last_ms = (t2 - t0) / 1000.0

var steer_src := ""
var seat_from_play := false   # g24: the seat panel was opened with V while driving (Done goes back to the road)

## g24: next gear along the lever P → R → N → D → P; while rolling, gears that are not allowed (P, R) are skipped
func gear_next() -> void:
	var sim := drive.sim
	var order := ["P", "R", "N", "D"]
	var i := order.find(sim.sel)
	var moving := absf(sim.v) > 0.6
	for st in range(1, 4):
		var g: String = order[(i + st) % 4]
		if moving and (g == "P" or g == "R" or (g == "D" and sim.gear < 0)):
			continue
		if sim.select_gear(g, ctl.brake_held()):
			snd.play("gear", -8.0)
		return   # g24: "kb" / "pad" while the keyboard / stick wheel is turned or still coming back

## #23 (owner: "however sensitive i try to be the car turns too fast, i can't do micro manoeuvring, i need space"): the
## whole stick travel now covers exactly what the car can do at this speed. Before, the stick was a plain wheel angle:
## at 5 km/h the car was at its tightest circle with 15 % of the wheel, at 50 km/h past the tyres with 51 %.
## pad_kcap = the tightest bend (1/m) at full stick: the turning circle in town, `padLat` x the tyre limit at speed
static func pad_kcap(av: float, C: Dictionary) -> float:
	var km := float(C.get("steer", 1.0)) / 4.6
	var lat := float(G.tune("steer.grip", 8.5)) * float(C.get("grip", 1.0)) * float(G.tune("steer.padLat", 1.2))
	if not G.SET.get("sspd", true):
		lat *= 2.0   # "Speed steering" off: twice the bend at speed (easy to slide)
	return minf(km, lat / maxf(av * av, 0.01))

## stick / key wheel (-1..1) -> the bend the car should follow (1/m): fine near the middle, finer still at speed
static func pad_curve(w: float, av: float, C: Dictionary) -> float:
	var t := clampf(av / 16.7, 0.0, 1.0)
	var lin := lerpf(float(G.tune("steer.padLin0", 0.4)), float(G.tune("steer.padLin1", 0.2)), t)
	return (w * lin + w * w * w * (1.0 - lin)) * pad_kcap(av, C)

## ... and the wheel value CarSim needs to follow that bend (the inverse of CarSim.preview_k)
static func pad_steer(w: float, av: float, C: Dictionary) -> float:
	var a1 := maxf(av, 1.5)
	return clampf(pad_curve(w, av, C) * a1 / (CarSim.steer_gain(a1) * float(C.get("steer", 1.0))), -1.0, 1.0)

## g24: the stick / keyboard wheel moves towards `want` (-1..1) like hands on a real wheel: turning in slows with
## speed (Wheel speed), coming back / counter-steering is quicker and the wheel self-centres harder at speed (Return)
static func steer_wheel(cur: float, want: float, av: float, dt: float) -> float:
	var tgt := clampf(want, -1.0, 1.0)
	var ws := float(G.SET.get("wspd", 1.0))
	if ws >= 50.0:
		return tgt   # "Instant": the stick is the wheel
	var rin := float(G.tune("steer.padRate", 2.6)) * ws / (1.0 + av * float(G.tune("steer.padRateV", 0.035)))
	var rback := float(G.tune("steer.padRate", 2.6)) * float(G.tune("steer.padBack", 2.0)) * float(G.SET.get("kret", 1.0)) * (0.8 + av * float(G.tune("steer.padBackV", 0.012)))
	var going_back := absf(tgt) < absf(cur) or (signf(tgt) != signf(cur) and cur != 0.0)
	var rate := maxf(rback, rin) if going_back else rin
	var nv := move_toward(cur, tgt, rate * dt)
	if want == 0.0 and absf(nv) < 0.004:
		nv = 0.0
	return nv

## v0.95: soft centre for the wheel / tilt — fine steering near the middle, full lock still full lock
static func soft_centre(v: float) -> float:
	var c := float(G.tune("steer.centreSoft", 0.4))
	return v * (1.0 - c) + v * v * v * c

func _step(dt: float) -> void:
	ctl.step_keys(dt)
	var sim := drive.sim
	drive.rules.clean_tick(sim.v * dt)
	if state == "play" and not pilot_on and not drv.is_empty():
		drv.secs += dt; drv.m += absf(sim.v) * dt
	# steering (web physics(): wheel return, tilt, buttons that build up)
	if G.SET.get("ctl", "wheel") == "tilt":
		_tilt_read()
		ctl.wheel_v = tilt.v
	var digital := ctl.digital()
	var steer := 0.0
	var stick := false
	if ctl.wheel_id < 0 and G.SET.get("ctl", "wheel") != "tilt" and (digital != 0.0 or ctl.pad.steer != 0.0 or steer_src != ""):
		# g24: controller stick / keyboard / steer buttons turn a wheel with its own speed (Settings > Controller)
		if digital != 0.0:
			steer_src = "kb"
		elif ctl.pad.steer != 0.0:
			steer_src = "pad"
		var want: float = digital if digital != 0.0 else float(ctl.pad.steer)
		if float(ctl.IN.left) > 0.0 or float(ctl.IN.right) > 0.0:
			want *= float(G.SET.get("steer", 1.0))   # the phone's steer buttons keep their Sensitivity setting
		if digital != 0.0 and ctl.fine_steer():
			want *= float(G.tune("steer.fineK", 0.4))
		ctl.wheel_v = steer_wheel(ctl.wheel_v, want, absf(sim.v), dt)
		steer = pad_steer(ctl.wheel_v, absf(sim.v), sim.C)
		stick = true
		if want == 0.0 and ctl.wheel_v == 0.0:
			steer_src = ""
	else:
		if ctl.wheel_id < 0 and ctl.wheel_v != 0.0 and G.SET.get("ctl", "wheel") != "tilt":
			var k := (1.6 + absf(sim.v) * 0.2) * float(G.SET.get("ret", 1.0))
			ctl.wheel_v *= exp(-k * dt)
			if absf(ctl.wheel_v) < 0.004:
				ctl.wheel_v = 0.0
		steer = soft_centre(ctl.wheel_v) * float(G.SET.get("steer", 1.0))
	var gas := ctl.gas()
	var brk := ctl.brake()
	if pilot_on and pilot and route.on:
		var pc := pilot.step(dt)
		gas = pc.gas; brk = pc.brake; steer = pc.steer; ind = pc.ind; belt = true
	var R := drive.rules
	R.C.ind = ind; R.C.haz = haz; R.C.belt = belt; R.C.horn = ctl.hold("horn"); R.C.flash = ctl.hold("flash")
	R.C.beam = 2 if ctl.hold("flash") else beam; R.C.night = atmos.time == "night"
	sim.stick = stick and not pilot_on
	drive.step(dt, gas, brk, steer)
	if R.ind_cancel:
		R.ind_cancel = false
		if not pilot_on:
			ind = 0
	if sim.hard_brake_vib and G.SET.get("vib", "light") == "strong":
		_vibrate(35)

## #21: your headlights for shaders/nightlight.gdshaderinc (where the lamps are, which way they point, low / high beam)
var _nl_beam := -1
func _night_globals(b: int) -> void:
	var on := atmos.time == "night" and b > 0 and car != null and car.visible
	if not on:
		if _nl_beam != 0:
			_nl_beam = 0
			RenderingServer.global_shader_parameter_set("nl_right", Vector4(1, 0, 0, 0.7))
		return
	_nl_beam = b
	var bs := car.global_transform.basis
	var fw := Vector2(-bs.z.x, -bs.z.z).normalized(); var rt := Vector2(bs.x.x, bs.x.z).normalized()
	var o := car.global_position + Vector3(fw.x, 0, fw.y) * (car.size.z * 0.5 - 0.15)
	RenderingServer.global_shader_parameter_set("nl_car", Vector4(o.x, o.z, fw.x, fw.y))
	RenderingServer.global_shader_parameter_set("nl_right", Vector4(rt.x, rt.y, float(b), car.global_position.y + 0.68))

func _visuals(delta: float) -> void:
	var sim := drive.sim
	car.position = G.v3(sim.x, sim.y, drive.hz)
	car.rotation.y = -sim.a
	car.rotation.x = drive.pitch   # H1: nose up / down on a ramp
	var bl := int(Time.get_ticks_msec() / 380) % 2 == 0
	if (ind != 0 or haz) and state == "play" and bl != blink:
		snd.play("tick" if bl else "tock", -8.0)
	blink = bl
	var eff_beam := 2 if ctl.hold("flash") else beam
	car.update_visual(sim, delta if state == "play" else 0.0, eff_beam, (ind == -1 or haz) and blink, (ind == 1 or haz) and blink, atmos.time != "day")
	_night_globals(eff_beam)
	_camera(delta)
	atmos.follow(car.global_position + Vector3(0, 0, 0))
	var cabin: bool = G.SET.get("cam", "chase") != "chase"
	snd.update(sim, delta, cabin, ctl.hold("horn"), drive.sand, state == "play")
	ctl.lamps = {"ind": ind, "haz": haz, "belt": belt, "beam": beam, "blink": blink}
	if state == "play" or state == "bench":
		var road := ""
		ui.set_hud(absf(sim.v) * 3.6, sim.sel, sim.engine, int(drive.NP.lim) if not drive.NP.e.is_empty() else 0, road)
		ui.chip.visible = drive.offroad
		ui.set_fines(drive.rules.total_min(), drive.rules.total_max(), drive.rules.RUN.mistakes.size())
		ui.set_pulse(bool(G.tune("fines.pulseOn", true)) and drive.rules.total_min() > int(G.tune("fines.pulseSar", 1500)), Time.get_ticks_msec() / 1000.0)
		ui.pc = not ctl.show_touch; ui.pad_on = Controls.pad_dev() >= 0   # chat #11: PC layout (no on-screen buttons)
		ctl.gears_top = ui.status.position.y + ui.status.size.y + 8.0; ctl.gears_left = ui.status.position.x
		ui.layout_hud(ctl.right_column_x(), ctl.left_top(), ctl.rects.gears.r if ctl.rects.has("gears") else Rect2())
		_gps(delta)
		_slow_t -= delta
		if _slow_t <= 0.0:
			_slow_t = 0.25
			world.update_lights(drive.rules, Vector2(sim.x, sim.y))
			_sign_cards()
			_over_chime(0.25)
		world.update_walkers(drive.rules, Vector2(sim.x, sim.y))
		ui.dash_span = ctl.free_span()
		ui.strip_k = ctl.scale_k()
		_rearcam_update()
		ui.set_cockpit(G.SET.get("cam") == "cockpit", {"kmh": absf(sim.v) * 3.6, "rpm": sim.rpm, "red": float(G.car().sound.redline), "sel": sim.sel if sim.engine else "OFF",
			"ind": ind, "blink": blink, "beam": eff_beam, "belt": belt, "haz": haz, "park": sim.park and sim.engine,
			"lim": int(drive.NP.lim) if not drive.NP.e.is_empty() else 0})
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
	if state == "walk" or (state == "pause" and pause_from == "walk"):
		walker.apply_camera(cam)
		cam.fov = _vfov(78); cam.near = 0.1
		_cockpit_body(false)
		_wheels_visible(true)
		return
	if state == "menu":
		# the car turns slowly in front of you
		var gt := Time.get_ticks_msec() / 1000.0 * 0.35
		var a := sim.a + 2.2 + gt
		var R := float(C.len) * 1.35 + 2.2
		var off := float(C.len) * 0.32
		cam.position = G.v3(sim.x + sin(a) * R, sim.y + cos(a) * R, 1.6 + float(C.seat) * 0.35 + drive.hz)
		cam.look_at(G.v3(sim.x + cos(a) * off, sim.y - sin(a) * off, 0.7 + drive.hz))
		cam.fov = _vfov(70); cam.near = 0.3
		_cockpit_body(false)
		_wheels_visible(true)
		return
	# g5-b (owner note 12): a swipe look stays where you leave it (photos of your car's side); it goes back to the
	# centre the moment you touch the wheel / steer buttons or press a pedal
	var steer_on: bool = ctl.wheel_id >= 0 or float(ctl.IN.left) > 0.0 or float(ctl.IN.right) > 0.0 or float(ctl.pad.steer) != 0.0
	var ped_on: bool = ctl.gas() > 0.02 or ctl.brake() > 0.02
	if ((steer_on and not _steer_was) or (ped_on and not _ped_was)) and ctl._look_id < 0:
		ctl.look_target = 0.0
	_steer_was = steer_on; _ped_was = ped_on
	# quick look buttons hold the head turned; swipe look otherwise
	var q := (1 if ctl.hold("lookR") else 0) - (1 if ctl.hold("lookL") else 0)
	var target := ctl.look_target
	if ctl.hold("lookB"):   # g24: R3 / "/" held = look over your shoulder (back to the front on release)
		target = Controls.LOOK_MAX; look_q = true; q = 1
	elif q != 0:
		target = float(G.tune("view.quickLook", 1.0)) * q; look_q = true
		look_last["L" if q < 0 else "R"] = drive.t
	elif look_q:
		look_q = false
	look_yaw += (target - look_yaw) * (1.0 - exp(-(14.0 if q != 0 or ctl._look_id >= 0 else 5.0) * dt))
	var so := seat_off()
	var hfov := float(so.fov)
	# #17 (owner: "the camera zooms in and out like a hiccup"): the speed widening is smaller, starts only past 30 km/h
	# and follows slowly — a hard stop (a hit) used to pull the view 11° in within half a second
	# #18 (owner: "the car does not feel fast in the driver's eye — a still cardboard dashboard"): inside the car the
	# head rides on a spring (HeadFeel) and the view widens more with speed; Settings > View > Speed feel
	var hk := HeadFeel.level_k(str(G.SET.get("speedFeel", "normal"))) if mode != "chase" else 0.0
	head.step(dt, sim.v, sim.feel_lon, sim.feel_lat, sim.yaw_rate, hk, 11.0 if mode == "driver" else 8.0)
	var fov_w := _vfov(hfov) + (head.fov_add if hk > 0.0 else clampf((absf(sim.v) - 8.3) * 0.16, 0.0, 6.0))   # the view widens with speed (owner: a feature — keep)
	cam.fov += (fov_w - cam.fov) * (1.0 - exp(-(4.0 if hk > 0.0 else 1.2) * dt))
	# g8 (owner: "driver's eye view is messed up, Family sedan"): a model without a cabin inside (cabin: false) shows only
	# its bonnet from the driver's seat, like the cockpit view — no roof / body panels across the picture
	var no_cabin: bool = mode == "driver" and not bool(C.get("hero", {}).get("cabin", true))
	# g10 (owner: "the Family sedan's driver's eye is broken — reuse the Mercedes interior"): such a car sits you in its
	# donor's cabin (car.cabin, seat on seat): your own body + wheels are hidden there
	var donor: bool = no_cabin and car.cabin != null
	_cockpit_body(mode == "cockpit" or (no_cabin and not donor))
	if donor:
		for ch in car.body.get_children():
			ch.visible = false
	if car.cabin and car.cabin.visible != donor:
		car.cabin.visible = donor
	_wheels_visible(mode != "cockpit" and not no_cabin)
	if mode != "chase":
		cam_a = null
	if mode != "cockpit":
		cam_b = null
	# chat #12 (owner: "driver's eye very shaky"): from inside, the cabin no longer leans against your eye (the dash and
	# pillars swung round the picture); body lean is shown in the chase view only
	car.lean = mode == "chase"
	car.set_inside(mode == "driver")   # chat #12 (owner: "windscreen looks foggy"): clear glass seen from the seat
	if mode == "cockpit":
		cam.near = 0.2   # g5-b: was 0.05 — 4× the depth precision far away (traffic cars flickered on the phone)
		var r := G.RT(sim.a)
		cam_b = sim.a if cam_b == null else cam_b + G.wrapA(sim.a - cam_b) * (1.0 - exp(-16.0 * dt))
		var f := G.F(sim.a)
		var fl := G.F(cam_b + look_yaw)
		# v0.90 (owner notes 16 + 17): a steady eye on the car's centre line behind its own bonnet (per car), no body lean
		# under it; the speed-up / braking dip is smoothed so the bonnet never jitters
		lon_s += (sim.feel_lon - lon_s) * (1.0 - exp(-3.0 * dt))
		var eye: Vector3 = car.bonnet_eye if car.bonnet_eye != null else Vector3(-0.12, float(C.seat) + 0.06, -0.25)
		eye += Vector3(float(so.x), float(so.h), -float(so.f))   # chat #12: the seat setting moves this eye too
		var h := eye.y + clampf(lon_s * 0.002, -0.02, 0.02) + drive.hz
		var cx := sim.x + f.x * (-eye.z) + r.x * eye.x
		var cy := sim.y + f.y * (-eye.z) + r.y * eye.x
		var rd := head.road(Time.get_ticks_msec() / 1000.0, sim.v, hk * 0.5)   # #18: the road under the bonnet, softer
		h += rd.y
		cam.position = G.v3(cx, cy, h)
		cam.look_at(G.v3(cx + fl.x * 20.0, cy + fl.y * 20.0, h - 1.15 + tan(drive.pitch) * 20.0 + tan(deg_to_rad(float(so.tilt))) * 20.0))   # g10: ~1.5° lower: the bonnet stays in view above the HUD strip
	elif mode == "driver":
		cam.near = 0.05
		# chat #12 (owner: "the driver's eye must be VERY customizable"): seat height / fore-aft / left-right, look up-down
		# and field of view from the Driver's seat panel (saved per car)
		var sl: Vector3 = car.seat + Vector3(float(so.x), float(so.h), -float(so.f))
		# #18: the head on its spring + the road under the seat (car-local), eyes a little into the turn
		var rd := head.road(Time.get_ticks_msec() / 1000.0, sim.v, hk)
		var hp := sl + head.pos + Vector3(rd.x, rd.y, 0.0)
		cam.position = car.global_transform * hp
		var ly := look_yaw + head.yaw
		var ty := hp.y - 0.30 + tan(deg_to_rad(float(so.tilt)) + head.pitch) * 20.0
		var tgt := car.global_transform * Vector3(hp.x + sin(ly) * 20.0, ty, hp.z - cos(ly) * 20.0)
		cam.look_at(tgt)
		cam.rotate_object_local(Vector3.FORWARD, -head.roll)
	else:
		cam.near = 0.8   # g5-b: was 0.3 — the camera is metres behind the car; far depth precision ×2.7 (flicker)
		# g5-b (owner note 3): the camera no longer swings round in reverse (the reverse camera picture shows behind);
		# distance = Chase distance setting
		var back := 1.0
		# g33 (owner: "the chase view still buffers, zooms in and out a little, does not lock"): the camera is LOCKED to
		# the car — it no longer trails behind on a spring (that lag was v / 11 m: 2.5 m at 100 km/h, so the car seemed to
		# drift away when speeding up and come closer when braking). The speed widening and the tilt in turns stay (owner:
		# "those are features"). Only the heading follows a touch softly (no jerk on a twitch of the wheel).
		cam_a = sim.a if cam_a == null else cam_a + G.wrapA(sim.a - cam_a) * (1.0 - exp(-14.0 * dt))
		var fb := G.F(cam_a + look_yaw)
		var ck := float(G.SET.get("chase", 0.85))
		var dist := (float(G.tune("view.chaseBase", 4.9)) + float(C.len) * float(G.tune("view.chasePerLen", 0.42))) * ck
		dist = maxf(2.5, dist - float(so.f) * 6.0)   # chat #12b: seat panel rows move the chase camera (x6 scale)
		var sd := G.F(cam_a + look_yaw + PI / 2.0) * float(so.x) * 5.0
		var ch := (float(G.tune("view.chaseH", 2.55)) + float(C.seat) * 0.38) * (0.55 + 0.45 * ck) + float(so.h) * 6.0
		# #17 (owner: "at the start the chase camera goes behind the garage wall"): the camera never goes into or behind a
		# wall, building or gate — it comes in closer (and a little higher, to look over the roof) and eases back out
		var off2 := Vector2(-fb.x * dist * back + sd.x, -fb.y * dist * back + sd.y)
		var room := _cam_room(Vector2(sim.x, sim.y), off2, ch + drive.hz)
		if room < cam_room or cam_room < 0.0:
			cam_room = room
		else:
			cam_room += (room - cam_room) * (1.0 - exp(-2.0 * dt))
		var kk := clampf(cam_room / maxf(off2.length(), 0.1), 0.0, 1.0)
		var want := G.v3(sim.x + off2.x * kk, sim.y + off2.y * kk, ch + (1.0 - kk) * 1.1 + drive.hz - tan(drive.pitch) * dist * kk)
		cam_pos = want
		cam.position = cam_pos
		var la := 7.0 - (1.0 - kk) * 4.0   # pulled in close (higher up): look down at the car, so it stays in the picture
		cam.look_at(G.v3(sim.x + fb.x * la * back + sd.x, sim.y + fb.y * la * back + sd.y, 0.2 + drive.hz + tan(drive.pitch) * la + tan(deg_to_rad(float(so.tilt))) * la))
	# #17 (owner: "when I hit anything the whole camera shakes like crazy"): a hit is one short, soft nudge (a damped
	# wave, ~0.4 s, a few cm), not random jumps every frame for over half a second
	if drive.shake > 0.0:
		_shk_a = maxf(_shk_a * exp(-_shk_t * 9.0), drive.shake); _shk_t = 0.0; drive.shake = 0.0
	if _shk_a > 0.0:
		_shk_t += dt
		var env := exp(-_shk_t * 9.0)
		if env < 0.02:
			_shk_a = 0.0
		else:
			var amp := _shk_a * env * (0.07 if mode == "chase" else 0.018)
			cam.position += Vector3(sin(_shk_t * 31.0) * amp * 0.4, sin(_shk_t * 26.0 + 1.0) * amp, 0)
	var rv := minf(1.0, absf(sim.v) / 35.0) * (0.0 if mode == "chase" else (0.0 if hk > 0.0 else 0.0006))   # #18: HeadFeel.road inside   # chat #12: inside = a faint road feel only
	var tt := Time.get_ticks_msec() / 1000.0
	cam.position.y += sin(tt * 37.0) * rv + sin(tt * 23.7) * rv * 0.6
	cam.rotate_object_local(Vector3.FORWARD, -clampf(sim.feel_lat * float(G.tune("view.camRoll", 0.0025)) * (1.0 if mode == "chase" else 0.25), -0.03, 0.03))   # the camera tilts in turns (owner: a feature — keep)
	atmos.follow_cam(cam.global_position)
	cam.far = float(QUALITY[q_level].fog) * (1.3 if q_level == 0 and pc_fx_ok() else 1.0) + 60.0

var _steer_was := false
var head := HeadFeel.new()   # #18: driver's head on a spring (speed feel)
var _ped_was := false
var _shk_a := 0.0   # #17: camera nudge after a hit (strength 0..1) and its time
var _shk_t := 0.0
var cam_room := -1.0   # #17: how far the chase camera may stand back (walls behind you), eased

## #17: how far back (metres along off) the chase camera may stand before a wall / building / gate is in the way
## (things lower than the camera — hedges, railings, parked cars, bollards — never block it)
func _cam_room(p: Vector2, off: Vector2, cam_h: float) -> float:
	var L := off.length()
	if L < 0.01 or world == null:
		return L
	var u := off / L
	var best := L
	for s in world.solids:
		if s.get("off", false):
			continue
		if s.has("r") and float(s.r) < 0.9:   # g33: thin poles, palms, bollards never pull the camera in (the "buffering")
			continue
		var c := Vector2(s.x, s.y)
		if absf(c.x - p.x) > 60.0 or absf(c.y - p.y) > 60.0:
			continue
		if _solid_h(s) < cam_h - 0.4:
			continue
		var tt := -1.0
		if s.has("r"):
			var q := p - c
			var b := q.dot(u); var cc := q.dot(q) - float(s.r) * float(s.r)
			var disc := b * b - cc
			if disc >= 0.0:
				tt = -b - sqrt(disc)
		else:
			var a := float(s.get("a", 0.0))
			var f := G.F(a); var r := G.RT(a)
			var q2 := p - c
			var o := Vector2(q2.dot(r), q2.dot(f)); var dv := Vector2(u.dot(r), u.dot(f))
			var hx := float(s.w) / 2.0 + 0.25; var hy := float(s.d) / 2.0 + 0.25
			var t0 := -1e9; var t1 := 1e9
			var ok := true
			for i in 2:
				var oo: float = o[i]; var vv: float = dv[i]; var hh := hx if i == 0 else hy
				if absf(vv) < 1e-6:
					if absf(oo) > hh:
						ok = false
				else:
					var ta := (-hh - oo) / vv; var tb := (hh - oo) / vv
					t0 = maxf(t0, minf(ta, tb)); t1 = minf(t1, maxf(ta, tb))
			if ok and t0 <= t1 and t1 > 0.0:
				tt = maxf(t0, 0.0)
		if tt >= 0.0 and tt < best:
			best = tt
	return maxf(best - 0.3, 1.6) if best < L else L

## height of a solid for the camera (walls and buildings are tall; hedges, railings, cars, bollards low)
static func _solid_h(s: Dictionary) -> float:
	if s.has("h"):
		return float(s.h)
	var w := str(s.get("what", "wall")).to_lower()
	for lo in ["hedge", "railing", "parked car", "bollard", "planter", "fountain", "kerb"]:
		if w.contains(lo):
			return 1.5
	return 6.0

# ---------------------------------------------------------------- driver's seat (chat #12)
## per car: h = seat height (m, + up), f = forward (m), x = right (m), tilt = look up (deg), fov = field of view (deg)
const SEAT_DEF := {"h": 0.0, "f": 0.0, "x": 0.0, "tilt": 0.0, "fov": 92.0}
const SEAT_STEP := {"h": 0.02, "f": 0.03, "x": 0.02, "tilt": 1.0, "fov": 2.0}
const SEAT_MIN := {"h": -0.25, "f": -0.35, "x": -0.20, "tilt": -12.0, "fov": 66.0}
const SEAT_MAX := {"h": 0.25, "f": 0.35, "x": 0.20, "tilt": 12.0, "fov": 112.0}
## chat #12b (owner: "seat adjustment and angle setting everywhere"): one panel for every view; each view of each car
## keeps its own values (driver = the car id, as in g23-a; cockpit / chase = "car|view"). In the chase view the same
## rows move the camera: height, closer / further, left / right, look angle, field of view.
const SEAT_FOV := {"driver": 92.0, "cockpit": 86.0, "chase": 78.0}
## #17 (owner: "I customised my camera — make it the default"): his own panel values (17 Dec screenshots) are what a
## new player (and Reset) gets. Chase rows are stored /6 (height, closer) as the panel shows them x6.
## The driver's-eye seat is per car (each cabin is different): his values are for the Family sedan (Camry in the CLS cabin).
const SEAT_DEF_V := {
	"chase": {"h": -0.12, "f": 0.17, "x": 0.0, "tilt": 6.0, "fov": 102.0},
	"cockpit": {"h": -0.16, "f": 0.35, "x": 0.0, "tilt": 7.0, "fov": 84.0}}
const SEAT_DEF_CAR := {"sedan": {"h": -0.06, "f": -0.30, "x": 0.14, "tilt": 4.0, "fov": 66.0}}
func _seat_key(view: String) -> String:
	var id := str(G.SET.get("car", "cls"))
	return id if view == "driver" else id + "|" + view

func seat_off(view := "") -> Dictionary:
	if view == "":
		view = str(G.SET.get("cam", "chase"))
	var all: Dictionary = G.SET.get("seats", {})
	var mine: Dictionary = all.get(_seat_key(view), {})
	var o := SEAT_DEF.duplicate()
	o.fov = float(SEAT_FOV.get(view, 92.0))
	var dv: Dictionary = SEAT_DEF_V.get(view, {}) if view != "driver" else SEAT_DEF_CAR.get(str(G.SET.get("car", "cls")), {})
	for k in dv:
		o[k] = float(dv[k])
	for k in mine:
		if o.has(k):
			o[k] = float(mine[k])
	return o

func seat_nudge(k: String, d: int) -> void:
	if not SEAT_DEF.has(k):
		return
	var view := str(G.SET.get("cam", "chase"))
	var all: Dictionary = G.SET.get("seats", {})
	var key := _seat_key(view)
	var mine: Dictionary = all.get(key, {})
	var o := seat_off(view)
	mine[k] = snappedf(clampf(float(o[k]) + float(SEAT_STEP[k]) * d, float(SEAT_MIN[k]), float(SEAT_MAX[k])), 0.001)
	all[key] = mine; G.SET.seats = all
	ui.seat_show(seat_off(view), view)

func seat_reset() -> void:
	var view := str(G.SET.get("cam", "chase"))
	var all: Dictionary = G.SET.get("seats", {})
	all.erase(_seat_key(view)); G.SET.seats = all
	ui.seat_show(seat_off(view), view)

func seat_view(view: String) -> void:
	G.SET.cam = view
	cam_pos = Vector3.ZERO; cam_room = -1.0
	ui.seat_show(seat_off(view), view)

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

var _mir_frame := 0
func _mirrors_update() -> void:
	var mode: String = G.SET.get("cam", "chase")
	var rear_on: bool = mode != "chase" and G.SET.get("mirror", true)
	var side_on: bool = mode != "chase" and G.SET.get("sidemir", true)
	var hid: Dictionary = G.SET.get("mirHide", {})
	ui.place_mirrors(rear_on, side_on, hid)
	ctl.mirror_spots = ui.mirror_spots if state == "play" else {}
	var phone := OS.has_feature("mobile")
	_mir_frame += 1
	var sim := drive.sim
	var C := G.car()
	var spec := {"rear": [rear_on, Vector3(0, float(C.seat) + 0.15, 0.1), 0.0, 2 if phone or q_start > 0 else 1],
		"left": [side_on, Vector3(-car.size.x / 2 - 0.12, float(C.seat) - 0.1, -0.6), -0.22, 4 if phone else 2],
		"right": [side_on, Vector3(car.size.x / 2 + 0.12, float(C.seat) - 0.1, -0.6), 0.22, 4 if phone else 2]}
	for k in spec:
		var m: Dictionary = mirrors[k]
		var s: Array = spec[k]
		if not s[0] or hid.get(k, false):   # g10: a hidden mirror is not rendered
			m.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; continue
		m.n += 1
		var c: Camera3D = m.cam
		c.global_transform = car.global_transform * Transform3D(Basis(Vector3.UP, PI + float(s[2])), s[1])
		# g9: staggered — the rear on even frames, the left / right side mirrors on alternate odd frames (phone): never
		# two mirror pictures in one frame (they all landed together every 4th frame = a hitch)
		var due: bool
		if phone:
			due = (_mir_frame % 2 == 0) if k == "rear" else (_mir_frame % 4 == (1 if k == "left" else 3))
		else:
			due = m.n % int(s[3]) == 0
		m.vp.render_target_update_mode = SubViewport.UPDATE_ONCE if due else SubViewport.UPDATE_DISABLED

# ---------------------------------------------------------------- g5-b: reverse camera (owner note 3)
## a small camera on the boot lid looking back and down; its picture replaces the speed readout while the gear is R
var rearcam := {}
func _setup_rearcam() -> void:
	var phone := OS.has_feature("mobile")
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 180) if phone else Vector2i(480, 270)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var c := Camera3D.new(); c.fov = float(G.tune("view.rearCamFov", 78)); c.near = 0.12; c.far = 120.0
	vp.add_child(c)
	add_child(vp)
	rearcam = {"vp": vp, "cam": c, "n": 0}

func _rearcam_update() -> void:
	if rearcam.is_empty():
		_setup_rearcam()
	var sim := drive.sim
	var on: bool = sim.engine and sim.sel == "R" and state == "play" or (state == "bench" and sim.sel == "R")
	ui.set_rearcam(on, rearcam.vp.get_texture(), absf(sim.v) * 3.6)
	if not on:
		rearcam.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	rearcam.n += 1
	var c: Camera3D = rearcam.cam
	var pos := Vector3(0, minf(car.size.y * 0.72, 1.15), car.size.z / 2.0 + 0.04)
	c.global_transform = car.global_transform * Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.42), pos)
	var every := 2 if OS.has_feature("mobile") else 1
	rearcam.vp.render_target_update_mode = SubViewport.UPDATE_ONCE if rearcam.n % every == 0 else SubViewport.UPDATE_DISABLED

# ---------------------------------------------------------------- driving aids (web 13-aids): wheel paths + parking sensor
func _kerb_dist(p: Vector2) -> float:
	var ne := net.nearest_edge(p.x, p.y, 60.0, drive.hz)
	var nd := net.node_at(p.x, p.y, drive.hz)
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
	ui.prox.color.a = 0.0; ui.prox.visible = false   # g9: a full-screen layer costs the phone even when see-through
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
		ui.prox.color = Color(1, 0, 0, 0.18); ui.prox.visible = true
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
	# chat #11 "PC High": the top level on a desktop (not phones, not the browser) adds MSAA 4x, bloom, finer + softer
	# shadows that reach further and a longer view; auto quality drops it the moment the frame rate falls under 50
	var pc_high := q_level == 0 and pc_fx_ok()
	get_viewport().msaa_3d = Viewport.MSAA_2X if pc_high else Viewport.MSAA_DISABLED   # g31 "optimization 2": 2x (4x cost ~a quarter of the pixel fill for little gain)
	atmos.set_fx(pc_high)
	if world:
		world.set_pc_light(pc_high)
	atmos.set_fog(q.fog * (1.3 if pc_high else 1.0))
	# g30: buildings, palms and lamps have painted-in shadows (world.paint_shade): the live shadow map only has to
	# hold the cars, the palace and other near pieces, so it is kept short (sharper, and far cheaper to draw)
	atmos.set_shadows(q.shadow and not G.is_phone(), minf(q.sd * (1.6 if pc_high else 1.0), 70.0))

static func pc_fx_ok() -> bool:
	return not G.is_phone() and not OS.has_feature("web")

## frame pacing (fix list #2): "vsync" = wait for the screen (default), "free60" = no vsync + 60 fps cap,
## "adaptive" = vsync, but a late frame is shown at once. The speed test measures the city with each one.
func apply_pace(p: String) -> void:
	match p:
		"free60":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 60
		"adaptive":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE); Engine.max_fps = 0
		"cap30":   # g25: a steady 30 (every frame the same length: smoother than a jumpy 40–55; saves battery)
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED); Engine.max_fps = 30
		"cap60":   # g25: vsync, never above 60 (90 / 120 / 144 Hz screens: steady 60 instead of a jumpy 70–110)
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED); Engine.max_fps = 60
		"auto":   # #23: the default — smooth, but never a 120 / 144 Hz screen's full speed (the laptop ran hot and loud)
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED); Engine.max_fps = auto_cap(DisplayServer.screen_get_refresh_rate())
		_:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED); Engine.max_fps = 0
	_pace_fps = Engine.max_fps

## #23: every 2nd (3rd ...) picture of a fast screen: 120 Hz -> 60, 144 -> 72, 165 -> 82; 60 / 90 Hz = the screen itself (0 =
## no cap). +2 so that the wait for the screen, not the timer, sets the rhythm (even frames)
static func auto_cap(hz: float) -> int:
	var n := maxi(1, roundi(hz / 70.0))
	return 0 if n == 1 else floori(hz / n) + 2

## #23: graphics built into the processor (most office laptops) share its heat: auto quality starts at Medium there
## (900p, no MSAA / bloom, half-size shadow map) and never climbs above it; High stays a choice in Settings
static func weak_gpu(nm := "") -> bool:
	if nm == "":
		nm = RenderingServer.get_video_adapter_name()
	nm = nm.to_lower()
	if nm.contains("intel"):
		for a in ["a350", "a370", "a380", "a550", "a580", "a730", "a750", "a770", "b570", "b580"]:
			if nm.contains(a):
				return false
		return true
	return nm.contains("radeon(tm) graphics") or nm.contains("radeon graphics") or nm.contains("vega 8") or nm.contains("adreno")

## #23: menus, pause, map and cards on a PC need no 60-144 pictures a second: 30 there, full speed again on the road
const MENU_FPS := 30
var _pace_fps := 0
func _idle_pace() -> void:
	if not _ready_done or (intro and is_instance_valid(intro)) or G.testing or G.is_phone() or OS.has_feature("web"):
		return
	var still: bool = state in ["menu", "menu-opts", "pause", "map", "summary"]
	var want := MENU_FPS if still else _pace_fps
	if Engine.max_fps != want:
		Engine.max_fps = want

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
		# g10 (phone: "minimum 450p" at ~40 fps = the pixels were not the limit): each drop is tried for one window; if fewer
		# pixels gave less than +3 fps it is undone and that level becomes the floor (sharp picture, same speed)
		var tried: Dictionary = q_acc.get("tried", {})
		if not tried.is_empty():
			q_acc.tried = {}
			if fps >= float(tried.fps) + 3.0:
				# #18 (owner: "not smooth"): the drop helped, so the level above is too heavy for this machine — never climb
				# back to it this session. Before, 5 s of 59 fps climbed back, it fell under 50 again, dropped again...:
				# every switch rebuilds the 4K shadow map + MSAA = a hitch every ~10 s on a 60 Hz laptop
				q_ceil = q_level
			if fps < float(tried.fps) + 3.0:
				q_floor = int(tried.lvl); q_level = q_floor; q_acc.good = 0; _apply_quality()
				q_acc.t = 0.0; q_acc.n = 0
				return
		if fps < 50.0 and q_level < QUALITY.size() - 1 and (q_floor < 0 or q_level < q_floor):
			q_acc.tried = {"lvl": q_level, "fps": fps}
			q_level += 1; q_acc.good = 0; _apply_quality()
		elif fps > 58.0 and q_level > maxi(q_start, q_ceil):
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
var intro: Intro = null    # First Hour: the logo intro over the loading
var time_override := ""   # M8: a mission's time of day (Night Drive), "" = the player's setting

func _apply_time() -> void:
	var t: String = time_override if time_override != "" else str(G.SET.get("time", "day"))
	atmos.set_time(t)
	world.set_night(t == "night")
	var L: Dictionary = Atmos.LOOK[atmos.time]
	world.paint_shade(float(L.elev), float(L.az), atmos.time == "night", atmos.fog_far)
	CarFX.set_time(t)
	if tview:
		tview.set_time(t)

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

# ---------------------------------------------------------------- g24 menus by keyboard / controller (focus ring)
## owner: "pick up the controller and never touch the keyboard till the session ends". Godot moves the focus with the
## arrows / WASD / D-pad / left stick (ui_up ...); Enter / Space / ✕ select (ui_accept); ○ / Esc / Backspace = back.
## Every screen gets a first focus as soon as a key / button is used; while driving or walking nothing holds focus
## (so Space brakes and arrows steer instead of pressing a button).
var nav_on := false

func _nav_setup() -> void:
	var add := func(act: String, ev: InputEvent):
		if InputMap.has_action(act) and not InputMap.action_has_event(act, ev):
			InputMap.action_add_event(act, ev)
	var ja := InputEventJoypadButton.new(); ja.button_index = JOY_BUTTON_A; add.call("ui_accept", ja)
	var jb := InputEventJoypadButton.new(); jb.button_index = JOY_BUTTON_B; add.call("ui_cancel", jb)
	for pr in [["ui_up", KEY_W], ["ui_down", KEY_S], ["ui_left", KEY_A], ["ui_right", KEY_D]]:
		var k := InputEventKey.new(); k.physical_keycode = pr[1]; add.call(pr[0], k)

## is a box that needs the buttons open over the drive / walk (a question, a story card, a list)?
func _nav_modal() -> bool:
	if sui and sui.card_open():
		return true
	for n in get_tree().get_nodes_in_group("nav_modal"):
		if (n as Control).is_visible_in_tree():
			return true
	return false

func _nav_free_state() -> bool:
	return state in ["play", "walk", "edit", "bench"] and not _nav_modal()

## the topmost screen that has buttons (last drawn = on top)
func _nav_scope() -> Control:
	var tops: Array = []
	for n in get_tree().get_nodes_in_group("nav_modal"):
		if (n as Control).is_visible_in_tree():
			tops.append(n)
	if not tops.is_empty():
		return tops[-1]
	if sui and sui.card_open():
		return sui.card
	if state == "map" and ui.mapper:
		return ui.mapper
	if state == "seat" and ui.seat_bar:
		return ui.seat_bar
	var kids := ui.root.get_children()
	for i in range(kids.size() - 1, -1, -1):
		var c = kids[i]
		if c is Control and (c as Control).is_visible_in_tree() and c != sui and not _nav_buttons(c).is_empty():
			return c
	return null

static func _nav_buttons(n: Node) -> Array:
	var out: Array = []
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is Control and not (c as Control).visible:
			continue
		if c is BaseButton and (c as BaseButton).focus_mode != Control.FOCUS_NONE and not (c as BaseButton).disabled:
			out.append(c)
		var ch := c.get_children()
		for i in range(ch.size() - 1, -1, -1):
			stack.append(ch[i])
	return out

func _nav_tick() -> void:
	var vp := get_viewport()
	if vp == null or ui == null or ui.root == null:
		return
	var fo := vp.gui_get_focus_owner()
	if _nav_free_state():
		if fo != null:
			vp.gui_release_focus()
		return
	if not nav_on:
		return
	var sc := _nav_scope()
	if sc == null or not is_instance_valid(sc):
		return
	if fo != null and fo.is_visible_in_tree() and sc.is_ancestor_of(fo):
		return
	var bs := _nav_buttons(sc)
	if bs.is_empty():
		return
	var first: Control = bs[0]
	for b in bs:
		if b.has_meta("nav_first") and (b as Control).is_visible_in_tree():
			first = b; break
	if first.is_visible_in_tree():
		first.grab_focus()

## ○ / Esc / Backspace: the screen's own back / close / cancel button
func _nav_back() -> bool:
	var sc := _nav_scope()
	if sc == null:
		return false
	if sc.has_meta("nav_back_free"):
		sc.queue_free(); return true
	if state == "map" and sc == ui.mapper:
		ui.mapper._btn("close"); return true
	if state == "seat":
		_on_action("seat-done", null); return true
	var words := ["‹", "✕", "close", "back", "cancel", "done", "not now", "no", "stop", "resume", "ok", "later"]
	var bs := _nav_buttons(sc)
	for b in bs:
		if b.has_meta("nav_back"):
			(b as BaseButton).pressed.emit(); return true
	for b in bs:
		if b is Button:
			var t := (b as Button).text.strip_edges().to_lower()
			for w in words:
				if t == w or t.begins_with(w + " ") or t.begins_with(w + "  ") or (w in ["‹", "✕"] and t.begins_with(w)):
					(b as BaseButton).pressed.emit(); return true
	return false

## keys in the menus (nothing else took them): Backspace = back
func ui_nav_key(ev: InputEventKey) -> void:
	if ev.keycode == KEY_BACKSPACE:
		_nav_back()

## controller buttons in the menus: ○ back, L1 / R1 = previous / next settings tab, Options = close the menu
func _pad_menu(ev: InputEventJoypadButton) -> void:
	if not ev.pressed:
		return
	match ev.button_index:
		JOY_BUTTON_B:
			_nav_back()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if state == "map":
				ui.mapper._btn("in" if ev.button_index == JOY_BUTTON_RIGHT_SHOULDER else "out")
			elif ui.pause.visible and not _nav_modal():
				var tabs: Array = ui.tabs_row.get_children().filter(func(t): return t is BaseButton and (t as Control).visible)
				var i := -1
				for j in tabs.size():
					if tabs[j].name == ui.cur_tab:
						i = j
				if tabs.size() > 0:
					var nt: BaseButton = tabs[(i + (1 if ev.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1) + tabs.size()) % tabs.size()]
					nt.pressed.emit()
					if nav_on:
						nt.grab_focus()
		JOY_BUTTON_START:
			if state == "map":
				ui.mapper._btn("close")
			elif state == "menu-opts" or (ui.pause.visible and _nav_modal() == false and state != "pause"):
				_nav_back()

## the map: right stick moves it (the left stick / D-pad walk the list of places)
func _map_pad(delta: float) -> void:
	var d := Controls.pad_dev()
	if d < 0 or not ui.mapper.visible:
		return
	var rx := Input.get_joy_axis(d, JOY_AXIS_RIGHT_X); var ry := Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y)
	var m := Vector2(rx, ry)
	if m.length() > 0.2:
		ui.mapper.center += Vector2(m.x, -m.y) * 520.0 * delta / ui.mapper.scale_k
		ui.mapper.queue_redraw()

# ---------------------------------------------------------------- input
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventJoypadButton:   # chat #09: game controller buttons
		_pad_button(ev); return
	if ev is InputEventKey and state == "walk":
		if ev.pressed and ev.keycode in [KEY_ESCAPE, KEY_BACKSPACE] and _nav_modal():
			_nav_back()
		elif ev.pressed and ev.keycode == KEY_ESCAPE:
			_toggle_pause()
		else:
			sui.pad.key_event(ev)
		return
	if ev is InputEventKey:
		if state == "play" or ev.keycode == KEY_ESCAPE or ev.keycode == KEY_P:
			if ev.pressed and ev.keycode == KEY_ESCAPE and (_nav_modal() or not (state in ["play", "pause", "walk", "seat", "map"])):
				if _nav_back():
					return
			if state == "seat" and ev.pressed and ev.keycode in [KEY_ESCAPE, KEY_P]:
				_on_action("seat-done", null); return
			if state == "map" and ev.pressed and ev.keycode == KEY_ESCAPE:
				ui.mapper._btn("close"); return
			ctl.key_event(ev)
		elif ev.pressed and not ev.echo and ((state == "seat" and ev.keycode == KEY_V) or (state == "map" and ev.keycode == KEY_M)):
			ctl.key_event(ev)
		elif ev.pressed and not ev.echo and state == "map" and ev.keycode in [KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT]:
			ui.mapper._btn("in" if ev.keycode in [KEY_EQUAL, KEY_KP_ADD] else "out")
		elif ev.pressed and not ev.echo:
			ui_nav_key(ev)

func _on_tap(what: String, arg) -> void:
	var sim := drive.sim
	match what:
		"shift":
			if arg == "K":
				sim.ignition(ctl.brake_held())
			else:
				if sim.select_gear(arg, ctl.brake_held()):
					snd.play("gear", -8.0)
		"gearRD":
			if sim.toggle_gear(ctl.brake_held()):
				snd.play("gear", -8.0)
		"gearNext":   # g24 (owner: "the gear key should switch between all gears"): R key / △ = P → R → N → D → P
			gear_next()
		"tips":   # g24: Tab / Share — show or hide every key / button tip
			G.SET.tips = not G.SET.get("tips", true); G.save_settings()
			ui.toast("Tips shown" if G.SET.tips else "Tips hidden  (Tab / Share shows them again)", 1.6)
		"map":   # g24: M opens and closes the map
			if state == "play":
				_on_action("map-open", null)
			elif state == "map":
				ui.mapper._btn("close")
		"seat-key":   # g24: V = Seat & camera angle straight from the road (and back to the road)
			if state == "play":
				seat_from_play = true; pause_from = "play"; ctl.release_all()
				_on_action("seat", null)
			elif state == "seat":
				_on_action("seat-done", null)
		"padGear":   # chat #09: controller △ — first press from P / N / R = D, from D = R
			if sim.select_gear("R" if sim.sel == "D" else "D", ctl.brake_held()):
				snd.play("gear", -8.0)
		"indL": ind = 0 if ind == -1 else -1; snd.play("stalk", -6.0)
		"indR": ind = 0 if ind == 1 else 1; snd.play("stalk", -6.0)
		"haz": haz = not haz
		"mirror":   # g10: tap a mirror = hidden (an arrow marks it), tap the arrow = back; saved per mirror
			var h: Dictionary = G.SET.get("mirHide", {}).duplicate()
			h[arg] = not h.get(arg, false)
			G.SET.mirHide = h; G.save_settings()
			snd.play("stalk", -10.0)
		"belt":
			belt = not belt; snd.play("belt_on" if belt else "belt_off", -4.0); ui.toast("Seat belt on ✓" if belt else "Seat belt off", 1.4, "good" if belt else "hint")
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
		"autopilot":
			if route.on:
				pilot_on = not pilot_on; drive.sim.auto = pilot_on
				ui.toast("Autopilot " + ("on (test mode)" if pilot_on else "off"), 1.6)
		"test":
			G.SET.fps = not G.SET.get("fps", false); test_x4 = false
			ui.toast("Test mode: FPS shown. Key F4 = x4 speed." if G.SET.fps else "Test mode off", 2.0)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST] and drive:
		drive.rules.save_carry()
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED] and drive and not drv.is_empty():
		_drive_end(); _drive_begin()   # the phone may close the app in the background: keep what was driven so far
	if what == NOTIFICATION_APPLICATION_RESUMED and cloud:
		cloud.check_in()

func _toggle_pause() -> void:
	if state == "play" or state == "walk":
		drive.rules.save_carry()
		pause_from = state
		state = "pause"; ctl.release_all(); sui.pad.release(); ui.show_pause(G.build(BUILD)); _offer_update()
	elif state == "pause":
		if pause_from == "walk":
			state = "walk"; ui.pause.visible = false; G.save_settings()
		else:
			state = "play"; ui.show_play(); _tilt_zero(); G.save_settings()

## chat #09: controller buttons — driving: PAD_TAPS in controls.gd; walking: Cross = the action (door, talk), Options =
## pause; in the pause menu Options = back to the game
func _pad_button(ev: InputEventJoypadButton) -> void:
	if state == "play" and _nav_modal():
		_pad_menu(ev)
	elif state == "play":
		ctl.pad_button(ev)
	elif state == "walk" and _nav_modal():
		_pad_menu(ev)
	elif state == "walk":
		if ev.pressed and ev.button_index == JOY_BUTTON_START:
			_toggle_pause()
		elif ev.pressed and ev.button_index == JOY_BUTTON_A and sui.pad.action_label != "":
			sui.pad.act.emit()
	elif state == "seat" and ev.pressed and ev.button_index in [JOY_BUTTON_START, JOY_BUTTON_B]:
		_on_action("seat-done", null)
	elif state == "pause" and ev.pressed and ev.button_index == JOY_BUTTON_START and not _nav_modal():
		_toggle_pause()
	else:
		_pad_menu(ev)

var _pad_was := -1
func _pad_watch() -> void:
	var d := Controls.pad_dev()
	if d != _pad_was:
		if d >= 0:
			print("PAD connected: ", Input.get_joy_name(d), " (", Input.get_joy_guid(d), ")")
		if d >= 0 and ui:
			ui.toast("Controller: R2 / R1 gas · L2 / L1 brake · left stick steer · ✕ engine · △ gear (hold = P) · Share = tips", 4.0)
		_pad_was = d

func _input(ev: InputEvent) -> void:
	if (ev is InputEventJoypadButton and ev.pressed) or (ev is InputEventJoypadMotion and absf(ev.axis_value) > 0.5):
		Controls.active_dev = ev.device   # g21-c: a controller counts only once it is really used
		nav_on = true
	elif ev is InputEventKey and ev.pressed:
		nav_on = true
	elif (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
		nav_on = false
	if ev is InputEventKey and ev.pressed and not ev.echo and (ev.keycode == KEY_F11 or (ev.keycode == KEY_ENTER and ev.alt_pressed)) and not OS.has_feature("mobile"):
		# chat #11: full screen on / off (the Windows game starts full screen)
		var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled(); return
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_F4 and G.SET.get("fps", false):
		test_x4 = not test_x4
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_F5 and G.SET.get("fps", false):
		_on_tap("autopilot", null)

func _on_action(name: String, arg) -> void:
	match name:
		"drive": _start()
		"theory":   # chat #06: the Theory centre over the menu (no palace walk needed)
			if story == null:
				return
			if gate_on() and not cloud.unlocked():
				ui.show_access(cloud); return
			ui.root.move_child(sui, ui.root.get_child_count() - 1)
			_theory_centre()
		"story": _story_start()
		"car":
			# v0.85: locked slots (silhouettes) are shown in the cycle but can't be driven; your car stays the last real one
			var keys: Array = G.data["cars"]["cars"].keys()
			var cur: String = menu_pick if menu_pick != "" else G.SET.get("car", "cls")
			var i := keys.find(cur)
			var k2: String = keys[(i + int(arg) + keys.size()) % keys.size()]
			var cd: Dictionary = G.data["cars"]["cars"][k2]
			if cd.get("locked", false):
				menu_pick = k2
				_menu(str(cd.get("name", "")), str(cd.get("silhouette", "")))
			else:
				menu_pick = ""
				G.SET.car = k2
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
		"resume":
			if state == "menu-opts":   # g6-b: options opened from the main menu: Back returns to the menu
				ui.pause.visible = false; ui.from_menu = false; G.save_settings(); _menu()
			else:
				_toggle_pause()
		"menu-settings":
			state = "menu-opts"; ui.show_pause(G.build(BUILD), true)
		"free-garage":
			_free_garage_go()
		"about":
			ui.show_about()   # g31: the real About screen (the disclaimer is one button inside it)
		"reset": _toggle_pause(); _on_tap("reset", null)
		"restart": _story_start() if in_story else _start()
		"speedtest": _bench_start()
		"end-drive":
			# g5-b (owner note 5): the drive really ends — car stopped, engine off, summary with this drive + earlier debt
			state = "summary"; ui.pause.visible = false; ctl.visible = false; ctl.release_all()
			drive.sim.v = 0.0; drive.sim.engine = false; drive.sim.park = true; drive.sim.sel = "P"; drive.sim.gear = 0
			drive.rules.save_carry()
			_drive_end()
			ui.show_summary(drive.rules.RUN, drive.rules.total_min(), drive.rules.total_max())
		"fines-clear":
			# g5-b: until the economy (paying fines) arrives, the saved fines can be cleared by hand
			ui.ask("Clear your saved fines?", "Your saved fines (SAR %s) go back to zero. Paying fines with money comes with the economy update." % UI.sar(drive.rules.total_min()),
				"Clear", "Cancel", func():
					drive.rules.carry = {"min": 0, "max": 0}
					drive.rules.RUN.fines.clear()
					drive.rules.save_carry()
					ui.toast("Saved fines cleared", 2.0, "good"))
		"summary-close":
			state = "play"; ui.show_play(); ctl.visible = true
		"map-open":
			if state == "play":
				state = "map"; ctl.release_all()
				ui.mapper.open_at(Vector2(drive.sim.x, drive.sim.y), drive.sim.a, route_pts)
		"menu": _drive_end(); _menu(); _offer_update(); cloud.check_in()
		"update-check":
			if upd:
				upd.check(true)
		"edit":
			state = "edit"; ui.pause.visible = false; ui.edit_bar.visible = true; ctl.visible = true; ctl.editing = true
		"pause-btn":   # chat #12: the laptop layout's pause button
			if state == "play" or state == "walk":
				_toggle_pause()
		"seat":   # chat #12: the Driver's seat panel, live over the driver's eye view
			if pause_from == "walk":
				ui.toast("Sit in your car first", 2.5); return
			var sv := str(G.SET.get("cam", "chase"))
			state = "seat"; ui.pause.visible = false; ui.seat_open(seat_off(sv), sv)
		"seat-view":
			seat_view(str(arg))
		"seat-nudge":
			seat_nudge(str(arg[0]), int(arg[1]))
		"seat-reset":
			seat_reset()
		"seat-done":
			ui.seat_close(); G.save_settings()
			if seat_from_play:
				seat_from_play = false; state = "play"; ui.show_play()
			else:
				state = "pause"; ui.show_pause(G.build(BUILD))
		"edit-done":
			ctl.editing = false; ui.edit_bar.visible = false; G.save_settings(); state = "pause"; ui.show_pause(G.build(BUILD))
		"btn+", "btn-":
			G.SET.btnSize = clampf(float(G.SET.get("btnSize", 1.0)) + (0.1 if name == "btn+" else -0.1), 0.6, 1.6)
		"alpha+", "alpha-":
			G.SET.btnAlpha = clampf(float(G.SET.get("btnAlpha", 0.85)) + (0.1 if name == "alpha+" else -0.1), 0.2, 1.0)
		"dash+", "dash-":
			G.SET.dashSize = clampf(float(G.SET.get("dashSize", 1.0)) + (0.1 if name == "dash+" else -0.1), 0.6, 1.6)
		"layout-reset":
			G.SET.layout = {}; G.SET.btnSize = 1.0; G.SET.btnAlpha = 0.85; G.SET.dashSize = 1.0
		"set":
			var key: String = arg[0]
			G.SET[key] = arg[1]
			G.save_settings()
			match key:
				"time": _apply_time()
				"quality": _apply_quality(true)
				"pace": apply_pace(arg[1])
				"snd": snd.on = arg[1]
				"tex", "carDetail", "map":
					G.SET["_autostart"] = true
					get_tree().reload_current_scene()
				"ctl": _tilt_zero()
				"traffic":
					_make_traffic()
					if traffic.on and state != "menu":
						traffic.reset_all()

# ---------------------------------------------------------------- v0.90 updates (scripts/updater.gd, scripts/boot.gd)
var upd: Updater
var pending_update := ""
var told_app := ""
func _updater() -> void:
	upd = Updater.new(); upd.app_build = BUILD; add_child(upd)
	upd.info.connect(func(t): ui.show_result("Updates", t))
	upd.ready_to_apply.connect(func(b):
		pending_update = b
		if state in ["menu", "pause"]:
			_offer_update())
	upd.new_app.connect(func(url, b):
		if told_app == b or url == "":
			return
		told_app = b
		ui.ask("New app version", "Version %s needs a new app install (the engine changed). Download it from the release page; your settings and progress stay." % b,
			"Open the page", "Later", func(): OS.shell_open(url)))
	upd.new_win.connect(func(url, b):   # chat #12: Windows = a notice + the download link (no self-update)
		pending_win = [url, b]
		if state in ["menu", "pause"]:
			_offer_update())
	if G.SET.get("updates", "auto") == "auto":
		upd.check(false)

var pending_win := []
## shown only in the menu or the pause menu — never while driving
func _offer_update() -> void:
	if not pending_win.is_empty():
		var w: Array = pending_win; pending_win = []
		ui.ask("New version %s" % w[1], "A newer Minhajur Rukhsah is out (you have %s). Download the new zip, unzip it over the old one and start it again — your settings and progress stay." % G.build(BUILD),
			"Download", "Later", func(): OS.shell_open(str(w[0])))
		return
	if pending_update == "":
		return
	var b := pending_update
	pending_update = ""
	ui.ask("Update %s ready" % b, "It is downloaded and installs the next time you open the game.",
		"Close the game now", "Later", func(): G.save_settings(); get_tree().quit())

# ---------------------------------------------------------------- one-tap speed test (pause -> Drive -> Speed test)
## The car drives itself along fixed stretches (no input needed) while each phase is timed. Result: one line to send.
## v0.90 phases (g4-a showed the wall is pixels: 3D at half scale = 60 fps): city at your quality · the real play view (controls
## drawn too) · city at the new "minimum" level · 3D only / 2D only · no fog and sky · cockpit with mirrors · traffic · highway.
## 5th column: frame pacing ("" = your setting). 6th column: "ctl" controls drawn, "nohud" 3D only, "hud" 2D only, "bare" no fog/sky,
## "cockpit" cockpit camera + mirrors, "traffic" traffic around you.
const BENCH := [["City", -1, true, 8.0, "", ""], ["Play view", -1, true, 7.0, "", "ctl"], ["City minimum", 4, true, 7.0, "", "ctl"],
	["3D only", -1, true, 6.0, "", "nohud"], ["2D only", -1, true, 6.0, "", "hud"], ["No fog/sky", -1, true, 6.0, "", "bare"],
	["Cockpit + mirrors", -1, true, 7.0, "", "cockpit"], ["City + traffic", -1, true, 8.0, "", "traffic"], ["Highway", -1, true, 7.0, "", "ctl"]]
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
		if Net.fwy(e.type) and (fw.is_empty() or float(e.len) > float(fw.len)):
			fw = e
	bench = {"i": -1, "t": 0.0, "res": [], "city": city, "fw": fw, "q0": q_level, "cam0": G.SET.get("cam", "chase"), "rid": get_viewport().get_viewport_rid()}
	RenderingServer.viewport_set_measure_render_time(bench.rid, true)
	G.SET.cam = "chase"
	drive.sim.ready_to_drive()
	_bench_next()

func _bench_next() -> void:
	if bench.i >= 0:
		var b: Dictionary = bench.cur
		bench.res.append("%s %d fps (slowest %d ms)%s" % [b.name, roundi(b.n / maxf(b.t, 0.01)), roundi(b.slow * 1000.0), (" traffic %.1f ms" % (float(b.tf_ms) / maxf(b.n + 48.0, 1.0))) if b.has("tf_ms") else ""])
	bench.i += 1
	if bench.i >= BENCH.size():
		_bench_end(); return
	var ph: Array = BENCH[bench.i]
	q_level = bench.q0 if int(ph[1]) < 0 else int(ph[1])
	_bench_mode("")
	_apply_quality()
	_bench_mode(str(ph[5]))
	apply_pace(str(ph[4]) if str(ph[4]) != "" else G.SET.get("pace", "auto"))
	for nm in ["Buildings", "Palms", "Lamps", "LampPools"]:
		var nd := world.get_node_or_null(nm)
		if nd:
			nd.visible = bool(ph[2]) and (nm != "LampPools" or atmos.time == "night")
	var e: Dictionary = bench.fw if ph[0] == "Highway" else bench.city
	drive.place(e, 40.0, float(e.off), 1, 110.0 if ph[0] == "Highway" else 60.0)
	if tview:
		tview.visible = str(ph[5]) == "traffic"
		if tview.visible and traffic and traffic.on:
			traffic.reset_all()
	cam_a = null; cam_pos = Vector3.ZERO; cam_room = -1.0
	bench.cur = {"name": ph[0], "t": -0.8, "n": 0, "slow": 0.0, "dur": float(ph[3]), "cpu": 0.0, "gpu": 0.0}

## the diagnosis phases switch one part of the frame off (or back on with "")
func _bench_mode(m: String) -> void:
	var vp := get_viewport()
	vp.disable_3d = m == "hud"
	ui.hud.visible = m != "nohud"
	ctl.visible = m in ["hud", "ctl", "cockpit", "traffic"]    # the controls are drawn as in play (2D only = all the 2D a frame has)
	G.SET.cam = "cockpit" if m == "cockpit" else "chase"
	if not bench.has("env0"):
		bench.env0 = {"bg": atmos.env.background_mode, "fog": atmos.env.fog_enabled, "sh": atmos.sun.shadow_enabled}
	var e0: Dictionary = bench.env0
	if m == "bare":
		atmos.env.background_mode = Environment.BG_COLOR; atmos.env.background_color = Color(0.62, 0.72, 0.82)
		atmos.env.fog_enabled = false; atmos.sun.shadow_enabled = false; atmos.dome.visible = false
	else:
		atmos.env.background_mode = e0.bg; atmos.env.fog_enabled = e0.fog; atmos.sun.shadow_enabled = e0.sh; atmos.dome.visible = true; atmos.env.background_color = atmos.LOOK[atmos.time].hor

func _bench_step(delta: float) -> void:
	var b: Dictionary = bench.cur
	var sim := drive.sim
	# drive straight along the road at a steady speed (kinematic: the test is about drawing, not driving)
	var f := G.F(sim.a)
	sim.x += f.x * sim.v * delta; sim.y += f.y * sim.v * delta
	drive.locate()
	b.t += delta
	if tview and tview.visible and traffic and traffic.on:
		var t0 := Time.get_ticks_usec()
		traffic.update(delta)
		b.tf_ms = float(b.get("tf_ms", 0.0)) + (Time.get_ticks_usec() - t0) / 1000.0
	if b.t > 0.0:   # skip the first 0.8 s after each jump (loading of what came into view)
		b.n += 1; b.slow = maxf(b.slow, delta)
		bench.cpu = bench.get("cpu", 0.0) + RenderingServer.viewport_get_measured_render_time_cpu(bench.rid) + prof_last_ms
		bench.gpu = bench.get("gpu", 0.0) + RenderingServer.viewport_get_measured_render_time_gpu(bench.rid)
		bench.frames = bench.get("frames", 0) + 1
	if b.t >= b.dur:
		_bench_next()

func _load_parts_text() -> String:
	var o: Array = []
	for k in load_parts:
		o.append("%s %.1f" % [k, load_parts[k] / 1000.0])
	return " ".join(o)

func _hz_text() -> String:
	var hz := DisplayServer.screen_get_refresh_rate()
	return ("%d Hz" % roundi(hz)) if hz > 1.0 and hz < 1000.0 else "? Hz"

func _bench_end() -> void:
	_bench_mode("")
	if tview:
		tview.visible = true
	for nm in ["Buildings", "Palms", "Lamps", "LampPools"]:
		var nd := world.get_node_or_null(nm)
		if nd:
			nd.visible = nm != "LampPools" or atmos.time == "night"
	q_level = bench.q0; _apply_quality()
	apply_pace(G.SET.get("pace", "auto"))
	G.SET.cam = bench.cam0
	var fr := maxf(float(bench.get("frames", 1)), 1.0)
	var ws := DisplayServer.window_get_size()
	var line := "%s · CPU %.1f ms · GPU %.1f ms · screen %dx%d %s · pace %s · menu %.1f s · city %.1f s (%s) · %s" % [" · ".join(bench.res), bench.get("cpu", 0.0) / fr, bench.get("gpu", 0.0) / fr, ws.x, ws.y, _hz_text(), G.SET.get("pace", "auto"), load_ms / 1000.0, city_ms / 1000.0, _load_parts_text(), BUILD]
	bench.line = line
	print("SPEEDTEST ", line)
	state = "play"; ctl.visible = true; ui.show_play()
	drive.start_at_spawn()
	if traffic and traffic.on:
		traffic.reset_all()
	ui.show_result("Speed test result — please send me this line:", line)

# ---------------------------------------------------------------- G2: fines, mistakes, good moves
func _on_fine(rec: Dictionary) -> void:
	var key: String = rec.sign
	var tex: Texture2D = world.signs.card_tex(key) if key != "" else null
	var ar := _ar() and str(rec.get("ar", "")) != ""
	ui.card("fine", rec.ar if ar else rec.en, "", tex, 4.5, ar)
	snd.play("fine", -4.0)
	_vibrate(160)

func _on_mistake(rec: Dictionary) -> void:
	var ar := _ar() and str(rec.get("ar", "")) != ""
	ui.card("mistake", rec.ar if ar else rec.en, rec.tipAr if ar else rec.tip, null, 4.0, ar)
	snd.play("mistake", -6.0)
	_vibrate(60)

## v0.75: cards in one language (setting Card language: English default / Arabic)
func _ar() -> bool:
	return G.SET.get("cardLang", "en") == "ar"

func _on_good(text: String, ar_text := "") -> void:
	if not G.SET.get("good", true):
		return
	var ar := _ar() and ar_text != ""
	ui.card("good", "✓ " + (ar_text if ar else text), "", null, 2.4, ar)
	snd.play("good", -8.0)

## sign cards: the sign you are passing, with its name (setting: Sign cards)
func _sign_cards() -> void:
	if not G.SET.get("cards", true):
		return
	var sim := drive.sim
	var f := G.F(sim.a)
	var names: Dictionary = G.data["signs"].get("names", {})
	for i in world.signs.list.size():
		var sg: Dictionary = world.signs.list[i]
		var dv := Vector2(sg.x - sim.x, sg.y - sim.y)
		if absf(dv.x) > 40.0 or absf(dv.y) > 40.0:
			continue
		var ahead := dv.dot(f)
		if ahead < 4.0 or ahead > 32.0 or cos(float(sg.face) - sim.a) < 0.75 or _shown_signs.has(i) or absf(sim.v) < 2.0:
			continue
		_shown_signs[i] = drive.t
		var key: String = sg.key
		if key.begins_with("speed:"):
			continue    # limit signs show in the speed box
		var nv = names.get(key, "")
		var nm := ""
		var ar := ""
		if nv is Dictionary:   # signs.json names: {"en", "ar", "tr"} (fix #1: the card showed the raw JSON)
			nm = str(nv.get("en", "")); ar = str(nv.get("ar", ""))
		else:
			nm = str(nv)
		var use_ar := _ar() and ar != ""
		if nm != "":
			ui.pill(ar if use_ar else nm, world.signs.card_tex(key), 2.6, use_ar)
	for k in _shown_signs.keys():
		if drive.t - float(_shown_signs[k]) > 40.0:
			_shown_signs.erase(k)

func _over_chime(dt: float) -> void:
	if not G.SET.get("chime", true):
		return
	var lim: int = int(drive.rules.NP.get("lim", 999))
	var kmh := absf(drive.sim.v) * 3.6
	_over_t -= dt
	if lim < 999 and kmh > lim + 2 and _over_t <= 0.0:
		snd.play("over", -12.0); _over_t = 1.5

# ---------------------------------------------------------------- G2: GPS
func _route_from() -> Dictionary:
	var NP: Dictionary = drive.rules.NP
	if not NP.e.is_empty() and NP.node.is_empty():
		return {"e": NP.e, "dir": NP.dir, "s": NP.s}
	var c: Dictionary = drive.crumb if not drive.crumb.is_empty() else {"e": net.spawn.e, "s": net.spawn.s, "dir": net.spawn.dir}
	return {"e": c.e, "dir": c.dir, "s": c.s}

func _on_map_go(tgt: Dictionary, label: String) -> void:
	if in_story and story and story.phase in ["go", "home"] and not bool(story.leg().get("gps", true)):
		# a no-GPS leg (missions 4, 8, 14): read the map, but the GPS stays off
		ui.toast("No GPS on this part of the mission — read the map and find your own way.", 3.5, "hint")
		ui.mapper.visible = false; state = "play"
		return
	var from := _route_from()
	if route.go(from, tgt, label):
		_route_built(from)
		ui.toast("GPS: " + label, 2.2)
	else:
		ui.toast("No route found from here: drive onto a street and try again.", 3.0)
	ui.mapper.visible = false
	state = "play"

func _route_built(from: Dictionary) -> void:
	pilot = Pilot.new(drive, route)
	var s0: float = from.s
	if route.items.size() > 0 and route.items[0].dir != from.dir:
		s0 = from.s
	pilot.build(s0)
	route_pts = []
	for i in range(0, pilot.pts.size(), 4):
		route_pts.append(pilot.pts[i].p)
	var tp := route.spot_pos(route.target)
	nav_marker.position = G.v3(tp.x, tp.y)
	nav_marker.visible = true

func _route_clear() -> void:
	if route:
		route.clear()
	route_pts = []
	pilot_on = false
	if drive:
		drive.sim.auto = false
	if nav_marker:
		nav_marker.visible = false

func _nav_marker() -> void:
	nav_marker = MeshInstance3D.new()
	var cy := CylinderMesh.new(); cy.top_radius = 2.4; cy.bottom_radius = 2.4; cy.height = 2.2; cy.cap_top = false; cy.cap_bottom = false
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.18, 0.82, 0.48, 0.35); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	cy.material = m; nav_marker.mesh = cy; nav_marker.visible = false; nav_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(nav_marker)
	nav_marker.set_meta("y", 1.1)

const GPS_WORDS := {"L": "Turn left", "R": "Turn right", "S": "Straight on", "U": "U-turn"}   # v0.95: short, fits the top line
const TURN_WORDS := {"L": "turn left", "R": "turn right", "S": "go straight on", "U": "make a U-turn"}
func _gps(delta: float) -> void:
	var NP: Dictionary = drive.rules.NP
	var sim := drive.sim
	if nav_marker and nav_marker.visible:
		nav_marker.position.y = 1.1
	if route.on:
		var i := -1
		if not NP.e.is_empty() and NP.node.is_empty():
			i = route.index_of(NP.e, NP.dir, NP.s)
			if i < 0:
				reroute_t += delta
				if reroute_t > 0.6:
					reroute_t = 0.0
					var from := _route_from()
					if route.go(from, route.target, route.label):
						_route_built(from); ui.toast("Rerouting…", 1.4)
			else:
				reroute_t = 0.0
		if i < 0:
			i = route.get_meta("last_i", -1) if route.has_meta("last_i") else -1
		route.set_meta("last_i", i)
		var stp := route.next_step(i, NP.s)
		# v0.95 GPS card: big line = distance · what to do, small line = the street (2 clean lines)
		var dist_t := func(dd: float) -> String: return "Now" if dd < 15.0 else ("%d m" % _round_d(dd) if dd < 1000.0 else "%.1f km" % (dd / 1000.0))
		if stp.is_empty():
			ui.set_gps("free", route.label, "Follow the green line")
		elif stp.kind == "arrive":
			ui.set_gps("arrive", dist_t.call(stp.dist), "Arrive: " + route.label)
			if stp.dist < 12.0 and absf(sim.v) < 0.6:
				ui.card("good", "✓ وصلت" if _ar() else "✓ You have arrived", route.label, null, 3.0, _ar())
				snd.play("good", -6.0)
				_route_clear()
		elif stp.kind == "ring":
			# v0.95 (owner, g5-b: "turn + street crammed on one line"): top = distance + what to do, under it = the street
			ui.set_gps("ring%d" % stp.exit, dist_t.call(stp.dist) + " · Exit %d" % stp.exit, stp.name if stp.name != "" else "Roundabout")
		else:
			var what: String = GPS_WORDS.get(stp.kind, "")
			if str(stp.get("exit", "")) != "":   # H1: an expressway exit: "1.0 km · Take the exit" / "Exit 2 · Camel market road"
				ui.set_gps("R", dist_t.call(stp.dist) + " · Take the exit", str(stp.exit))
			else:
				ui.set_gps(stp.kind, dist_t.call(stp.dist) + " · " + what, stp.name)
	else:
		var nm := ""
		if not NP.node.is_empty():
			nm = str(NP.node.get("name", ""))
		elif not NP.e.is_empty():
			nm = str(NP.e.get("name", ""))
		# #17 (logic pass): on a no-GPS mission leg the card must not invite you to tap the map for a route
		var no_gps: bool = in_story and story != null and story.phase in ["go", "home"] and not bool(story.leg().get("gps", true))
		ui.set_gps("free", nm if nm != "" else "Jeddah", "No GPS on this part — read the map" if no_gps else "Tap the map for a destination")
	ui.mini_update(net, sim.x, sim.y, sim.a, route_pts, route.spot_pos(route.target) if route.on else null)   # g9: every frame, cheap

func _round_d(d: float) -> int:
	return roundi(d / 10.0) * 10 if d > 100.0 else roundi(d)

func _km(m: float) -> String:
	return "%.1f km to go" % (m / 1000.0) if m >= 1000.0 else "%d m to go" % roundi(m)

# ---------------------------------------------------------------- M1 access + learner record (scripts/cloud.gd)
var cloud: Cloud
var drv := {}   # the drive going on now: start time, seconds, metres, crashes

## the password screen is for the phone app (and a desktop run with "-- cloud"); tests and dev runs skip it
func gate_on() -> bool:
	# chat #09 (owner): the browser game is OPEN FOR ALL — no invitation, no Phone ID
	if OS.has_feature("web") or OS.has_feature("windows"):   # chat #11: the Windows download is open like the browser
		return false
	return not G.testing and (not G.version().is_empty() or OS.get_cmdline_user_args().has("cloud"))

func _cloud_setup() -> void:
	cloud = Cloud.new(); cloud.build = G.build(BUILD); add_child(cloud)
	if OS.get_cmdline_user_args().has("emu"):
		cloud.emu = "127.0.0.1"
	cloud.relaxed_changed.connect(func(on: bool):
		if drive:
			drive.rules.relaxed = on
		if state in ["play", "pause"]:
			ui.toast("Mamu switched fines %s for you." % ("off" if on else "back on"), 4.0, "good" if on else "hint"))
	cloud.licence_changed.connect(func(l: Dictionary):   # M9: Mamu's answer to the licence application
		if story == null:
			return
		var news := story.licence_from_server(l)
		if news != "":
			ui.card("good" if story.licence_state() == "approved" else "hint", "Your licence", news, null, 8.0)
			snd.play("good", -4.0)
			if sui:
				sui.set_objective(story.objective()))
	cloud.status_changed.connect(func(st: String):
		if st == "ok":
			ui.hide_access()
			_fresh_record_note()
		elif gate_on() or st == "off":
			if state == "play":
				_drive_end(); _menu()
			ui.show_access(cloud))
	if not G.testing:
		cloud.check_in()

## M1: the learner record starts fresh with the accounts — old saved fines are cleared once, with a message
func _fresh_record_note() -> void:
	var c: Dictionary = G.career()
	if G.testing or c.get("m1", false):
		return
	var had := int(c.get("debtMin", 0))
	c.m1 = true; c.debtMin = 0; c.debtMax = 0; G.save_career()
	if drive:
		drive.rules.carry = {"min": 0, "max": 0}
	if had > 0:
		ui.show_result("A fresh start", "Your learner record starts today, with your account. The old saved fines (SAR %s) are cleared." % UI.sar(had))

func _drive_begin() -> void:
	drv = {"at": int(Time.get_unix_time_from_system()), "secs": 0.0, "m": 0.0, "crashes": 0}

## the drive ends (End drive, Main menu, Drive again, the app closing): it goes into the diary and uploads when online
func _drive_end(mode := "") -> void:
	if drv.is_empty():
		_drive_begin(); return
	var d := drv
	_drive_begin()
	if d.secs < 20.0 and d.m < 50.0:   # sat in the car, nothing driven
		return
	var R := drive.rules.RUN
	var fines := []
	var sar := 0
	for f in R.fines:
		fines.append({"k": str(f.get("key", "")), "sar": int(f.get("min", 0))}); sar += int(f.get("min", 0))
	var mistakes := []
	for m in R.mistakes:
		mistakes.append(str(m.get("key", "")))
	if in_story and story:   # M7: the learner record keeps its own copy (km by road, last drives)
		story.drive_done({"secs": d.secs, "m": d.m, "fines": R.fines.size(), "mistakes": R.mistakes.size(), "sar": sar})
	cloud.add_drive({"at": d.at, "secs": int(d.secs), "km": snappedf(d.m / 1000.0, 0.01), "sar": sar, "fines": fines.slice(0, 150),
		"mistakes": mistakes.slice(0, 300), "good": int(R.get("good", 0)), "crashes": int(d.crashes), "map": str(G.SET.get("map", "real")),
		"mode": mode if mode != "" else ("relaxed" if drive.rules.relaxed else ("story" if in_story else "free")), "build": G.build(BUILD)})
	cloud.sync()

# ---------------------------------------------------------------- M3: the story — walking, rooms, lesson, mission 4
const SHORT := {"desk_guest": "Record", "desk_reception": "Talk", "relief": "Office", "out": "Go out", "out_office": "Hall",
	"guest": "Enter\nroom", "reception": "Enter", "car": "Get in", "officer": "Talk", "board": "Keys"}

func _story_setup() -> void:
	if world.palace == null or world.press == null:
		return
	rooms = Rooms.new(); rooms.name = "Rooms"; add_child(rooms)
	rooms.setup(world.palace)
	story = Story.new(drive, world.palace, world.press)
	story.route_to = func(t: Dictionary, lbl: String) -> void:
		var from := _route_from()
		if route.go(from, t, lbl):
			_route_built(from)
	story.route_off = func() -> void: _route_clear()
	story.set_time = func(t: String) -> void:
		time_override = t
		_apply_time()
	story.note.connect(func(kind: String, title: String, text: String) -> void:
		ui.card(kind, title, text, null, 6.0)
		snd.play("good" if kind == "good" else "stalk", -8.0))
	story.brief.connect(func(id: String, title: String, _text: String, btn: String) -> void:
		# #17: the briefing card — the task on the left, reward / GPS / traffic tiles and Mamu's words on the right
		var bi: Dictionary = story.brief_info
		var stats: Array = []
		stats.append(["Reward", "SAR %d" % int(bi.get("reward", 0)) if int(bi.get("reward", 0)) > 0 else "Practice", UI.K_GOOD if int(bi.get("reward", 0)) > 0 else UI.K_MUTED])
		if bool(bi.get("out", true)):
			stats.append(["GPS", "On" if bool(bi.get("gps", true)) else "Off — read the map", UI.K_TEXT if bool(bi.get("gps", true)) else Color(1.0, 0.8, 0.4)])
		else:
			stats.append(["Where", "Palace grounds", UI.K_TEXT])
		if bool(bi.get("traffic", false)):
			stats.append(["Traffic", "On" if drive.traffic != null else "Switches on", UI.K_TEXT])
		stats.append(["Goal", "No fines", UI.K_TEXT])
		sui.show_report({"eyebrow": "Mission briefing", "title": title, "text": str(bi.get("task", "")), "stats": stats,
			"quote": str(bi.get("quote", "")), "accent": StoryUI.GOLD,
			"buttons": [["Missions", func(): story.phase = ""; _reception_desk()], ["Later", func(): story.phase = ""], [btn, func():
				if bool(story.mission(id).get("traffic", false)) and drive.traffic == null:   # chat #06: no Settings detour
					G.SET.traffic = "normal"; G.save_settings(); _make_traffic()
					ui.toast("Traffic switched on (Normal) for this mission.", 3.0, "hint")
				story.start(id)]]}))
	story.result.connect(func(id: String, title: String, lines: Array, ok: bool) -> void:
		snd.play("good" if ok else "stalk", -4.0)
		# #17: the report card — what went right / wrong as a checklist, the numbers as tiles, Mamu's words apart
		var lr: Dictionary = story.last_res
		var rows: Array = []
		for ln in lines:
			var t := str(ln)
			if t == lr.get("quote", "") or t.begins_with("Reward:"):
				continue
			if t.begins_with("✓"):
				rows.append(["✓", t.substr(1).strip_edges(), UI.K_GOOD])
			elif t.begins_with("✗"):
				rows.append(["✗", t.substr(1).strip_edges(), UI.K_BAD])
			elif t.begins_with("To improve:"):
				rows.append(["→", t.substr(11).strip_edges().left(1).to_upper() + t.substr(11).strip_edges().substr(1), Color(1.0, 0.8, 0.4)])
			else:
				rows.append(["•", t, UI.K_MUTED])
		var secs := int(lr.get("secs", 0))
		var stats: Array = [] if (id == "lesson" or lr.has("lesson")) else [["Fines", str(int(lr.get("fines", 0))), UI.K_GOOD if int(lr.get("fines", 0)) == 0 else UI.K_BAD],
			["Mistakes", str(int(lr.get("mistakes", 0))), UI.K_GOOD if int(lr.get("mistakes", 0)) == 0 else Color(1.0, 0.8, 0.4)],
			["Time", "%d:%02d" % [secs / 60, secs % 60], UI.K_TEXT]]
		if int(lr.get("paid", 0)) > 0 and not stats.is_empty():
			stats.append(["Reward", "+ SAR %d" % int(lr.paid), UI.K_GOOD])
		var nm := title.substr(0, title.rfind(" — ")) if title.rfind(" — ") > 0 else title
		if id == "lesson":
			nm = "Courtyard lesson"
		sui.show_report({"eyebrow": ("Passed ✓" if ok else ("Try again" if id == "lesson" else "Not passed yet")), "title": nm, "rows": rows, "stats": stats,
			"quote": str(lr.get("quote", "")), "accent": Color(0.4, 0.95, 0.55) if ok else Color(1.0, 0.72, 0.3),
			"buttons": [["OK", Callable()]]}))
	story.record.connect(func(rec: Dictionary) -> void:
		if not G.testing:
			cloud.add_drive({"at": int(rec.at), "secs": int(rec.get("secs", 0)), "km": 0.0, "sar": 0, "fines": [], "mistakes": [],
				"good": 0, "crashes": 0, "map": "real", "mode": "%s-%s" % [rec.what, "pass" if rec.ok else "retry"], "build": G.build(BUILD)})
			cloud.sync())
	story.home.connect(func() -> void:   # chat #06: you stay in the car; the next briefing comes when the cards are read
		get_tree().create_timer(0.6).timeout.connect(func(): _after_cards(func():
			if state == "play" and in_story and story.phase == "":
				story.seated()
				sui.set_objective(story.objective()))))
	add_child(_lesson_marks())
	_arena_setup()
	gview = GarageView.new(); gview.name = "LearnerGarage"; add_child(gview)
	gview.setup(world.palace, story)
	gview.refresh(str(G.SET.get("car", "cls")))

# ---------------------------------------------------------------- M6: people crossing in a mission (simple figures)
func _mpeds_update() -> void:
	var ws: Array = story.watch.walkers() if story and story.watch else []
	if ws.is_empty() and mpeds.is_empty():
		return
	while mpeds.size() < ws.size():
		var n := Node3D.new(); n.name = "MissionWalker%d" % mpeds.size(); add_child(n)
		var cols := [Color(0.96, 0.96, 0.94), Color(0.1, 0.1, 0.12), Color(0.78, 0.74, 0.66), Color(0.25, 0.4, 0.7)]
		var b := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.radius = 0.22; cm.height = 1.35
		b.mesh = cm; b.position.y = 0.76
		var bm := StandardMaterial3D.new(); bm.albedo_color = cols[mpeds.size() % cols.size()]; G.lite_mat(bm); b.material_override = bm
		var h := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.13; sm.height = 0.26
		h.mesh = sm; h.position.y = 1.58
		var hm := StandardMaterial3D.new(); hm.albedo_color = Color(0.55, 0.38, 0.27); G.lite_mat(hm); h.material_override = hm
		n.add_child(b); n.add_child(h)
		mpeds.append(n)
	for i in mpeds.size():
		var n: Node3D = mpeds[i]
		n.visible = i < ws.size()
		if n.visible:
			var p: Vector2 = ws[i].p
			n.position = G.v3(p.x, p.y, 0.0) + Vector3(0, absf(sin(p.x * 3.0 + p.y * 3.0)) * 0.04, 0)
			n.rotation.y = -float(ws[i].a)

# ---------------------------------------------------------------- M5: the courtyard arena (practice menu at the board)
func _arena_setup() -> void:
	arena = Arena.new(story)
	story.arena = arena
	aview = ArenaView.new(); aview.name = "ArenaView"; add_child(aview)
	aview.setup(arena, world.palace, fonts.get("bold") if fonts else null)
	arena.note.connect(func(kind: String, title: String, text: String) -> void:
		ui.card(kind, title, text, null, 6.0)
		snd.play("good" if kind == "good" else "stalk", -8.0))
	arena.result.connect(func(id: String, title: String, lines: Array, ok: bool) -> void:
		snd.play("good" if ok else "stalk", -4.0)
		sui.show_card(title, "\n".join(lines), [["Again", func(): arena.begin(id)], ["Practice menu", _arena_menu], ["OK", Callable()]],
			Color(0.4, 0.95, 0.55) if ok else Color(1.0, 0.72, 0.3))
		sui.set_objective(story.objective()))
	arena.record.connect(func(rec: Dictionary) -> void:
		if not G.testing:
			cloud.add_drive({"at": int(rec.at), "secs": int(rec.get("secs", 0)), "km": 0.0, "sar": 0, "fines": [], "mistakes": [],
				"good": 0, "crashes": 0, "map": "real", "mode": "%s-%s" % [rec.what, "pass" if rec.ok else "retry"], "build": G.build(BUILD)})
			cloud.sync())
	arena.menu.connect(_arena_menu)

func _arena_menu() -> void:
	var btns: Array = []
	var bl: Array = story.board_lesson()   # M7: the city-key lesson / a relief lesson comes first
	if not bl.is_empty() and not arena.busy():
		var lid: String = bl[1]
		btns.append([bl[0], func(): _begin_practice(lid)])
	for g in arena.D.groups:
		var key: String = g.key
		btns.append([str(g.title), func(): _arena_group(key)])
	if arena.busy():
		btns.append(["Stop this exercise", func():
			arena.cancel()
			sui.set_objective(story.objective())])
	btns.append(["Close", Callable()])
	sui.show_card("Courtyard arena · practice", arena.menu_text(), btns)

## #22: start a courtyard exercise from anywhere — the gold arrow and the objective lead you to its spot
func _begin_practice(id: String) -> void:
	arena.begin(id)
	sui.set_objective(story.objective())
	if state == "walk":
		ui.card("good", "Lesson ready", "Sit in your car: the gold arrow shows where it starts.", null, 5.0)

## #22 (owner: "the mission box does not open anywhere"): tapping the objective line opens what it is about —
## the running exercise (how to do it, stop it), the held-key lesson (start it), or the mission list
func _mission_box() -> void:
	if story == null or not in_story or sui.card_open():
		return
	if arena and arena.busy():
		var x: Dictionary = arena.ex(arena.cur)
		sui.show_card(("Courtyard test · " if not arena.T.is_empty() else "Courtyard · ") + str(x.get("title", "")),
			story.objective() + "\n\n" + str(x.get("how", "")),
			[["Close", Callable()], ["Stop this exercise", func():
				arena.cancel(); sui.set_objective(story.objective())]])
		return
	if story.phase in ["", "brief"]:
		if story.phase == "brief":
			story.phase = ""
		_reception_desk()
		return
	# a mission is running: what to do now, in full
	var m := story.mission(str(story.S.get("sel", "")))
	sui.show_card(("Mission %d · %s" % [int(m.n), str(m.title)]) if not m.is_empty() else "Your mission", story.objective(), [["Close", Callable()]])

func _arena_group(key: String) -> void:
	var btns: Array = []
	for it in arena.group_list(key):
		var id: String = it[1]
		btns.append([it[0], func():
			arena.begin(id)
			sui.set_objective(story.objective())])
	btns.append(["Back", _arena_menu])
	var title := "Courtyard arena"
	for g in arena.D.groups:
		if g.key == key:
			title = "Courtyard · " + str(g.title)
	sui.show_card(title, arena.group_text(key), btns)

## courtyard lesson marks: the start box, the cone lane, the stop line (one mesh)
func _lesson_marks() -> MeshInstance3D:
	var P := world.palace
	var B := Palace.PB.new()
	var white := Color(0.95, 0.95, 0.92)
	var LS: Dictionary = story.LS
	var LX := float(LS.lx); var LINE := float(LS.lineY); var HW := float(LS.laneHw)
	# First Hour (owner): ONE yellow box in the arena (the practice board's). Mission 1 starts in a big green START zone
	# (the whole lane) and stops in a 4 m STOP zone between two white lines, with a STOP board beside it
	var zn := float(LS.get("zoneN", float(LS.boxY) + 2.8)); var zs := float(LS.get("zoneS", float(LS.boxY) - 2.8))
	# #22 (owner: "the start green box is not always in use, why is it a highlight / eyesore all the time?"): the green
	# START zone and the red STOP zone are their own mesh, shown only while lesson 1 / mission 1 is yours (_lesson_zones_vis)
	var Z := Palace.PB.new()
	var green := Color(0.16, 0.7, 0.36)
	Z.rect(P.LR(Rect2(LX - HW + 0.3, zs, (HW - 0.3) * 2.0, zn - zs)), 0.05, Color(0.1, 0.36, 0.2))
	for e in [Rect2(LX - HW + 0.3, zs, (HW - 0.3) * 2.0, 0.22), Rect2(LX - HW + 0.3, zn - 0.22, (HW - 0.3) * 2.0, 0.22),
			Rect2(LX - HW + 0.3, zs, 0.22, zn - zs), Rect2(LX + HW - 0.52, zs, 0.22, zn - zs)]:
		Z.rect(P.LR(e), 0.06, green)
	var ok_m := float(LS.lineOk)
	Z.rect(P.LR(Rect2(LX - HW, LINE - ok_m, HW * 2.0, ok_m * 2.0)), 0.05, Color(0.62, 0.12, 0.1))   # the STOP zone
	for yy in [LINE - ok_m, LINE + ok_m]:   # the two white lines stay (a plain painted stop line when not in use)
		B.rect(P.LR(Rect2(LX - HW, yy - 0.2, HW * 2.0, 0.4)), 0.06, white)
	var bpost := P.L(LX + HW + 1.4, LINE)
	B.box(Rect2(bpost.x - 0.06, bpost.y - 0.06, 0.12, 0.12), 0.0, 2.1, Color(0.5, 0.52, 0.55))
	B.box(Rect2(bpost.x - 0.55, bpost.y - 0.05, 1.1, 0.1), 2.0, 3.1, Color(0.8, 0.08, 0.08))
	var y := -50.0
	while y > LINE - 9.0:
		for sd in [-1.0, 1.0]:
			var c := P.L(LX + sd * (HW + 0.4), y)
			B.cone(c.x, c.y, 0.2, 0.0, 0.7, 8, Color(1.0, 0.42, 0.05))
			B.box(Rect2(c.x - 0.22, c.y - 0.22, 0.44, 0.44), 0.0, 0.05, Color(0.1, 0.1, 0.1))
		y -= 6.0
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED   # M5: the flat paint (start box, stop line) was culled — wound the other way
	var mi := B.mesh(m); mi.name = "LessonMarks"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 400.0
	lesson_zones = Z.mesh(m); lesson_zones.name = "LessonZones"; lesson_zones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lesson_zones.visibility_range_end = 400.0; lesson_zones.visible = false
	mi.add_child(lesson_zones)
	for t in [["STOP ZONE", P.L(LX, LINE + ok_m + 1.4), Color(1, 1, 1), true],   # (the zone's own lane label "1 · START" is the arena's)
			["STOP\nbumper\nhere", bpost + Vector2(0, 0.08), Color(1, 1, 1), false]]:
		var l := Label3D.new(); l.text = str(t[0]); l.modulate = t[2]; l.outline_size = 8
		l.font_size = 96 if t[3] else 40; l.pixel_size = 0.012 if t[3] else 0.01
		var tp: Vector2 = t[1]
		if t[3]:   # painted on the ground, read from a car facing south
			l.position = G.v3(tp.x, tp.y, 0.08); l.rotation = Vector3(-PI / 2, 0, 0); l.rotation.y = PI
		else:
			l.position = G.v3(tp.x, tp.y, 2.55); l.rotation.y = PI
		l.visibility_range_end = 160.0
		(lesson_zones if t[3] else mi).add_child(l)
	return mi

## #22: the lesson-1 zones show only while that lesson is yours (mission 1's lesson, or arena lesson 1 / test part 1)
var lesson_zones: MeshInstance3D
func _lesson_zones_vis() -> void:
	if lesson_zones == null:
		return
	var on := in_story and story != null and (story.phase in ["lesson_wait", "lesson_run"] or (arena != null and arena.cur == "start"))
	if lesson_zones.visible != on:
		lesson_zones.visible = on

## #22 (owner: tests "don't say where to go, just roam around until you get it right"): while driving, the gold arrow
## floats over the ONE place to go now — the running exercise's spot (Arena.guide), or the START zone of lesson 1
func _drive_guides() -> void:
	var tp := Vector2.INF
	if in_story and story and state == "play":
		if arena and arena.busy() and story.phase in ["", "brief"]:
			tp = arena.guide_world()
		elif story.phase == "lesson_wait" and world.palace:
			var LS: Dictionary = story.LS
			var zn := float(LS.get("zoneN", float(LS.boxY) + 2.8)); var zs := float(LS.get("zoneS", float(LS.boxY) - 2.8))
			tp = world.palace.L(float(LS.lx), (zn + zs) * 0.5)
	var b := _beacon()
	var near := tp != Vector2.INF and Vector2(drive.sim.x, drive.sim.y).distance_to(tp) < 4.5
	b.visible = tp != Vector2.INF and not near
	if b.visible:
		var bob := 0.25 * sin(Time.get_ticks_msec() * 0.004)
		b.position = G.v3(tp.x, tp.y, 4.2 + bob)
		b.rotation.y = Time.get_ticks_msec() * 0.0015
		b.scale = Vector3.ONE * 2.2
	_lesson_zones_vis()

func _story_start() -> void:
	sui.close_card()
	ui.root.move_child(sui, 1)   # back under pause + menu (the menu's theory row lifts it)
	if gate_on() and not cloud.unlocked():
		ui.show_access(cloud); return
	if story == null:
		_start(); return
	_drive_end()
	in_story = true
	story.live = true
	ui.free_drive = false
	var want := story.car_ok(str(G.SET.get("storyCar", G.SET.get("car", "cls"))))   # M7: only cars whose key you earned (else your learner car); g31: the Story's own car
	if want != str(G.SET.get("car", "cls")):
		G.SET.car = want; G.save_settings(); _make_car()
	if gview:
		gview.refresh(want)
	_route_clear()
	drive.rules.clear_run()
	drive.rules.relaxed = cloud.relaxed()
	drive.rules.roam = false
	if traffic and traffic.on:
		traffic.reset_all()
	_park_in_bay()
	story.phase = ""
	ui.show_play()
	ui.hud.visible = false; ui.map_btn.visible = false; ui.mini_hide.visible = false
	ctl.visible = false; ctl.release_all()
	state = "walk"
	sui.walking(true)
	if bool(story.S.get("key", false)):   # chat #06: straight into your car (shortcuts: Missions / Get out)
		_go_outside(Vector2(drive.sim.x, drive.sim.y) - G.RT(drive.sim.a) * 1.7, G.wrapA(drive.sim.a + PI))
		_seat()
		return
	_enter_room("guest")
	sui.set_objective(story.objective())
	if not bool(story.S.get("key", false)):
		sui.show_card("Good morning, guest", "You are staying at Qasr Hisan al-Mamu to learn driving on Jeddah's roads.\n\nWalk with the stick on the left (push it to the edge to jog), look around by dragging on the right, and use the round button at doors and desks.\n\nFirst: the reception, to get your car key. Go out through the door in front of you (EXIT), then follow the gold arrow and the map at the top right.", [["Let's go", Callable()]])

## the car waits in bay 1, engine off, in P (route + crumb set so the GPS can start from the palace)
func _park_in_bay() -> void:
	var bp := story.bay_pose()
	drive.sim.place(bp.x, bp.y, bp.a, 0.0)
	drive.sim.engine = false; drive.sim.park = true; drive.sim.sel = "P"; drive.sim.gear = 0
	drive.locate()
	var P := world.palace
	var ne := net.nearest_edge(P.L(66, 0).x, P.L(66, 0).y, 30.0)
	if not ne.is_empty():
		drive.crumb = {"e": ne.e, "s": ne.s, "dir": -1 if Net.hd(ne.e, ne.s) > 0.0 and Net.hd(ne.e, ne.s) < PI else 1}

func _story_stop() -> void:
	if not in_story:
		return
	in_story = false
	if story:
		story.live = false; story.in_car = false
		story.phase = ""
		story.M = {}
		story.watch.stop()
	for n in mpeds:
		n.visible = false
	room = ""
	if rooms:
		rooms.show_room("")
	cam.cull_mask = 0xFFFFF
	world.visible = true; car.visible = true
	if tview:
		tview.visible = true
	sui.walking(false); sui.set_objective(""); sui.close_card(); sui.set_quick([])
	if beacon:
		beacon.visible = false

func _enter_room(key: String, at: Array = []) -> void:
	room = key
	var R: Dictionary = rooms.list[key]
	rooms.show_room(key)
	cam.cull_mask = 2   # only the room's own layer (nothing of the city is drawn inside)
	world.visible = false; car.visible = false
	if tview:
		tview.visible = false
	walker.area = R.area; walker.boxes = R.boxes; walker.circles = R.circles; walker.turned = []
	walker.floor_h = float(R.floor)
	if at.is_empty():
		walker.place(R.spawn[0], R.spawn[1])
	else:
		walker.place(at[0], at[1])

func _go_outside(at: Vector2, yaw: float) -> void:
	room = ""
	rooms.show_room("")
	cam.cull_mask = 0xFFFFF
	world.visible = true; car.visible = true
	if tview:
		tview.visible = true
	var P := world.palace
	walker.area = P.areas.zone_a; walker.boxes = []; walker.circles = []; walker.floor_h = 0.0
	for s in world.solids:
		if s.get("pal", false) and not str(s.get("what", "")).contains("porch") and not s.has("sd"):   # (#22 gate leaves: not for people)
			if s.has("r"):
				walker.circles.append({"c": Vector2(s.x, s.y), "r": float(s.r)})
			else:
				walker.boxes.append(Rect2(Vector2(s.x - s.w / 2, s.y - s.d / 2), Vector2(s.w, s.d)))
	for x in [32.0, 37.0, 43.0, 48.0]:   # the portico's columns (its roof is not a wall for people)
		walker.circles.append({"c": P.L(x, 11.5), "r": 0.35})
	walker.turned = [{"c": Vector2(drive.sim.x, drive.sim.y), "a": drive.sim.a, "hl": 2.3, "hw": 0.95}]
	walker.place(at, yaw)

func _spots() -> Array:
	if room != "":
		var out: Array = []
		for s in rooms.list[room].spots:
			var q: Dictionary = s.duplicate()
			q.short = SHORT.get("%s_%s" % [s.id, room], SHORT.get(s.id, "Use"))
			out.append(q)
		return out
	var P := world.palace
	var sp: Array = [{"id": "guest", "p": P.L(92, 20.9), "r": 2.0, "short": SHORT.guest},
		{"id": "reception", "p": P.L(40, 12.9), "r": 2.2, "short": SHORT.reception}]
	if bool(story.S.get("key", false)):
		var door := Vector2(drive.sim.x, drive.sim.y) - G.RT(drive.sim.a) * 1.35   # the driver's door (left side)
		sp.append({"id": "car", "p": door, "r": 1.8, "short": SHORT.car})
		if gview:
			sp.append({"id": "board", "p": gview.board_spot(), "r": 1.8, "short": SHORT.board})
	return sp

func _walk_step(delta: float) -> void:
	# chat #09: controller on foot — left stick walks (pushed hard = jog), right stick looks round
	ctl.read_pad()
	var mv: Vector2 = sui.pad.move
	var lk: Vector2 = sui.pad.take_look()
	if ctl.pad.dev >= 0:
		var ps := Vector2(ctl.pad.lx, -ctl.pad.ly)
		if ps != Vector2.ZERO:
			mv = ps.limit_length(1.0)
		lk += Vector2(ctl.pad.rx, -ctl.pad.ry) * 2.6 * delta
	walker.step(delta, mv, lk)
	sui.pad.set_jog(walker.jogging)
	_walk_guides(delta)
	_quick_update()
	_spot = walker.spot_ahead(_spots())
	sui.pad.set_action("" if sui.card_open() else str(_spot.get("short", "")))
	_obj_t -= delta
	if _obj_t <= 0.0:
		_obj_t = 0.5; sui.set_objective(story.objective())

# ---------------------------------------------------------------- First Hour: where to go next while walking
## the next place to walk to: {p (world), label, h (beacon height)}; in a room its door, unless the room itself is it
func _walk_target() -> Dictionary:
	var P := world.palace
	var key := bool(story.S.get("key", false))
	var car_p := Vector2(drive.sim.x, drive.sim.y)
	match room:
		"guest": return {"p": P.L(92, 23.2), "label": "Door · go outside", "h": 2.05}
		"reception":
			if not key or story.desk_due():
				return {"p": P.L(40, 26.3), "label": "Reception desk", "h": 2.9}
			return {"p": P.L(40, 15.0), "label": "Door · your car is in bay 1", "h": 2.05}
		"office": return {"p": P.L(58.5, 19.3), "label": "Door · back to the reception", "h": 2.05}
	if not key:
		return {"p": P.L(40, 12.6), "label": "Reception (get your key)", "h": 3.4}
	if story.desk_due():   # M9: the theory test / the licence are at the reception desk
		return {"p": P.L(40, 12.6), "label": "Reception desk", "h": 3.4}
	return {"p": car_p, "label": "Your car · bay 1", "h": 2.6}

var beacon: Node3D
var _pmap_ready := false
func _beacon() -> Node3D:
	if beacon == null:
		beacon = Node3D.new(); beacon.name = "WalkBeacon"; add_child(beacon)
		var m := StandardMaterial3D.new(); m.albedo_color = Color(1.0, 0.78, 0.2); m.emission_enabled = true
		m.emission = Color(1.0, 0.7, 0.15); m.emission_energy_multiplier = 0.8; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var cone := MeshInstance3D.new(); var cm := CylinderMesh.new()
		cm.top_radius = 0.42; cm.bottom_radius = 0.0; cm.height = 0.75; cm.radial_segments = 4   # a gold arrow pointing down
		cone.mesh = cm; cone.material_override = m; cone.layers = 3
		var shaft := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(0.24, 0.5, 0.24)
		shaft.mesh = sm; shaft.position.y = 0.6; shaft.material_override = m; shaft.layers = 3
		beacon.add_child(cone); beacon.add_child(shaft)
	return beacon

func _pmap_fill() -> void:
	var pm := sui.palace_map()
	var P := world.palace
	var za: Rect2 = P.areas.zone_a
	pm.shapes = []
	for s2 in world.solids:
		if s2.get("pal", false) and not s2.has("r") and not s2.get("garage", false) and float(s2.w) * float(s2.d) > 6.0:
			pm.shapes.append(Rect2(Vector2(s2.x - s2.w / 2, s2.y - s2.d / 2), Vector2(s2.w, s2.d)))
	pm.roads = []
	for e in net.edges:
		var a: Vector2 = Net.at(e, 0.0); var b: Vector2 = Net.at(e, float(e.len))
		if not (za.grow(60).has_point(a) or za.grow(60).has_point(b)):
			continue
		var pts := PackedVector2Array()
		var s3 := 0.0
		while s3 < float(e.len):
			pts.append(Net.at(e, s3)); s3 += 8.0
		pts.append(b)
		pm.roads.append(pts)
	pm.labels = [["Reception", P.L(40, 23)], ["Guest house", P.L(92, 26.5)], ["Garage", P.L(40, -22)],
		["Bay 1", P.L(25, -31)], ["Arena", P.L(110, -70)], ["Gate", P.L(4, 4)]]
	_pmap_ready = true

func _walk_guides(_dt: float) -> void:
	var tg := _walk_target()
	var b := _beacon()
	var bob := 0.18 * sin(Time.get_ticks_msec() * 0.004)
	var tp: Vector2 = tg.p
	b.visible = state == "walk" and not sui.card_open()
	b.scale = Vector3.ONE
	b.position = G.v3(tp.x, tp.y, float(tg.h) + bob)
	b.rotation.y = Time.get_ticks_msec() * 0.0015
	if room == "":
		if not _pmap_ready:
			_pmap_fill()
		var pm := sui.palace_map()
		pm.me = walker.pos(); pm.yaw = walker.yaw; pm.target = tp; pm.target_lbl = str(tg.label)
		sui.palace_map_show(true, "▸ " + str(tg.label))
	else:
		sui.palace_map_show(false)

func _walk_act() -> void:
	if _spot.is_empty() or sui.card_open():
		return
	snd.play("stalk", -8.0)
	match str(_spot.id):
		"guest": sui.fade_through(func(): _enter_room("guest"))
		"reception": sui.fade_through(func(): _enter_room("reception"))
		"out":
			var R: Dictionary = rooms.list[room]
			if R.has("back"):   # M7: the office leads back into the reception hall
				var bk: String = R.back; var ba: Array = R.back_at
				sui.fade_through(func(): _enter_room(bk, ba))
			else:
				var ex: Array = R.exit
				sui.fade_through(func(): _go_outside(ex[0], ex[1]))
		"car": sui.fade_through(_seat)
		"relief": sui.fade_through(func(): _enter_room("office"))
		"officer": _office_card()
		"board": _garage_card()
		"desk":
			if room == "guest":
				sui.show_book("Learner record", story.record_book())
			else:
				_reception_desk()

## First Hour (owner): the reception means something now — the receptionist says what to do next, hands over keys
## ("Key acquired" pop-up) and shows the missions as cards you tap to choose
func _reception_desk() -> void:
	var r := story.desk()
	var pops: Array = []
	if r.get("key", false):
		pops.append(["Key acquired", "Your learner car · waiting in bay 1"])
	for kn in r.get("keys_new", []):
		pops.append(["Key acquired", "%s · on the garage key board" % str(kn)])
	for i in pops.size():
		var pp: Array = pops[i]
		get_tree().create_timer(0.25 + 3.4 * i).timeout.connect(func():
			sui.key_popup(str(pp[0]), str(pp[1]))
			snd.play("good", -4.0))
	if (r.get("items", []) as Array).is_empty() or str(r.title).contains("held"):
		# #22 (owner: "the city key hold mission should be startable anywhere, then guide me to the spot"): start the
		# lesson right here; the gold arrow then leads to the courtyard and its start spot
		var bl: Array = story.board_lesson()
		var btns: Array = [["Close", Callable()]]
		if not bl.is_empty() and arena and not arena.busy():
			var lid: String = bl[1]
			btns.append(["Start the lesson now", func(): _begin_practice(lid)])
		sui.show_card(str(r.title), str(r.text).replace("stop at the board just inside the arena gate", "start it here, then follow the gold arrow"), btns)
	else:
		var acts := {}
		for a in G.data.missions.get("acts", []):
			acts[int(a.n)] = str(a.title)
		sui.show_missions(str(r.title), str(r.get("intro", "")), r.items, acts, func(id: String):
			var mm0 := story.mission(id)
			if str(mm0.get("kind", "")) == "licence":   # M9: the licence is made here at the desk
				story.choose(id); _licence_card(); return
			if bool(mm0.get("theory", false)) and story.theory_due():   # M9: the theory test, here at the desk
				story.choose(id); _theory_start(); return
			story.choose(id)
			sui.set_objective(story.objective())
			if state == "play" and in_story:   # chat #06: picked from the car — its briefing right away
				story.phase = ""; story.seated(); return
			var m := story.mission(id)
			ui.card("good", "Mission %d chosen" % int(m.n), "%s — it starts when you sit in your car (bay 1)." % str(m.title), null, 4.0))
	sui.set_objective(story.objective())

# ---------------------------------------------------------------- M9: the theory test and the licence (reception desk)
var _thq: Array = []   # the questions of the test going on
var _tha: Array = []   # the answers so far

## a sign picture for a question: the atlas cell if the city has that sign, else the drawing (no text on it)
func _quiz_tex(key: String) -> Texture2D:
	if key == "" or world == null:
		return null
	if world.signs.cells.has(key) and world.signs.tex:
		return world.signs.card_tex(key)
	var sv: Dictionary = world.signs.svg_of(key)
	var img := Image.new()
	if str(sv.get("svg", "")) == "" or img.load_svg_from_string(str(sv.svg), 1.28) != OK:
		return null
	return ImageTexture.create_from_image(img)

## chat #07: the picture of a question — a drawn road situation (q.pic) or the sign
func _quiz_pic(q: Dictionary, small := false):
	var pk := str(q.get("pic", ""))
	if pk != "" and SitPic.has_pic(pk):
		var sp := SitPic.make(pk)
		if small:
			sp.custom_minimum_size = Vector2(150, 108) * sui.k
		return sp
	var tex := _quiz_tex(str(q.get("sign", "")))
	if small and tex:
		var tr := TextureRect.new(); tr.texture = tex; tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; tr.custom_minimum_size = Vector2(62, 62) * sui.k
		return tr
	return tex

## signs the test may show: in the atlas, or drawings with no text on them (Godot's SVG reader skips text)
func _quiz_pool() -> Array:
	return story.sign_pool().filter(func(k): return world.signs.cells.has(k) or (world.signs.svg_of(k).get("texts", []) as Array).is_empty())

func _theory_start() -> void:
	var T: Dictionary = G.data.get("theory", {})
	var n := int(T.get("n", 20))
	var need := int(ceil(float(T.get("pass", 0.85)) * n - 0.001))
	sui.show_card("Theory test", "%d questions: %d about signs, %d about the rules of the road. You pass with %d right answers (%d %%).\n\nTake your time — there is no clock. You see your mistakes at the end, and you may take the test again whenever you like.%s" % [
		n, int(T.get("signs", 8)), int(T.get("rules", 12)), need, int(round(float(T.get("pass", 0.85)) * 100.0)),
		("\n\nBest so far: %d / %d." % [int(story.S.theory.best), n] if int(story.S.theory.get("best", -1)) >= 0 else "") + "\n\n" + story.mentor("l01")],
		[["Later", Callable()], ["Begin", func():
			_thq = story.theory_new(_quiz_pool()); _tha = []
			_theory_q()]])

# ---- chat #06: the Theory centre (practice by topic with instant explanations, your mistakes, the real test any time)
var _prq: Array = []
var _pri := 0
var _prok := 0
var _prcat := ""

func _theory_centre() -> void:
	var mn := (story.S.theory.get("miss", []) as Array).size()
	var b: Array = [["Real test", _theory_start], ["Exam like the real one (35)", _exam_start], ["Practise a topic", _theory_topics]]
	if mn > 0:
		b.append(["My mistakes (%d)" % mn, func(): _practice("mistakes")])
	b.append(["Close", Callable()])
	sui.show_card("Theory centre", story.theory_centre_text(), b)

func _theory_topics() -> void:
	var b: Array = []
	const SHORT_T := {"common": "★ Most asked", "signs": "Signs", "right": "Right of way", "lanes": "Lanes", "speed": "Speed", "lights": "Lights", "safety": "Safety",
		"park": "Parking", "xway": "Expressways", "fines": "Fines", "marks": "Markings", "hazard": "Hazards", "law": "The law"}
	for c in story.theory_cats():
		var key := str(c[0])
		b.append([str(SHORT_T.get(key, c[1])), func(): _practice(key)])
	b.append(["Back", _theory_centre])
	sui.show_card("Practise a topic", "Every answer explained. ★ Most asked = 20 questions like the real test.", b)

func _practice(cat: String) -> void:
	_prcat = cat
	_prq = story.theory_set(cat, 20 if cat == "common" else 10, _quiz_pool())
	_pri = 0; _prok = 0
	if _prq.is_empty():
		sui.show_card("Nothing to practise", "No questions here right now." if cat != "mistakes" else "No mistakes left to go over. Well done!", [["Back", _theory_centre]])
		return
	_practice_q()

func _practice_q() -> void:
	if _pri >= _prq.size():
		story.save()
		var pct := int(round(100.0 * _prok / float(_prq.size())))
		snd.play("good" if pct >= 85 else "tick", -4.0)
		sui.show_card("Practice — %d of %d right (%d %%)" % [_prok, _prq.size(), pct],
			"%s\n\nThe real test needs 85 %%." % ("Excellent — you are ready for this topic." if pct >= 85 else "Go over it once more: every question explains itself."),
			[["Theory centre", _theory_centre], ["Again", func(): _practice(_prcat)]], Color(0.4, 0.95, 0.55) if pct >= 85 else Color(1.0, 0.72, 0.3))
		return
	var q: Dictionary = _prq[_pri]
	sui.show_quiz("Practice · %d / %d" % [_pri + 1, _prq.size()], str(q.q), _quiz_pic(q), q.a,
		func(i: int):
			var ok := i == int(q.ok)
			story.theory_mark(q, ok)
			if ok:
				_prok += 1
			snd.play("good" if ok else "stalk", -8.0)
			_pri += 1
			# chat #07: your answer (red) and the right one (green) as boxes, then why
			sui.show_answer(ok, str(q.a[i]), str(q.a[int(q.ok)]), str(q.why), _quiz_pic(q, true), [["Stop", func(): story.save()], ["Next", _practice_q]]),
		func(): story.save())

func _theory_q() -> void:
	if _tha.size() >= _thq.size():
		_theory_done(); return
	var q: Dictionary = _thq[_tha.size()]
	sui.show_quiz("Theory test · %d / %d" % [_tha.size() + 1, _thq.size()], str(q.q), _quiz_pic(q), q.a,
		func(i: int):
			_tha.append(i)
			snd.play("tick", -10.0)
			_theory_q(),
		func(): _thq = []; _tha = []; ui.card("hint", "Theory test stopped", "Not counted. Start it again at the desk whenever you like.", null, 4.0))

func _theory_done() -> void:
	var r := story.theory_grade(_thq, _tha)
	_thq = []; _tha = []
	var t := "%d of %d right (pass: %d).\n" % [int(r.score), int(r.n), int(r.need)]
	if bool(r.pass):
		var ex := story._exam_mission()
		if story.unlocked(str(ex.get("id", ""))):
			t += "\nWell done — the theory part is passed. Next: the driving test, Mission %d. Your car waits in bay 1: sit in and the examiner briefs you.\n" % int(ex.get("n", 15))
			story.choose(str(ex.get("id", "")))
		else:
			t += "\nWell done — the theory part of your licence is passed for good. The driving test (Mission %d) opens after the campaign.\n" % int(ex.get("n", 15))
	else:
		t += "\nNot passed yet. Read the answers below, then take the test again at the desk — no penalty.\n"
	for w in r.wrong:
		t += "\n✗ %s%s\n   You: %s\n   Right: %s\n   %s\n" % [str(w.q), (" (sign)" if str(w.sign) != "" else (" (picture)" if str(w.get("pic", "")) != "" else "")), str(w.yours), str(w.right), str(w.why)]
	snd.play("good" if r.pass else "stalk", -4.0)
	sui.show_card("Theory test — %s" % ("Passed" if r.pass else "Not passed yet"), t,
		[["OK", func(): if state != "menu": sui.set_objective(story.objective())], ["Theory centre", _theory_centre]] if r.pass else [["Later", Callable()], ["Practise", _theory_centre], ["Try again", _theory_start]],
		Color(0.4, 0.95, 0.55) if r.pass else Color(1.0, 0.72, 0.3))
	if state != "menu":
		sui.set_objective(story.objective())

# ---- chat #07: "Exam like the real one" — 35 questions (14 signs, situation pictures, rules), 22 right to pass (one
## prep site's numbers, unverified: so it is PRACTICE and never counts for the licence). A clock runs (not enforced);
## Skip puts a question at the end of the queue.
var _exq: Array = []      # questions in the order asked (skipped ones move to the end)
var _exa := {}            # question index (in _exorder) -> answer
var _exorder: Array = []  # queue of question indexes still to answer
var _ex_t0 := 0

func _exam_start() -> void:
	var E: Dictionary = G.data.get("theory", {}).get("exam", {"n": 35, "need": 22})
	sui.show_card("Exam like the real one", "%d questions — about 40 %% signs, the rest rules and road situations (pictures), like the real computer test. %d right answers pass.\n\nA clock shows how long you take; there is no time limit. Skip a question to come back to it at the end.\n\nThis is practice: it does not count for your licence (take the Real test for that). Real-test numbers are from a prep site and may differ." % [int(E.n), int(E.need)],
		[["Later", _theory_centre], ["Begin", func():
			_exq = story.exam_set(_quiz_pool()); _exa = {}
			_exorder = range(_exq.size())
			_ex_t0 = Time.get_ticks_msec()
			_exam_q()]])

func _exam_q() -> void:
	if _exorder.is_empty():
		_exam_done(); return
	var qi: int = _exorder[0]
	var q: Dictionary = _exq[qi]
	var opts := {"clock": _ex_t0}
	if _exorder.size() > 1:
		opts.skip = func():
			_exorder.push_back(_exorder.pop_front())
			_exam_q()
	sui.show_quiz("Exam · %d / %d" % [_exa.size() + 1, _exq.size()], str(q.q), _quiz_pic(q), q.a,
		func(i: int):
			_exa[qi] = i
			_exorder.pop_front()
			snd.play("tick", -10.0)
			_exam_q(),
		func():
			_exq = []; _exa = {}; _exorder = []
			ui.card("hint", "Exam stopped", "Not counted. Start it again from the Theory centre.", null, 4.0), opts)

func _exam_done() -> void:
	var ans: Array = []
	for i in _exq.size():
		ans.append(int(_exa.get(i, -1)))
	var r := story.exam_grade(_exq, ans)
	var secs := int((Time.get_ticks_msec() - _ex_t0) / 1000)
	_exq = []; _exa = {}; _exorder = []
	var t := "%d of %d right — %s (pass: %d).   Time: %d:%02d\n" % [int(r.score), int(r.n), "PASS" if r.pass else "not yet", int(r.need), secs / 60, secs % 60]
	t += "\nPractice only — it does not count for your licence.\n" if r.pass else "\nGo over the answers below, then try again. Your mistakes are saved under \"My mistakes\".\n"
	for w in r.wrong:
		t += "\n✗ %s%s\n   You: %s\n   Right: %s\n   %s\n" % [str(w.q), (" (sign)" if str(w.sign) != "" else (" (picture)" if str(w.pic) != "" else "")), str(w.yours), str(w.right), str(w.why)]
	snd.play("good" if r.pass else "stalk", -4.0)
	sui.show_card("Exam — %d / %d" % [int(r.score), int(r.n)], t, [["Close", Callable()], ["Theory centre", _theory_centre], ["Again", _exam_start]],
		Color(0.4, 0.95, 0.55) if r.pass else Color(1.0, 0.72, 0.3))

## mission 16: the application, Mamu's answer, the graduation
func _licence_card() -> void:
	var L: Dictionary = story.S.lic
	var stt := story.licence_state()
	var lm := story._lic_mission()
	var steps := ""
	for s0 in story.licence_steps():
		steps += "%s  %s\n" % ["✓" if s0[0] else "·", str(s0[1])]
	var note := ("\nMamu's note: \"%s\"\n" % str(L.note)) if str(L.get("note", "")) != "" else ""
	var lv := func() -> Control:
		return sui.licence_view(str(L.get("name", "")), str(L.get("no", "")), Story._date(int(L.get("dec_at", L.get("at", 0)))), str(story.LD().get("note", "")))
	if stt == "approved" and not story.done(str(lm.id)):
		sui.show_card("Mission %d · %s" % [int(lm.n), str(lm.title)],
			"The receptionist stands up and hands you a gold-edged card.\n\n\"Mamu has read your record and approved it. Congratulations, driver — the licence is the beginning, the road is a story.\"" + note,
			[["Collect my licence", func():
				story.graduate()
				snd.play("good", -2.0)
				sui.key_popup("Licence acquired", str(L.get("no", "")))
				_fund_card(lv)]],
			StoryUI.GOLD, lv.call())
		return
	if stt == "approved":
		sui.show_card("Your licence", "Approved by Mamu." + note, [["Close", Callable()], ["My fund", func(): _fund_card(lv)]], StoryUI.GOLD, lv.call())
		return
	if stt == "applied":
		sui.show_card("Mission %d · %s" % [int(lm.n), str(lm.title)],
			"Your application went to Mamu on %s, with your learner record. He reads it and decides: approve, more practice, a retest, or not yet.\n\nCome back later — you will see his answer here and as a message." % Story._date(int(L.get("at", 0))),
			[["Close", Callable()], ["Check now", func():
				ui.toast("Asking the server…", 2.0, "hint")
				await cloud.check_in()
				_licence_card()]])
		return
	var head := (story.licence_state_text() + "." + note + "\n") if stt != "" else ""
	if story.can_apply():
		var nf := sui.name_field(str(L.get("name", cloud.st.get("name", "") if cloud else "")))
		sui.show_card("Mission %d · Apply for your licence" % int(lm.n),
			head + "Your graduation fund today: SAR %s (driver score %d / 100) — fixed on the day you graduate.\n\nEverything is done:\n\n" % [Story._sar(int(story.fund_now().fund)), int(story.fund_now().score)] + steps + "\nType your name as it should be printed on the licence, then send. Mamu receives your learner record with it. (Needs the internet.)",
			[["Later", Callable()], ["Send application", func():
				var nm := nf.text.strip_edges()
				if nm.length() < 2:
					ui.card("hint", "Your name", "Type the name to print on the licence.", null, 4.0); _licence_card(); return
				var err := "No server."
				if cloud:
					err = await cloud.apply_licence(nm, story.licence_summary())
				if err != "":
					sui.show_card("Not sent", err, [["OK", Callable()]], Color(1.0, 0.72, 0.3)); return
				story.licence_applied(nm)
				snd.play("good", -4.0)
				sui.show_card("Application sent ✓", "Mamu has your application and your learner record. His answer comes here and as a message.\n\n" + story.mentor("l02"), [["OK", func(): sui.set_objective(story.objective())]], Color(0.4, 0.95, 0.55))]],
			StoryUI.GOLD, nf)
		return
	sui.show_card("Mission %d · %s" % [int(lm.n), str(lm.title)], head + "The way to your licence:\n\n" + steps, [["Close", Callable()]])

## M10: the graduation fund ceremony (and later: "My fund" on the licence card)
func _fund_card(lv: Callable) -> void:
	var f := story.fund_now()
	var t := "You are a graduate of Qasr Hisan al-Mamu.\nGraduation fund: SAR %s (driver score %d / 100)\n" % [Story._sar(int(f.fund)), int(f.score)]
	t += "SAR %s for your score − SAR %s of fines after relief" % [Story._sar(int(f.pre)), Story._sar(int(f.fines))]
	if bool(f.get("floored", false)):
		t += " (never below SAR %s)" % Story._sar(int(story.FD().get("floor", 6000)))
	if int(f.get("merit", 0)) > 0:
		t += " + SAR %s merit bonus from Mamu" % Story._sar(int(f.merit))
	t += ".\n" + story.mentor("l05")
	sui.show_card("Graduated ✓", t, [["OK", func(): sui.set_objective(story.objective())],
		["Full record", func(): sui.show_book("Learner record", story.record_book(), story.record_book().size() - 1)]], StoryUI.GOLD, lv.call())

# ---------------------------------------------------------------- M7: the Fine Relief Office and the key board
func _office_card() -> void:
	var btns: Array = []
	for it in story.office_list():
		var n: int = it[1]
		btns.append([it[0], func(): _office_fine(n)])
	btns.append(["Close", Callable()])
	sui.show_card("Fine Relief Office", story.office_text(), btns)

func _office_fine(n: int) -> void:
	var r := story.office_pick(n)
	if r.is_empty():
		return
	sui.show_card(str(r.title), str(r.text), [["Back", _office_card], ["Take the lesson", func():
		story.office_accept(n)
		sui.set_objective(story.objective())
		ui.card("good", "Relief lesson booked", "Drive into the courtyard arena and stop at the board inside its gate.", null, 5.0)]])

func _garage_card() -> void:
	var cur := str(G.SET.get("car", "cls"))
	var btns: Array = []
	for c in story.key_cars():
		if c != cur and story.earned(c):
			var k2: String = c
			btns.append(["Take the " + str(G.car(c).get("name", c)), func(): _take_car(k2)])
	btns.append(["Close", Callable()])
	var cols: Array = G.data["cars"]["colors"].map(func(h): return Color.html(h))
	var sw := sui.swatches(cols, int(G.SET.get("color", 0)), func(i: int):
		G.SET.color = i; G.save_settings()
		car.set_color(cols[i])
		if car.paint_mats.is_empty() or not car.hero:
			_make_car(); _park_in_bay(); _go_outside(walker.pos(), walker.yaw)
		_garage_card())
	sui.show_card("Learner garage · key board", story.garage_text(cur) + "\nColour of your car:", btns, StoryUI.GOLD, sw)

func _take_car(k: String) -> void:
	if not story.earned(k):
		return
	G.SET.car = k; G.SET.storyCar = k; G.save_settings()
	sui.fade_through(func():
		var at := walker.pos(); var yaw := walker.yaw
		_make_car(); _park_in_bay()
		gview.refresh(k)
		_go_outside(at, yaw)
		ui.card("good", "Your car: %s" % str(G.car(k).get("name", k)), "It stands in bay 1, ready.", null, 4.0))

# ---------------------------------------------------------------- g31: the palace garage in Free drive (owner #18)
## the car Free drive uses: the one picked in the palace garage if its key is earned, else the Story's car
func free_car() -> String:
	return story.free_car(G.SET) if story else str(G.SET.get("car", "cls"))

## stopped in the marked garage bay (Free drive): every key car — earned ones to take, the rest locked with why
func _free_garage_card() -> void:
	if story == null:
		return
	var cur := str(G.SET.get("car", "cls"))
	var btns: Array = []
	var t := "Cars whose key you earned in the Story. Pick one: it waits in this bay, colour kept, and Free drive remembers it.\n\n"
	for c in story.key_cars():
		var nm := str(G.car(c).get("name", c))
		if c == cur:
			t += "•  %s — you drive it now\n" % nm
		elif story.earned(c):
			t += "✓  %s — key earned\n" % nm
			var k2: String = c
			btns.append(["Take the " + nm, func(): _free_take(k2)])
		else:
			t += "×  %s — locked — finish %s to earn it\n" % [nm, story.key_why(c).trim_prefix("key after ")]
	btns.append(["Close", Callable()])
	sui.show_card("Palace garage", t, btns, StoryUI.GOLD)

func _free_take(k: String) -> void:
	if story == null or not story.earned(k) or in_story:
		return
	G.SET.freeCar = k; G.SET.car = k; G.save_settings()
	sui.fade_through(func():
		var x := drive.sim.x; var y := drive.sim.y; var a := drive.sim.a
		_make_car()
		drive.rules.roam = true
		drive.sim.place(x, y, a, 0.0)
		drive.sim.engine = false; drive.sim.park = true; drive.sim.sel = "P"; drive.sim.gear = 0
		drive.locate()
		gview.refresh(k)
		ui.card("good", "Your car: %s" % str(G.car(k).get("name", k)), "Free drive will start with it from now on.", null, 4.0))

## pause menu "Palace garage": straight to the bay, then the card
func _free_garage_go() -> void:
	if story == null or in_story:
		return
	if ui.pause.visible:
		_toggle_pause()
	sui.fade_through(func():
		_park_in_bay()
		drive.sim.v = 0.0
		_free_garage_card())

## chat #06: the shortcut buttons (see StoryUI.set_quick)
func _quick_update() -> void:
	var it: Array = []
	if state == "play" and not in_story and story and absf(drive.sim.v) < 0.3 and story.in_bay():
		it = [["Palace garage", _free_garage_card]]   # g31: stopped in the marked bay in Free drive
	elif state == "walk" and in_story and bool(story.S.get("key", false)):
		it = [["Reception desk", _quick_desk], ["My car", func(): sui.fade_through(_seat)], ["Theory", _theory_centre]]
	elif state == "play" and in_story and story.phase in ["", "brief"] and absf(drive.sim.v) < 0.3:
		it = [["Missions", func(): story.phase = ""; _reception_desk()], ["Theory", _theory_centre]]
		if story.in_bay() or _in_grounds():   # #21 owner: "Get out" anywhere inside the palace grounds, not just the bay
			it.append(["Practice", _arena_menu])   # #22: the courtyard menu from anywhere inside the walls
			it.append(["Get out", func(): sui.fade_through(_leave_car)])
	sui.set_quick(it)

## #21: the car stands inside the palace walls (Zone A, 2 m in from the walls so you step out onto the grounds)
func _in_grounds() -> bool:
	if world.palace == null:
		return false
	var za: Rect2 = world.palace.areas.get("zone_a", Rect2())
	return za.grow(-2.0).has_point(Vector2(drive.sim.x, drive.sim.y))

func _quick_desk() -> void:
	sui.fade_through(func():
		_enter_room("reception")
		_reception_desk())

## call f once no card is open (the result card is read first)
func _after_cards(f: Callable) -> void:
	if sui.card_open():
		get_tree().create_timer(0.3).timeout.connect(func(): _after_cards(f))
	else:
		f.call()

func _seat() -> void:
	state = "play"
	sui.walking(false)
	if beacon:
		beacon.visible = false
	ui.show_play()
	ctl.visible = true
	drive.sim.v = 0.0; drive.sim.engine = false; drive.sim.park = true; drive.sim.sel = "P"; drive.sim.gear = 0
	belt = false; ind = 0; haz = false
	beam = 1 if G.SET.get("time", "day") == "night" else 0
	cam_a = null; cam_b = null; cam_pos = Vector3.ZERO; cam_room = -1.0
	_tilt_zero()
	_drive_begin()
	snd.play("door", -5.0)
	ui.toast("Seat belt on, hold the brake and press START.", 4.0, "hint")
	story.in_car = true
	story.seated()
	sui.set_objective(story.objective())

func _leave_car() -> void:
	if arena:
		arena.cancel(false)
	_drive_end("story")
	_route_clear()
	story.in_car = false
	state = "walk"
	ctl.visible = false; ctl.release_all()
	drive.sim.v = 0.0; drive.sim.engine = false; drive.sim.park = true; drive.sim.sel = "P"; drive.sim.gear = 0
	ui.hud.visible = false; ui.map_btn.visible = false; ui.mini_hide.visible = false
	sui.walking(true)
	snd.play("door", -5.0)
	var out := Vector2(drive.sim.x, drive.sim.y) - G.RT(drive.sim.a) * 1.7
	_go_outside(out, G.wrapA(drive.sim.a + PI))
	sui.set_objective(story.objective())

## g10-a note (3): a side card "Gate opening…" with a bar while the Grand Gate swings open for you
var _gate_box: PanelContainer
var _gate_bar: ProgressBar
func _gate_card() -> void:
	var f := world.palace.opening() if world.palace else -1.0
	if f < 0.0 or state != "play":
		if _gate_box and _gate_box.visible:
			_gate_box.visible = false
		return
	if _gate_box == null:
		_gate_box = PanelContainer.new(); _gate_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_gate_box.add_theme_stylebox_override("panel", sui._box(StoryUI.GOLD))
		var vb := VBoxContainer.new(); _gate_box.add_child(vb)
		var l := Label.new(); l.text = "Gate opening…"; l.add_theme_font_size_override("font_size", int(13 * sui.k)); vb.add_child(l)
		_gate_bar = ProgressBar.new(); _gate_bar.show_percentage = false; _gate_bar.custom_minimum_size = Vector2(170 * sui.k, 8 * sui.k)
		_gate_bar.max_value = 1.0; vb.add_child(_gate_bar)
		sui.add_child(_gate_box)
	_gate_box.visible = true
	_gate_box.position = sui.under_objective(_gate_box.size.x)
	_gate_bar.value = f
