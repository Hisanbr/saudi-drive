extends Control
class_name WalkPad
## M3: touch controls for walking — a floating stick on the left half (put your thumb down anywhere there), drag on the
## right half to look around, a round ACTION button (shows what it does: "Enter", "Get in", …) and a pause button.
## Keyboard / mouse on a PC: WASD or arrows, mouse drag to look, E / Space / Enter = action, Esc = pause.

signal act()
signal paused()

var move := Vector2.ZERO
var _look := Vector2.ZERO
var stick := {"id": -1, "c": Vector2.ZERO, "p": Vector2.ZERO}
var look := {"id": -1, "p": Vector2.ZERO}
var action_label := ""
var keys := {}
var k := 1.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func take_look() -> Vector2:
	var l := _look; _look = Vector2.ZERO
	return l

func set_action(label: String) -> void:
	if label != action_label:
		action_label = label; queue_redraw()

func _act_rect() -> Rect2:
	var r := 46.0 * k
	return Rect2(size.x - r * 2.0 - 34.0 * k, size.y - r * 2.0 - 40.0 * k, r * 2.0, r * 2.0)

func _pause_rect() -> Rect2:
	return Rect2(size.x - 54.0 * k, 12.0 * k, 42.0 * k, 42.0 * k)

func release() -> void:
	stick.id = -1; look.id = -1; move = Vector2.ZERO; keys.clear(); queue_redraw()

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		var p: Vector2 = ev.position
		if ev.pressed:
			if _act_rect().grow(8).has_point(p):
				if action_label != "":
					act.emit()
			elif _pause_rect().grow(8).has_point(p):
				paused.emit()
			elif p.x < size.x * 0.45 and stick.id < 0:
				stick = {"id": ev.index, "c": p, "p": p}
			elif look.id < 0:
				look = {"id": ev.index, "p": p}
		else:
			if ev.index == stick.id:
				stick.id = -1; move = Vector2.ZERO
			if ev.index == look.id:
				look.id = -1
		queue_redraw(); accept_event()
	elif ev is InputEventScreenDrag:
		if ev.index == stick.id:
			stick.p = ev.position
			var R := 60.0 * k
			var dv: Vector2 = (stick.p - stick.c) / R
			if dv.length() > 1.0:
				stick.c = stick.p - dv.normalized() * R   # the stick follows your thumb past its edge
				dv = dv.normalized()
			move = Vector2(dv.x, -dv.y)
			queue_redraw()
		elif ev.index == look.id:
			var dd: Vector2 = ev.position - look.p
			look.p = ev.position
			var s := 3.2 / maxf(size.x, 1.0)
			_look += Vector2(dd.x * s, -dd.y * s)
		accept_event()

func key_event(ev: InputEventKey) -> void:
	keys[ev.keycode] = ev.pressed
	if ev.pressed and not ev.echo and ev.keycode in [KEY_E, KEY_SPACE, KEY_ENTER]:
		if action_label != "":
			act.emit()
	var kx := int(keys.get(KEY_D, false) or keys.get(KEY_RIGHT, false)) - int(keys.get(KEY_A, false) or keys.get(KEY_LEFT, false))
	var ky := int(keys.get(KEY_W, false) or keys.get(KEY_UP, false)) - int(keys.get(KEY_S, false) or keys.get(KEY_DOWN, false))
	if stick.id < 0:
		move = Vector2(kx, ky)

func _draw() -> void:
	var R := 60.0 * k
	# stick: a faint ring where your thumb went down (or a hint ring bottom-left)
	var c: Vector2 = stick.c if stick.id >= 0 else Vector2(110.0 * k, size.y - 110.0 * k)
	draw_circle(c, R, Color(0.08, 0.1, 0.12, 0.45))
	draw_arc(c, R, 0, TAU, 40, Color(0.4, 0.86, 0.95, 0.6), 2.0 * k, true)
	var kp: Vector2 = stick.p if stick.id >= 0 else c
	draw_circle(kp, 24.0 * k, Color(0.85, 0.92, 0.95, 0.85))
	# action button
	var ar := _act_rect()
	var on := action_label != ""
	draw_circle(ar.get_center(), ar.size.x / 2, Color(0.08, 0.1, 0.12, 0.92 if on else 0.35))
	draw_arc(ar.get_center(), ar.size.x / 2, 0, TAU, 48, Color(0.88, 0.75, 0.42, 1.0 if on else 0.3), 3.0 * k, true)
	if on:
		var f := ThemeDB.fallback_font
		var fs := int(15 * k)
		var lines := action_label.split("\n")
		var y0 := ar.get_center().y - (lines.size() - 1) * fs * 0.6
		for i in lines.size():
			var w := f.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(f, Vector2(ar.get_center().x - w / 2, y0 + i * fs * 1.2 + fs * 0.35), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.8))
	# pause
	var pr := _pause_rect()
	draw_rect(pr, Color(0.08, 0.1, 0.12, 0.8))
	draw_rect(Rect2(pr.position + Vector2(pr.size.x * 0.32, pr.size.y * 0.25), Vector2(pr.size.x * 0.12, pr.size.y * 0.5)), Color.WHITE)
	draw_rect(Rect2(pr.position + Vector2(pr.size.x * 0.56, pr.size.y * 0.25), Vector2(pr.size.x * 0.12, pr.size.y * 0.5)), Color.WHITE)
