class_name Controls
extends Control
## Touch + keyboard controls — a port of js/src/10-input.js: one full-screen layer picks the nearest control with a
## generous margin (taps need a direct touch), progressive pedals (finger height = pressure, a pedal stays under its
## finger), the steering wheel turned round its rim (each move adds its angle, full lock = setting, inner 22 % ignored),
## the thin shifter (🔑 P R N D), signals, hazard, flash, horn, quick-look, swipe-to-look, and the layout editor.
## Positions and sizes match the web game on a phone (844 x 390 design units).

signal tapped(what: String, arg)

const DESIGN_H := 390.0
# id, kind (hold key / tap action), anchor (lb lt rb rt = corner the offsets count from), x, y, w, h (design units)
const DEF := [
	["wheel", "wheel", "lb", 16, 74, 172, 172],
	["gears", "tap:shift", "lt", 16, 70, 172, 34],   # v0.90 (owner note 18): P R N D in one slim strip under the top-left panel
	["bL", "tap:indL", "lb", 16, 5, 66, 40],          # g10: the signal + hazard keys sit in the HUD's bottom strip
	["haz", "tap:haz", "lb", 94, 5, 44, 40],
	["bR", "tap:indR", "lb", 150, 5, 66, 40],
	["horn", "horn", "rb", 222, 14, 56, 56],
	["flash", "flash", "rb", 222, 80, 46, 46],
	["lkL", "lookL", "rb", 167, 152, 43, 40],
	["lkR", "lookR", "rb", 118, 152, 43, 40],
	["brake", "brake", "rb", 118, 14, 92, 130],
	["gas", "gas", "rb", 16, 14, 92, 210],
	["left", "left", "lb", 16, 74, 80, 80],
	["right", "right", "lb", 108, 74, 80, 80],
	# v0.70: one icon style — a 2 x 2 grid of round-cornered icon buttons in the top-right corner
	["pause", "tap:pause", "rt", 10, 8, 36, 36],
	["cam", "tap:cam", "rt", 52, 8, 36, 36],
	["belt", "tap:belt", "rt", 10, 50, 36, 36],
	["lights", "tap:lights", "rt", 52, 50, 36, 36],
	["key", "tap:key", "lt", 196, 64, 46, 46],        # g5-b (owner note 10): push-button start on the LEFT (right thumb holds the brake), beside P R N D
]

var IN := {"gas": 0.0, "brake": 0.0, "left": 0.0, "right": 0.0, "horn": 0.0, "flash": 0.0, "lookL": 0.0, "lookR": 0.0}
var wheel_v := 0.0          # -1..1 (WHL.v)
var wheel_id := -1
var wheel_la := 0.0
var look_target := 0.0      # swipe look (radians)
const LOOK_MAX := 3.1       # g5-b: all the way round (side / front shots of your car in the chase view)
var _look_id := -1
var _look_x0 := 0.0
var _look_base := 0.0
var ptrs := {}              # touch index -> control id
var py := {}                # touch index -> y
var kb := {"gas": false, "brake": false, "g": 0.0, "b": 0.0}
var keys_held := {}
var editing := false
var _drag := {}
var show_touch := true
var sim: CarSim             # for the shifter / lamps look
var lamps := {"ind": 0, "haz": false, "belt": false, "beam": 0, "blink": false}
var font: Font
var fade := 1.0            # (kept for callers) extra fade factor
const IDLE_A := 0.35       # v0.70: controls rest at ~35 % opacity and come up to full while a finger is on them
var rects := {}
var mirror_spots := {}     # g10: set by main (UI.mirror_spots): mirror key -> Rect2 to tap

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	font = ThemeDB.fallback_font
	# g22-b (owner: "Windows download, no touch screen, starts with a phone layout"): on Windows Godot reports a touch
	# screen whenever mouse clicks are turned into touches (pointing/emulate_touch_from_mouse), so a desktop starts with
	# NO on-screen buttons; a real finger on a real touch screen (not the mouse, device -1) brings them back.
	var real_touch := DisplayServer.is_touchscreen_available() and (OS.has_feature("mobile") or OS.has_feature("web"))
	show_touch = real_touch or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("touch")
	_touch_base = show_touch

## chat #09: with a controller connected the on-screen buttons hide (they come back the moment the screen is touched)
var _touch_base := true
var _pad_seen := -1
var _touched_with_pad := false
func _pad_touch_check() -> void:
	var d := pad_dev()
	if d != _pad_seen:
		_pad_seen = d; _touched_with_pad = false
	var want := _touch_base and (d < 0 or _touched_with_pad or OS.has_feature("mobile"))   # a phone keeps its buttons
	if want != show_touch:
		show_touch = want
		release_all()

func lock_rad() -> float:
	var d := float(G.SET.get("wlock", 0))
	if d <= 0.0:
		d = float(G.tune("steer.lockPhone", 450)) if show_touch else float(G.tune("steer.lockPc", 540))
	return deg_to_rad(d)

func scale_k() -> float:
	# by the smaller of height and width (tablets / 4:3 screens: by height alone the groups ran into each other)
	return minf(size.y / DESIGN_H, size.x / 844.0) * float(G.SET.get("btnSize", 1.0))

func visible_ctl(id: String) -> bool:
	if not show_touch:
		return false
	var m: String = G.SET.get("ctl", "wheel")
	if id == "wheel":
		return m == "wheel"
	if id == "left" or id == "right":
		return m == "buttons"
	return true

var gears_top := -1.0     # v0.90: set by main from the HUD's top-left panel
var gears_left := 12.0
const PARTNER := {"bL": "bR", "bR": "bL", "lkL": "lkR", "lkR": "lkL"}
func ctl_rect(c: Array) -> Rect2:
	if G.SET.get("side", "left") == "right" and PARTNER.has(c[0]) and not G.SET.get("layout", {}).has(c[0]):
		# wheel on the right: everything mirrors, but ◀ stays on the left of ▶
		for d in DEF:
			if d[0] == PARTNER[c[0]]:
				var dd: Array = d.duplicate(); dd[0] = "_m"
				return ctl_rect(dd)
	var k := scale_k()
	var w: float = c[5] * k; var h: float = c[6] * k
	var lay: Dictionary = G.SET.get("layout", {})
	var side_swap: bool = G.SET.get("side", "left") == "right"
	if lay.has(c[0]):
		var p: Array = lay[c[0]]
		return Rect2(Vector2(float(p[0]) * size.x - w / 2, float(p[1]) * size.y - h / 2), Vector2(w, h))
	var anc: String = c[2]
	var x: float = c[3] * k
	var y: float = c[4] * k
	if c[0] == "gears" and gears_top > 0.0:   # right under the speed / fines panel (main passes its bottom edge)
		return Rect2(Vector2(gears_left, gears_top), Vector2(w, h))
	if c[0] == "key" and gears_top > 0.0:     # g5-b: the start button sits right of the P R N D strip, centred on it
		var gh: float = 34.0 * k
		return Rect2(Vector2(gears_left + 172.0 * k + 10.0 * k, gears_top + gh / 2.0 - h / 2.0), Vector2(w, h))
	var left := anc[0] == "l"
	var bottom := anc[1] == "b"
	if side_swap and c[0] not in ["pause", "cam", "belt", "lights", "key", "gears"]:
		left = not left   # wheel on the right, pedals on the left
	var px := x if left else size.x - x - w
	var pyy := size.y - y - h if bottom else y
	return Rect2(Vector2(px, pyy), Vector2(w, h))

func _layout() -> void:
	rects.clear()
	for c in DEF:
		if visible_ctl(c[0]):
			rects[c[0]] = {"r": ctl_rect(c), "k": c[1]}
	# v0.75: in the layout editor the cockpit dash is a box you can drag too (size: Dash − / +)
	if editing and G.SET.get("dash", "round") != "hidden":
		rects["dash"] = {"r": dash_box(), "k": "dash"}

## where the cockpit dash is drawn (same numbers as the HUD uses)
func dash_box() -> Rect2:
	return UI.dash_rect(free_span(), size.x, size.y, float(G.SET.get("dashSize", 1.0)), str(G.SET.get("dash", "round")), G.SET.get("layout", {}).get("dash"))

func hit(p: Vector2, hold_only := false) -> String:
	var best := ""
	var bd := 1e9
	for id in rects:
		var k: String = rects[id].k
		var tap := k.begins_with("tap:")
		if hold_only and (tap or k == "wheel" or k == "horn"):
			continue
		var r: Rect2 = rects[id].r
		var d := Vector2(maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x), maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)).length()
		var pad := 6.0 if tap else maxf(34.0, minf(r.size.x, r.size.y) * 0.55)
		var score := (d - 1000.0 * float(d == 0.0)) if tap else d
		if d < pad and score < bd:
			bd = score; best = id
	return best

func pedal_amt(id: String, y: float) -> float:
	var r: Rect2 = rects[id].r
	var t := clampf((r.end.y - y - r.size.y * 0.06) / (r.size.y * 0.84), 0.0, 1.0)
	return 0.05 + 0.95 * t

func refresh_held() -> void:
	for k in ["gas", "brake", "left", "right", "horn", "flash", "lookL", "lookR"]:
		IN[k] = 0.0
	for idx in ptrs:
		var id: String = ptrs[idx]
		var k: String = rects[id].k if rects.has(id) else ""
		if k == "gas" or k == "brake":
			IN[k] = maxf(IN[k], pedal_amt(id, py[idx]))
		elif IN.has(k):
			IN[k] = 1.0
	_repaint()

# ---------------------------------------------------------------- touch
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		var finger: bool = ev.device != -1   # -1 = a mouse click turned into a touch
		if ev.pressed and finger and not _touch_base and not OS.has_feature("mobile"):
			_touch_base = true; _pad_touch_check()   # g22-b: a real touch screen on a laptop
		if ev.pressed and finger and not _touched_with_pad and _pad_seen >= 0:
			_touched_with_pad = true; _pad_touch_check()
		if ev.pressed:
			_down(ev.index, ev.position)
		else:
			_up(ev.index)
		accept_event()
	elif ev is InputEventScreenDrag:
		_move(ev.index, ev.position)
		accept_event()
	elif ev is InputEventMouseButton and not show_touch:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_look_id = 999; _look_x0 = ev.position.x; _look_base = look_target
			else:
				_look_id = -1   # g5-b (owner note 12): the view stays where you leave it (main re-centres on wheel / pedal)
	elif ev is InputEventMouseMotion and not show_touch and _look_id == 999:
		look_target = clampf(_look_base + (ev.position.x - _look_x0) / size.x * 3.4, -LOOK_MAX, LOOK_MAX)

func _down(idx: int, p: Vector2) -> void:
	_layout()
	if editing:
		var c := hit(p)
		if c != "":
			_drag = {"id": c, "idx": idx}
		return
	for mk in mirror_spots:   # g10: tap a mirror to hide it, tap its arrow to bring it back
		if (mirror_spots[mk] as Rect2).has_point(p) and hit(p) == "":
			tapped.emit("mirror", mk); return
	var id := hit(p)
	if id == "":
		_look_id = idx; _look_x0 = p.x; _look_base = look_target; return
	var k: String = rects[id].k
	if k == "wheel":
		var r: Rect2 = rects[id].r
		wheel_id = idx; wheel_la = atan2(p.y - r.get_center().y, p.x - r.get_center().x); return
	if k.begins_with("tap:"):
		var act := k.substr(4)
		if act == "shift":
			var r2: Rect2 = rects[id].r
			var gc := gear_cells(r2)
			var best := "D"; var bd := INF
			for g in gc:   # g6-b: the nearest position (P button or R / N / D on the track)
				var dd: float = absf(p.x - (gc[g] as Rect2).get_center().x)
				if dd < bd:
					bd = dd; best = g
			tapped.emit("shift", best)
		elif act == "key":
			tapped.emit("shift", "K")
		else:
			tapped.emit(act, null)
		_flash_t[id] = 0.15
		_repaint(); return
	ptrs[idx] = id; py[idx] = p.y
	refresh_held()

func _move(idx: int, p: Vector2) -> void:
	if editing:
		if not _drag.is_empty() and _drag.idx == idx:
			var lay: Dictionary = G.SET.get("layout", {})
			lay[_drag.id] = [clampf(p.x / size.x, 0.03, 0.97), clampf(p.y / size.y, 0.05, 0.97)]
			G.SET.layout = lay
			_layout(); _repaint()
		return
	if idx == _look_id:
		look_target = clampf(_look_base + (p.x - _look_x0) / size.x * 3.4, -LOOK_MAX, LOOK_MAX); return
	if idx == wheel_id:
		var r: Rect2 = rects["wheel"].r
		var d := p - r.get_center()
		var a := atan2(d.y, d.x)
		var st := 0.0 if d.length() < r.size.x / 2 * 0.22 else G.wrapA(a - wheel_la) / lock_rad()
		wheel_la = a
		wheel_v = clampf(wheel_v + st, -1.0, 1.0)
		_repaint(); return
	if not ptrs.has(idx):
		return
	var cur: String = ptrs[idx]
	var ck: String = rects[cur].k if rects.has(cur) else ""
	if ck in ["horn", "flash", "lookL", "lookR"]:
		return
	py[idx] = p.y
	if ck == "gas" or ck == "brake":
		refresh_held(); return
	var c := hit(p, true)
	if c != "" and c != cur and rects[c].k in ["left", "right"]:
		ptrs[idx] = c; refresh_held()

func _up(idx: int) -> void:
	if editing:
		if not _drag.is_empty() and _drag.idx == idx:
			_drag = {}; G.save_settings()
		return
	if idx == _look_id:
		_look_id = -1; return   # g5-b: no snap back on release
	if idx == wheel_id:
		wheel_id = -1; return
	py.erase(idx)
	if ptrs.erase(idx):
		refresh_held()

func release_all() -> void:
	ptrs.clear(); py.clear(); wheel_id = -1; _look_id = -1; look_target = 0.0
	pad.g = 0.0; pad.b = 0.0; pad.r1 = 0.0; pad.l1 = 0.0; pad.steer = 0.0; pad.looking = false
	for k in keys_held.keys():
		keys_held[k] = false
	kb.gas = false; kb.brake = false
	refresh_held()

# ---------------------------------------------------------------- keyboard (same keys as the web)
## g24 (owner: "perfect keyboard, perfect controller"): the old keys all stay, new ones only add. KEY_LIST (below) is the
## one list Settings > Controller shows, so it never goes out of date.
const KEYS := {KEY_H: "horn", KEY_F: "flash", KEY_UP: "gas", KEY_W: "gas", KEY_DOWN: "brake", KEY_S: "brake",
	KEY_SPACE: "brake", KEY_LEFT: "left", KEY_A: "left", KEY_RIGHT: "right", KEY_D: "right", KEY_COMMA: "lookL",
	KEY_PERIOD: "lookR", KEY_SLASH: "lookB"}
const KEY_TAPS := {KEY_R: ["gearNext", null], KEY_I: ["shift", "K"], KEY_ENTER: ["shift", "K"], KEY_1: ["shift", "P"],
	KEY_2: ["shift", "R"], KEY_3: ["shift", "N"], KEY_4: ["shift", "D"], KEY_G: ["haz", null], KEY_Q: ["indL", null],
	KEY_Z: ["indL", null], KEY_E: ["indR", null], KEY_X: ["indR", null], KEY_B: ["belt", null], KEY_L: ["lights", null],
	KEY_C: ["cam", null], KEY_K: ["reset", null], KEY_ESCAPE: ["pause", null], KEY_P: ["pause", null],
	KEY_TAB: ["tips", null], KEY_M: ["map", null], KEY_V: ["seat-key", null], KEY_7: ["mirror", "left"],
	KEY_8: ["mirror", "rear"], KEY_9: ["mirror", "right"], KEY_QUOTELEFT: ["test", null]}
const KEY_LIST := [["W / ↑", "Gas (builds up while held)"], ["S / ↓ / Space", "Brake (builds up while held)"],
	["A D / ← →", "Steer"], ["Hold Shift + steer", "Fine steering (small corrections)"], ["I / Enter", "Engine on / off (hold the brake)"],
	["R", "Next gear: P → R → N → D → P (skips what is not allowed now)"], ["1 2 3 4", "P · R · N · D"],
	["Q / Z  ·  E / X", "Left / right signal"], ["G", "Hazard lights"], ["L", "Headlights"], ["H (hold)", "Horn"], ["F (hold)", "Flash high beam"],
	["B", "Seat belt"], [", / .  (hold)", "Look left / right"], ["/ (hold)", "Look back"], ["C", "Change camera"],
	["V", "Seat & camera angle"], ["7 8 9", "Left / rear-view / right mirror on · off"], ["M", "Map (open · close)"],
	["Tab", "Show / hide the key tips"], ["K", "Back on the road"], ["Esc / P", "Pause · settings"], ["F11", "Full screen"],
	["Menus", "Arrows / WASD move · Enter / Space select · Esc / Backspace back"], ["On foot", "WASD / arrows walk · E / Space / Enter = the action"]]

func key_event(ev: InputEventKey) -> bool:
	var code: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
	if KEYS.has(code):
		var k: String = KEYS[code]
		# two keys can hold the same thing (S and Space): it lets go only when neither is down
		keys_held[k] = ev.pressed or _key_down(k, code)
		if k == "gas":
			kb.gas = keys_held[k]
		elif k == "brake":
			kb.brake = keys_held[k]
		return true
	if not ev.pressed or ev.echo:
		return false
	if KEY_TAPS.has(code):
		var a: Array = KEY_TAPS[code]
		tapped.emit(a[0], a[1])
		return true
	return false

## g24: Shift held = fine steering for the keyboard
func fine_steer() -> bool:
	return Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SHIFT)

func key_held(k: String) -> float:
	return 1.0 if keys_held.get(k, false) else 0.0

## per step: keyboard pedals ramp from 5 % to full (+1.2/s), like the web
func step_keys(dt: float) -> void:
	kb.g = minf(1.0, maxf(0.05, kb.g + 1.2 * dt)) if kb.gas else 0.0
	kb.b = minf(1.0, maxf(0.05, kb.b + 1.2 * dt)) if kb.brake else 0.0
	step_pad(dt)

func gas() -> float:
	return maxf(maxf(IN.gas, kb.g), pad.g)
func brake() -> float:
	return maxf(maxf(IN.brake, kb.b), pad.b)
func brake_held() -> bool:
	return IN.brake > 0.05 or kb.brake or kb.b > 0.05 or pad.b > 0.05

# ---------------------------------------------------------------- game controller (chat #09: PS4-style pad on a laptop)
## R2 = gas, L2 = brake: how far the trigger is pressed = how hard (progressive).
## R1 = gas, L1 = brake on the shoulder buttons: they build up while held (5 % -> full in PAD_RAMP s) and drop at once
## on release — the same progressive feel for players who like the top buttons.
## Left stick = steering (soft centre like the wheel), right stick = look around (back to the front when let go).
## Buttons: see PAD_TAPS / PAD_HOLDS. Works the same in the browser (standard gamepad) and in a desktop build.
const PAD_DZ := 0.14          # stick dead zone (cheap pads drift)
const PAD_TDZ := 0.04         # trigger dead zone
const PAD_RAMP := 1.1         # seconds for L1 / R1 to reach full
var pad := {"dev": -1, "g": 0.0, "b": 0.0, "r1": 0.0, "l1": 0.0, "steer": 0.0, "look": 0.0, "lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0, "looking": false}
## tap buttons -> the same actions as the keyboard / touch keys
## g24: △ is handled on its own (tap = next gear, hold PAD_PARK_T s = P); R3 = look back (held), Share = key tips
const PAD_TAPS := {JOY_BUTTON_A: ["shift", "K"],
	JOY_BUTTON_DPAD_LEFT: ["indL", null], JOY_BUTTON_DPAD_RIGHT: ["indR", null], JOY_BUTTON_DPAD_UP: ["lights", null],
	JOY_BUTTON_DPAD_DOWN: ["haz", null], JOY_BUTTON_LEFT_STICK: ["belt", null], JOY_BUTTON_BACK: ["tips", null],
	JOY_BUTTON_TOUCHPAD: ["cam", null], JOY_BUTTON_START: ["pause", null]}
## held buttons -> held keys
const PAD_HOLDS := {JOY_BUTTON_X: "horn", JOY_BUTTON_B: "flash", JOY_BUTTON_RIGHT_STICK: "lookB"}
const PAD_PARK_T := 0.6
var _tri := {"t": -1.0, "done": false}   # △ held since (s), P already given

static var test_dev := -1   # tests: a pad "connected" by hand (headless Godot has no joypads)
## g21-c (owner: "even restricted my phone"): many phones list a built-in device (sensor, fingerprint key) as a
## "joypad", so the touch buttons hid and the phone could not be driven. A pad now counts only after a real button
## press or a stick / trigger pushed past half way (main._input sets active_dev).
static var active_dev := -1
static func pad_dev() -> int:
	if test_dev >= 0:
		return test_dev
	if active_dev >= 0 and Input.get_connected_joypads().has(active_dev):
		return active_dev
	return -1

static func dz(v: float, d: float) -> float:
	if absf(v) <= d:
		return 0.0
	return signf(v) * (absf(v) - d) / (1.0 - d)

## read the pad (every physics step while driving; also called by the walk pad)
func read_pad() -> void:
	var d := pad_dev()
	pad.dev = d
	if d < 0:
		pad.lx = 0.0; pad.ly = 0.0; pad.rx = 0.0; pad.ry = 0.0
		return
	var z := pad_dz()
	pad.lx = dz(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), z)
	pad.ly = dz(Input.get_joy_axis(d, JOY_AXIS_LEFT_Y), z)
	pad.rx = dz(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X), z)
	pad.ry = dz(Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y), z)

## chat #12 (owner: Controller settings): stick dead zone and steering sensitivity from Settings > Controller
static func pad_dz() -> float:
	return clampf(float(G.SET.get("padDz", PAD_DZ)), 0.02, 0.4)
static func pad_sens() -> float:
	return clampf(float(G.SET.get("padSens", 1.0)), 0.4, 2.0)

func step_pad(dt: float) -> void:
	read_pad()
	var d: int = pad.dev
	if d < 0:
		pad.g = 0.0; pad.b = 0.0; pad.r1 = 0.0; pad.l1 = 0.0; pad.steer = 0.0
		if pad.looking:
			pad.looking = false; look_target = 0.0; _look_id = -1
		return
	var r2 := dz(clampf(Input.get_joy_axis(d, JOY_AXIS_TRIGGER_RIGHT), 0.0, 1.0), PAD_TDZ)
	var l2 := dz(clampf(Input.get_joy_axis(d, JOY_AXIS_TRIGGER_LEFT), 0.0, 1.0), PAD_TDZ)
	pad.r1 = minf(1.0, maxf(0.05, pad.r1 + dt / PAD_RAMP)) if Input.is_joy_button_pressed(d, JOY_BUTTON_RIGHT_SHOULDER) else 0.0
	pad.l1 = minf(1.0, maxf(0.05, pad.l1 + dt / PAD_RAMP)) if Input.is_joy_button_pressed(d, JOY_BUTTON_LEFT_SHOULDER) else 0.0
	pad.g = maxf(r2, pad.r1)
	pad.b = maxf(l2, pad.l1)
	# sensitivity: < 1 = more stick for the same wheel (finer near the middle), > 1 = quicker; full lock always reachable
	var sv := pad_sens()
	pad.steer = clampf(signf(pad.lx) * pow(absf(pad.lx), 1.0 / sv) if sv < 1.0 else pad.lx * sv, -1.0, 1.0)
	# right stick: look left / right while pushed (round to the back at full push), straight ahead when let go
	if pad.rx != 0.0:
		look_target = clampf(pad.rx * LOOK_MAX * 0.85, -LOOK_MAX, LOOK_MAX)
		_look_id = 998; pad.looking = true
	elif pad.looking:
		pad.looking = false; look_target = 0.0; _look_id = -1
	for b in PAD_HOLDS:
		keys_held[PAD_HOLDS[b]] = Input.is_joy_button_pressed(d, b) or (keys_held.get(PAD_HOLDS[b], false) and _key_down(PAD_HOLDS[b]))
	if _tri.t >= 0.0:
		_tri.t += dt
		if _tri.t >= PAD_PARK_T and not _tri.done:
			_tri.done = true
			tapped.emit("shift", "P")

## a held key also held on the keyboard (so the pad never lets go of a key the keyboard holds); `but` = skip that key
func _key_down(k: String, but := -1) -> bool:
	for code in KEYS:
		if code != but and KEYS[code] == k and Input.is_physical_key_pressed(code):
			return true
	return false

## a pad button press while driving -> the action (true = used)
func pad_button(ev: InputEventJoypadButton) -> bool:
	if ev.button_index == JOY_BUTTON_Y:   # g24: tap = next gear, hold = P (given in step_pad when the time is up)
		if ev.pressed:
			_tri.t = 0.0; _tri.done = false
		else:
			if _tri.t >= 0.0 and not _tri.done:
				tapped.emit("gearNext", null)
			_tri.t = -1.0
		return true
	if not ev.pressed:
		return PAD_HOLDS.has(ev.button_index)
	if PAD_TAPS.has(ev.button_index):
		var a: Array = PAD_TAPS[ev.button_index]
		tapped.emit(a[0], a[1])
		return true
	return PAD_HOLDS.has(ev.button_index)
func digital() -> float:
	return (maxf(IN.right, key_held("right")) - maxf(IN.left, key_held("left")))
func hold(k: String) -> bool:
	return IN.get(k, 0.0) > 0.0 or keys_held.get(k, false)

# ---------------------------------------------------------------- drawing
var _flash_t := {}
var _sig: Array = []
func _process(dt: float) -> void:
	_pad_touch_check()
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO; size = vs
	if _vp == null and not G.SET.get("ctlDirect", false) and size.x > 2.0:
		_cache_setup()
	if _vp and Vector2(_vp.size) != size.floor():
		_vp.size = Vector2i(maxi(int(size.x), 2), maxi(int(size.y), 2)); _painter.size = Vector2(_vp.size); _shown.size = Vector2(_vp.size)
		_repaint()
	_patch_update()
	_wheel_frame()
	for k in _flash_t.keys():
		_flash_t[k] -= dt
		if _flash_t[k] <= 0:
			_flash_t.erase(k)
	# g6-b: the shift knob slides to its gear (~0.12 s)
	if sim and rects.has("gears"):
		var gr: Rect2 = rects["gears"].r
		var gcs := gear_cells(gr)
		var tgt: float = (gcs[sim.sel] as Rect2).get_center().x if sim.sel in ["R", "N", "D"] else (gcs.R as Rect2).get_center().x
		if _knob_x >= 0.0 and absf(_knob_x - tgt) > 0.5:
			_knob_x = lerpf(_knob_x, tgt, clampf(dt * 22.0, 0.0, 1.0))
			_repaint()
	# redraw only when something you can see changed (v0.60: the full-screen redraw every frame cost ~25 ms on the owner's phone)
	var pulse := 0
	if sim and not sim.engine:
		pulse = int(Time.get_ticks_msec() / 120)   # the KEY cell pulses while the engine is off
	var sig := [IN.gas, IN.brake, IN.left, IN.right, IN.horn, IN.flash, IN.lookL, IN.lookR, (snappedf(wheel_v, 0.002) if _wheel_view == null or editing else 0.0), lamps.hash(), _flash_t.size(), wheel_id >= 0,
		sim.engine if sim else false, sim.sel if sim else "", fade, editing, size, G.SET.get("btnSize", 1.0), G.SET.get("btnAlpha", 0.85), G.SET.get("layout", {}).hash(),
		G.SET.get("ctl", ""), G.SET.get("side", ""), G.SET.get("cam", ""), pulse, show_touch, gears_top]
	if sig != _sig:
		_sig = sig
		_repaint()

## top of the lower-left control group (the toast column must end above it)
func left_top() -> float:
	_layout()
	var t := size.y
	for id in rects:
		var r: Rect2 = rects[id].r
		if r.get_center().x < size.x / 2 and r.get_center().y > size.y * 0.3:
			t = minf(t, r.position.y)
	return t

## left edge of the top-right button column (the HUD keeps its mini-map left of it)
func right_column_x() -> float:
	_layout()
	var x := size.x - 12.0
	for id in ["pause", "cam", "belt", "lights"]:
		if rects.has(id):
			x = minf(x, rects[id].r.position.x)
	return x

func _draw() -> void:
	if _vp == null:   # no picture cache (not set up yet): draw straight onto the screen
		_paint()

## g9 speed: the controls are painted into a picture (_vp) only when something you can see changes; each frame the
## screen just shows that picture (2 draw calls instead of ~170). The wheel is its own picture, turned by rotation.
var cv: CanvasItem = self    # what the draw_* calls paint on (the cache painter, or the control itself)
var _vp: SubViewport
var _painter: Control
var _shown: TextureRect
var _wvp: SubViewport
var _wpainter: Control
var _wheel_view: TextureRect
var _wheel_static := false
var _wheel_size := Vector2.ZERO
var _wheel_a := 1.0

func _premult() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new(); m.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	return m

func _cache_setup() -> void:
	_vp = SubViewport.new(); _vp.transparent_bg = true; _vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_vp.size = Vector2i(maxi(int(size.x), 2), maxi(int(size.y), 2))
	add_child(_vp)
	_painter = Control.new(); _painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painter.size = Vector2(_vp.size)
	_painter.draw.connect(func():
		cv = _painter; _paint(); cv = self)
	_vp.add_child(_painter)
	_shown = TextureRect.new(); _shown.mouse_filter = Control.MOUSE_FILTER_IGNORE; _shown.texture = _vp.get_texture()
	_shown.material = _premult(); _shown.position = Vector2.ZERO; _shown.size = Vector2(_vp.size)
	add_child(_shown)
	_wvp = SubViewport.new(); _wvp.transparent_bg = true; _wvp.disable_3d = true
	_wvp.render_target_update_mode = SubViewport.UPDATE_ONCE; _wvp.size = Vector2i(8, 8)
	add_child(_wvp)
	_wpainter = Control.new(); _wpainter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wpainter.draw.connect(func():
		if _wheel_size.x < 4.0:
			return
		cv = _wpainter; _wheel_static = true
		_draw_wheel(Rect2(Vector2.ZERO, _wheel_size), 1.0)
		_wheel_static = false; cv = self)
	_wvp.add_child(_wpainter)
	_wheel_view = TextureRect.new(); _wheel_view.mouse_filter = Control.MOUSE_FILTER_IGNORE; _wheel_view.texture = _wvp.get_texture()
	_wheel_view.material = _premult(); _wheel_view.visible = false
	add_child(_wheel_view)

## g10 speed: the cached picture is shown only in PATCHES round the control groups (AtlasTexture regions of it), not as
## one full-screen quad (~3 ms of fill on the phone). The layout editor still shows the whole picture.
var _patches: Array = []
var _patch_sig := []
var _pmat: CanvasItemMaterial
func patch_boxes() -> Array:
	var full := Rect2(Vector2.ZERO, size)
	var boxes: Array = []
	for id in rects:
		if id == "wheel" and _wheel_view != null:
			continue   # the wheel is its own picture
		var b: Rect2 = (rects[id].r as Rect2).grow(5.0).intersection(full)
		if b.size.x > 1.0 and b.size.y > 1.0:
			boxes.append(b)
	var merged := true
	while merged:   # neighbouring controls share one patch
		merged = false
		for i in boxes.size():
			for j in range(i + 1, boxes.size()):
				if (boxes[i] as Rect2).grow(8.0).intersects(boxes[j]):
					boxes[i] = (boxes[i] as Rect2).merge(boxes[j]); boxes.remove_at(j); merged = true; break
			if merged:
				break
	return boxes

func _patch_update() -> void:
	if _vp == null:
		return
	var boxes: Array = [] if editing else patch_boxes()
	var sig := [editing, boxes, _vp.size]
	if sig == _patch_sig:
		return
	_patch_sig = sig
	_shown.visible = editing
	if _pmat == null:
		_pmat = _premult()
	while _patches.size() < boxes.size():
		var tr := TextureRect.new(); tr.mouse_filter = Control.MOUSE_FILTER_IGNORE; tr.material = _pmat
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
		var at := AtlasTexture.new(); at.atlas = _vp.get_texture(); tr.texture = at
		add_child(tr); move_child(tr, _shown.get_index())
		_patches.append(tr)
	for i in _patches.size():
		var tr: TextureRect = _patches[i]
		tr.visible = i < boxes.size()
		if tr.visible:
			var b: Rect2 = boxes[i]
			(tr.texture as AtlasTexture).region = b
			tr.position = b.position; tr.size = b.size

func _repaint() -> void:
	if _vp:
		_painter.queue_redraw(); _vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		queue_redraw()

## the wheel picture: placed, turned and faded every frame (no repaint while you steer)
func _wheel_frame() -> void:
	if _wheel_view == null:
		return
	var on := rects.has("wheel") and not editing
	_wheel_view.visible = on
	if not on:
		return
	var r: Rect2 = rects["wheel"].r
	if r.size != _wheel_size:
		_wheel_size = r.size
		_wvp.size = Vector2i(ceili(r.size.x), ceili(r.size.y)); _wpainter.size = r.size
		_wpainter.queue_redraw(); _wvp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_wheel_view.size = r.size; _wheel_view.position = r.position; _wheel_view.pivot_offset = r.size / 2.0
	_wheel_view.rotation = wheel_v * lock_rad()
	var full := minf(1.0, float(G.SET.get("btnAlpha", 0.85)) / 0.85)
	_wheel_view.modulate.a = full if wheel_id >= 0 else full * fade

func _paint() -> void:
	_layout()
	# resting controls are faint (35 % at the default strength; Fainter / Stronger in the editor scale it), full while touched
	var full := minf(1.0, float(G.SET.get("btnAlpha", 0.85)) / 0.85)
	var idle := full * fade   # v0.90 (owner note 18): no fading when not touched — only the Transparency setting
	for id in rects:
		var r: Rect2 = rects[id].r
		var k: String = rects[id].k
		var on: bool = (IN.get(k, 0.0) > 0.0) or _flash_t.has(id) or (editing and not _drag.is_empty() and _drag.id == id)
		var touched: bool = on or (id == "wheel" and wheel_id >= 0) or (id == "gears" and _flash_t.has(id))
		var alpha := full if (touched or editing) else idle
		match id:
			"dash": _draw_dash_box(r)
			"wheel":
				if _wheel_view == null or editing:
					_draw_wheel(r, alpha)
			"gears": _draw_shifter(r, alpha)
			"gas", "brake": _draw_pedal(r, id, alpha)
			_: _draw_button(r, id, on, alpha)
	if editing:
		cv.draw_string(font, Vector2(size.x / 2 - 220, 40), "Drag the controls. Tap Done in the menu when finished.", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.95))

func _panel(r: Rect2, fill: Color, edge: Color, rad := 10.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill; sb.border_color = edge
	sb.set_border_width_all(2); sb.set_corner_radius_all(int(rad))
	cv.draw_style_box(sb, r)

func _label(r: Rect2, t: String, col := Color.WHITE, fs := 0) -> void:
	var s := fs if fs > 0 else int(clampf(r.size.y * 0.36, 10, 22))
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	cv.draw_string(font, r.get_center() + Vector2(-w / 2, s * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)

## one style for every button (g10 skin): a solid slate key with a steel edge (pre-made 9-slice texture), cyan when
## pressed; a coloured warning fill (belt, lit signal) sits inside it. White vector icon on top.
func _btn_base(r: Rect2, fill: Color, a: float) -> void:
	var on := fill.s < 0.08 and fill.v > 0.9          # pressed (white-ish fill)
	var sb: StyleBox = UI.skin_box("btn_on" if on else "btn", minf(16.0, minf(r.size.x, r.size.y) * 0.34))
	if sb is StyleBoxTexture:
		(sb as StyleBoxTexture).modulate_color = Color(1, 1, 1, maxf(a, fill.a if fill.s > 0.3 else 0.0))
		cv.draw_style_box(sb, r)
		if fill.s > 0.3:   # coloured warning / lit fill inside the key
			_panel(r.grow(-3.0), Color(fill.r, fill.g, fill.b, maxf(fill.a, 0.85)), Color(0, 0, 0, 0), minf(r.size.x, r.size.y) * 0.24)
	else:
		_panel(r, fill, Color(1, 1, 1, 0.32 * a), minf(r.size.x, r.size.y) * 0.3)

## g10: the signal / hazard keys; g21-d: the same dark key as every other button (the grey metal keys sat on the old
## bottom bar, which is gone); lit = coloured edge + arrow / triangle
func _metal_key(r: Rect2, lit_col: Color, lit: bool, a: float) -> void:
	var sb: StyleBox = UI.skin_box("btn", minf(16.0, minf(r.size.x, r.size.y) * 0.34))
	if sb is StyleBoxTexture:
		(sb as StyleBoxTexture).modulate_color = Color(1, 1, 1, maxf(a, 0.9 if lit else 0.0))
		cv.draw_style_box(sb, r)
	else:
		_panel(r, Color(0.5, 0.52, 0.55, a), Color(0.1, 0.1, 0.1, a), 10.0)
	if lit:
		var e := StyleBoxFlat.new(); e.draw_center = false; e.border_color = lit_col; e.set_border_width_all(2)
		e.set_corner_radius_all(int(minf(r.size.x, r.size.y) * 0.24))
		cv.draw_style_box(e, r.grow(-1.0))

func _draw_button(r: Rect2, id: String, on: bool, a: float) -> void:
	var fill := Color(0.05, 0.06, 0.07, 0.6 * a)
	if on:
		fill = Color(1, 1, 1, 0.38 * a)
	var col := Color(1, 1, 1, a)
	match id:
		"bL", "bR":
			var mine: bool = (lamps.ind == -1 and id == "bL") or (lamps.ind == 1 and id == "bR") or lamps.haz
			var lit: bool = mine and lamps.blink
			_metal_key(r, Color(0.3, 1.0, 0.45), lit, a)
			var ac := Color(0.25, 0.95, 0.4, 1.0) if lit else Color(1, 1, 1, a)
			_arrow(r.get_center(), -1.0 if id == "bL" else 1.0, r.size.y * 0.26, ac)
		"left", "right":
			_btn_base(r, fill, a)
			_arrow(r.get_center(), -1.0 if id == "left" else 1.0, r.size.y * 0.22, col)
		"haz":
			var hl: bool = lamps.haz and lamps.blink
			_metal_key(r, Color(1.0, 0.3, 0.25), hl, a)
			var c2 := r.get_center(); var s2 := r.size.y * 0.28
			var rc := Color(1.0, 0.22, 0.16, 1.0) if hl else Color(1.0, 0.4, 0.35, a)
			cv.draw_polyline(PackedVector2Array([c2 + Vector2(0, -s2), c2 + Vector2(s2 * 1.1, s2 * 0.8), c2 + Vector2(-s2 * 1.1, s2 * 0.8), c2 + Vector2(0, -s2)]), rc, maxf(2.0, s2 * 0.18), true)
			var s3 := s2 * 0.45
			cv.draw_polyline(PackedVector2Array([c2 + Vector2(0, -s3 * 0.6), c2 + Vector2(s3 * 1.1, s3 * 1.3), c2 + Vector2(-s3 * 1.1, s3 * 1.3), c2 + Vector2(0, -s3 * 0.6)]), rc, maxf(1.5, s2 * 0.12), true)
		"belt":
			if not lamps.belt:
				fill = Color(0.85, 0.12, 0.12, maxf(0.85, a))   # warning: always clear
				col.a = 1.0
			_btn_base(r, fill, a)
			_icon("belt", r, col)
		"lights":
			_btn_base(r, fill, a)
			_icon("lights", r, col)
		"key":
			_draw_start(r, a)
		_:
			_btn_base(r, fill, a)
			_icon(id, r, col)

## g5-b (owner note 10): a round ENGINE START / STOP push button (modern cars: hold the brake and press it).
## Engine off: the ring pulses red until you start; on: a calm green ring.
func _draw_start(r: Rect2, a: float) -> void:
	var c := r.get_center()
	var R := minf(r.size.x, r.size.y) / 2.0
	var off := sim != null and not sim.engine
	var pulse_k := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 160.0)
	cv.draw_circle(c, R, Color(0.55, 0.57, 0.6, maxf(a, 0.7)))                 # brushed metal bezel
	cv.draw_circle(c, R * 0.86, Color(0.06, 0.07, 0.08, maxf(a, 0.85)))         # black button face
	var ring := Color(0.95, 0.2, 0.15, pulse_k) if off else Color(0.25, 0.9, 0.4, 0.85 * maxf(a, 0.7))
	cv.draw_arc(c, R * 0.93, 0, TAU, 40, ring, maxf(2.0, R * 0.09), true)
	# power symbol
	var pc := Color(1, 1, 1, maxf(a, 0.9))
	var pr := R * 0.3
	var py0 := c + Vector2(0, -R * 0.16)
	cv.draw_arc(py0, pr, deg_to_rad(-55), deg_to_rad(235), 20, pc, maxf(1.5, R * 0.07), true)
	cv.draw_line(py0 + Vector2(0, -pr * 1.25), py0 + Vector2(0, -pr * 0.15), pc, maxf(1.5, R * 0.07))
	var fs := int(clampf(R * 0.22, 7, 12))
	var t := "START" if off else "STOP"
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	cv.draw_string(font, c + Vector2(-w / 2, R * 0.52), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, maxf(a, 0.85)))

## the dash's place in the layout editor: a dashed outline with its name
func _draw_dash_box(r: Rect2) -> void:
	_panel(r, Color(0.1, 0.35, 0.2, 0.35), Color(0.5, 1.0, 0.65, 0.9), 12.0)
	var fs := int(clampf(r.size.y * 0.16, 11, 18))
	var lr := Rect2(Vector2(r.position.x, r.position.y - fs * 1.9), Vector2(r.size.x, fs * 1.6))   # above the box (the dash itself is drawn over it)
	_panel(lr, Color(0.05, 0.2, 0.1, 0.85), Color(0.5, 1.0, 0.65, 0.9), 8.0)
	_label(lr, "DASH · drag it · Dash − / +", Color(1, 1, 1, 0.95), fs)

## a signal-style arrow (stem + head)
func _arrow(c: Vector2, dir: float, s: float, col: Color) -> void:
	var tip := c + Vector2(dir * s * 1.3, 0)
	cv.draw_colored_polygon(PackedVector2Array([tip, c + Vector2(dir * s * 0.1, -s), c + Vector2(dir * s * 0.1, -s * 0.42), c + Vector2(-dir * s * 1.2, -s * 0.42),
		c + Vector2(-dir * s * 1.2, s * 0.42), c + Vector2(dir * s * 0.1, s * 0.42), c + Vector2(dir * s * 0.1, s)]), col)

## v0.75 pedal art: a brushed-metal pedal on a dark base, rubber ridges with rounded ends, a coloured glow rising with
## the pressure (green gas, red brake). Touch zone and feel unchanged (the whole rect, finger height = pressure).
func _draw_pedal(r: Rect2, id: String, a: float) -> void:
	var gas := id == "gas"
	var tint := Color(0.35, 0.9, 0.5) if gas else Color(0.95, 0.38, 0.35)
	var rad := minf(r.size.x * 0.22, 22.0)
	_panel(r, Color(0.04, 0.045, 0.05, 0.62 * a), Color(1, 1, 1, 0.18 * a), rad)
	# metal plate (inset), lighter at the top like a lit brushed surface
	var pr := r.grow(-maxf(4.0, r.size.x * 0.07))
	var steps := 6
	for i in steps:
		var u := float(i) / steps
		var band := Rect2(Vector2(pr.position.x, pr.position.y + pr.size.y * u), Vector2(pr.size.x, pr.size.y / steps + 1.0))
		var g := lerpf(0.62, 0.34, u)
		cv.draw_rect(band, Color(g, g * 1.01, g * 1.04, 0.55 * a))
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0, 0, 0, 0); sb.border_color = Color(0.85, 0.88, 0.92, 0.55 * a)
	sb.set_border_width_all(2); sb.set_corner_radius_all(int(rad * 0.7)); sb.draw_center = false
	cv.draw_style_box(sb, pr)
	# pressure glow from the bottom
	var amt: float = IN.get(id, 0.0)
	if amt > 0.0:
		var fr := Rect2(Vector2(pr.position.x, pr.end.y - pr.size.y * amt), Vector2(pr.size.x, pr.size.y * amt))
		_panel(fr, Color(tint.r, tint.g, tint.b, 0.42 * a), Color(tint.r, tint.g, tint.b, 0.9 * a), rad * 0.6)
	# rubber ridges: dark rounded strips with a light lower lip
	var n := 7 if gas else 5
	var x0 := pr.position.x + pr.size.x * 0.16
	var x1 := pr.end.x - pr.size.x * 0.16
	var top := pr.position.y + pr.size.y * 0.08
	var span := pr.size.y * 0.72
	var th := maxf(3.0, span / n * 0.42)
	for i in n:
		var yy := top + span * (float(i) + 0.5) / n
		cv.draw_line(Vector2(x0, yy), Vector2(x1, yy), Color(0.06, 0.06, 0.07, 0.85 * a), th, true)
		cv.draw_circle(Vector2(x0, yy), th / 2.0, Color(0.06, 0.06, 0.07, 0.85 * a))
		cv.draw_circle(Vector2(x1, yy), th / 2.0, Color(0.06, 0.06, 0.07, 0.85 * a))
		cv.draw_line(Vector2(x0, yy + th * 0.55), Vector2(x1, yy + th * 0.55), Color(1, 1, 1, 0.22 * a), 1.0, true)
	_label(Rect2(Vector2(r.position.x, r.end.y - 28 * scale_k()), Vector2(r.size.x, 24 * scale_k())), "GAS" if gas else "BRAKE",
		Color(tint.r, tint.g, tint.b, a), int(11 * scale_k()))

## v0.75 steering-wheel art: leather rim (dark, lighter outer edge, inner shade) with stitching, three brushed spokes,
## a hub with a horn pad and a centre ring, a tan top marker. Touch handling unchanged (turned round its rim).
func _draw_wheel(r: Rect2, a: float) -> void:
	var c := r.get_center()
	var R := r.size.x / 2
	var ang := 0.0 if _wheel_static else wheel_v * lock_rad()
	var rim := maxf(10.0, R * 0.17)
	var rc := R - rim / 2.0 - 1.0
	# leather rim
	cv.draw_arc(c, rc, 0, TAU, 72, Color(0.07, 0.07, 0.075, 0.9 * a), rim, true)
	cv.draw_arc(c, rc + rim * 0.36, 0, TAU, 72, Color(0.32, 0.32, 0.34, 0.75 * a), rim * 0.22, true)    # light outer edge
	cv.draw_arc(c, rc - rim * 0.4, 0, TAU, 72, Color(0, 0, 0, 0.55 * a), rim * 0.18, true)              # inner shade
	# stitching: short light dashes along the middle of the rim, turning with the wheel
	var nst := 36
	for i in nst:
		var u := ang + TAU * float(i) / nst
		var u2 := u + TAU / nst * 0.45
		cv.draw_line(c + Vector2(cos(u), sin(u)) * (rc - rim * 0.05), c + Vector2(cos(u2), sin(u2)) * (rc - rim * 0.05), Color(0.78, 0.66, 0.48, 0.7 * a), 1.2, true)
	# top marker (12 o'clock of the wheel)
	var up := ang - PI / 2.0
	cv.draw_arc(c, rc, up - 0.13, up + 0.13, 8, Color(0.85, 0.62, 0.28, a), rim * 0.92, true)
	# spokes: tapered, brushed metal with a dark edge (left, right, bottom)
	var hub := R * 0.27
	for sp in [PI, 0.0, PI / 2.0]:
		var d := Vector2(cos(sp + ang), sin(sp + ang))
		var nrm := Vector2(-d.y, d.x)
		var w0 := R * (0.17 if sp != PI / 2.0 else 0.13)
		var w1 := R * (0.09 if sp != PI / 2.0 else 0.07)
		var p0 := c + d * hub * 0.8
		var p1 := c + d * (rc - rim * 0.45)
		var poly := PackedVector2Array([p0 + nrm * w0, p1 + nrm * w1, p1 - nrm * w1, p0 - nrm * w0])
		cv.draw_colored_polygon(poly, Color(0.2, 0.21, 0.23, 0.92 * a))
		cv.draw_line(p0 + nrm * w0 * 0.45, p1 + nrm * w1 * 0.45, Color(0.7, 0.72, 0.76, 0.6 * a), maxf(1.5, w1 * 0.35), true)
		poly.append(poly[0])
		cv.draw_polyline(poly, Color(0, 0, 0, 0.6 * a), 1.2, true)
	# hub + horn pad + centre ring
	cv.draw_circle(c, hub, Color(0.1, 0.1, 0.11, 0.95 * a))
	cv.draw_arc(c, hub, 0, TAU, 40, Color(0.55, 0.56, 0.6, 0.7 * a), 2.0, true)
	cv.draw_circle(c, hub * 0.62, Color(0.16, 0.16, 0.18, 0.95 * a))
	cv.draw_arc(c, hub * 0.34, 0, TAU, 28, Color(0.8, 0.82, 0.86, 0.85 * a), maxf(1.5, hub * 0.08), true)
	var k := Vector2(cos(ang - PI / 2.0), sin(ang - PI / 2.0))
	cv.draw_line(c - k * hub * 0.34, c + k * hub * 0.34, Color(0.8, 0.82, 0.86, 0.85 * a), maxf(1.5, hub * 0.08), true)

## g6-b (owner: "a more modern, solid and realistic gearbox"): an electronic shift-by-wire selector, same slim strip.
## A round P button at the left end; a recessed track R · N · D with a solid knob (chrome rim, lit letter) that slides
## to the selected position. Tap a position (or the P button). Engine off = the knob is dark.
func gear_cells(r: Rect2) -> Dictionary:
	var h := r.size.y
	var pb := Rect2(r.position, Vector2(h, h))
	var tx := r.position.x + h + h * 0.22
	var tw := r.end.x - tx
	var w := tw / 3.0
	return {"P": pb, "R": Rect2(Vector2(tx, r.position.y), Vector2(w, h)), "N": Rect2(Vector2(tx + w, r.position.y), Vector2(w, h)),
		"D": Rect2(Vector2(tx + 2.0 * w, r.position.y), Vector2(w, h))}

var _knob_x := -1.0          # g6-b: the knob's drawn centre (slides towards the selected gear)
func _draw_shifter(r: Rect2, a: float) -> void:
	var gc := gear_cells(r)
	var h := r.size.y
	var on := sim != null and sim.engine
	var sel: String = sim.sel if sim else "P"
	var fs := int(clampf(h * 0.42, 10, 18))
	# P button: a raised round button, red ring + lit P when parked
	var pr: Rect2 = gc.P
	var pc := pr.get_center(); var pR := h * 0.5 - 1.0
	cv.draw_circle(pc + Vector2(0, 1.5), pR, Color(0, 0, 0, 0.35 * a))
	cv.draw_circle(pc, pR, Color(0.09, 0.09, 0.1, 0.92 * a))
	cv.draw_circle(pc, pR * 0.86, Color(0.16, 0.16, 0.18, 0.95 * a))
	cv.draw_arc(pc, pR - 1.0, 0, TAU, 32, Color(0.78, 0.8, 0.84, 0.55 * a), 1.5, true)
	var p_on := on and sel == "P"
	cv.draw_arc(pc, pR * 0.86, 0, TAU, 32, Color(0.95, 0.25, 0.2, (0.95 if p_on else 0.25) * a), maxf(1.5, h * 0.06), true)
	_label(pr, "P", Color(1, 0.35, 0.3, a) if p_on else Color(1, 1, 1, (0.7 if on else 0.35) * a), fs)
	# the track: a recessed groove from R to D
	var t0: Rect2 = gc.R; var t2: Rect2 = gc.D
	var tr := Rect2(Vector2(t0.position.x, r.position.y), Vector2(t2.end.x - t0.position.x, h))
	_panel(tr, Color(0.07, 0.07, 0.08, 0.88 * a), Color(1, 1, 1, 0.14 * a), h * 0.5)
	var gy := tr.get_center().y
	cv.draw_line(Vector2(t0.get_center().x, gy), Vector2(t2.get_center().x, gy), Color(0, 0, 0, 0.6 * a), maxf(3.0, h * 0.16), true)
	# the knob: slides to R / N / D; parked = it rests on N's side, dark
	var target: float = (gc[sel] as Rect2).get_center().x if sel in ["R", "N", "D"] else (gc.R as Rect2).get_center().x
	if _knob_x < 0.0 or absf(_knob_x - target) > tr.size.x:
		_knob_x = target
	var kw := (t0.size.x) * 0.92; var kh := h - 4.0
	var kr := Rect2(Vector2(_knob_x - kw / 2.0, r.position.y + 2.0), Vector2(kw, kh))
	var knob_on := on and sel in ["R", "N", "D"]
	_panel(Rect2(kr.position + Vector2(0, 1.5), kr.size), Color(0, 0, 0, 0.35 * a), Color(0, 0, 0, 0), kh * 0.42)
	_panel(kr, Color(0.2, 0.21, 0.23, 0.97 * a) if knob_on else Color(0.13, 0.13, 0.14, 0.95 * a), Color(0.82, 0.84, 0.88, (0.7 if knob_on else 0.3) * a), kh * 0.42)
	cv.draw_line(kr.position + Vector2(kh * 0.4, 3.0), Vector2(kr.end.x - kh * 0.4, kr.position.y + 3.0), Color(1, 1, 1, 0.16 * a), 1.5, true)
	# letters: the selected one lit in its colour (R white-red, N amber, D green), the others dim on the track
	for g in ["R", "N", "D"]:
		var cr: Rect2 = gc[g]
		var lit: bool = knob_on and sel == g
		var col := Color(1, 1, 1, (0.55 if on else 0.3) * a)
		if lit:
			col = {"R": Color(1, 0.55, 0.5), "N": Color(1, 0.8, 0.3), "D": Color(0.45, 1, 0.6)}[g]
			col.a = a
		_label(cr, g, col, fs + (2 if lit else 0))
	if knob_on:
		var lc: Color = {"R": Color(1, 0.4, 0.35), "N": Color(1, 0.75, 0.25), "D": Color(0.35, 0.95, 0.55)}[sel]
		cv.draw_line(Vector2(kr.position.x + kw * 0.3, kr.end.y - 3.0), Vector2(kr.end.x - kw * 0.3, kr.end.y - 3.0), Color(lc, 0.9 * a), 2.0, true)

## the free strip at the bottom between the left and right control groups (x from, x to) — the cockpit dashboard sits there
func free_span() -> Vector2:
	if rects.is_empty():
		_layout()
	var lx := 0.0
	var rx := size.x
	for id in rects:
		var r: Rect2 = rects[id].r
		if r.end.y < size.y * 0.55 or id in ["pause", "cam", "belt", "lights", "dash"]:
			continue
		if r.get_center().x < size.x / 2:
			lx = maxf(lx, r.end.x)
		else:
			rx = minf(rx, r.position.x)
	return Vector2(lx + 8, rx - 8)

## vector icons (same meaning as the web's emoji buttons): horn = trumpet, flash = torch, quick look = eyes + arrow
func _icon(id: String, r: Rect2, col: Color) -> void:
	var c := r.get_center()
	var s := minf(r.size.x, r.size.y) * 0.28
	var lw := maxf(2.0, s * 0.16)
	match id:
		"horn":
			# trumpet: mouthpiece tube widening into a bell, plus sound waves
			var tube := PackedVector2Array([c + Vector2(-s * 1.1, -s * 0.15), c + Vector2(s * 0.2, -s * 0.35), c + Vector2(s * 0.75, -s * 0.85),
				c + Vector2(s * 0.75, s * 0.85), c + Vector2(s * 0.2, s * 0.35), c + Vector2(-s * 1.1, s * 0.15)])
			cv.draw_colored_polygon(tube, Color(0.95, 0.72, 0.2, col.a))
			cv.draw_line(c + Vector2(-s * 1.25, -s * 0.3), c + Vector2(-s * 1.25, s * 0.3), Color(0.95, 0.72, 0.2, col.a), lw)
			for k in 2:
				cv.draw_arc(c + Vector2(s * 0.75, 0), s * (0.55 + 0.4 * k), -0.7, 0.7, 10, col, lw * 0.8, true)
		"flash":
			# torch: handle, head, light rays
			var h := PackedVector2Array([c + Vector2(-s * 1.1, -s * 0.22), c + Vector2(-s * 0.1, -s * 0.22), c + Vector2(-s * 0.1, s * 0.22), c + Vector2(-s * 1.1, s * 0.22)])
			cv.draw_colored_polygon(h, Color(0.35, 0.55, 0.95, col.a))
			cv.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.1, -s * 0.22), c + Vector2(s * 0.35, -s * 0.5), c + Vector2(s * 0.35, s * 0.5), c + Vector2(-s * 0.1, s * 0.22)]), Color(0.55, 0.75, 1.0, col.a))
			for k in [-1, 0, 1]:
				var d := Vector2(cos(k * 0.45), sin(k * 0.45))
				cv.draw_line(c + Vector2(s * 0.5, 0) + d * s * 0.2, c + Vector2(s * 0.5, 0) + d * s * 0.85, Color(1.0, 0.92, 0.5, col.a), lw * 0.8, true)
		"pause":
			for ex in [-s * 0.38, s * 0.38]:
				cv.draw_rect(Rect2(c + Vector2(ex - s * 0.17, -s * 0.62), Vector2(s * 0.34, s * 1.24)), col)
		"cam":
			# camera body + lens; a small letter says the view you are in (C = chase, D = cockpit dash, E = driver's eye)
			var body := Rect2(c + Vector2(-s * 0.95, -s * 0.55), Vector2(s * 1.9, s * 1.2))
			_panel(body, Color(0, 0, 0, 0), col, s * 0.25)
			cv.draw_rect(Rect2(c + Vector2(-s * 0.35, -s * 0.78), Vector2(s * 0.7, s * 0.24)), col)
			cv.draw_arc(c + Vector2(0, s * 0.05), s * 0.36, 0, TAU, 18, col, lw * 0.8, true)
			var v: String = G.SET.get("cam", "chase")
			var lt: String = "C" if v == "chase" else ("D" if v == "cockpit" else "E")
			var fs := int(s * 0.62)
			cv.draw_string(font, c + Vector2(s * 0.62, s * 1.05), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		"belt":
			# seated figure with the belt across
			cv.draw_circle(c + Vector2(-s * 0.1, -s * 0.72), s * 0.24, col)
			cv.draw_line(c + Vector2(-s * 0.15, -s * 0.42), c + Vector2(-s * 0.3, s * 0.35), col, lw * 1.3, true)
			cv.draw_line(c + Vector2(-s * 0.3, s * 0.35), c + Vector2(s * 0.55, s * 0.42), col, lw * 1.3, true)
			cv.draw_line(c + Vector2(s * 0.55, s * 0.42), c + Vector2(s * 0.6, s * 0.95), col, lw * 1.3, true)
			cv.draw_line(c + Vector2(-s * 0.7, -s * 0.5), c + Vector2(s * 0.45, s * 0.2), Color(col.r, col.g, col.b, col.a * 0.85), lw, true)
		"lights":
			# headlamp: a "D" with rays — off = dim, low beam = green rays pointing down, high beam = blue straight rays
			var bm := int(lamps.beam)
			var lc := col if bm == 0 else (Color(0.35, 1.0, 0.45, maxf(col.a, 0.9)) if bm == 1 else Color(0.4, 0.65, 1.0, maxf(col.a, 0.9)))
			var lx := c + Vector2(s * 0.35, 0)
			cv.draw_arc(lx, s * 0.6, -PI / 2, PI / 2, 14, lc, lw, true)
			cv.draw_line(lx + Vector2(0, -s * 0.6), lx + Vector2(0, s * 0.6), lc, lw)
			for k in 3:
				var yy := -s * 0.45 + k * s * 0.45
				cv.draw_line(c + Vector2(-s * 0.95, yy + (s * 0.22 if bm == 1 else 0.0)), c + Vector2(-s * 0.1, yy), lc, lw * 0.9, true)
		"lkL", "lkR":
			var dir := -1.0 if id == "lkL" else 1.0
			var ec := c + Vector2(-dir * s * 0.35, 0)
			for ex in [-s * 0.42, s * 0.42]:
				cv.draw_circle(ec + Vector2(ex, 0), s * 0.36, col)
				cv.draw_circle(ec + Vector2(ex + dir * s * 0.14, 0), s * 0.17, Color(0.08, 0.08, 0.1, col.a))
			var tip := c + Vector2(dir * s * 1.25, 0)
			cv.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-dir * s * 0.45, -s * 0.38), tip + Vector2(-dir * s * 0.45, s * 0.38)]), col)
