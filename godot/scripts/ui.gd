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

# ---------------------------------------------------------------- cockpit dashboard (Dr.-Driving style, like the web v0.37+)
var dash_data := {"kmh": 0.0, "rpm": 0.0, "red": 6500.0, "sel": "P", "ind": 0, "blink": false, "beam": 0, "belt": true, "haz": false, "park": false}
var dash_span := Vector2.ZERO   # free strip between the control groups (set by main)

func _gauge(c: Vector2, R: float, frac: float, max_v: int, step_v: int, label_div: int, red_from: float, unit: String) -> void:
	var f := ThemeDB.fallback_font
	var a0 := deg_to_rad(135.0)
	var span := deg_to_rad(270.0)
	dash.draw_arc(c, R, a0, a0 + span, 64, Color(1, 1, 1, 0.18), 2.0, true)
	if red_from < 1.0:
		dash.draw_arc(c, R - 3, a0 + span * red_from, a0 + span, 24, Color(0.92, 0.12, 0.1), 5.0, true)
	var n := max_v / step_v
	for i in n + 1:
		var a := a0 + span * float(i) / n
		var dv := Vector2(cos(a), sin(a))
		var major := (i * step_v) % (step_v * 2) == 0 or n <= 10
		dash.draw_line(c + dv * (R - (12.0 if major else 7.0)), c + dv * R, Color(1, 1, 1, 0.9 if major else 0.5), 2.0 if major else 1.0, true)
		if major:
			var t := str(i * step_v / label_div)
			var fs := int(R * 0.16)
			var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			dash.draw_string(f, c + dv * (R - 26.0 * R / 90.0) + Vector2(-w / 2, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.92))
	var na := a0 + span * clampf(frac, 0.0, 1.0)
	dash.draw_line(c - Vector2(cos(na), sin(na)) * R * 0.12, c + Vector2(cos(na), sin(na)) * (R - 10), Color(1.0, 0.25, 0.1), 3.5, true)
	dash.draw_circle(c, R * 0.09, Color(0.25, 0.25, 0.27))
	var fs2 := int(R * 0.13)
	var w2 := f.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	dash.draw_string(f, c + Vector2(-w2 / 2, R * 0.55), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1, 1, 1, 0.5))

func _draw_dash() -> void:
	var r := Rect2(Vector2.ZERO, dash.size)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.025, 0.027, 0.03, 0.97); sb.set_corner_radius_all(18)
	dash.draw_style_box(sb, r)
	var h := r.size.y
	var w := r.size.x
	var f := ThemeDB.fallback_font
	var d := dash_data
	var R := minf(h * 0.44, w * 0.2)
	_gauge(Vector2(w * 0.22, h * 0.55), R, d.kmh / 200.0, 200, 10, 1, 1.0, "km/h")
	_gauge(Vector2(w * 0.78, h * 0.55), R, d.rpm / 8000.0, 8000, 500, 1000, d.red / 8000.0, "×1000 rpm")
	# middle: digital speed + gear
	var cx := w / 2
	var t := str(roundi(d.kmh))
	var fs := int(h * 0.27)
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	dash.draw_string(f, Vector2(cx - tw / 2, h * 0.56), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var u := "km/h"; var uw := f.get_string_size(u, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.08)).x
	dash.draw_string(f, Vector2(cx - uw / 2, h * 0.67), u, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.08), Color(1, 1, 1, 0.5))
	var g: String = d.sel
	var gw := f.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.16)).x
	dash.draw_string(f, Vector2(cx - gw / 2, h * 0.86), g, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.16), Color(0.35, 0.9, 0.45))
	# icon row: ◀ (left signal) · high beam · belt · hazard · P · ▶ (right signal)
	var y := h * 0.17
	var s := h * 0.07
	var bl: bool = d.blink
	var dim := 0.16
	var green := Color(0.2, 1.0, 0.35)
	var on_l: bool = (d.ind == -1 or d.haz) and bl
	var on_r: bool = (d.ind == 1 or d.haz) and bl
	var arrow := func(x: float, dir: float, on_: bool) -> void:
		var col := green if on_ else Color(green.r, green.g, green.b, dim)
		var tip := Vector2(x + dir * s * 1.2, y)
		dash.draw_colored_polygon(PackedVector2Array([tip, Vector2(x, y - s), Vector2(x, y - s * 0.4), Vector2(x - dir * s, y - s * 0.4), Vector2(x - dir * s, y + s * 0.4), Vector2(x, y + s * 0.4), Vector2(x, y + s)]), col)
	arrow.call(cx - w * 0.17, -1.0, on_l)
	arrow.call(cx + w * 0.17, 1.0, on_r)
	# high beam: a "D" lamp with horizontal rays, blue
	var hb := Color(0.3, 0.55, 1.0, 1.0 if d.beam == 2 else dim)
	var hx := cx - w * 0.08
	dash.draw_arc(Vector2(hx + s * 0.2, y), s * 0.8, -PI / 2, PI / 2, 12, hb, 2.5, true)
	dash.draw_line(Vector2(hx + s * 0.2, y - s * 0.8), Vector2(hx + s * 0.2, y + s * 0.8), hb, 2.5)
	for k in 3:
		var yy := y - s * 0.55 + k * s * 0.55
		dash.draw_line(Vector2(hx - s * 0.9, yy), Vector2(hx - s * 0.15, yy), hb, 2.0)
	# belt: a red seated figure when not buckled
	var bc := Color(1.0, 0.2, 0.15, 1.0 if not d.belt else dim)
	var bx := cx - w * 0.025
	dash.draw_circle(Vector2(bx, y - s * 0.75), s * 0.28, bc)
	dash.draw_line(Vector2(bx, y - s * 0.4), Vector2(bx - s * 0.15, y + s * 0.5), bc, 3.0)
	dash.draw_line(Vector2(bx - s * 0.15, y + s * 0.5), Vector2(bx + s * 0.55, y + s * 0.55), bc, 3.0)
	dash.draw_line(Vector2(bx - s * 0.5, y - s * 0.4), Vector2(bx + s * 0.4, y + s * 0.2), Color(bc.r, bc.g, bc.b, bc.a * 0.8), 2.0)
	# hazard: red triangle outline
	var hc := Color(1.0, 0.25, 0.2, 1.0 if d.haz and bl else dim)
	var tx := cx + w * 0.035
	dash.draw_polyline(PackedVector2Array([Vector2(tx, y - s), Vector2(tx + s, y + s * 0.75), Vector2(tx - s, y + s * 0.75), Vector2(tx, y - s)]), hc, 2.5, true)
	# P (parking) in a circle, amber when in P
	var pc := Color(1.0, 0.7, 0.15, 1.0 if d.park else dim)
	var px := cx + w * 0.095
	dash.draw_arc(Vector2(px, y), s * 0.85, 0, TAU, 20, pc, 2.0, true)
	var pw := f.get_string_size("P", HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.3)).x
	dash.draw_string(f, Vector2(px - pw / 2, y + s * 0.45), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.3), pc)

func set_cockpit(on: bool, data: Dictionary) -> void:
	dash.visible = on
	if on:
		var h := clampf(root.size.y * 0.27, 96, 200)
		var x0 := dash_span.x if dash_span.y > dash_span.x + 200 else root.size.x * 0.27
		var x1 := dash_span.y if dash_span.y > dash_span.x + 200 else root.size.x * 0.73
		var w := minf(x1 - x0, h * 3.6)
		dash.position = Vector2((x0 + x1) / 2 - w / 2, root.size.y - h)
		dash.size = Vector2(w, h)
		dash_data = data
		dash.queue_redraw()

var _mirror_shader: Shader
func _mirror_mat() -> ShaderMaterial:
	## rounded corners + a dark frame, like a real mirror (the picture is also flipped left-right)
	if _mirror_shader == null:
		_mirror_shader = Shader.new()
		_mirror_shader.code = """shader_type canvas_item;
uniform vec2 px_size = vec2(300.0, 80.0);
uniform float radius = 14.0;
void fragment() {
	vec2 p = UV * px_size;
	vec2 q = abs(p - px_size * 0.5) - (px_size * 0.5 - vec2(radius));
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	vec4 c = texture(TEXTURE, vec2(1.0 - UV.x, UV.y));
	float frame = smoothstep(-5.0, -3.5, d);
	c.rgb = mix(c.rgb, vec3(0.05), frame);
	c.a = 1.0 - smoothstep(-1.0, 0.5, d);
	COLOR = c;
}"""
	var m := ShaderMaterial.new(); m.shader = _mirror_shader
	return m

func place_mirrors(rear: bool, sides: bool) -> void:
	var W := root.size.x
	if mirror_rect.material == null:
		for m in [mirror_rect, side_l, side_r]:
			m.material = _mirror_mat(); m.flip_h = false
	mirror_rect.visible = rear
	var mw := clampf(W * 0.24, 170, 330); var mh := mw / 3.6
	mirror_rect.position = Vector2(W / 2 - mw / 2, 6); mirror_rect.size = Vector2(mw, mh)
	side_l.visible = sides; side_r.visible = sides
	var sw := mw * 0.36; var sh := mh * 0.82
	side_l.position = Vector2(W / 2 - mw / 2 - sw - 12, 12); side_l.size = Vector2(sw, sh)
	side_r.position = Vector2(W / 2 + mw / 2 + 12, 12); side_r.size = Vector2(sw, sh)
	for m in [mirror_rect, side_l, side_r]:
		(m.material as ShaderMaterial).set_shader_parameter("px_size", m.size)
		(m.material as ShaderMaterial).set_shader_parameter("radius", minf(m.size.y * 0.3, 16.0))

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
			_btn_row([["Speed test (60 s)", "speedtest"], ["Main menu", "menu"]])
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

## a result box with selectable text (so the line can be copied) and an OK button
func show_result(title: String, text: String) -> void:
	var p := PanelContainer.new()
	var st := _panel_style(0.94); st.set_content_margin_all(16); p.add_theme_stylebox_override("panel", st)
	p.set_anchors_preset(Control.PRESET_CENTER); p.custom_minimum_size = Vector2(minf(root.size.x * 0.8, 820), 0)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); p.add_child(vb)
	var t := Label.new(); t.text = title; vb.add_child(t)
	var te := TextEdit.new(); te.text = text; te.editable = false; te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = Vector2(0, 110); te.add_theme_font_size_override("font_size", 15)
	te.add_theme_color_override("font_readonly_color", Color(1, 1, 1)); vb.add_child(te)
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_END; vb.add_child(row)
	var cp := Button.new(); cp.text = "Copy"; cp.pressed.connect(func(): DisplayServer.clipboard_set(text); cp.text = "Copied ✓"); row.add_child(cp)
	var okb := Button.new(); okb.text = "OK"; okb.pressed.connect(func(): p.queue_free()); row.add_child(okb)
	root.add_child(p)
	p.position = root.size / 2 - p.custom_minimum_size / 2 - Vector2(0, 80)
