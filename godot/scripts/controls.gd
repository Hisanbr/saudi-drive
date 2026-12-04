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
	["shifter", "tap:shift", "lb", 228, 14, 44, 195],
	["bL", "tap:indL", "lb", 16, 24, 66, 40],
	["haz", "tap:haz", "lb", 94, 24, 44, 40],
	["bR", "tap:indR", "lb", 150, 24, 66, 40],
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
]

var IN := {"gas": 0.0, "brake": 0.0, "left": 0.0, "right": 0.0, "horn": 0.0, "flash": 0.0, "lookL": 0.0, "lookR": 0.0}
var wheel_v := 0.0          # -1..1 (WHL.v)
var wheel_id := -1
var wheel_la := 0.0
var look_target := 0.0      # swipe look (radians)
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

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	font = ThemeDB.fallback_font
	show_touch = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("touch")

func lock_rad() -> float:
	var d := float(G.SET.get("wlock", 0))
	if d <= 0.0:
		d = 270.0 if show_touch else 540.0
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
	var left := anc[0] == "l"
	var bottom := anc[1] == "b"
	if side_swap and c[0] not in ["pause", "cam", "belt", "lights"]:
		left = not left   # wheel on the right, pedals on the left
	var px := x if left else size.x - x - w
	var pyy := size.y - y - h if bottom else y
	return Rect2(Vector2(px, pyy), Vector2(w, h))

func _layout() -> void:
	rects.clear()
	for c in DEF:
		if visible_ctl(c[0]):
			rects[c[0]] = {"r": ctl_rect(c), "k": c[1]}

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
	queue_redraw()

# ---------------------------------------------------------------- touch
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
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
				_look_id = -1; look_target = 0.0
	elif ev is InputEventMouseMotion and not show_touch and _look_id == 999:
		look_target = clampf(_look_base + (ev.position.x - _look_x0) / size.x * 3.4, -1.75, 1.75)

func _down(idx: int, p: Vector2) -> void:
	_layout()
	if editing:
		var c := hit(p)
		if c != "":
			_drag = {"id": c, "idx": idx}
		return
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
			var cells := ["K", "P", "R", "N", "D"]
			var ci := clampi(floori((p.y - r2.position.y) / (r2.size.y / cells.size())), 0, cells.size() - 1)
			tapped.emit("shift", cells[ci])
		else:
			tapped.emit(act, null)
		_flash_t[id] = 0.15
		queue_redraw(); return
	ptrs[idx] = id; py[idx] = p.y
	refresh_held()

func _move(idx: int, p: Vector2) -> void:
	if editing:
		if not _drag.is_empty() and _drag.idx == idx:
			var lay: Dictionary = G.SET.get("layout", {})
			lay[_drag.id] = [clampf(p.x / size.x, 0.03, 0.97), clampf(p.y / size.y, 0.05, 0.97)]
			G.SET.layout = lay
			_layout(); queue_redraw()
		return
	if idx == _look_id:
		look_target = clampf(_look_base + (p.x - _look_x0) / size.x * 3.4, -1.75, 1.75); return
	if idx == wheel_id:
		var r: Rect2 = rects["wheel"].r
		var d := p - r.get_center()
		var a := atan2(d.y, d.x)
		var st := 0.0 if d.length() < r.size.x / 2 * 0.22 else G.wrapA(a - wheel_la) / lock_rad()
		wheel_la = a
		wheel_v = clampf(wheel_v + st, -1.0, 1.0)
		queue_redraw(); return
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
		_look_id = -1; look_target = 0.0; return
	if idx == wheel_id:
		wheel_id = -1; return
	py.erase(idx)
	if ptrs.erase(idx):
		refresh_held()

func release_all() -> void:
	ptrs.clear(); py.clear(); wheel_id = -1; _look_id = -1; look_target = 0.0
	for k in keys_held.keys():
		keys_held[k] = false
	kb.gas = false; kb.brake = false
	refresh_held()

# ---------------------------------------------------------------- keyboard (same keys as the web)
const KEYS := {KEY_H: "horn", KEY_F: "flash", KEY_UP: "gas", KEY_W: "gas", KEY_DOWN: "brake", KEY_S: "brake",
	KEY_LEFT: "left", KEY_A: "left", KEY_RIGHT: "right", KEY_D: "right", KEY_COMMA: "lookL", KEY_PERIOD: "lookR"}

func key_event(ev: InputEventKey) -> bool:
	var code: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
	if KEYS.has(code):
		var k: String = KEYS[code]
		keys_held[k] = ev.pressed
		if k == "gas":
			kb.gas = ev.pressed
		elif k == "brake":
			kb.brake = ev.pressed
		return true
	if not ev.pressed or ev.echo:
		return false
	match code:
		KEY_R: tapped.emit("gearRD", null)
		KEY_I, KEY_ENTER: tapped.emit("shift", "K")
		KEY_1: tapped.emit("shift", "P")
		KEY_2: tapped.emit("shift", "R")
		KEY_3: tapped.emit("shift", "N")
		KEY_4: tapped.emit("shift", "D")
		KEY_G: tapped.emit("haz", null)
		KEY_Q, KEY_Z: tapped.emit("indL", null)
		KEY_E, KEY_X: tapped.emit("indR", null)
		KEY_B: tapped.emit("belt", null)
		KEY_L: tapped.emit("lights", null)
		KEY_C: tapped.emit("cam", null)
		KEY_K: tapped.emit("reset", null)
		KEY_ESCAPE, KEY_P: tapped.emit("pause", null)
		KEY_QUOTELEFT: tapped.emit("test", null)
		_: return false
	return true

func key_held(k: String) -> float:
	return 1.0 if keys_held.get(k, false) else 0.0

## per step: keyboard pedals ramp from 5 % to full (+1.2/s), like the web
func step_keys(dt: float) -> void:
	kb.g = minf(1.0, maxf(0.05, kb.g + 1.2 * dt)) if kb.gas else 0.0
	kb.b = minf(1.0, maxf(0.05, kb.b + 1.2 * dt)) if kb.brake else 0.0

func gas() -> float:
	return maxf(IN.gas, kb.g)
func brake() -> float:
	return maxf(IN.brake, kb.b)
func brake_held() -> bool:
	return IN.brake > 0.05 or kb.brake or kb.b > 0.05
func digital() -> float:
	return (maxf(IN.right, key_held("right")) - maxf(IN.left, key_held("left")))
func hold(k: String) -> bool:
	return IN.get(k, 0.0) > 0.0 or keys_held.get(k, false)

# ---------------------------------------------------------------- drawing
var _flash_t := {}
var _sig: Array = []
func _process(dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO; size = vs
	for k in _flash_t.keys():
		_flash_t[k] -= dt
		if _flash_t[k] <= 0:
			_flash_t.erase(k)
	# redraw only when something you can see changed (v0.60: the full-screen redraw every frame cost ~25 ms on the owner's phone)
	var pulse := 0
	if sim and not sim.engine:
		pulse = int(Time.get_ticks_msec() / 120)   # the KEY cell pulses while the engine is off
	var sig := [IN.gas, IN.brake, IN.left, IN.right, IN.horn, IN.flash, IN.lookL, IN.lookR, snappedf(wheel_v, 0.002), lamps.hash(), _flash_t.size(), wheel_id >= 0,
		sim.engine if sim else false, sim.sel if sim else "", fade, editing, size, G.SET.get("btnSize", 1.0), G.SET.get("btnAlpha", 0.85), G.SET.get("layout", {}).hash(),
		G.SET.get("ctl", ""), G.SET.get("side", ""), G.SET.get("cam", ""), pulse, show_touch]
	if sig != _sig:
		_sig = sig
		queue_redraw()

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
	_layout()
	# resting controls are faint (35 % at the default strength; Fainter / Stronger in the editor scale it), full while touched
	var full := minf(1.0, float(G.SET.get("btnAlpha", 0.85)) / 0.85)
	var idle := clampf(IDLE_A * float(G.SET.get("btnAlpha", 0.85)) / 0.85, 0.15, 1.0) * fade
	for id in rects:
		var r: Rect2 = rects[id].r
		var k: String = rects[id].k
		var on: bool = (IN.get(k, 0.0) > 0.0) or _flash_t.has(id) or (editing and not _drag.is_empty() and _drag.id == id)
		var touched: bool = on or (id == "wheel" and wheel_id >= 0) or (id == "shifter" and _flash_t.has(id))
		var alpha := full if (touched or editing) else idle
		match id:
			"wheel": _draw_wheel(r, alpha)
			"shifter": _draw_shifter(r, alpha)
			"gas", "brake": _draw_pedal(r, id, alpha)
			_: _draw_button(r, id, on, alpha)
	if editing:
		draw_string(font, Vector2(size.x / 2 - 220, 40), "Drag the controls. Tap Done in the menu when finished.", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.95))

func _panel(r: Rect2, fill: Color, edge: Color, rad := 10.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill; sb.border_color = edge
	sb.set_border_width_all(2); sb.set_corner_radius_all(int(rad))
	draw_style_box(sb, r)

func _label(r: Rect2, t: String, col := Color.WHITE, fs := 0) -> void:
	var s := fs if fs > 0 else int(clampf(r.size.y * 0.36, 10, 22))
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	draw_string(font, r.get_center() + Vector2(-w / 2, s * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)

## one style for every button: dark glass, rounded corners (30 % of the short side), white vector icon
func _btn_base(r: Rect2, fill: Color, a: float) -> void:
	_panel(r, fill, Color(1, 1, 1, 0.32 * a), minf(r.size.x, r.size.y) * 0.3)

func _draw_button(r: Rect2, id: String, on: bool, a: float) -> void:
	var fill := Color(0.05, 0.06, 0.07, 0.6 * a)
	if on:
		fill = Color(1, 1, 1, 0.38 * a)
	var col := Color(1, 1, 1, a)
	match id:
		"bL", "bR":
			var mine: bool = (lamps.ind == -1 and id == "bL") or (lamps.ind == 1 and id == "bR") or lamps.haz
			if mine and lamps.blink:
				fill = Color(0.2, 0.85, 0.35, maxf(0.8, a))   # a lit signal is always clear, even when the button rests
				col.a = 1.0
			_btn_base(r, fill, a)
			_arrow(r.get_center(), -1.0 if id == "bL" else 1.0, r.size.y * 0.26, col)
		"left", "right":
			_btn_base(r, fill, a)
			_arrow(r.get_center(), -1.0 if id == "left" else 1.0, r.size.y * 0.22, col)
		"haz":
			if lamps.haz and lamps.blink:
				fill = Color(0.9, 0.2, 0.15, maxf(0.8, a))
			_btn_base(r, fill, a)
			var c2 := r.get_center(); var s2 := r.size.y * 0.28
			var rc := Color(1, 1, 1, maxf(a, 0.9)) if lamps.haz and lamps.blink else Color(0.95, 0.3, 0.25, a)
			draw_polyline(PackedVector2Array([c2 + Vector2(0, -s2), c2 + Vector2(s2 * 1.1, s2 * 0.8), c2 + Vector2(-s2 * 1.1, s2 * 0.8), c2 + Vector2(0, -s2)]), rc, maxf(2.0, s2 * 0.18), true)
			var s3 := s2 * 0.45
			draw_polyline(PackedVector2Array([c2 + Vector2(0, -s3 * 0.6), c2 + Vector2(s3 * 1.1, s3 * 1.3), c2 + Vector2(-s3 * 1.1, s3 * 1.3), c2 + Vector2(0, -s3 * 0.6)]), rc, maxf(1.5, s2 * 0.12), true)
		"belt":
			if not lamps.belt:
				fill = Color(0.85, 0.12, 0.12, maxf(0.85, a))   # warning: always clear
				col.a = 1.0
			_btn_base(r, fill, a)
			_icon("belt", r, col)
		"lights":
			_btn_base(r, fill, a)
			_icon("lights", r, col)
		_:
			_btn_base(r, fill, a)
			_icon(id, r, col)

## a signal-style arrow (stem + head)
func _arrow(c: Vector2, dir: float, s: float, col: Color) -> void:
	var tip := c + Vector2(dir * s * 1.3, 0)
	draw_colored_polygon(PackedVector2Array([tip, c + Vector2(dir * s * 0.1, -s), c + Vector2(dir * s * 0.1, -s * 0.42), c + Vector2(-dir * s * 1.2, -s * 0.42),
		c + Vector2(-dir * s * 1.2, s * 0.42), c + Vector2(dir * s * 0.1, s * 0.42), c + Vector2(dir * s * 0.1, s)]), col)

func _draw_pedal(r: Rect2, id: String, a: float) -> void:
	var gas := id == "gas"
	var edge := Color(0.45, 0.9, 0.55, 0.9 * a) if gas else Color(0.95, 0.45, 0.45, 0.9 * a)
	_panel(r, Color(0.05, 0.06, 0.07, 0.6 * a), edge, minf(r.size.x * 0.22, 22.0))
	var amt: float = IN.get(id, 0.0)
	if amt > 0.0:
		var fr := Rect2(Vector2(r.position.x + 3, r.end.y - 3 - (r.size.y - 6) * amt), Vector2(r.size.x - 6, (r.size.y - 6) * amt))
		_panel(fr, Color(edge.r, edge.g, edge.b, 0.4 * a), Color(0, 0, 0, 0), minf(r.size.x * 0.2, 20.0))
	for i in 6:
		var yy := r.position.y + r.size.y * (0.12 + 0.1 * i)
		draw_line(Vector2(r.position.x + r.size.x * 0.2, yy), Vector2(r.end.x - r.size.x * 0.2, yy), Color(1, 1, 1, 0.18 * a), 2.0)
	_label(Rect2(Vector2(r.position.x, r.end.y - 30 * scale_k()), Vector2(r.size.x, 26 * scale_k())), "GAS" if gas else "BRAKE", Color(1, 1, 1, a), int(11 * scale_k()))

func _draw_wheel(r: Rect2, a: float) -> void:
	var c := r.get_center()
	var R := r.size.x / 2
	var ang := wheel_v * lock_rad()
	var col := Color(1, 1, 1, 0.82 * a)
	draw_arc(c, R - 7, 0, TAU, 64, col, 14.0, true)
	for sp in [0.0, 2.0944, 4.18879]:
		var d := Vector2(cos(sp + ang + PI / 2), sin(sp + ang + PI / 2))
		draw_line(c + d * R * 0.22, c + d * (R - 12), col, 11.0, true)
	draw_circle(c, R * 0.24, Color(1, 1, 1, 0.75 * a))
	var top := c + Vector2(sin(ang), -cos(ang)) * (R - 7)
	draw_circle(top, 8, Color(1.0, 0.8, 0.1, a))

func _draw_shifter(r: Rect2, a: float) -> void:
	_panel(r, Color(0.05, 0.06, 0.07, 0.6 * a), Color(1, 1, 1, 0.32 * a), minf(r.size.x * 0.3, 14.0))
	var cells := ["K", "P", "R", "N", "D"]
	var h := r.size.y / cells.size()
	for i in cells.size():
		var cr := Rect2(r.position + Vector2(3, h * i + 2), Vector2(r.size.x - 6, h - 4))
		var t: String = cells[i]
		var active := false
		if sim:
			active = (t == "K" and (not sim.engine)) or (sim.engine and sim.sel == t)
			if t == "K":
				t = "OFF" if sim.engine else "KEY"
		if active:
			var fc := Color(0.95, 0.75, 0.1, 0.95 * a) if cells[i] != "K" else Color(0.85, 0.2, 0.15, 0.9 * a)
			if cells[i] == "K" and sim and not sim.engine:
				fc.a *= 0.6 + 0.4 * sin(Time.get_ticks_msec() / 160.0)
			_panel(cr, fc, Color(0, 0, 0, 0), 9)
		_label(cr, t, Color(0.1, 0.1, 0.1, a) if active and cells[i] != "K" else Color(1, 1, 1, 0.8 * a), int(clampf(h * 0.36, 9, 16)))

## the free strip at the bottom between the left and right control groups (x from, x to) — the cockpit dashboard sits there
func free_span() -> Vector2:
	_layout()
	var lx := 0.0
	var rx := size.x
	for id in rects:
		var r: Rect2 = rects[id].r
		if r.end.y < size.y * 0.55 or id in ["pause", "cam", "belt", "lights"]:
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
			draw_colored_polygon(tube, Color(0.95, 0.72, 0.2, col.a))
			draw_line(c + Vector2(-s * 1.25, -s * 0.3), c + Vector2(-s * 1.25, s * 0.3), Color(0.95, 0.72, 0.2, col.a), lw)
			for k in 2:
				draw_arc(c + Vector2(s * 0.75, 0), s * (0.55 + 0.4 * k), -0.7, 0.7, 10, col, lw * 0.8, true)
		"flash":
			# torch: handle, head, light rays
			var h := PackedVector2Array([c + Vector2(-s * 1.1, -s * 0.22), c + Vector2(-s * 0.1, -s * 0.22), c + Vector2(-s * 0.1, s * 0.22), c + Vector2(-s * 1.1, s * 0.22)])
			draw_colored_polygon(h, Color(0.35, 0.55, 0.95, col.a))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.1, -s * 0.22), c + Vector2(s * 0.35, -s * 0.5), c + Vector2(s * 0.35, s * 0.5), c + Vector2(-s * 0.1, s * 0.22)]), Color(0.55, 0.75, 1.0, col.a))
			for k in [-1, 0, 1]:
				var d := Vector2(cos(k * 0.45), sin(k * 0.45))
				draw_line(c + Vector2(s * 0.5, 0) + d * s * 0.2, c + Vector2(s * 0.5, 0) + d * s * 0.85, Color(1.0, 0.92, 0.5, col.a), lw * 0.8, true)
		"pause":
			for ex in [-s * 0.38, s * 0.38]:
				draw_rect(Rect2(c + Vector2(ex - s * 0.17, -s * 0.62), Vector2(s * 0.34, s * 1.24)), col)
		"cam":
			# camera body + lens; a small letter says the view you are in (C = chase, D = cockpit dash, E = driver's eye)
			var body := Rect2(c + Vector2(-s * 0.95, -s * 0.55), Vector2(s * 1.9, s * 1.2))
			_panel(body, Color(0, 0, 0, 0), col, s * 0.25)
			draw_rect(Rect2(c + Vector2(-s * 0.35, -s * 0.78), Vector2(s * 0.7, s * 0.24)), col)
			draw_arc(c + Vector2(0, s * 0.05), s * 0.36, 0, TAU, 18, col, lw * 0.8, true)
			var v: String = G.SET.get("cam", "chase")
			var lt: String = "C" if v == "chase" else ("D" if v == "cockpit" else "E")
			var fs := int(s * 0.62)
			draw_string(font, c + Vector2(s * 0.62, s * 1.05), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		"belt":
			# seated figure with the belt across
			draw_circle(c + Vector2(-s * 0.1, -s * 0.72), s * 0.24, col)
			draw_line(c + Vector2(-s * 0.15, -s * 0.42), c + Vector2(-s * 0.3, s * 0.35), col, lw * 1.3, true)
			draw_line(c + Vector2(-s * 0.3, s * 0.35), c + Vector2(s * 0.55, s * 0.42), col, lw * 1.3, true)
			draw_line(c + Vector2(s * 0.55, s * 0.42), c + Vector2(s * 0.6, s * 0.95), col, lw * 1.3, true)
			draw_line(c + Vector2(-s * 0.7, -s * 0.5), c + Vector2(s * 0.45, s * 0.2), Color(col.r, col.g, col.b, col.a * 0.85), lw, true)
		"lights":
			# headlamp: a "D" with rays — off = dim, low beam = green rays pointing down, high beam = blue straight rays
			var bm := int(lamps.beam)
			var lc := col if bm == 0 else (Color(0.35, 1.0, 0.45, maxf(col.a, 0.9)) if bm == 1 else Color(0.4, 0.65, 1.0, maxf(col.a, 0.9)))
			var lx := c + Vector2(s * 0.35, 0)
			draw_arc(lx, s * 0.6, -PI / 2, PI / 2, 14, lc, lw, true)
			draw_line(lx + Vector2(0, -s * 0.6), lx + Vector2(0, s * 0.6), lc, lw)
			for k in 3:
				var yy := -s * 0.45 + k * s * 0.45
				draw_line(c + Vector2(-s * 0.95, yy + (s * 0.22 if bm == 1 else 0.0)), c + Vector2(-s * 0.1, yy), lc, lw * 0.9, true)
		"lkL", "lkR":
			var dir := -1.0 if id == "lkL" else 1.0
			var ec := c + Vector2(-dir * s * 0.35, 0)
			for ex in [-s * 0.42, s * 0.42]:
				draw_circle(ec + Vector2(ex, 0), s * 0.36, col)
				draw_circle(ec + Vector2(ex + dir * s * 0.14, 0), s * 0.17, Color(0.08, 0.08, 0.1, col.a))
			var tip := c + Vector2(dir * s * 1.25, 0)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-dir * s * 0.45, -s * 0.38), tip + Vector2(-dir * s * 0.45, s * 0.38)]), col)
