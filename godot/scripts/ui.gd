class_name UI
extends CanvasLayer
## Screens and HUD: main menu (very dark forest green, humble), pause menu with tabs (Drive · Controls · View ·
## Sound & feel · Graphics), the speed box, one side column of toasts (never over the road), FPS box,
## "Return to the road" chip, mirrors, and the Dr.-Driving-style dashboard strip for the cockpit view.

signal action(name: String, arg)

const GREEN := Color("#0b2216")
var theme_ := Theme.new()
var root := Control.new()
var menu := Control.new()
var pause := Control.new()
var hud := Control.new()
var speed_lbl := Label.new()
var gear_lbl := Label.new()
var limit_box := Control.new()
var limit_val := 0
var toasts := VBoxContainer.new()
var fps_lbl := Label.new()
var chip := Label.new()
var road_lbl := Label.new()
var dash: Control
var mirror_rect := TextureRect.new()
var side_l := TextureRect.new()
var side_r := TextureRect.new()
var prox := ColorRect.new()
var edit_bar := HBoxContainer.new()
var tab_box := VBoxContainer.new()
var tabs_row := HBoxContainer.new()
var cur_tab := "drive"
var build_label := ""
var car_name := ""

func _ready() -> void:
	layer = 5
	_theme()
	root.theme = theme_
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	for c in [hud, pause, menu]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(c)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()
	_build_pause()
	pause.visible = false

func _theme() -> void:
	theme_.default_font_size = 17
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(1, 1, 1, 0.08); sb.set_corner_radius_all(10); sb.set_content_margin_all(10)
	sb.border_color = Color(1, 1, 1, 0.18); sb.set_border_width_all(1)
	var sbh := sb.duplicate(); sbh.bg_color = Color(1, 1, 1, 0.16)
	var sbp := sb.duplicate(); sbp.bg_color = Color(0.85, 0.7, 0.25, 0.35)
	theme_.set_stylebox("normal", "Button", sb)
	theme_.set_stylebox("hover", "Button", sbh)
	theme_.set_stylebox("pressed", "Button", sbp)
	theme_.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme_.set_color("font_color", "Button", Color(0.95, 0.95, 0.92))
	theme_.set_color("font_color", "Label", Color(0.95, 0.95, 0.92))

func _panel_style(alpha := 0.72) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.05, 0.06, 0.07, alpha); sb.set_corner_radius_all(12); sb.set_content_margin_all(8)
	return sb

# ---------------------------------------------------------------- HUD
func _build_hud() -> void:
	var sp := PanelContainer.new(); sp.add_theme_stylebox_override("panel", _panel_style())
	sp.position = Vector2(12, 10); sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", -6); sp.add_child(vb)
	speed_lbl.add_theme_font_size_override("font_size", 34); speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_lbl.custom_minimum_size = Vector2(110, 0)
	gear_lbl.add_theme_font_size_override("font_size", 13); gear_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_lbl.modulate = Color(1, 1, 1, 0.75)
	vb.add_child(speed_lbl); vb.add_child(gear_lbl)
	hud.add_child(sp)
	limit_box = Control.new(); limit_box.position = Vector2(140, 14); limit_box.custom_minimum_size = Vector2(50, 50); limit_box.size = Vector2(50, 50)
	limit_box.draw.connect(_draw_limit); limit_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(limit_box)
	road_lbl.position = Vector2(200, 20); road_lbl.add_theme_font_size_override("font_size", 14); road_lbl.modulate = Color(1, 1, 1, 0.85)
	road_lbl.add_theme_constant_override("outline_size", 4); road_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hud.add_child(road_lbl)
	toasts.position = Vector2(12, 104); toasts.custom_minimum_size = Vector2(300, 0); toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_theme_constant_override("separation", 6)
	hud.add_child(toasts)
	fps_lbl.position = Vector2(14, 84); fps_lbl.add_theme_font_size_override("font_size", 12); fps_lbl.visible = false
	fps_lbl.add_theme_constant_override("outline_size", 4); fps_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hud.add_child(fps_lbl)
	chip.text = "  Return to the road  "; chip.visible = false; chip.add_theme_font_size_override("font_size", 15)
	var cs := _panel_style(0.8); cs.bg_color = Color(0.75, 0.45, 0.1, 0.9); chip.add_theme_stylebox_override("normal", cs)
	chip.set_anchors_preset(Control.PRESET_CENTER_TOP); chip.position = Vector2(-90, 64)
	hud.add_child(chip)
	for m in [mirror_rect, side_l, side_r]:
		m.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; m.stretch_mode = TextureRect.STRETCH_SCALE; m.flip_h = true
		m.visible = false; m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(m)
	prox.color = Color(1, 0, 0, 0); prox.set_anchors_preset(Control.PRESET_FULL_RECT); prox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(prox)
	dash = Control.new(); dash.visible = false; dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash.draw.connect(_draw_dash)
	hud.add_child(dash)
	edit_bar.visible = false
	edit_bar.set_anchors_preset(Control.PRESET_CENTER_TOP); edit_bar.position = Vector2(-260, 56)
	for pr in [["Smaller", "btn-"], ["Bigger", "btn+"], ["Fainter", "alpha-"], ["Stronger", "alpha+"], ["Reset", "layout-reset"], ["Done", "edit-done"]]:
		var b := Button.new(); b.text = pr[0]; var key: String = pr[1]
		b.pressed.connect(func(): action.emit(key, null))
		edit_bar.add_child(b)
	root.add_child(edit_bar)

func _draw_limit() -> void:
	if limit_val <= 0:
		return
	var c := Vector2(25, 25)
	limit_box.draw_circle(c, 24, Color(0.82, 0.1, 0.1))
	limit_box.draw_circle(c, 18.5, Color.WHITE)
	var f := ThemeDB.fallback_font
	var t := "—" if limit_val >= 999 else str(limit_val)
	var fs := 17 if t.length() < 3 else 14
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	limit_box.draw_string(f, c + Vector2(-w / 2, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)

func set_hud(kmh: float, sel: String, engine: bool, limit: int, road: String) -> void:
	speed_lbl.text = str(roundi(kmh))
	gear_lbl.text = "km/h · " + (sel if engine else "OFF")
	if limit != limit_val:
		limit_val = limit; limit_box.queue_redraw()
	road_lbl.text = road

func toast(text: String, secs := 2.0, kind := "hint") -> void:
	var max_n := 1 if root.size.y < 430 else 2
	while toasts.get_child_count() >= max_n:
		var old := toasts.get_child(0)
		toasts.remove_child(old); old.queue_free()
	var p := PanelContainer.new()
	var st := _panel_style(0.85)
	if kind == "good":
		st.bg_color = Color(0.08, 0.35, 0.16, 0.9)
	elif kind == "bad":
		st.bg_color = Color(0.45, 0.07, 0.07, 0.9)
	p.add_theme_stylebox_override("panel", st)
	var l := Label.new(); l.text = text; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(290, 0)
	l.add_theme_font_size_override("font_size", 15)
	p.add_child(l); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_child(p)
	get_tree().create_timer(secs).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free())

func set_fps(on: bool, txt: String) -> void:
	fps_lbl.visible = on
	fps_lbl.text = txt

# ---------------------------------------------------------------- cockpit dashboard strip
var dash_data := {"kmh": 0.0, "rpm": 0.0, "red": 6500.0, "sel": "P", "ind": 0, "blink": false, "beam": 0, "belt": true, "haz": false}
func _draw_dash() -> void:
	var r := Rect2(Vector2.ZERO, dash.size)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.03, 0.03, 0.035, 0.96); sb.corner_radius_top_left = 40; sb.corner_radius_top_right = 40
	dash.draw_style_box(sb, r)
	var h := r.size.y
	var f := ThemeDB.fallback_font
	var gauge := func(c: Vector2, R: float, frac: float, txt: String, sub: String, red_from: float) -> void:
		dash.draw_arc(c, R, deg_to_rad(135), deg_to_rad(405), 48, Color(1, 1, 1, 0.25), 3.0, true)
		if red_from < 1.0:
			dash.draw_arc(c, R, deg_to_rad(135 + 270 * red_from), deg_to_rad(405), 16, Color(0.9, 0.15, 0.1), 4.0, true)
		for i in 11:
			var a := deg_to_rad(135 + 27 * i)
			dash.draw_line(c + Vector2(cos(a), sin(a)) * (R - 8), c + Vector2(cos(a), sin(a)) * R, Color(1, 1, 1, 0.7), 2.0)
		var na := deg_to_rad(135 + 270 * clampf(frac, 0.0, 1.0))
		dash.draw_line(c, c + Vector2(cos(na), sin(na)) * (R - 6), Color(1.0, 0.4, 0.1), 3.0, true)
		dash.draw_circle(c, 5, Color(0.8, 0.8, 0.8))
		var w: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(R * 0.42)).x
		dash.draw_string(f, c + Vector2(-w / 2, R * 0.62), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(R * 0.42), Color.WHITE)
		var w2: float = f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, int(R * 0.2)).x
		dash.draw_string(f, c + Vector2(-w2 / 2, R * 0.88), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, int(R * 0.2), Color(1, 1, 1, 0.6))
	var R := h * 0.42
	var cx := r.size.x / 2
	gauge.call(Vector2(cx - R * 1.25, h * 0.56), R, dash_data.kmh / 260.0, str(roundi(dash_data.kmh)), "km/h", 1.0)
	gauge.call(Vector2(cx + R * 1.25, h * 0.56), R, dash_data.rpm / 8000.0, dash_data.sel, "x1000 rpm", dash_data.red / 8000.0)
	var lamp := func(x: float, col: Color, on_: bool, label: String) -> void:
		dash.draw_circle(Vector2(x, h * 0.2), 7, col if on_ else Color(col.r, col.g, col.b, 0.15))
		var w3: float = f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		dash.draw_string(f, Vector2(x - w3 / 2, h * 0.2 + 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.5))
	var bl: bool = dash_data.blink
	lamp.call(cx - 40, Color(0.2, 1.0, 0.3), (dash_data.ind == -1 or dash_data.haz) and bl, "L")
	lamp.call(cx + 40, Color(0.2, 1.0, 0.3), (dash_data.ind == 1 or dash_data.haz) and bl, "R")
	lamp.call(cx - 14, Color(0.3, 0.5, 1.0), dash_data.beam == 2, "high")
	lamp.call(cx + 14, Color(1.0, 0.2, 0.15), not dash_data.belt, "belt")

func set_cockpit(on: bool, data: Dictionary) -> void:
	dash.visible = on
	if on:
		var h := clampf(root.size.y * 0.27, 90, 190)
		var w := minf(root.size.x * 0.46, h * 3.4)
		dash.position = Vector2(root.size.x / 2 - w / 2, root.size.y - h)
		dash.size = Vector2(w, h)
		dash_data = data
		dash.queue_redraw()

func place_mirrors(rear: bool, sides: bool) -> void:
	var W := root.size.x
	mirror_rect.visible = rear
	var mw := clampf(W * 0.3, 180, 384); var mh := mw / 4.0
	mirror_rect.position = Vector2(W / 2 - mw / 2, 8); mirror_rect.size = Vector2(mw, mh)
	side_l.visible = sides; side_r.visible = sides
	var sw := mw * 0.42; var sh := mh * 0.9
	side_l.position = Vector2(W / 2 - mw / 2 - sw - 10, 12); side_l.size = Vector2(sw, sh)
	side_r.position = Vector2(W / 2 + mw / 2 + 10, 12); side_r.size = Vector2(sw, sh)

# ---------------------------------------------------------------- main menu
func show_menu(car: String, color_i: int, time: String) -> void:
	for c in menu.get_children():
		c.queue_free()
	menu.visible = true; hud.visible = false; pause.visible = false
	var bg := ColorRect.new(); bg.color = GREEN; bg.set_anchors_preset(Control.PRESET_FULL_RECT); menu.add_child(bg)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); menu.add_child(cc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); cc.add_child(vb)
	var t := Label.new(); t.text = "Road to KSA: Rukhsa"; t.add_theme_font_size_override("font_size", 38); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var by := Label.new(); by.text = "H I S A N   E N T E R P R I S E S"; by.add_theme_font_size_override("font_size", 12); by.modulate = Color(1, 1, 1, 0.55)
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t); vb.add_child(by)
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 10); vb.add_child(sp)
	var mk := func(txt: String, key: String, arg = null) -> Button:
		var b := Button.new(); b.text = txt; b.custom_minimum_size = Vector2(360, 46)
		b.pressed.connect(func(): action.emit(key, arg))
		vb.add_child(b); return b
	mk.call("Free drive · Jeddah", "drive")
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.add_theme_constant_override("separation", 8); vb.add_child(row)
	for pr in [["◀", -1], [car, 0], ["▶", 1]]:
		var b2 := Button.new(); b2.text = pr[0]; var d: int = pr[1]
		b2.custom_minimum_size = Vector2(52 if d != 0 else 240, 46)
		if d != 0:
			b2.pressed.connect(func(): action.emit("car", d))
		row.add_child(b2)
	var crow := HBoxContainer.new(); crow.alignment = BoxContainer.ALIGNMENT_CENTER; crow.add_theme_constant_override("separation", 8); vb.add_child(crow)
	var cols: Array = G.data["cars"]["colors"]
	for i in cols.size():
		var b3 := Button.new(); b3.custom_minimum_size = Vector2(46, 34)
		var st := StyleBoxFlat.new(); st.bg_color = Color.html(cols[i]); st.set_corner_radius_all(8)
		st.border_color = Color(1, 0.85, 0.3) if i == color_i else Color(1, 1, 1, 0.3); st.set_border_width_all(3 if i == color_i else 1)
		b3.add_theme_stylebox_override("normal", st); b3.add_theme_stylebox_override("hover", st); b3.add_theme_stylebox_override("pressed", st)
		var ii := i
		b3.pressed.connect(func(): action.emit("color", ii))
		crow.add_child(b3)
	mk.call("Time of day: " + time.capitalize(), "time-cycle")
	var foot := Label.new(); foot.text = "Godot test build " + build_label; foot.add_theme_font_size_override("font_size", 11)
	foot.modulate = Color(1, 1, 1, 0.4); foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(foot)

func show_play() -> void:
	menu.visible = false; pause.visible = false; hud.visible = true

# ---------------------------------------------------------------- pause menu with tabs
func _build_pause() -> void:
	var bg := ColorRect.new(); bg.color = Color(0.02, 0.07, 0.04, 0.88); bg.set_anchors_preset(Control.PRESET_FULL_RECT); pause.add_child(bg)
	var mc := MarginContainer.new(); mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + s, 18)
	pause.add_child(mc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); mc.add_child(vb)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 10); vb.add_child(top)
	var res := Button.new(); res.text = "▶  Resume"; res.custom_minimum_size = Vector2(180, 44); res.pressed.connect(func(): action.emit("resume", null))
	top.add_child(res)
	var ver := Label.new(); ver.name = "ver"; ver.modulate = Color(1, 1, 1, 0.5); ver.add_theme_font_size_override("font_size", 12)
	ver.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(ver)
	tabs_row.add_theme_constant_override("separation", 6); vb.add_child(tabs_row)
	for pr in [["drive", "Drive"], ["controls", "Controls"], ["view", "View"], ["sound", "Sound & feel"], ["graphics", "Graphics"]]:
		var b := Button.new(); b.text = pr[1]; b.toggle_mode = true; var key: String = pr[0]
		b.pressed.connect(func(): show_tab(key))
		b.name = key
		tabs_row.add_child(b)
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; vb.add_child(sc)
	tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(tab_box)

func show_pause(ver: String) -> void:
	pause.visible = true
	(pause.find_child("ver", true, false) as Label).text = "Road to KSA: Rukhsa · Godot " + ver + " · " + car_name
	show_tab(G.SET.get("ptab", "drive"))

const OPTS := {
	"ctl": [["wheel", "Wheel"], ["buttons", "Buttons"], ["tilt", "Tilt the phone"]],
	"wlock": [[0, "Auto (phone 270°, PC 540°)"], [180, "180°"], [270, "270°"], [360, "360°"], [540, "540° (real car)"]],
	"steer": [[0.8, "Gentle"], [1.0, "Normal"], [1.2, "Quick"]],
	"ret": [[0.6, "Slow"], [1.0, "Normal"], [1.6, "Quick"]],
	"side": [["left", "Wheel left"], ["right", "Wheel right"]],
	"tiltInv": [[false, "Normal"], [true, "Inverted"]],
	"cam": [["chase", "Chase"], ["cockpit", "Cockpit"], ["driver", "Driver's eye"]],
	"mirror": [[true, "On"], [false, "Off"]], "sidemir": [[true, "On"], [false, "Off"]], "aids": [[true, "On"], [false, "Off"]],
	"snd": [[true, "On"], [false, "Off"]], "vib": [["off", "Off"], ["light", "Light"], ["strong", "Strong"]],
	"quality": [["auto", "Auto"], ["high", "High"], ["medium", "Medium"], ["low", "Low"], ["lowest", "Lowest"]],
	"tex": [["auto", "Auto (phone 1K, PC 2K)"], ["low", "Low (no download)"], ["medium", "Medium 1K"], ["high", "High 2K"]],
	"carDetail": [["auto", "Auto (phone light)"], ["light", "Light"], ["full", "Full"]],
	"time": [["day", "Day"], ["sunset", "Sunset"], ["night", "Night"]],
	"fps": [[false, "Hidden"], [true, "Shown"]],
}

func _opt_row(label: String, key: String) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10)
	var l := Label.new(); l.text = label; l.custom_minimum_size = Vector2(230, 0); h.add_child(l)
	var b := Button.new(); b.custom_minimum_size = Vector2(260, 40)
	var list: Array = OPTS[key]
	var cur = G.SET.get(key)
	var idx := 0
	for i in list.size():
		if str(list[i][0]) == str(cur):
			idx = i
	b.text = list[idx][1]
	b.pressed.connect(func():
		var ni := (idx + 1) % list.size()
		action.emit("set", [key, list[ni][0]])
		show_tab(cur_tab))
	h.add_child(b)
	tab_box.add_child(h)

func _btn_row(items: Array) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10)
	for it in items:
		var b := Button.new(); b.text = it[0]; b.custom_minimum_size = Vector2(220, 42); var k: String = it[1]
		b.pressed.connect(func(): action.emit(k, null))
		h.add_child(b)
	tab_box.add_child(h)

func show_tab(t: String) -> void:
	cur_tab = t
	G.SET.ptab = t
	for b in tabs_row.get_children():
		(b as Button).button_pressed = b.name == t
	for c in tab_box.get_children():
		c.queue_free()
	match t:
		"drive":
			_btn_row([["Back on the road", "reset"], ["Restart", "restart"]])
			_btn_row([["Main menu", "menu"]])
		"controls":
			_opt_row("Steering control", "ctl"); _opt_row("Steering lock", "wlock"); _opt_row("Sensitivity", "steer")
			_opt_row("Wheel return", "ret"); _opt_row("Wheel side", "side"); _opt_row("Tilt direction", "tiltInv")
			_btn_row([["Edit controls (move, size)", "edit"]])
		"view":
			_opt_row("Camera", "cam"); _opt_row("Rear-view mirror", "mirror"); _opt_row("Side mirrors", "sidemir"); _opt_row("Driving aids", "aids")
		"sound":
			_opt_row("Sound", "snd"); _opt_row("Vibration", "vib")
		"graphics":
			_opt_row("Quality", "quality"); _opt_row("Textures (restarts)", "tex"); _opt_row("Your car detail (restarts)", "carDetail")
			_opt_row("Time of day", "time"); _opt_row("Show FPS", "fps")
