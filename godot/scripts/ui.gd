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
var rear_cam := TextureRect.new()
var rear_lines := Control.new()
var rear_kmh := 0
var mirror_rect := TextureRect.new()
var side_l := TextureRect.new()
var side_r := TextureRect.new()
var prox := ColorRect.new()
var edit_bar := HBoxContainer.new()
var tab_box := VBoxContainer.new()
var tabs_row := HBoxContainer.new()
var cur_tab := "drive"
var build_label := ""
var fines_box: PanelContainer
var fines_lbl := Label.new()
var mist_lbl := Label.new()
var gps: PanelContainer
var gps_icon: Control
var gps_main := Label.new()
var gps_sub := Label.new()
var gps_kind := ""
var mini: Control
var map_btn := Button.new()
var mini_hide := Button.new()
const COMPASS := 58.0
var pulse := Control.new()   # v0.90: three thin edge strips (the old full-screen layer cost ~4 ms a frame on the phone)
var pulse_on := false
var mapper: Control          # full-screen map (MapView)
var mini_data := {}          # set by main: {net, x, y, a, route_pts}
var drive_btn: Button
var load_note: Label
var load_frac := 0.0
var car_name := ""

func _ready() -> void:
	layer = 5
	_theme()
	root.theme = theme_
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	for c in [hud, pause, menu]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(c)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()
	_build_pause()
	pause.visible = false

## g6-b: one look for every screen (menu, options, questions, disclaimer): deep green, gold accent, calm flat buttons
const GOLD := Color(0.88, 0.75, 0.42)
const INK := Color(0.95, 0.95, 0.92)
func _sbox(bg: Color, border: Color, rad := 10, bw := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = bg; sb.set_corner_radius_all(rad); sb.set_content_margin_all(10)
	sb.border_color = border; sb.set_border_width_all(bw); sb.anti_aliasing = true
	return sb

func _theme() -> void:
	theme_.default_font_size = 17
	theme_.set_stylebox("normal", "Button", _sbox(Color(0.05, 0.11, 0.08, 0.82), Color(1, 1, 1, 0.14)))
	theme_.set_stylebox("hover", "Button", _sbox(Color(0.08, 0.16, 0.11, 0.9), Color(GOLD, 0.55)))
	theme_.set_stylebox("pressed", "Button", _sbox(Color(GOLD, 0.3), Color(GOLD, 0.9)))
	theme_.set_stylebox("disabled", "Button", _sbox(Color(0.05, 0.08, 0.06, 0.5), Color(1, 1, 1, 0.06)))
	theme_.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme_.set_color("font_color", "Button", INK)
	theme_.set_color("font_pressed_color", "Button", Color(1, 0.95, 0.8))
	theme_.set_color("font_hover_color", "Button", Color(1, 1, 0.97))
	theme_.set_color("font_disabled_color", "Button", Color(INK, 0.4))
	theme_.set_color("font_color", "Label", INK)
	theme_.set_color("font_color", "CheckBox", INK)
	theme_.set_stylebox("normal", "CheckBox", StyleBoxEmpty.new())
	theme_.set_stylebox("pressed", "CheckBox", StyleBoxEmpty.new())
	theme_.set_stylebox("hover", "CheckBox", StyleBoxEmpty.new())
	theme_.set_stylebox("hover_pressed", "CheckBox", StyleBoxEmpty.new())
	theme_.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())

func _panel_style(alpha := 0.72) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.05, 0.06, 0.07, alpha); sb.set_corner_radius_all(12); sb.set_content_margin_all(8)
	return sb

# ---------------------------------------------------------------- HUD (v0.70 redesign)
## One style everywhere: dark glass panels, 12 px corners, 8 px grid, one font. Layout (cockpit and chase share it):
##   top-left  = one small block: [speed (chase only)] [limit sign] [fines total + mistakes]
##   top-centre = cockpit only: a smaller rear mirror with the side mirrors attached
##   top-right = GPS turn arrow + distance, mini-map under it (tap it = full map), then the 2 x 2 icon buttons
##   left edge = one toast column under the block (max 2, never over the road, slides in and away)
##   bottom centre = cockpit only: the slim curved dash strip (~18 % of the screen height) between the control groups
const M := 12.0                    # screen margin
const GAP := 8.0                   # spacing grid
const TW := 290.0                  # toast width
const GPS_W := 252.0
const MINI := 112.0
var status: PanelContainer
var spd_box := VBoxContainer.new()
var toast_room := 200.0            # height free for toasts (down to the wheel group)
var cockpit_on := false
var _last := {}                    # last texts set (labels only change when the text does)

func _glass(alpha := 0.62) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.04, 0.05, 0.06, alpha); sb.set_corner_radius_all(12); sb.set_content_margin_all(GAP)
	sb.content_margin_top = 5; sb.content_margin_bottom = 5
	sb.border_color = Color(1, 1, 1, 0.1); sb.set_border_width_all(1)
	return sb

# ---------------------------------------------------------------- g10 HUD skin (art only: layout + contents unchanged)
## Solid, high-contrast panels with a real background, crisp edges, a cyan accent, no glow and nothing live: pre-made
## textures (tools/hud-skin.py -> textures/hud/) drawn as 9-slice boxes.
const CYAN := Color(0.13, 0.83, 0.93)
static var _hud_tex := {}
static func hud_tex(n: String) -> Texture2D:
	if not _hud_tex.has(n):
		var p := "res://textures/hud/%s.png" % n
		_hud_tex[n] = load(p) if ResourceLoader.exists(p) else null
	return _hud_tex[n]

## a 9-slice box from a HUD texture (falls back to the old flat glass if the texture is missing)
static func skin_box(n: String, margin := 16.0) -> StyleBox:
	var t := hud_tex(n)
	if t == null:
		var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.07, 0.09, 0.11); sb.set_corner_radius_all(12)
		sb.border_color = Color(0.29, 0.34, 0.39); sb.set_border_width_all(1)
		return sb
	var st := StyleBoxTexture.new(); st.texture = t
	st.texture_margin_left = margin; st.texture_margin_right = margin; st.texture_margin_top = margin; st.texture_margin_bottom = margin
	return st

func _skin_panel() -> StyleBox:
	var sb := skin_box("panel")
	sb.content_margin_left = GAP; sb.content_margin_right = GAP; sb.content_margin_top = 5; sb.content_margin_bottom = 7
	return sb

var strip := Control.new()        # g10: slim solid strip across the bottom, raised notch in the middle for the speedometer
var strip_bar: NinePatchRect
var notch: NinePatchRect
var strip_k := 1.0                # the controls' size factor (set by main)
func _build_strip(parent: Control) -> void:
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE; strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(strip)
	strip_bar = NinePatchRect.new(); strip_bar.texture = hud_tex("strip"); strip_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip_bar.patch_margin_top = 6; strip_bar.patch_margin_bottom = 6
	strip.add_child(strip_bar)
	notch = NinePatchRect.new(); notch.texture = hud_tex("notch"); notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notch.patch_margin_left = 48; notch.patch_margin_right = 48
	strip.add_child(notch)

func place_strip() -> void:
	if strip_bar == null:
		return
	var W := root.size.x; var H := root.size.y
	var hs := roundf(50.0 * strip_k)
	strip_bar.position = Vector2(0, H - hs); strip_bar.size = Vector2(W, hs)
	notch.visible = false
	if dash.visible and dash.position.y + dash.size.y >= H - 12.0:
		var r := Rect2(dash.position, dash.size)
		var c := r.get_center()
		var nt := r.position.y + 4.0
		var nw := r.size.x * 0.8
		if dash_style == "gt":
			var R := r.size.y * 0.46
			nt = c.y - R - 7.0; nw = 2.0 * R + 30.0
		var nh := (H - hs + 2.0) - nt
		if nh > 8.0:
			notch.visible = true
			notch.position = Vector2(c.x - nw / 2.0 - 44.0, nt); notch.size = Vector2(nw + 88.0, nh)

func _lbl(l: Label, fs: int, a := 1.0) -> void:
	l.add_theme_font_size_override("font_size", fs); l.modulate = Color(1, 1, 1, a); l.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _build_hud() -> void:
	# top-left block
	# g5-b (owner notes 3 + 11): a slim SOLID strip with only the fines total and the mistakes. The speed moved to the GT
	# readout at the bottom centre (every view); the limit sign moved into the GPS card (it belongs to the road).
	var sst := _skin_panel(); sst.content_margin_top = 4; sst.content_margin_bottom = 6; sst.content_margin_left = 12; sst.content_margin_right = 12
	status = PanelContainer.new(); status.add_theme_stylebox_override("panel", sst); status.position = Vector2(M, M - 4)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); row.alignment = BoxContainer.ALIGNMENT_CENTER; status.add_child(row)
	_lbl(speed_lbl, 27); _lbl(gear_lbl, 11, 0.7)   # kept for callers (not shown: the GT readout has the speed)
	spd_box.add_child(speed_lbl); spd_box.add_child(gear_lbl)
	limit_box = Control.new(); limit_box.custom_minimum_size = Vector2(44, 44); limit_box.size = Vector2(44, 44)
	limit_box.draw.connect(_draw_limit); limit_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl(fines_lbl, 17); _lbl(mist_lbl, 12, 0.72)
	fines_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; mist_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(fines_lbl); row.add_child(mist_lbl)
	fines_box = status
	hud.add_child(status)
	# GPS (top right, left of the buttons)
	gps = PanelContainer.new(); var gst := _skin_panel(); gst.set_content_margin_all(6); gst.content_margin_bottom = 8; gps.add_theme_stylebox_override("panel", gst)
	gps.mouse_filter = Control.MOUSE_FILTER_IGNORE; gps.custom_minimum_size = Vector2(GPS_W, 0)
	var gh := HBoxContainer.new(); gh.add_theme_constant_override("separation", GAP); gps.add_child(gh)
	gh.add_child(limit_box)   # g5-b: the speed limit of the road you are on, next to its name
	gps_icon = Control.new(); gps_icon.custom_minimum_size = Vector2(44, 44); gps_icon.draw.connect(_draw_gps_icon); gh.add_child(gps_icon)
	var gv := VBoxContainer.new(); gv.add_theme_constant_override("separation", -1); gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gv.alignment = BoxContainer.ALIGNMENT_CENTER; gh.add_child(gv)
	_lbl(gps_main, 18); _lbl(gps_sub, 13, 0.8)
	for l in [gps_main, gps_sub]:
		l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; l.custom_minimum_size = Vector2(GPS_W - 70, 0)
	gv.add_child(gps_main); gv.add_child(gps_sub)
	hud.add_child(gps)
	# mini-map under the GPS; the whole disc is the Map button
	mini = Control.new(); mini.custom_minimum_size = Vector2(MINI, MINI); mini.size = Vector2(MINI, MINI); mini.draw.connect(_draw_mini)
	mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# everything drawn in the mini-map is cut to its disc (roads and the route used to run across the whole screen)
	hud.add_child(mini)
	map_btn.text = ""; map_btn.flat = true; map_btn.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus"]:
		map_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	map_btn.pressed.connect(func():
		if G.SET.get("mini", true):
			action.emit("map-open", null)
		else:
			action.emit("set", ["mini", true]))   # g5-b: the compass grows back into the mini-map
	root.add_child(map_btn)
	# g5-b (owner note 11): a small "–" on the disc hides the mini-map; it shrinks to a compass
	mini_hide.text = "–"; mini_hide.focus_mode = Control.FOCUS_NONE; mini_hide.custom_minimum_size = Vector2(30, 30)
	mini_hide.add_theme_font_size_override("font_size", 18)
	var hs := _glass(1.0); hs.set_corner_radius_all(15); hs.set_content_margin_all(0)
	for st in ["normal", "hover", "pressed", "focus"]:
		mini_hide.add_theme_stylebox_override(st, hs)
	mini_hide.pressed.connect(func(): action.emit("set", ["mini", false]))
	root.add_child(mini_hide)
	# red pulse (owner N9): a thin band on the top and side edges only — never over the dash
	pulse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(pulse); pulse.visible = false
	var pm := _pulse_mat()
	for side in 3:   # 0 top, 1 left, 2 right: only these strips are drawn
		var r := ColorRect.new(); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; r.material = pm
		r.set_meta("side", side)
		if side == 0:
			r.anchor_right = 1.0; r.offset_bottom = 18.0
		else:
			r.anchor_left = 0.0 if side == 1 else 1.0; r.anchor_right = r.anchor_left; r.anchor_bottom = 0.8
			r.offset_left = 0.0 if side == 1 else -22.0; r.offset_right = 22.0 if side == 1 else 0.0
		pulse.add_child(r)
	toasts.custom_minimum_size = Vector2(TW, 0); toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_theme_constant_override("separation", 6)
	hud.add_child(toasts)
	_lbl(fps_lbl, 11, 0.85); fps_lbl.visible = false
	fps_lbl.add_theme_constant_override("outline_size", 4); fps_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hud.add_child(fps_lbl)
	chip.text = "Return to the road"; chip.visible = false; chip.add_theme_font_size_override("font_size", 15)
	var cs := _glass(0.9); cs.bg_color = Color(0.75, 0.45, 0.1, 0.92); chip.add_theme_stylebox_override("normal", cs)
	hud.add_child(chip)
	road_lbl.visible = false
	for m in [mirror_rect, side_l, side_r]:
		m.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; m.stretch_mode = TextureRect.STRETCH_SCALE; m.flip_h = true
		m.visible = false; m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(m)
	prox.color = Color(1, 0, 0, 0); prox.visible = false; prox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); prox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(prox)
	dash = Control.new(); dash.visible = false; dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash.draw.connect(_draw_dash)
	# v0.90 (owner note 17): the cockpit dash sits UNDER the touch controls (layer 3 < controls 4), so buttons placed over
	# it (quick look) stay visible and usable; it shows and hides with the HUD
	var dl := CanvasLayer.new(); dl.layer = 3; add_child(dl)
	var dhold := Control.new(); dhold.mouse_filter = Control.MOUSE_FILTER_IGNORE; dhold.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dl.add_child(dhold); _build_strip(dhold); dhold.add_child(dash)
	# g5-b: reverse camera picture (bottom centre while in R, every view) with parking guide lines
	rear_cam.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; rear_cam.stretch_mode = TextureRect.STRETCH_SCALE
	rear_cam.visible = false; rear_cam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dhold.add_child(rear_cam)
	rear_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE; rear_lines.draw.connect(_draw_rear_lines)
	rear_cam.add_child(rear_lines)
	hud.visibility_changed.connect(func(): dl.visible = hud.is_visible_in_tree())
	edit_bar.visible = false
	edit_bar.set_anchors_preset(Control.PRESET_CENTER_TOP); edit_bar.position = Vector2(-330, 56)
	for pr in [["Smaller", "btn-"], ["Bigger", "btn+"], ["Fainter", "alpha-"], ["Stronger", "alpha+"], ["Dash −", "dash-"], ["Dash +", "dash+"], ["Reset", "layout-reset"], ["Done", "edit-done"]]:
		var b := Button.new(); b.text = pr[0]; var key: String = pr[1]
		b.pressed.connect(func(): action.emit(key, null))
		edit_bar.add_child(b)
	root.add_child(edit_bar)

func _draw_limit() -> void:
	if limit_val <= 0:
		return
	var c := limit_box.size / 2
	var R := minf(c.x, c.y) - 1
	limit_box.draw_circle(c, R, Color(0.82, 0.1, 0.1))
	limit_box.draw_circle(c, R * 0.77, Color.WHITE)
	var f := ThemeDB.fallback_font
	var t := "—" if limit_val >= 999 else str(limit_val)
	var fs := int(R * (0.78 if t.length() < 3 else 0.62))
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	limit_box.draw_string(f, c + Vector2(-w / 2, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK)

func _set_text(l: Label, key: String, t: String) -> void:
	if _last.get(key, null) != t:
		_last[key] = t; l.text = t

func set_fines(tmin: int, tmax: int, mistakes: int) -> void:
	# g5-b: one figure — the lowest amount, what is actually issued for a first offence (was a min–max range)
	_set_text(fines_lbl, "f", "SAR " + sar(tmin))
	_set_text(mist_lbl, "m", ("· %d mistake%s" % [mistakes, "" if mistakes == 1 else "s"]) if mistakes > 0 else "· No mistakes")
	var red := tmin > 0
	if _last.get("fr", null) != red:
		_last.fr = red
		fines_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.42) if red else Color(0.6, 1.0, 0.7))

## 36250 -> "36,250"
static func sar(v: int) -> String:
	var s := str(absi(v))
	var o := ""
	while s.length() > 3:
		o = "," + s.substr(s.length() - 3) + o; s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + o

func set_gps(kind: String, main_t: String, sub_t: String) -> void:
	_set_text(gps_main, "gm", main_t); _set_text(gps_sub, "gs", sub_t)
	gps_sub.visible = sub_t != ""
	if kind != gps_kind:
		gps_kind = kind; gps_icon.queue_redraw()

func _draw_gps_icon() -> void:
	var c := gps_icon.size / 2
	gps_icon.draw_circle(c, 21, Color(0.08, 0.55, 0.28))
	var col := Color.WHITE
	var k := gps_kind
	if k == "free" or k == "":
		# compass needle
		gps_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -14), c + Vector2(5, 0), c + Vector2(-5, 0)]), Color(1.0, 0.35, 0.3))
		gps_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 14), c + Vector2(5, 0), c + Vector2(-5, 0)]), Color(0.92, 0.95, 0.95))
		return
	if k == "arrive":
		gps_icon.draw_circle(c + Vector2(0, -4), 9, col); gps_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 0), c + Vector2(8, 0), c + Vector2(0, 16)]), col)
		gps_icon.draw_circle(c + Vector2(0, -4), 4, Color(0.08, 0.55, 0.28)); return
	if k.begins_with("ring"):
		gps_icon.draw_arc(c, 10, 0, TAU, 24, col, 4.0, true)
		gps_icon.draw_line(c + Vector2(0, 20), c + Vector2(0, 10), col, 4.0)
		var t := k.substr(4)
		var f := ThemeDB.fallback_font
		gps_icon.draw_string(f, c + Vector2(-5, 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
		return
	var ang := 0.0
	if k == "R":
		ang = PI / 2
	elif k == "L":
		ang = -PI / 2
	gps_icon.draw_line(c + Vector2(0, 16), c + Vector2(0, 0), col, 5.0)
	var dirv := Vector2(sin(ang), -cos(ang)) if k != "U" else Vector2(0, 1)
	var tip := c + dirv * 12.0 + (Vector2(0, -4) if k != "U" else Vector2(-8, 0))
	if k == "U":
		gps_icon.draw_arc(c + Vector2(-4, 0), 4, PI, TAU, 8, col, 5.0)
		tip = c + Vector2(-8, 10)
	else:
		gps_icon.draw_line(c, tip, col, 5.0)
	var perp := Vector2(-dirv.y, dirv.x)
	gps_icon.draw_colored_polygon(PackedVector2Array([tip + dirv * 7.0, tip + perp * 7.0, tip - perp * 7.0]), col)

## mini-map: heading-up, roads around you, the GPS route in green; "MAP" at the bottom (tap = full map)
func _draw_mini() -> void:
	var R := mini.size.x / 2.0
	var c := Vector2(R, R)
	if not G.SET.get("mini", true):
		# g5-b: the hidden mini-map is a compass — N points north, heading-up like the map
		mini.draw_circle(c, R, Color(0.06, 0.07, 0.08, 0.95))
		mini.draw_arc(c, R - 1, 0, TAU, 40, Color(1, 1, 1, 0.35), 1.5, true)
		var a: float = float(mini_data.get("a", 0.0))
		var nv := Vector2(sin(-a), -cos(-a))
		var pv := Vector2(-nv.y, nv.x)
		var L := R * 0.55
		mini.draw_colored_polygon(PackedVector2Array([c + nv * L, c + pv * R * 0.17, c - pv * R * 0.17]), Color(1.0, 0.35, 0.3))
		mini.draw_colored_polygon(PackedVector2Array([c - nv * L, c + pv * R * 0.17, c - pv * R * 0.17]), Color(0.92, 0.95, 0.95))
		var fn := ThemeDB.fallback_font
		var lp := c + nv * (R - 8.0)
		mini.draw_string(fn, lp + Vector2(-4, 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.8, 0.75))
		return
	mini.draw_circle(c, R, Color(0.06, 0.07, 0.08, 0.82))

## g9 speed: the mini-map's roads are drawn ONCE (world metres, in 300 m cells) and only moved / turned each frame.
## (It used to redraw every road of the city 10 times a second: a 5–8 ms spike on the phone = the stutter.)
const MINI_CELL := 300.0
const MINI_M := 220.0        # metres from the centre to the edge
var _mini_net: Net = null
var _mini_pivot: Node2D
var _mini_world: Node2D
var _mini_route: Node2D
var _mini_top: Control
var _mini_cells := {}        # Vector2i -> Node2D
var _mini_cell_at := Vector2(1e9, 1e9)
var _mini_route_sig := []
var _mini_route_pts: Array = []
var _mini_target = null
var _mini_mat: ShaderMaterial

func _mini_setup() -> void:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform vec2 c = vec2(0.0);
uniform float r = 56.0;
varying vec2 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
void fragment() { if (distance(wp, c) > r) { discard; } }"""
	_mini_mat = ShaderMaterial.new(); _mini_mat.shader = sh
	_mini_pivot = Node2D.new(); _mini_pivot.material = _mini_mat
	mini.add_child(_mini_pivot)
	_mini_world = Node2D.new(); _mini_world.use_parent_material = true
	_mini_pivot.add_child(_mini_world)
	_mini_route = Node2D.new(); _mini_route.use_parent_material = true
	_mini_route.draw.connect(_draw_mini_route)
	_mini_world.add_child(_mini_route)
	_mini_top = Control.new(); _mini_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini_top.draw.connect(_draw_mini_top)
	mini.add_child(_mini_top)

## the roads of one network, cut into cells (built once per city)
func _mini_build(net: Net) -> void:
	_mini_net = net
	for k in _mini_cells:
		(_mini_cells[k] as Node2D).queue_free()
	_mini_cells.clear()
	var runs := {}    # cell -> Array of [PackedVector2Array, width]
	for e in net.edges:
		var pts: Array = []
		if e.straight:
			var A := Vector2(e.x0, e.y0); var B := Vector2(e.x1, e.y1)
			var n := maxi(1, ceili(A.distance_to(B) / 120.0))
			for i in n + 1:
				pts.append(A.lerp(B, float(i) / n))
		else:
			for k in e.knots:
				pts.append(Net.at(e, k))
		var w := float(e.hw) * 1.6
		var cur := PackedVector2Array(); var cell := Vector2i(1 << 30, 0)
		for i in pts.size():
			var q: Vector2 = pts[i]
			var L := Vector2(q.x, -q.y)
			if i > 0:
				var mid: Vector2 = (pts[i - 1] + q) / 2.0
				var ck := Vector2i(floori(mid.x / MINI_CELL), floori(mid.y / MINI_CELL))
				if ck != cell:
					if cur.size() >= 2:
						runs.get_or_add(cell, []).append([cur, w])
					var p0: Vector2 = pts[i - 1]
					cur = PackedVector2Array([Vector2(p0.x, -p0.y)]); cell = ck
				cur.append(L)
		if cur.size() >= 2:
			runs.get_or_add(cell, []).append([cur, w])
	for ck in runs:
		var nd := Node2D.new(); nd.use_parent_material = true; nd.visible = false
		var rr: Array = runs[ck]
		nd.draw.connect(func():
			var min_w := 2.0 / (mini.size.x / 2.0 / MINI_M)
			for run in rr:
				nd.draw_polyline(run[0], Color(0.62, 0.64, 0.68), maxf(min_w, float(run[1]))))
		_mini_world.add_child(nd); _mini_world.move_child(nd, 0)
		_mini_cells[ck] = nd
	_mini_cell_at = Vector2(1e9, 1e9)

func _draw_mini_route() -> void:
	var sc := mini.size.x / 2.0 / MINI_M
	var rp := _mini_route_pts
	if rp.size() >= 2:
		var pl := PackedVector2Array()
		for p in rp:
			pl.append(Vector2(p.x, -p.y))
		_mini_route.draw_polyline(pl, Color(0.2, 0.9, 0.45), 4.0 / sc)
	if _mini_target != null:
		_mini_route.draw_circle(Vector2(_mini_target.x, -_mini_target.y), 6.0 / sc, Color(0.2, 0.9, 0.45))

func _draw_mini_top() -> void:
	if not G.SET.get("mini", true):
		return
	var R := mini.size.x / 2.0
	var c := Vector2(R, R)
	_mini_top.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(6, 7), c + Vector2(-6, 7)]), Color.WHITE)
	_mini_top.draw_arc(c, R - 1, 0, TAU, 64, Color(1, 1, 1, 0.35), 1.5, true)
	var f := ThemeDB.fallback_font
	var tr2 := Rect2(Vector2(R - 22, R * 2 - 22), Vector2(44, 17))
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.04, 0.05, 0.06, 0.85); sb.set_corner_radius_all(8)
	_mini_top.draw_style_box(sb, tr2)
	var w := f.get_string_size("MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_mini_top.draw_string(f, tr2.get_center() + Vector2(-w / 2, 4), "MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.9))

## every frame (cheap): move and turn the drawn roads under the arrow
func mini_update(net: Net, x: float, y: float, a: float, route_pts: Array, target) -> void:
	mini_data = {"net": net, "x": x, "y": y, "a": a}
	if _mini_pivot == null:
		_mini_setup()
	var shown: bool = G.SET.get("mini", true)
	_mini_pivot.visible = shown
	if not shown:
		mini.queue_redraw()   # the compass turns (tiny drawing)
		return
	if net != _mini_net:
		_mini_build(net)
	var R := mini.size.x / 2.0
	var sc := R / MINI_M
	if _mini_top.size != mini.size:
		_mini_top.size = mini.size; _mini_top.queue_redraw(); mini.queue_redraw()
		for k in _mini_cells:
			(_mini_cells[k] as Node2D).queue_redraw()
		_mini_route.queue_redraw()
	_mini_pivot.position = Vector2(R, R); _mini_pivot.rotation = -a; _mini_pivot.scale = Vector2(sc, sc)
	_mini_world.position = Vector2(-x, y)
	_mini_mat.set_shader_parameter("c", mini.global_position + Vector2(R, R)); _mini_mat.set_shader_parameter("r", R)
	if Vector2(x, y).distance_to(_mini_cell_at) > 40.0:
		_mini_cell_at = Vector2(x, y)
		var reach := MINI_M * 1.5
		for k in _mini_cells:
			var ck: Vector2i = k
			var cc := (Vector2(ck) + Vector2(0.5, 0.5)) * MINI_CELL
			(_mini_cells[k] as Node2D).visible = absf(cc.x - x) < reach + MINI_CELL / 2.0 and absf(cc.y - y) < reach + MINI_CELL / 2.0
	var sig := [route_pts.size(), route_pts[0] if route_pts.size() > 0 else null, route_pts[-1] if route_pts.size() > 0 else null, target]
	if sig != _mini_route_sig:
		_mini_route_sig = sig; _mini_route_pts = route_pts; _mini_target = target
		_mini_route.queue_redraw()

## lays out the top row every frame (cheap: positions only). col_x = left edge of the icon buttons, left_top = top of the wheel group
func layout_hud(col_x := -1.0, left_top := -1.0, gears := Rect2()) -> void:
	var W := root.size.x
	var H := root.size.y
	cockpit_on = G.SET.get("cam", "chase") == "cockpit" or G.SET.get("cam", "chase") == "driver"
	var right := col_x if col_x > 0.0 else W - 100.0
	limit_box.visible = limit_val > 0
	# the turn arrow only while a route is on (or the compass when there is no limit sign, e.g. open ground)
	gps_icon.visible = not (gps_kind == "free" or gps_kind == "") or limit_val <= 0
	status.position = Vector2(M, M - 4)
	status.size = Vector2.ZERO   # shrink to content
	gps.size = Vector2.ZERO
	gps.position = Vector2(right - GAP - gps.size.x, M - 4)
	var shown: bool = G.SET.get("mini", true)
	var ms := MINI if shown else COMPASS
	if mini.size.x != ms:
		mini.custom_minimum_size = Vector2(ms, ms); mini.size = Vector2(ms, ms)
		mini.queue_redraw()
	mini.position = Vector2(gps.position.x + gps.size.x - ms, gps.position.y + gps.size.y + GAP)
	map_btn.position = mini.position; map_btn.size = mini.size
	map_btn.visible = hud.visible
	mini_hide.visible = hud.visible and shown and mini.visible
	mini_hide.position = mini.position + Vector2(-6, -4)
	var y := status.position.y + status.size.y + GAP
	if gears.size.x > 0.0 and gears.position.x < W / 2 and gears.position.y < H * 0.4:
		y = maxf(y, gears.end.y + GAP)   # v0.90: the gears strip sits under the panel; fps line and cards go below it
	fps_lbl.position = Vector2(M + 2, y - 2)
	if fps_lbl.visible:
		y += 16.0
	toasts.position = Vector2(M, y)
	var bottom := left_top if left_top > 0.0 else H * 0.38
	toast_room = bottom - GAP - y
	# chip under the mirrors (cockpit) or at the top (chase)
	var chip_y := (mirror_rect.position.y + mirror_rect.size.y + GAP) if mirror_rect.visible else M
	chip.position = Vector2(W / 2 - chip.size.x / 2, chip_y)

func _max_toasts() -> int:
	return 2 if toast_room >= 104.0 else 1

func _pulse_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float k = 0.0;
void fragment() {
	// UV is inside each strip: the top strip fades downwards, the side strips fade inwards and towards the bottom
	float top = 1.0 - UV.y;
	COLOR = vec4(0.95, 0.0, 0.0, top * k);
}"""
	var m := ShaderMaterial.new(); m.shader = sh
	return m

var _side_mat: ShaderMaterial
func _side_shader() -> ShaderMaterial:
	if _side_mat == null:
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
uniform float k = 0.0;
uniform float flip = 0.0;
void fragment() {
	float dx = mix(UV.x, 1.0 - UV.x, flip);
	COLOR = vec4(0.95, 0.0, 0.0, (1.0 - dx) * (1.0 - smoothstep(0.69, 1.0, UV.y)) * k);
}"""
		_side_mat = ShaderMaterial.new(); _side_mat.shader = sh
	return _side_mat

## owner N9: fines above the limit make a thin band at the screen edges pulse red (uncomfortable, never over the dash)
func set_pulse(on: bool, t: float) -> void:
	pulse.visible = on
	if on:
		var k := 0.55 + 0.4 * (0.5 + 0.5 * sin(t * 4.0))
		for r in pulse.get_children():
			var side: int = r.get_meta("side")
			if side > 0 and not (r.material is ShaderMaterial and r.material.shader.code.contains("flip")):
				r.material = _side_shader().duplicate(); r.material.set_shader_parameter("flip", 1.0 if side == 2 else 0.0)
			(r.material as ShaderMaterial).set_shader_parameter("k", k)

func set_hud(kmh: float, sel: String, engine: bool, limit: int, road: String) -> void:
	_set_text(speed_lbl, "s", str(roundi(kmh)))
	_set_text(gear_lbl, "g", "km/h · " + (sel if engine else "OFF"))
	if limit != limit_val:
		limit_val = limit; limit_box.queue_redraw()
	road_lbl.text = road

# ---- toasts: one column at the left edge, max 2, slide in from the left and away again
func _style_for(kind: String) -> StyleBoxFlat:
	# g10: solid cards with a crisp edge (no see-through); the colour says the kind
	var st := _glass(1.0); st.content_margin_top = 4; st.content_margin_bottom = 4
	st.bg_color = Color(0.08, 0.1, 0.12); st.border_color = Color(0.29, 0.34, 0.39); st.set_border_width_all(1)
	st.border_width_bottom = 2; st.border_color = Color(0.29, 0.34, 0.39)
	match kind:
		"fine": st.bg_color = Color(0.45, 0.07, 0.06); st.border_color = Color(1, 0.42, 0.36)
		"mistake", "bad": st.bg_color = Color(0.46, 0.27, 0.04); st.border_color = Color(1.0, 0.72, 0.3)
		"good": st.bg_color = Color(0.07, 0.34, 0.17); st.border_color = Color(0.4, 0.95, 0.55)
		_: st.border_color = CYAN
	return st

const RANK := {"hint": 0, "sign": 1, "good": 2, "mistake": 3, "bad": 3, "fine": 4}
func _push(p: PanelContainer, kind: String, secs: float, width := TW) -> void:
	var max_n := _max_toasts()
	var live: Array = toasts.get_children().filter(func(h): return not h.get_meta("leaving", false))
	while live.size() >= max_n:
		# fines are the last to go: drop the oldest hint, then sign card, good move, mistake, and only then a fine;
		# a card less important than everything on screen is simply not shown (a sign card never pushes out a fine)
		var old: Control = live[0]
		var found := false
		for kd in ["hint", "sign", "good", "mistake", "bad", "fine"]:
			for h in live:
				if h.get_meta("kind", "") == kd:
					old = h; found = true; break
			if found:
				break
		if RANK.get(kind, 0) < RANK.get(old.get_meta("kind", ""), 0):
			p.queue_free(); return
		live.erase(old)
		toasts.remove_child(old); old.queue_free()
	var holder := Control.new(); holder.set_meta("kind", kind); holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size.x = width
	holder.add_child(p)
	toasts.add_child(holder)
	var hgt := p.get_combined_minimum_size().y
	holder.custom_minimum_size = Vector2(TW, hgt)
	p.position = Vector2(-TW - 20.0, 0); p.size = Vector2(width, hgt)
	p.resized.connect(func():
		if is_instance_valid(holder) and not holder.get_meta("leaving", false):
			holder.custom_minimum_size.y = p.size.y)
	var tw := p.create_tween(); tw.tween_property(p, "position:x", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tm := Timer.new(); tm.wait_time = secs; tm.one_shot = true; tm.autostart = true
	tm.timeout.connect(func(): _leave(holder, p))
	holder.add_child(tm)

func _leave(holder: Control, p: Control) -> void:
	if not is_instance_valid(holder) or holder.get_meta("leaving", false):
		return
	holder.set_meta("leaving", true)
	var tw := holder.create_tween()
	tw.tween_property(p, "position:x", -TW - 20.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(holder, "custom_minimum_size:y", 0.0, 0.12)
	tw.tween_callback(holder.queue_free)

## v0.75 cards: ONE language (setting Card language, View tab), clean fixed layout: [sign icon] title on one line, the tip
## (mistakes) as a smaller line under it; no SAR amount (the fines block shows the total). Arabic = right to left, icon right.
## kinds: fine (red) · mistake (orange) · good (green) · bad. Sign cards are pills (see pill()).
func card(kind: String, title: String, sub: String, tex: Texture2D, secs := 4.0, rtl := false) -> void:
	var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", _style_for(kind))
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", GAP); p.add_child(h)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var ic: TextureRect = null
	if tex:
		ic = TextureRect.new(); ic.texture = tex; ic.custom_minimum_size = Vector2(30, 30); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if ic and not rtl:
		h.add_child(ic)
	h.add_child(v)
	if ic and rtl:
		h.add_child(ic)
	var t := Label.new(); t.text = title; _lbl(t, 15)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.custom_minimum_size = Vector2(TW - (70 if ic else 28), 0)
	v.add_child(t)
	if sub != "":
		var sb := Label.new(); sb.text = sub; _lbl(sb, 12, 0.78)
		sb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; sb.custom_minimum_size = Vector2(TW - (70 if ic else 28), 0); v.add_child(sb)
	for l in v.get_children():
		if rtl:
			(l as Label).text_direction = Control.TEXT_DIRECTION_RTL
			(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_push(p, kind, secs)

## sign card = a small pill: small icon + one short line (e.g. "Motorway begins"), not a big board
func pill(title: String, tex: Texture2D, secs := 2.6, rtl := false) -> void:
	var p := PanelContainer.new()
	var st := _glass(0.8); st.content_margin_top = 3; st.content_margin_bottom = 3; st.content_margin_left = 6; st.content_margin_right = 10
	st.set_corner_radius_all(15)
	p.add_theme_stylebox_override("panel", st)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); p.add_child(h)
	var ic := TextureRect.new(); ic.texture = tex; ic.custom_minimum_size = Vector2(22, 22); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := Label.new(); l.text = title; _lbl(l, 13, 0.95); l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if rtl:
		l.text_direction = Control.TEXT_DIRECTION_RTL
	if tex and not rtl:
		h.add_child(ic)
	h.add_child(l)
	if tex and rtl:
		h.add_child(ic)
	# as wide as its text (capped at the toast width)
	var f := ThemeDB.fallback_font
	var w := minf(TW, f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + (22.0 + 6.0 if tex else 0.0) + 22.0)
	l.custom_minimum_size.x = w - (28.0 if tex else 0.0) - 16.0
	_push(p, "sign", secs, w)

func toast(text: String, secs := 2.0, kind := "hint") -> void:
	var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", _style_for(kind))
	var l := Label.new(); l.text = text; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(TW - 20, 0)
	_lbl(l, 14)
	p.add_child(l)
	_push(p, "hint" if kind == "hint" else kind, secs)

func set_fps(on: bool, txt: String) -> void:
	fps_lbl.visible = on
	fps_lbl.text = txt

# ---------------------------------------------------------------- cockpit dash strip (v0.70)
## A slim curved strip at the bottom centre: one round speedo (thin speed arc, digital speed inside, gear letter, thin
## rev arc), warning lamps on the wings only while they are on.
var dash_data := {"kmh": 0.0, "rpm": 0.0, "red": 6500.0, "sel": "P", "ind": 0, "blink": false, "beam": 0, "belt": true, "haz": false, "park": false}
var dash_span := Vector2.ZERO   # free strip between the control groups (set by main)
var _dash_sig: Array = []

## where the dash strip goes (also used by the test that it never covers a control).
## v0.75: k = size (layout editor Dash − / +), style = Round / Twin gauges / Digital bar, pos = [x, y] share of the screen
## (dragged in the layout editor) or null = centred in the free strip between the control groups
const DASH_W := {"round": 3.4, "twin": 4.3, "bar": 3.7, "gt": 2.6}
static func dash_rect(span: Vector2, W: float, H: float, k := 1.0, style := "round", pos = null) -> Rect2:
	var h := clampf(H * 0.18, 64.0, 150.0) * clampf(k, 0.6, 1.6)
	if style == "gt":   # g5-b: the GT readout is a small disc + lamp wings, never a strip — the bonnet stays in view
		h = clampf(H * 0.2, 72.0, 160.0) * clampf(k, 0.6, 1.6)
		var gw := h * float(DASH_W.gt)
		var cx := (span.x + span.y) / 2.0 if span.y > span.x + 200.0 else W / 2.0
		var gr := Rect2(Vector2(cx - gw / 2.0, H - h - 4.0), Vector2(gw, h))
		if pos is Array and pos.size() >= 2:
			gr.position = Vector2(clampf(float(pos[0]) * W - gw / 2.0, 0.0, maxf(W - gw, 0.0)), clampf(float(pos[1]) * H - h / 2.0, 0.0, maxf(H - h, 0.0)))
		return gr
	var x0 := span.x if span.y > span.x + 200.0 else W * 0.3
	var x1 := span.y if span.y > span.x + 200.0 else W * 0.7
	var w := minf(x1 - x0, h * float(DASH_W.get(style, 3.4)))
	if w < h * 2.6:   # not enough room between the groups (big dash): keep its shape, the editor can move it
		w = h * float(DASH_W.get(style, 3.4))
	var r := Rect2(Vector2((x0 + x1) / 2.0 - w / 2.0, H - h), Vector2(w, h))
	if pos is Array and pos.size() >= 2:
		r.position = Vector2(clampf(float(pos[0]) * W - w / 2.0, 0.0, maxf(W - w, 0.0)), clampf(float(pos[1]) * H - h / 2.0, 0.0, maxf(H - h, 0.0)))
	return r

func _draw_dash() -> void:
	var w := dash.size.x
	var h := dash.size.y
	if dash_style == "gt":
		_dash_gt(w, h); return
	# the strip: curved top (high in the middle), open bottom
	var pts := PackedVector2Array()
	var top := PackedVector2Array()
	var bend := 0.34 if dash_style != "bar" else 0.16
	for i in 25:
		var u := float(i) / 24.0
		var p := Vector2(u * w, h * bend * pow(2.0 * u - 1.0, 2.0) + h * 0.1)
		pts.append(p); top.append(p)
	pts.append(Vector2(w, h)); pts.append(Vector2(0, h))
	dash.draw_colored_polygon(pts, Color(0.025, 0.03, 0.035, 0.9))
	dash.draw_polyline(top, Color(1, 1, 1, 0.14), 1.5, true)
	match dash_style:
		"twin": _dash_twin(w, h)
		"bar": _dash_bar(w, h)
		_: _dash_round(w, h)

## one round gauge: thin value arc, ticks, optional rev arc inside, digital value + unit, gear letter
func _gauge(c: Vector2, R: float, frac: float, ticks: int, label: String, unit: String, rev_frac := -1.0, red := 1.0, gear := "") -> void:
	var f := ThemeDB.fallback_font
	dash.draw_circle(c, R + 3, Color(0.015, 0.018, 0.02, 1.0))
	dash.draw_arc(c, R + 3, 0, TAU, 48, Color(1, 1, 1, 0.12), 1.5, true)
	var a0 := deg_to_rad(135.0)
	var span := deg_to_rad(270.0)
	dash.draw_arc(c, R - 3, a0, a0 + span, 48, Color(1, 1, 1, 0.14), 3.0, true)
	if red < 1.0:
		dash.draw_arc(c, R - 3, a0 + span * red, a0 + span, 12, Color(0.9, 0.15, 0.1, 0.55), 3.0, true)
	var fk := clampf(frac, 0.0, 1.0)
	if fk > 0.002:
		var vc := Color(1.0, 0.3, 0.15) if fk >= red else Color(0.85, 0.95, 1.0)
		dash.draw_arc(c, R - 3, a0, a0 + span * fk, maxi(4, int(48 * fk)), vc, 3.5, true)
	for i in ticks + 1:
		var a := a0 + span * float(i) / ticks
		var dv := Vector2(cos(a), sin(a))
		var major := i % 2 == 0
		dash.draw_line(c + dv * (R - (11.0 if major else 8.0)), c + dv * (R - 5.5), Color(1, 1, 1, 0.75 if major else 0.4), 1.5, true)
	if rev_frac >= 0.0:
		var rr := R - 15.0
		dash.draw_arc(c, rr, a0 + span * red, a0 + span, 12, Color(0.9, 0.15, 0.1, 0.45), 2.0, true)
		var fr := clampf(rev_frac, 0.0, 1.0)
		if fr > 0.002:
			dash.draw_arc(c, rr, a0, a0 + span * fr, maxi(4, int(40 * fr)), Color(1.0, 0.3, 0.15) if fr >= red else Color(1.0, 0.72, 0.2, 0.9), 2.0, true)
	var fs := int(R * 0.6)
	var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	dash.draw_string(f, Vector2(c.x - tw / 2, c.y + fs * 0.12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var ufs := int(R * 0.17); var uw := f.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, ufs).x
	dash.draw_string(f, Vector2(c.x - uw / 2, c.y + R * 0.36), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, ufs, Color(1, 1, 1, 0.5))
	if gear != "":
		var gfs := int(R * (0.2 if gear == "OFF" else 0.27))
		var gw := f.get_string_size(gear, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs).x
		dash.draw_string(f, Vector2(c.x - gw / 2, c.y + R * 0.8), gear, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, _gear_col(gear))

func _gear_col(g: String) -> Color:
	return Color(0.35, 0.95, 0.45) if g == "D" else (Color(1.0, 0.7, 0.2) if g == "R" else (Color(0.9, 0.3, 0.25) if g == "OFF" else Color(1, 1, 1, 0.9)))

## Round (v0.70): one speedo with the digital speed, gear letter and a thin rev arc
func _dash_round(w: float, h: float) -> void:
	var d := dash_data
	var R := h * 0.45
	var c := Vector2(w / 2.0, h * 0.52)
	var red := clampf(float(d.red) / 8000.0, 0.0, 1.0)
	_gauge(c, R, float(d.kmh) / 200.0, 10, str(roundi(float(d.kmh))), "km/h", float(d.rpm) / 8000.0, red, str(d.sel))
	_dash_lamps(c, R, h)

## g5-b (owner note 3): Gran Turismo style — one big speed number on a small dark disc, a thin rev ring round it, the
## gear letter under the number. Turns red over the limit. Warning lamps on the wings only while on. Drawn in every view.
func _dash_gt(w: float, h: float) -> void:
	var d := dash_data
	var f := ThemeDB.fallback_font
	var R := h * 0.46
	var c := Vector2(w / 2.0, h * 0.5)
	var gt := hud_tex("gauge")   # g10: a solid disc with a steel bezel (was a see-through black disc)
	if gt:
		dash.draw_texture_rect(gt, Rect2(c - Vector2(R, R) * 1.06, Vector2(R, R) * 2.12), false)
	else:
		dash.draw_circle(c, R, Color(0.05, 0.06, 0.08))
	var a0 := deg_to_rad(135.0)
	var span := deg_to_rad(270.0)
	var red := clampf(float(d.red) / 8000.0, 0.0, 1.0)
	var rr := R - 4.0
	dash.draw_arc(c, rr, a0, a0 + span, 40, Color(1, 1, 1, 0.12), 3.0, true)
	dash.draw_arc(c, rr, a0 + span * red, a0 + span, 10, Color(0.9, 0.15, 0.1, 0.5), 3.0, true)
	var fr := clampf(float(d.rpm) / 8000.0, 0.0, 1.0)
	if fr > 0.002:
		dash.draw_arc(c, rr, a0, a0 + span * fr, maxi(4, int(40 * fr)), Color(1.0, 0.3, 0.15) if fr >= red else CYAN, 3.5, true)
	var kmh := roundi(float(d.kmh))
	var lim := int(d.get("lim", 0))
	var over := lim > 0 and lim < 999 and kmh > lim
	var label := str(kmh)
	var fs := int(R * (0.78 if label.length() < 3 else 0.62))
	var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	dash.draw_string(f, Vector2(c.x - tw / 2.0, c.y + fs * 0.22), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.32, 0.28) if over else Color.WHITE)
	var ufs := int(R * 0.17); var uw := f.get_string_size("km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, ufs).x
	dash.draw_string(f, Vector2(c.x - uw / 2.0, c.y + R * 0.45), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, ufs, Color(1, 1, 1, 0.5))
	var g := str(d.sel)
	var gfs := int(R * (0.2 if g == "OFF" else 0.26))
	var gw := f.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs).x
	dash.draw_string(f, Vector2(c.x - gw / 2.0, c.y - R * 0.5), g, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, _gear_col(g))
	_dash_lamps(c, R, h)

## Twin gauges: speedo left, rev counter right (x1000 rpm, red zone), gear letter between them
func _dash_twin(w: float, h: float) -> void:
	var d := dash_data
	var f := ThemeDB.fallback_font
	var R := h * 0.42
	var gap := R * 0.62
	var cl := Vector2(w / 2.0 - R - gap / 2.0, h * 0.54)
	var cr := Vector2(w / 2.0 + R + gap / 2.0, h * 0.54)
	var red := clampf(float(d.red) / 8000.0, 0.0, 1.0)
	_gauge(cl, R, float(d.kmh) / 200.0, 10, str(roundi(float(d.kmh))), "km/h")
	_gauge(cr, R, float(d.rpm) / 8000.0, 8, "%.1f" % (float(d.rpm) / 1000.0), "x1000 rpm", -1.0, red)
	var g := str(d.sel)
	var gfs := int(R * (0.34 if g == "OFF" else 0.5))
	var gw := f.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs).x
	dash.draw_string(f, Vector2(w / 2.0 - gw / 2.0, h * 0.62), g, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, _gear_col(g))
	_dash_lamps(Vector2(w / 2.0, h * 0.54), R * 2.0 + gap / 2.0, h)

## Digital bar: big digital speed, gear box, a segmented rev bar along the bottom (amber, red past the redline)
func _dash_bar(w: float, h: float) -> void:
	var d := dash_data
	var f := ThemeDB.fallback_font
	var fs := int(h * 0.42)
	var t := str(roundi(float(d.kmh)))
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var cx := w / 2.0
	dash.draw_string(f, Vector2(cx - tw / 2.0, h * 0.6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var ufs := int(h * 0.12)
	dash.draw_string(f, Vector2(cx + tw / 2.0 + 6.0, h * 0.6), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, ufs, Color(1, 1, 1, 0.55))
	# gear in a rounded box left of the speed
	var g := str(d.sel)
	var gfs := int(h * (0.16 if g == "OFF" else 0.24))
	var gb := Rect2(Vector2(cx - tw / 2.0 - h * 0.48, h * 0.3), Vector2(h * 0.34, h * 0.34))
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(1, 1, 1, 0.06); sb.border_color = _gear_col(g); sb.set_border_width_all(2); sb.set_corner_radius_all(int(h * 0.08))
	dash.draw_style_box(sb, gb)
	var gw := f.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs).x
	dash.draw_string(f, gb.get_center() + Vector2(-gw / 2.0, gfs * 0.36), g, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, _gear_col(g))
	# rev bar: 24 segments
	var n := 24
	var x0 := w * 0.14
	var bw := w * 0.72
	var sw := bw / n
	var y := h * 0.76
	var red := clampf(float(d.red) / 8000.0, 0.0, 1.0)
	var fr := clampf(float(d.rpm) / 8000.0, 0.0, 1.0)
	for i in n:
		var u := (float(i) + 0.5) / n
		var lit := u <= fr
		var col := Color(0.9, 0.15, 0.1, 0.9 if lit else 0.3) if u >= red else (Color(1.0, 0.72, 0.2, 0.95) if lit else Color(1, 1, 1, 0.1))
		dash.draw_rect(Rect2(Vector2(x0 + i * sw + 1.0, y), Vector2(sw - 2.0, h * 0.1)), col)
	_dash_lamps(Vector2(cx, h * 0.45), maxf(tw / 2.0 + h * 0.62, h * 0.9), h)

## warning lamps on the wings — only while on
func _dash_lamps(c: Vector2, R: float, h: float) -> void:
	var d := dash_data
	var s := h * 0.1
	var ly := h * 0.64
	var bl: bool = d.blink
	var left_l := []
	var right_l := []
	if (d.ind == -1 or d.haz) and bl:
		left_l.append("sigL")
	if int(d.beam) == 2:
		left_l.append("high")
	elif int(d.beam) == 1:
		left_l.append("low")
	if not d.belt:
		left_l.append("belt")
	if d.haz and bl:
		right_l.append("haz")
	if d.park:
		right_l.append("P")
	if (d.ind == 1 or d.haz) and bl:
		right_l.append("sigR")
	var step := s * 3.0
	for i in left_l.size():
		_lamp(left_l[i], Vector2(c.x - R - s * 2.2 - i * step, ly), s)
	for i in right_l.size():
		_lamp(right_l[i], Vector2(c.x + R + s * 2.2 + i * step, ly), s)

func _lamp(k: String, p: Vector2, s: float) -> void:
	var f := ThemeDB.fallback_font
	match k:
		"sigL", "sigR":
			var dir := -1.0 if k == "sigL" else 1.0
			var col := Color(0.2, 1.0, 0.35)
			var tip := p + Vector2(dir * s * 1.2, 0)
			dash.draw_colored_polygon(PackedVector2Array([tip, p + Vector2(0, -s), p + Vector2(0, -s * 0.4), p + Vector2(-dir * s, -s * 0.4), p + Vector2(-dir * s, s * 0.4), p + Vector2(0, s * 0.4), p + Vector2(0, s)]), col)
		"high", "low":
			var hb := Color(0.3, 0.55, 1.0) if k == "high" else Color(0.25, 0.95, 0.4)
			dash.draw_arc(p + Vector2(s * 0.3, 0), s * 0.8, -PI / 2, PI / 2, 12, hb, 2.5, true)
			dash.draw_line(p + Vector2(s * 0.3, -s * 0.8), p + Vector2(s * 0.3, s * 0.8), hb, 2.5)
			for j in 3:
				var yy := -s * 0.55 + j * s * 0.55
				dash.draw_line(p + Vector2(-s * 0.9, yy + (s * 0.3 if k == "low" else 0.0)), p + Vector2(-s * 0.1, yy), hb, 2.0)
		"belt":
			var bc := Color(1.0, 0.22, 0.18)
			dash.draw_circle(p + Vector2(0, -s * 0.75), s * 0.28, bc)
			dash.draw_line(p + Vector2(0, -s * 0.4), p + Vector2(-s * 0.15, s * 0.5), bc, 3.0)
			dash.draw_line(p + Vector2(-s * 0.15, s * 0.5), p + Vector2(s * 0.55, s * 0.55), bc, 3.0)
			dash.draw_line(p + Vector2(-s * 0.5, -s * 0.4), p + Vector2(s * 0.4, s * 0.2), bc, 2.0)
		"haz":
			dash.draw_polyline(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, s * 0.75), p + Vector2(-s, s * 0.75), p + Vector2(0, -s)]), Color(1.0, 0.25, 0.2), 2.5, true)
		"P":
			var pc := Color(1.0, 0.7, 0.15)
			dash.draw_arc(p, s * 0.9, 0, TAU, 20, pc, 2.0, true)
			var pw := f.get_string_size("P", HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.3)).x
			dash.draw_string(f, p + Vector2(-pw / 2, s * 0.45), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.3), pc)

var dash_style := "round"
## g5-b: on = cockpit view. The speed readout shows in every view (chase uses the GT style); while the reverse camera
## picture is up it takes the readout's place
func set_cockpit(on: bool, data: Dictionary) -> void:
	dash_style = str(G.SET.get("dash", "gt"))
	if not on and dash_style != "hidden":
		dash_style = "gt"
	dash.visible = dash_style != "hidden" and not rear_cam.visible
	if dash.visible:
		var r := dash_rect(dash_span, root.size.x, root.size.y, float(G.SET.get("dashSize", 1.0)), dash_style, G.SET.get("layout", {}).get("dash"))
		dash.position = r.position
		dash.size = r.size
		var sig := [roundi(data.kmh), roundi(data.rpm / 100.0), data.sel, data.ind, data.blink, data.beam, data.belt, data.haz, data.get("park", false), dash.size, dash_style, data.get("lim", 0)]
		if sig != _dash_sig:
			_dash_sig = sig
			dash_data = data
			dash.queue_redraw()
	place_strip()

## g5-b: the reverse camera picture: on while the gear is R. Mirrored like a real one (left on the screen = left of the car).
func set_rearcam(on: bool, tex: Texture2D, kmh: float) -> void:
	rear_cam.visible = on
	if not on:
		return
	if rear_cam.texture != tex:
		rear_cam.texture = tex
	if rear_cam.material == null:
		rear_cam.material = _mirror_mat()
	var H := root.size.y
	var h := H * float(G.tune("view.rearCamH", 0.34))
	var w := h * 16.0 / 9.0
	var cx := (dash_span.x + dash_span.y) / 2.0 if dash_span.y > dash_span.x + 200.0 else root.size.x / 2.0
	rear_cam.position = Vector2(cx - w / 2.0, H - h - 6.0); rear_cam.size = Vector2(w, h)
	rear_lines.size = rear_cam.size; rear_lines.position = Vector2.ZERO
	(rear_cam.material as ShaderMaterial).set_shader_parameter("px_size", rear_cam.size)
	(rear_cam.material as ShaderMaterial).set_shader_parameter("radius", 12.0)
	var k := roundi(kmh)
	if k != rear_kmh:
		rear_kmh = k; rear_lines.queue_redraw()

func _draw_rear_lines() -> void:
	var w := rear_lines.size.x; var h := rear_lines.size.y
	# two guide lines from the bumper corners towards the distance: red (≈ 0.5 m), yellow (≈ 1 m), green (≈ 2 m)
	var bl := Vector2(w * 0.14, h * 0.98); var br := Vector2(w * 0.86, h * 0.98)
	var tl := Vector2(w * 0.36, h * 0.42); var tr := Vector2(w * 0.64, h * 0.42)
	var cuts := [0.0, 0.28, 0.55, 1.0]
	var cols := [Color(1.0, 0.25, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.95, 0.4)]
	for i in 3:
		var a: float = cuts[i]; var b: float = cuts[i + 1]
		for side in [[bl, tl], [br, tr]]:
			dash_line(side[0].lerp(side[1], a), side[0].lerp(side[1], b), cols[i])
		var la := bl.lerp(tl, b); var ra := br.lerp(tr, b)
		var tick := (ra.x - la.x) * 0.16
		rear_lines.draw_line(la, la + Vector2(tick, 0), cols[i], 3.0)
		rear_lines.draw_line(ra, ra - Vector2(tick, 0), cols[i], 3.0)
	var f := ThemeDB.fallback_font
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0, 0, 0, 0.55); sb.set_corner_radius_all(6)
	var t := "R · %d km/h" % rear_kmh
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	rear_lines.draw_style_box(sb, Rect2(Vector2(10, 8), Vector2(tw + 14, 22)))
	rear_lines.draw_string(f, Vector2(17, 24), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.75, 0.3))

func dash_line(a: Vector2, b: Vector2, col: Color) -> void:
	rear_lines.draw_line(a, b, Color(0, 0, 0, 0.45), 6.0, true)
	rear_lines.draw_line(a, b, col, 3.5, true)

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
	float frame = smoothstep(-4.0, -2.5, d);
	c.rgb = mix(c.rgb, vec3(0.04), frame);
	c.a = 1.0 - smoothstep(-1.0, 0.5, d);
	COLOR = c;
}"""
	var m := ShaderMaterial.new(); m.shader = _mirror_shader
	return m

## g10 (owner: "like Dr. Driving"): tap a mirror = it hides, a small arrow (no outline) marks its spot; tap the arrow =
## it comes back. A hidden mirror's picture is not rendered at all (main). Spots + hit boxes: mirror_spots.
var mirror_arrows := {}     # key -> Control (draws the arrow)
var mirror_spots := {}      # key -> Rect2 to tap (the mirror, or the arrow round its spot)
func _mirror_arrow(key: String) -> Control:
	if not mirror_arrows.has(key):
		var c := Control.new(); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.size = Vector2(34, 26); c.visible = false
		c.draw.connect(func():
			var ctr := c.size / 2.0
			var s2 := 9.0
			var pts: PackedVector2Array
			match key:
				"left": pts = PackedVector2Array([ctr + Vector2(-s2, 0), ctr + Vector2(s2 * 0.6, -s2), ctr + Vector2(s2 * 0.6, s2)])
				"right": pts = PackedVector2Array([ctr + Vector2(s2, 0), ctr + Vector2(-s2 * 0.6, -s2), ctr + Vector2(-s2 * 0.6, s2)])
				_: pts = PackedVector2Array([ctr + Vector2(0, s2 * 0.8), ctr + Vector2(-s2 * 1.1, -s2 * 0.6), ctr + Vector2(s2 * 1.1, -s2 * 0.6)])
			var sh := PackedVector2Array()
			for q in pts:
				sh.append(q + Vector2(0, 1.5))
			c.draw_colored_polygon(sh, Color(0, 0, 0, 0.55))
			c.draw_colored_polygon(pts, Color(0.86, 0.96, 1.0, 0.95)))
		hud.add_child(c)
		mirror_arrows[key] = c
	return mirror_arrows[key]

## the rear mirror (smaller) with the side mirrors attached to it, centred in the free space of the top row
func place_mirrors(rear: bool, sides: bool, hidden := {}) -> void:
	var W := root.size.x
	if mirror_rect.material == null:
		for m in [mirror_rect, side_l, side_r]:
			m.material = _mirror_mat(); m.flip_h = false
	mirror_rect.visible = rear and not hidden.get("rear", false)
	side_l.visible = sides and not hidden.get("left", false); side_r.visible = sides and not hidden.get("right", false)
	var mw := clampf(W * 0.19, 150.0, 260.0); var mh := mw / 3.8
	var sw := mh * 1.55; var sh := mh * 0.92
	var gw := mw + (2.0 * (sw + 4.0) if sides else 0.0)
	# keep clear of the status block and the GPS
	var x0 := status.position.x + status.size.x + GAP * 2
	var x1 := gps.position.x - GAP * 2
	var k := minf(1.0, maxf(0.5, (x1 - x0) / gw))
	mw *= k; mh *= k; sw *= k; sh *= k; gw *= k
	var cx := clampf(W / 2.0, x0 + gw / 2.0, maxf(x0 + gw / 2.0, x1 - gw / 2.0))
	var y := M - 4
	mirror_rect.position = Vector2(cx - mw / 2, y); mirror_rect.size = Vector2(mw, mh)
	side_l.position = Vector2(cx - mw / 2 - 4 - sw, y + 2); side_l.size = Vector2(sw, sh)
	side_r.position = Vector2(cx + mw / 2 + 4, y + 2); side_r.size = Vector2(sw, sh)
	for m in [mirror_rect, side_l, side_r]:
		(m.material as ShaderMaterial).set_shader_parameter("px_size", m.size)
		(m.material as ShaderMaterial).set_shader_parameter("radius", minf(m.size.y * 0.3, 12.0))
	mirror_spots.clear()
	for it in [["rear", mirror_rect, rear], ["left", side_l, sides], ["right", side_r, sides]]:
		var key: String = it[0]; var m: TextureRect = it[1]; var on: bool = it[2]
		var ar := _mirror_arrow(key)
		var hid: bool = on and hidden.get(key, false)
		ar.visible = hid and hud.visible
		if not on:
			continue
		var y_arrow := m.position.y + 2.0
		ar.position = Vector2(m.position.x + m.size.x / 2.0 - ar.size.x / 2.0, y_arrow)
		mirror_spots[key] = Rect2(ar.position - Vector2(6, 4), ar.size + Vector2(12, 12)) if hid else Rect2(m.position, m.size)

# ---------------------------------------------------------------- main menu
var menu_locked := ""   # v0.85: silhouette name when the menu shows a locked garage slot
var _menu_tw: Tween = null
var disc_box: Control = null
## g6-b menu (owner: "the menu looks cheap, noob dev vibe"): the art with its dark side for the text; on it, in order:
## the name in Arabic (gold) + MINHAJUR RUKHSAH + slogan, one big gold Drive button, then calm text rows (Garage with
## the car and its colours, Time of day) with thin dividers; Settings / About small in the top-right corner; version and
## map credit small at the bottom. The column slides in when the menu opens; pressed buttons give a little.
func show_menu(car: String, color_i: int, time: String) -> void:
	map_btn.visible = false; mini_hide.visible = false   # v0.95: the mini-map "–" showed on the menu
	var fresh := not menu.visible
	if _menu_tw and _menu_tw.is_valid():
		_menu_tw.kill()
	menu.modulate.a = 1.0
	for c in menu.get_children():
		c.queue_free()
	menu.visible = true; hud.visible = false; pause.visible = false
	var bg := ColorRect.new(); bg.color = GREEN; bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); menu.add_child(bg)
	var art := _menu_art()
	if art:
		var tr0 := TextureRect.new(); tr0.texture = art; tr0.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr0.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr0.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr0.mouse_filter = Control.MOUSE_FILTER_IGNORE; menu.add_child(tr0)
	var shade := TextureRect.new(); shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gt := GradientTexture2D.new(); var gr := Gradient.new()
	gr.set_color(0, Color(GREEN, 0.95)); gr.set_color(1, Color(GREEN, 0.0)); gr.add_point(0.45, Color(GREEN, 0.82))
	gt.gradient = gr; gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0.7, 0); gt.width = 256; gt.height = 4
	shade.texture = gt; shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; shade.stretch_mode = TextureRect.STRETCH_SCALE
	menu.add_child(shade)
	var vw := get_viewport().get_visible_rect().size if get_viewport() else Vector2(844, 390)
	var kk := clampf(minf(vw.y / 390.0, vw.x / 844.0), 0.7, 2.2)
	var cc := MarginContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.add_theme_constant_override("margin_left", int(vw.x * 0.065)); cc.add_theme_constant_override("margin_top", int(16 * kk))
	cc.add_theme_constant_override("margin_bottom", int(10 * kk))
	menu.add_child(cc)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 0); col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cc.add_child(col)
	var CW := 300.0 * kk
	# --- the name
	var ar := Label.new(); ar.text = "منهاج الرخصة"; ar.add_theme_font_size_override("font_size", int(30 * kk))
	ar.add_theme_color_override("font_color", GOLD)
	var arb: Font = load("res://fonts/NotoSansArabic-Bold.woff2")
	if arb:
		ar.add_theme_font_override("font", arb)
	col.add_child(ar)
	var lat := Label.new(); lat.text = "MINHAJUR RUKHSAH"; lat.add_theme_font_size_override("font_size", int(15 * kk))
	var fv := FontVariation.new(); fv.base_font = ThemeDB.fallback_font; fv.spacing_glyph = int(3 * kk); fv.variation_embolden = 0.6
	lat.add_theme_font_override("font", fv); col.add_child(lat)
	var rule := ColorRect.new(); rule.color = Color(GOLD, 0.85); rule.custom_minimum_size = Vector2(48 * kk, maxf(2.0, 2.0 * kk))
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var rr := MarginContainer.new(); rr.add_theme_constant_override("margin_top", int(7 * kk)); rr.add_theme_constant_override("margin_bottom", int(6 * kk))
	rr.add_child(rule); col.add_child(rr)
	var slog := Label.new(); slog.text = "The licence is the beginning, the road is a story."
	slog.add_theme_font_size_override("font_size", int(11.5 * kk)); slog.modulate = Color(1, 1, 1, 0.62); col.add_child(slog)
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 16 * kk); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(sp)
	# --- the Drive button (gold)
	drive_btn = Button.new(); drive_btn.custom_minimum_size = Vector2(CW, 46 * kk)
	var gold_n := _sbox(Color(GOLD, 0.96), Color(1, 0.92, 0.7, 0.9), int(11 * kk))
	var gold_h := _sbox(Color(0.93, 0.81, 0.5), Color(1, 0.95, 0.8), int(11 * kk))
	var gold_p := _sbox(Color(0.78, 0.64, 0.32), Color(1, 0.9, 0.6), int(11 * kk))
	var gold_d := _sbox(Color(0.1, 0.16, 0.12, 0.85), Color(GOLD, 0.35), int(11 * kk))
	for pr in [["normal", gold_n], ["hover", gold_h], ["pressed", gold_p], ["disabled", gold_d]]:
		drive_btn.add_theme_stylebox_override(pr[0], pr[1])
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		drive_btn.add_theme_color_override(k, Color(0.07, 0.12, 0.08))
	drive_btn.add_theme_color_override("font_disabled_color", Color(GOLD, 0.9))
	var fvb := FontVariation.new(); fvb.base_font = ThemeDB.fallback_font; fvb.variation_embolden = 0.7; fvb.spacing_glyph = int(1 * kk)
	drive_btn.add_theme_font_override("font", fvb)
	drive_btn.add_theme_font_size_override("font_size", int(17 * kk))
	drive_btn.pressed.connect(func(): action.emit("story", null))   # M3: the gold button = the story (campaign)
	_give(drive_btn)
	col.add_child(drive_btn)
	# g8 (owner: "g7-b is slow to load"): while the city is being built, say why it takes a while
	load_note = Label.new(); load_note.text = "The first start after an update builds the whole city — this takes a while. Later starts are quicker."
	load_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; load_note.custom_minimum_size = Vector2(CW, 0)
	load_note.add_theme_font_size_override("font_size", int(10.5 * kk)); load_note.modulate = Color(1, 1, 1, 0.6)
	load_note.visible = load_frac < 1.0
	col.add_child(load_note)
	if menu_locked != "":
		drive_btn.disabled = true
	var sp2 := Control.new(); sp2.custom_minimum_size = Vector2(0, 8 * kk); col.add_child(sp2)
	var fd_holder := HBoxContainer.new(); col.add_child(fd_holder)   # filled below (needs the row helpers)
	# --- text rows: Garage (car ‹ name › + colours), Time of day
	var flat := func(b: Button, fs: int) -> void:
		var e := StyleBoxEmpty.new()
		for k in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(k, e)
		b.add_theme_font_size_override("font_size", fs)
		b.add_theme_color_override("font_hover_color", GOLD); b.add_theme_color_override("font_pressed_color", GOLD)
	var divider := func() -> void:
		var d := ColorRect.new(); d.color = Color(1, 1, 1, 0.12); d.custom_minimum_size = Vector2(CW, 1); col.add_child(d)
	var row_h := 34.0 * kk
	var cap := func(txt: String) -> Label:
		var l := Label.new(); l.text = txt; l.add_theme_font_size_override("font_size", int(10.5 * kk)); l.modulate = Color(GOLD, 0.85)
		var f2 := FontVariation.new(); f2.base_font = ThemeDB.fallback_font; f2.spacing_glyph = int(2 * kk); l.add_theme_font_override("font", f2)
		l.custom_minimum_size = Vector2(92 * kk, 0); l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return l
	divider.call()
	# M3: free driving (the old DRIVE) stays one tap away under the story button
	var f_row := HBoxContainer.new(); f_row.custom_minimum_size = Vector2(CW, row_h)
	f_row.add_child(cap.call("FREE DRIVE"))
	var fb := Button.new(); fb.text = "Jeddah  ›"; flat.call(fb, int(14 * kk)); fb.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fb.pressed.connect(func(): if load_frac >= 1.0: action.emit("drive", null))
	f_row.add_child(fb); fd_holder.add_child(f_row)
	fd_holder.add_child(Control.new())
	var g_row := HBoxContainer.new(); g_row.custom_minimum_size = Vector2(CW, row_h); g_row.add_theme_constant_override("separation", int(4 * kk))
	g_row.add_child(cap.call("GARAGE"))
	var prv := Button.new(); prv.text = "‹"; flat.call(prv, int(22 * kk)); prv.custom_minimum_size = Vector2(26 * kk, row_h)
	prv.pressed.connect(func(): action.emit("car", -1)); g_row.add_child(prv)
	var cn := Label.new(); cn.text = car; cn.add_theme_font_size_override("font_size", int(14 * kk)); cn.clip_text = true
	cn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g_row.add_child(cn)
	var nxt := Button.new(); nxt.text = "›"; flat.call(nxt, int(22 * kk)); nxt.custom_minimum_size = Vector2(26 * kk, row_h)
	nxt.pressed.connect(func(): action.emit("car", 1)); g_row.add_child(nxt)
	col.add_child(g_row)
	if menu_locked != "":
		var tr := TextureRect.new(); tr.custom_minimum_size = Vector2(CW, 70 * kk)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var tp := "res://textures/ui/%s.png" % menu_locked
		if ResourceLoader.exists(tp):
			tr.texture = load(tp)
		elif FileAccess.file_exists(tp):
			tr.texture = ImageTexture.create_from_image(Image.load_from_file(tp))
		tr.modulate = Color(1, 1, 1, 0.8)
		col.add_child(tr)
		var cs := Label.new(); cs.text = "Coming soon · after v1.0"; cs.modulate = Color(1, 1, 1, 0.55); cs.custom_minimum_size = Vector2(CW, 0)
		cs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cs.add_theme_font_size_override("font_size", int(11 * kk)); col.add_child(cs)
	else:
		var c_row := HBoxContainer.new(); c_row.custom_minimum_size = Vector2(CW, 24 * kk); c_row.add_theme_constant_override("separation", int(8 * kk))
		var pad := Control.new(); pad.custom_minimum_size = Vector2(92 * kk, 0); c_row.add_child(pad)
		var cols: Array = G.data["cars"]["colors"]
		var dot := 18.0 * kk
		for i in cols.size():
			var b3 := Button.new(); b3.custom_minimum_size = Vector2(dot, dot); b3.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var st := _sbox(Color.html(cols[i]), GOLD if i == color_i else Color(1, 1, 1, 0.35), int(dot), 2 if i == color_i else 1)
			st.set_content_margin_all(0)
			for k in ["normal", "hover", "pressed"]:
				b3.add_theme_stylebox_override(k, st)
			b3.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			var ii := i
			b3.pressed.connect(func(): action.emit("color", ii))
			c_row.add_child(b3)
		col.add_child(c_row)
		var sp3 := Control.new(); sp3.custom_minimum_size = Vector2(0, 6 * kk); col.add_child(sp3)
	divider.call()
	var t_row := HBoxContainer.new(); t_row.custom_minimum_size = Vector2(CW, row_h)
	t_row.add_child(cap.call("TIME OF DAY"))
	var tb := Button.new(); tb.text = time.capitalize() + "  ›"; flat.call(tb, int(14 * kk)); tb.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tb.pressed.connect(func(): action.emit("time-cycle", null)); t_row.add_child(tb)
	col.add_child(t_row)
	divider.call()
	var sp4 := Control.new(); sp4.custom_minimum_size = Vector2(0, 8 * kk); sp4.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(sp4)
	var foot := Label.new(); foot.text = "Test build " + build_label + "   ·   By Hisan Enterprises   ·   Map data © OpenStreetMap contributors"
	foot.add_theme_font_size_override("font_size", int(9.5 * kk)); foot.modulate = Color(1, 1, 1, 0.4)
	col.add_child(foot)
	# --- corner: Settings · About
	var corner := HBoxContainer.new(); corner.add_theme_constant_override("separation", int(4 * kk))
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	for pr in [["SETTINGS", "menu-settings"], ["ABOUT", "about"]]:
		var b4 := Button.new(); b4.text = pr[0]; var key: String = pr[1]
		var cst := _sbox(Color(0.02, 0.06, 0.04, 0.55), Color(1, 1, 1, 0.16), int(14 * kk)); cst.content_margin_left = 12 * kk; cst.content_margin_right = 12 * kk
		cst.content_margin_top = 5 * kk; cst.content_margin_bottom = 5 * kk
		b4.add_theme_stylebox_override("normal", cst)
		var csh := cst.duplicate(); csh.border_color = Color(GOLD, 0.8); b4.add_theme_stylebox_override("hover", csh); b4.add_theme_stylebox_override("pressed", csh)
		b4.add_theme_font_size_override("font_size", int(10.5 * kk))
		var f3 := FontVariation.new(); f3.base_font = ThemeDB.fallback_font; f3.spacing_glyph = int(1.5 * kk); b4.add_theme_font_override("font", f3)
		b4.pressed.connect(func(): action.emit(key, null))
		_give(b4)
		corner.add_child(b4)
	menu.add_child(corner)
	corner.position = Vector2(vw.x - 196 * kk - 14 * kk, 14 * kk)
	set_loading(load_frac)
	if fresh:
		col.modulate.a = 0.0
		cc.add_theme_constant_override("margin_left", int(vw.x * 0.065 - 24 * kk))
		_menu_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_menu_tw.tween_property(col, "modulate:a", 1.0, 0.38)
		_menu_tw.tween_method(func(v: float): if is_instance_valid(cc): cc.add_theme_constant_override("margin_left", int(v)),
			vw.x * 0.065 - 24 * kk, vw.x * 0.065, 0.38)

## g6-b: a pressed button gives a little (scales to 96 %) and springs back
func _give(b: Button) -> void:
	b.button_down.connect(func():
		b.pivot_offset = b.size / 2.0
		var tw := b.create_tween(); tw.tween_property(b, "scale", Vector2(0.96, 0.96), 0.06))
	b.button_up.connect(func():
		var tw := b.create_tween(); tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT); tw.tween_property(b, "scale", Vector2.ONE, 0.16))

## v0.95: the menu art (textures/ui/menu-bg.jpg, approved art pack); null if missing
var _menu_tex: Texture2D = null
func _menu_art() -> Texture2D:
	if _menu_tex == null:
		var tp := "res://textures/ui/menu-bg.jpg"
		if ResourceLoader.exists(tp):
			_menu_tex = load(tp)
		elif FileAccess.file_exists(tp):
			_menu_tex = ImageTexture.create_from_image(Image.load_from_file(tp))
	return _menu_tex

func show_play() -> void:
	pause.visible = false; hud.visible = true; map_btn.visible = true
	if disc_box and is_instance_valid(disc_box):
		disc_box.queue_free(); disc_box = null
	if menu.visible and not G.testing:   # g6-b: the menu fades away (0.25 s) instead of vanishing
		if _menu_tw and _menu_tw.is_valid():
			_menu_tw.kill()
		_menu_tw = create_tween(); _menu_tw.tween_property(menu, "modulate:a", 0.0, 0.25)
		_menu_tw.tween_callback(func(): menu.visible = false; menu.modulate.a = 1.0)
	else:
		menu.visible = false

# ---------------------------------------------------------------- pause menu with tabs
func _build_pause() -> void:
	var bg := ColorRect.new(); bg.color = Color(0.02, 0.07, 0.04, 0.88); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); pause.add_child(bg)
	var mc := MarginContainer.new(); mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + s, 18)
	pause.add_child(mc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); mc.add_child(vb)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 10); vb.add_child(top)
	var res := Button.new(); res.name = "res"; res.text = "▶  Resume"; res.custom_minimum_size = Vector2(180, 44); res.pressed.connect(func(): leave_options(func(): action.emit("resume", null)))
	top.add_child(res)
	save_btn = Button.new(); save_btn.name = "save"; save_btn.custom_minimum_size = Vector2(150, 44)
	save_btn.add_theme_stylebox_override("normal", _sbox(Color(GOLD, 0.95), Color(1, 0.92, 0.7), 10))
	save_btn.add_theme_stylebox_override("hover", _sbox(Color(0.93, 0.81, 0.5), Color(1, 0.95, 0.8), 10))
	save_btn.add_theme_stylebox_override("pressed", _sbox(Color(0.78, 0.64, 0.32), Color(1, 0.9, 0.6), 10))
	save_btn.add_theme_stylebox_override("disabled", _sbox(Color(0.1, 0.16, 0.12, 0.85), Color(GOLD, 0.25), 10))
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		save_btn.add_theme_color_override(k, Color(0.07, 0.12, 0.08))
	save_btn.add_theme_color_override("font_disabled_color", Color(GOLD, 0.5))
	save_btn.pressed.connect(func(): save_pending())
	top.add_child(save_btn)
	_save_state()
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

var from_menu := false   # g6-b: the options opened from the main menu (Back returns there; no drive buttons)
func show_pause(ver: String, menu_mode := false) -> void:
	from_menu = menu_mode
	pause.visible = true
	pause.move_to_front()   # g8 (owner: "Settings on the main menu does not work"): the menu was drawn over the options
	(pause.find_child("res", true, false) as Button).text = "◀  Back" if menu_mode else "▶  Resume"
	(pause.find_child("ver", true, false) as Label).text = "Minhajur Rukhsah · " + ver + " · " + car_name
	show_tab(G.SET.get("ptab", "drive"))

const OPTS := {
	"ctl": [["wheel", "Wheel"], ["buttons", "Buttons"], ["tilt", "Tilt the phone"]],
	"wlock": [[0, "Auto (phone 450°, PC 540°)"], [270, "270° (quick)"], [360, "360°"], [450, "450°"], [540, "540° (real car)"]],
	"steer": [[0.8, "Gentle"], [1.0, "Normal"], [1.2, "Quick"]],
	"ret": [[0.6, "Slow"], [1.0, "Normal"], [1.6, "Quick"]],
	"side": [["left", "Wheel left"], ["right", "Wheel right"]],
	"tiltInv": [[false, "Normal"], [true, "Inverted"]],
	"cam": [["chase", "Chase"], ["cockpit", "Cockpit"], ["driver", "Driver's eye"]],
	"mirror": [[true, "On"], [false, "Off"]], "sidemir": [[true, "On"], [false, "Off"]], "aids": [[true, "On"], [false, "Off"]],
	"snd": [[true, "On"], [false, "Off"]], "vib": [["off", "Off"], ["light", "Light"], ["strong", "Strong"]],
	"quality": [["auto", "Auto"], ["high", "High"], ["medium", "Medium"], ["low", "Low"], ["lowest", "Lowest"], ["minimum", "Minimum"]],
	"tex": [["auto", "Auto (phone 1K, PC 2K)"], ["low", "Low (no download)"], ["medium", "Medium 1K"], ["high", "High 2K"]],
	"carDetail": [["auto", "Auto (phone light)"], ["light", "Light"], ["full", "Full"]],
	"time": [["day", "Day"], ["sunset", "Sunset"], ["night", "Night"]],
	"fps": [[false, "Hidden"], [true, "Shown"]],
	"cardLang": [["en", "English"], ["ar", "العربية (Arabic)"]],
	"map": [["real", "Real Jeddah · Al-Rawdah"], ["district", "Practice district"]],
	"traffic": [["normal", "Normal"], ["busy", "Busy"], ["light", "Light"], ["off", "Off"]],
	"dash": [["gt", "GT (speed number)"], ["round", "Round (cockpit)"], ["twin", "Twin gauges (cockpit)"], ["bar", "Digital bar (cockpit)"], ["hidden", "Hidden"]],
	"chase": [[0.7, "Very close"], [0.85, "Close"], [1.0, "Medium"], [1.15, "Far"]],
	"mini": [[true, "Shown"], [false, "Compass only"]],
	"updates": [["auto", "Automatic"], ["off", "Off"]],
	"pace": [["vsync", "Vsync (smooth)"], ["free60", "Vsync off · 60 cap"], ["adaptive", "Adaptive vsync"]],
}

## g9 (owner: "a Save button; show me the choices, I choose, then save — and ask before reloading"): tapping an option
## opens its choices; a choice is only marked (gold "changed") until SAVE; options that rebuild the city ask first.
const RELOAD_KEYS := ["tex", "carDetail", "map"]
var pending := {}            # key -> chosen value, not saved yet
var save_btn: Button

func _opt_val(key: String):
	return pending[key] if pending.has(key) else G.SET.get(key)

func _opt_label(key: String, v) -> String:
	for it in OPTS[key]:
		if str(it[0]) == str(v):
			return str(it[1])
	return str(v)

func _opt_row(label: String, key: String) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10)
	var l := Label.new(); l.text = label; l.custom_minimum_size = Vector2(230, 0); h.add_child(l)
	var b := Button.new(); b.custom_minimum_size = Vector2(260, 40)
	b.text = _opt_label(key, _opt_val(key)) + "   ▾"
	if pending.has(key):
		b.add_theme_color_override("font_color", GOLD); b.add_theme_color_override("font_hover_color", GOLD)
		l.add_theme_color_override("font_color", GOLD); l.text = label + "  · changed"
	b.pressed.connect(func(): _opt_choices(label, key))
	h.add_child(b)
	tab_box.add_child(h)

## the list of choices for one option (the current one ticked)
func _opt_choices(label: String, key: String) -> void:
	var box := Control.new(); box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.45); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(dim)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed or ev is InputEventScreenTouch and ev.pressed:
			box.queue_free())
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); cc.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(cc)
	var pc := PanelContainer.new()
	var st := _panel_style(0.97); st.set_content_margin_all(14); pc.add_theme_stylebox_override("panel", st)
	cc.add_child(pc)
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(360, minf(root.size.y * 0.8, 60.0 + 46.0 * OPTS[key].size()))
	pc.add_child(sc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 6); vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(vb)
	var t := Label.new(); t.text = label; t.add_theme_color_override("font_color", GOLD); vb.add_child(t)
	var cur = _opt_val(key)
	for it in OPTS[key]:
		var ob := Button.new(); ob.custom_minimum_size = Vector2(330, 40); ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var mine := str(it[0]) == str(cur)
		ob.text = ("✓  " if mine else "     ") + str(it[1])
		var v = it[0]
		ob.pressed.connect(func():
			if str(v) == str(G.SET.get(key)):
				pending.erase(key)
			else:
				pending[key] = v
			box.queue_free()
			_save_state(); show_tab(cur_tab))
		vb.add_child(ob)
	root.add_child(box)

func _save_state() -> void:
	if save_btn:
		save_btn.disabled = pending.is_empty()
		save_btn.text = "Save" if pending.is_empty() else "Save  (%d)" % pending.size()

## SAVE: apply every marked choice; ask first when one of them reloads the game
func save_pending(after := Callable()) -> void:
	if pending.is_empty():
		if after.is_valid(): after.call()
		return
	var reload: Array = pending.keys().filter(func(k): return k in RELOAD_KEYS)
	var apply := func():
		var p := pending.duplicate(); pending.clear(); _save_state()
		for k in p:
			if not (k in RELOAD_KEYS):
				action.emit("set", [k, p[k]])
		var rk: Array = p.keys().filter(func(k): return k in RELOAD_KEYS)
		if rk.is_empty():
			show_tab(cur_tab)
			if after.is_valid(): after.call()
			return
		for i in rk.size() - 1:
			G.SET[rk[i]] = p[rk[i]]
		action.emit("set", [rk[-1], p[rk[-1]]])   # saves and reloads the game once
	if reload.is_empty():
		apply.call()
	else:
		var names := ", ".join(reload.map(func(k): return {"tex": "Textures", "carDetail": "Your car detail", "map": "Map"}[k]))
		ask("Save and reload?", "%s: the game reloads to build the city again (a few seconds). Your drive starts over." % names,
			"Save and reload", "Cancel", apply)

## leaving the options with choices not saved: save them or throw them away
func leave_options(go_on: Callable) -> void:
	if pending.is_empty():
		go_on.call(); return
	ask("Unsaved changes", "You changed %d setting(s) without saving." % pending.size(), "Save", "Discard",
		func(): save_pending(go_on), func(): pending.clear(); _save_state(); go_on.call())

func _btn_row(items: Array) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10)
	for it in items:
		if from_menu and it[1] == "edit":   # g6-b: moving the controls needs the drive screen
			continue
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
			if not from_menu:
				_btn_row([["Back on the road", "reset"], ["Restart", "restart"]])
				_btn_row([["End drive · see my fines", "end-drive"], ["Speed test (80 s)", "speedtest"]])
				_btn_row([["Main menu", "menu"], ["Clear my saved fines", "fines-clear"]])
			else:
				_btn_row([["About this game", "about"]])
			_opt_row("Traffic", "traffic")
			_opt_row("Updates", "updates")
			_btn_row([["Check for updates", "update-check"]])
		"controls":
			_opt_row("Steering control", "ctl"); _opt_row("Steering lock", "wlock"); _opt_row("Sensitivity", "steer")
			_opt_row("Wheel return", "ret"); _opt_row("Wheel side", "side"); _opt_row("Tilt direction", "tiltInv")
			_btn_row([["Edit controls (move, size)", "edit"]])
		"view":
			_opt_row("Camera", "cam"); _opt_row("Chase distance", "chase"); _opt_row("Mini-map", "mini"); _opt_row("Rear-view mirror", "mirror"); _opt_row("Side mirrors", "sidemir"); _opt_row("Driving aids", "aids")
			_opt_row("Card language", "cardLang"); _opt_row("Speed display", "dash")
			_btn_row([["Move / size the dash", "edit"]])
		"sound":
			_opt_row("Sound", "snd"); _opt_row("Vibration", "vib")
		"graphics":
			_opt_row("Quality", "quality"); _opt_row("Textures (restarts)", "tex"); _opt_row("Your car detail (restarts)", "carDetail")
			_opt_row("Time of day", "time"); _opt_row("Show FPS", "fps"); _opt_row("Frame pacing", "pace")

## v0.90: a question with two buttons (updates); on_yes runs on the first button
func ask(title: String, text: String, yes: String, no: String, on_yes: Callable, on_no := Callable()) -> void:
	var cc := CenterContainer.new()
	var p := PanelContainer.new()
	var st := _panel_style(0.94); st.set_content_margin_all(16); p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size = Vector2(minf(root.size.x * 0.7, 640), 0)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12); p.add_child(vb)
	var t := Label.new(); t.text = title; t.add_theme_font_size_override("font_size", 20); vb.add_child(t)
	var tx := Label.new(); tx.text = text; tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; vb.add_child(tx)
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_END; row.add_theme_constant_override("separation", 10); vb.add_child(row)
	var nb := Button.new(); nb.text = no; nb.pressed.connect(func():
		cc.queue_free()
		if on_no.is_valid(): on_no.call()); row.add_child(nb)
	var yb := Button.new(); yb.text = yes; yb.pressed.connect(func(): cc.queue_free(); on_yes.call()); row.add_child(yb)
	# g9: centred by a container at its real height (it used to keep empty space under the buttons); blocks taps behind
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); cc.mouse_filter = Control.MOUSE_FILTER_STOP
	cc.add_child(p)
	root.add_child(cc)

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

## End drive: every fine and mistake with place and SAR, good moves, totals, licence points
func show_summary(run: Dictionary, tmin: int, tmax: int) -> void:
	var p := PanelContainer.new()
	var st := _panel_style(0.96); st.set_content_margin_all(16); p.add_theme_stylebox_override("panel", st)
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8); p.add_child(vb)
	var t := Label.new(); t.text = "Your drive"; t.add_theme_font_size_override("font_size", 26); vb.add_child(t)
	# g5-b (owner note 5): this drive's fines AND the unpaid ones carried from earlier drives (the summary used to show
	# only this drive, so "no fines" while the screen showed thousands)
	var this_sar := 0
	for f0 in run.fines:
		this_sar += int(f0.min)
	var earlier := maxi(0, tmin - this_sar)
	var tot := Label.new()
	tot.text = "This drive: SAR %s  ·  %d fine%s  ·  %d mistake%s  ·  %d good move%s  ·  licence points: %d" % [sar(this_sar), run.fines.size(), "" if run.fines.size() == 1 else "s",
		run.mistakes.size(), "" if run.mistakes.size() == 1 else "s", run.good, "" if run.good == 1 else "s", run.points]
	tot.add_theme_font_size_override("font_size", 16); tot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; vb.add_child(tot)
	var owe := Label.new(); owe.name = "owe"
	owe.text = ("Unpaid fines from earlier drives: SAR %s  ·  total you owe: SAR %s" % [sar(earlier), sar(tmin)]) if earlier > 0 else "No unpaid fines from earlier drives."
	owe.add_theme_font_size_override("font_size", 15); owe.add_theme_color_override("font_color", Color(1.0, 0.6, 0.55) if earlier > 0 else Color(0.6, 1.0, 0.7))
	vb.add_child(owe)
	var stars := 3 if run.fines.is_empty() and run.mistakes.is_empty() else (2 if run.fines.is_empty() else 1)
	var sl := Label.new(); sl.text = "★".repeat(stars) + "☆".repeat(3 - stars); sl.add_theme_font_size_override("font_size", 30)
	sl.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2)); vb.add_child(sl)
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; vb.add_child(sc)
	var lv := VBoxContainer.new(); lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(lv)
	if run.fines.is_empty() and run.mistakes.is_empty():
		var ok := Label.new(); ok.text = "No fines, no mistakes. Well driven!"; lv.add_child(ok)
	for f in run.fines:
		var l := Label.new(); l.text = "•  %s — SAR %s · %d pts%s" % [f.ar if G.SET.get("cardLang", "en") == "ar" and str(f.get("ar", "")) != "" else f.en, sar(int(f.min)), f.points, (" · " + f.where) if f.where != "" else ""]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5)); lv.add_child(l)
	for m in run.mistakes:
		var l2 := Label.new(); var mar: bool = G.SET.get("cardLang", "en") == "ar" and str(m.get("ar", "")) != ""
		l2.text = "•  %s%s — %s" % [m.ar if mar else m.en, (" · " + m.where) if m.where != "" else "", m.tipAr if mar else m.tip]
		l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l2.modulate = Color(1, 1, 1, 0.85); lv.add_child(l2)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); vb.add_child(row)
	for pr in [["Drive again", "restart"], ["Main menu", "menu"]]:   # g5-b: End drive really ends the drive
		var b := Button.new(); b.text = pr[0]; b.custom_minimum_size = Vector2(200, 44); var k: String = pr[1]
		b.pressed.connect(func(): p.queue_free(); action.emit(k, null))
		row.add_child(b)
	root.add_child(p)

## menu: the drive button waits until the city is built (it is built behind the menu)
func set_loading(f: float) -> void:
	load_frac = f
	if drive_btn and is_instance_valid(drive_btn):
		drive_btn.disabled = f < 1.0 or menu_locked != ""
		var begun := str(G.career().get("story", {}).get("step", "wake")) != "wake"
		drive_btn.text = ("CONTINUE   ·   STORY" if begun else "BEGIN   ·   STORY") if f >= 1.0 else "Building the city…  %d %%" % roundi(f * 100.0)
	if load_note and is_instance_valid(load_note):
		load_note.visible = f < 1.0

func setup_map(net: Net, route: Route) -> void:
	mapper = MapView.new()
	root.add_child(mapper)
	mapper.setup(net, route)
	mapper.visible = false

# ---------------------------------------------------------------- g6-b disclaimer
## Owner (6 Dec 2026): players must read and acknowledge what the game is and what it is for. Shown on the first start
## and again whenever DISC_V goes up (the text changed); "I have read and understand" must be ticked to continue.
## Also opened any time from the menu (About) or Settings → Drive. English / Arabic switch.
const DISC_V := 2   # g8-c: owner's patience lines added (everyone reads it once more)
const DISC := {
	"en": {"title": "Before you drive", "lines": [
		"Minhajur Rukhsah is a practice game for the rules of Saudi roads: signs, lanes, roundabouts and right of way.",
		"This game is boring, and it is made to be boring. Rules are boring, and this game trains your patience. Unless you are here to learn the rules of the Saudi road authorities, you will find it boring — on purpose.",
		"You can drive freely later: Free Roam is the reward for your patience. First, have patience.",
		"It is not a driving school. It does not replace official driving lessons or the official Saudi driving test.",
		"The rules in the game are simplified and may differ from the regulations in force. Always follow the official traffic rules, the road signs and the traffic police.",
		"Fines, money and the licence in this game are not real.",
		"This game is not connected to the General Department of Traffic (Muroor), Najm or any government body.",
		"Never play while driving."],
		"tick": "I have read and understand this.", "go": "Continue", "close": "Close", "switch": "العربية"},
	"ar": {"title": "قبل أن تبدأ القيادة", "lines": [
		"منهاج الرخصة لعبة للتدريب على أنظمة الطرق في المملكة: الإشارات والمسارات والدوارات وحق الأولوية.",
		"هذه اللعبة مملة، وقد صُنعت لتكون مملة. القواعد مملة، وهذه اللعبة تدرّب صبرك. إن لم تكن هنا لتتعلم أنظمة المرور في المملكة فستجدها مملة، وهذا مقصود.",
		"يمكنك أن تقود بحرية لاحقاً، فالقيادة الحرة مكافأة على صبرك. فاصبر أولاً.",
		"هذه اللعبة ليست مدرسة لتعليم القيادة، ولا تغني عن دروس القيادة الرسمية أو اختبار القيادة الرسمي في المملكة العربية السعودية.",
		"القواعد في اللعبة مبسطة وقد تختلف عن الأنظمة المعمول بها. التزم دائماً بأنظمة المرور الرسمية وإشارات الطريق وتعليمات رجال المرور.",
		"المخالفات والأموال والرخصة في هذه اللعبة ليست حقيقية.",
		"هذه اللعبة غير مرتبطة بالإدارة العامة للمرور أو نجم أو أي جهة حكومية.",
		"لا تلعب أبداً أثناء القيادة."],
		"tick": "قرأت ذلك وفهمته.", "go": "متابعة", "close": "إغلاق", "switch": "English"},
}
## a clear tick box (the default one is nearly invisible on the dark panel): gold frame, gold fill + dark tick when on
func _tick_icon(on: bool, n: int) -> ImageTexture:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var edge := x < 2 or y < 2 or x >= n - 2 or y >= n - 2
			if edge:
				img.set_pixel(x, y, GOLD)
			elif on:
				img.set_pixel(x, y, GOLD)
	if on:   # the tick: two strokes
		var pts := [[0.22, 0.52], [0.42, 0.72], [0.8, 0.3]]
		for k in 2:
			var a: Array = pts[k]; var b: Array = pts[k + 1]
			for i in 40:
				var t := i / 39.0
				var cx: float = (float(a[0]) + (float(b[0]) - float(a[0])) * t) * n; var cy: float = (float(a[1]) + (float(b[1]) - float(a[1])) * t) * n
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var px := clampi(int(cx) + dx, 0, n - 1); var py := clampi(int(cy) + dy, 0, n - 1)
						img.set_pixel(px, py, Color(0.07, 0.12, 0.08))
	return ImageTexture.create_from_image(img)

func disclaimer_needed() -> bool:
	return int(G.SET.get("disc", 0)) < DISC_V

func show_disclaimer(required: bool, lang := "") -> void:
	if disc_box and is_instance_valid(disc_box):
		disc_box.queue_free()
	if lang == "":
		lang = "ar" if G.SET.get("cardLang", "en") == "ar" else "en"
	var T: Dictionary = DISC[lang]
	var rtl := lang == "ar"
	var vw := get_viewport().get_visible_rect().size if get_viewport() else Vector2(844, 390)
	var kk := clampf(minf(vw.y / 390.0, vw.x / 844.0), 0.7, 2.2)
	var box := Control.new(); box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.mouse_filter = Control.MOUSE_FILTER_STOP
	disc_box = box
	var dim := ColorRect.new(); dim.color = Color(0.01, 0.04, 0.02, 0.82); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(dim)
	var pc := PanelContainer.new()
	var st := _sbox(Color(0.035, 0.1, 0.065, 0.98), Color(GOLD, 0.45), int(14 * kk)); st.set_content_margin_all(18 * kk)
	st.content_margin_top = 14 * kk; st.content_margin_bottom = 14 * kk
	pc.add_theme_stylebox_override("panel", st)
	var W := minf(vw.x * 0.78, 700 * kk)
	pc.custom_minimum_size = Vector2(W, 0)
	box.add_child(pc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(3 * kk)); pc.add_child(vb)
	var arf: Font = load("res://fonts/NotoSansArabic-Regular.woff2")
	var arb: Font = load("res://fonts/NotoSansArabic-Bold.woff2")
	var head := HBoxContainer.new(); vb.add_child(head)
	var t := Label.new(); t.text = T.title; t.add_theme_font_size_override("font_size", int(19 * kk)); t.add_theme_color_override("font_color", GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if rtl:
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; t.text_direction = Control.TEXT_DIRECTION_RTL
		if arb:
			t.add_theme_font_override("font", arb)
	var sw := Button.new(); sw.text = T.switch; sw.add_theme_font_size_override("font_size", int(12 * kk))
	if lang == "en" and arf:
		sw.add_theme_font_override("font", arf)
	sw.pressed.connect(func(): show_disclaimer(required, "en" if rtl else "ar"))
	if rtl:
		head.add_child(sw); head.add_child(t)
	else:
		head.add_child(t); head.add_child(sw)
	var rule := ColorRect.new(); rule.color = Color(GOLD, 0.5); rule.custom_minimum_size = Vector2(0, 1); vb.add_child(rule)
	for ln in T.lines:
		var l := Label.new(); l.text = "•  " + ln
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(W - 40 * kk, 0)
		l.add_theme_font_size_override("font_size", int(12 * kk))
		l.add_theme_constant_override("line_spacing", int(-5 * kk))   # the Arabic fallback font makes lines tall
		if rtl:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; l.text_direction = Control.TEXT_DIRECTION_RTL
			if arf:
				l.add_theme_font_override("font", arf)
		if ln == T.lines[T.lines.size() - 1]:
			l.add_theme_color_override("font_color", Color(1, 0.78, 0.55))
		vb.add_child(l)
	var foot := HBoxContainer.new(); foot.add_theme_constant_override("separation", int(10 * kk)); vb.add_child(foot)
	var go := Button.new(); go.custom_minimum_size = Vector2(150 * kk, 38 * kk)
	go.add_theme_stylebox_override("normal", _sbox(Color(GOLD, 0.95), Color(1, 0.92, 0.7), int(10 * kk)))
	go.add_theme_stylebox_override("hover", _sbox(Color(0.93, 0.81, 0.5), Color(1, 0.95, 0.8), int(10 * kk)))
	go.add_theme_stylebox_override("pressed", _sbox(Color(0.78, 0.64, 0.32), Color(1, 0.9, 0.6), int(10 * kk)))
	go.add_theme_stylebox_override("disabled", _sbox(Color(0.1, 0.16, 0.12, 0.85), Color(GOLD, 0.25), int(10 * kk)))
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		go.add_theme_color_override(k, Color(0.07, 0.12, 0.08))
	go.add_theme_color_override("font_disabled_color", Color(GOLD, 0.5))
	go.text = T.go if required else T.close
	if rtl and arb:
		go.add_theme_font_override("font", arb)
	_give(go)
	var tick: CheckBox = null
	if required:
		tick = CheckBox.new(); tick.text = T.tick; tick.add_theme_font_size_override("font_size", int(13 * kk))
		tick.add_theme_icon_override("unchecked", _tick_icon(false, int(18 * kk)))
		tick.add_theme_icon_override("checked", _tick_icon(true, int(18 * kk)))
		tick.add_theme_constant_override("h_separation", int(8 * kk))
		tick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if rtl:
			tick.text_direction = Control.TEXT_DIRECTION_RTL
			if arf:
				tick.add_theme_font_override("font", arf)
		go.disabled = true
		tick.toggled.connect(func(on: bool): go.disabled = not on)
	else:
		var gap := Control.new(); gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tick = null
		if rtl:
			foot.add_child(go); foot.add_child(gap)
		else:
			foot.add_child(gap); foot.add_child(go)
	if tick:
		if rtl:
			foot.add_child(go); foot.add_child(tick)
		else:
			foot.add_child(tick); foot.add_child(go)
	go.pressed.connect(func():
		if required:
			G.SET.disc = DISC_V; G.save_settings()
		var tw := box.create_tween(); tw.tween_property(box, "modulate:a", 0.0, 0.2); tw.tween_callback(box.queue_free)
		disc_box = null)
	# g9 (owner: "the disclaimer is misaligned at first"): a centre container keeps the panel in the middle at every size
	# and every frame (it used to be placed once, a frame late, so the first frame showed it off-centre); fades in
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.remove_child(pc); cc.add_child(pc); box.add_child(cc)
	box.modulate.a = 0.0
	root.add_child(box)
	var tw2 := box.create_tween(); tw2.tween_property(box, "modulate:a", 1.0, 0.25)

# ---------------------------------------------------------------- M1 access (password per phone, scripts/cloud.gd)
## Full-screen box over the menu until this phone has its password. Shows the Phone ID to send to the owner, a box for the
## password, and "switched off" when the owner has paused the account. Sits high on the screen (the keyboard comes up).
var access_box: Control = null
var _access_cloud: Cloud = null

func hide_access() -> void:
	if access_box and is_instance_valid(access_box):
		var b := access_box
		var tw := b.create_tween(); tw.tween_property(b, "modulate:a", 0.0, 0.2); tw.tween_callback(b.queue_free)
	access_box = null

func show_access(cloud: Cloud) -> void:
	_access_cloud = cloud
	if not cloud.status_changed.is_connected(_access_redraw):
		cloud.status_changed.connect(_access_redraw)
	_access_redraw(cloud.status())
	if cloud.status() == "new":
		_access_fetch()

func _access_fetch() -> void:
	var ok := await _access_cloud.ensure_phone()
	if not ok and access_box and is_instance_valid(access_box):
		_access_redraw("new", "No connection. Connect to the internet once to get your Phone ID." if not _access_cloud.online else "The server did not answer (%s)." % _access_cloud.last_error)

func _access_redraw(st: String, note := "") -> void:
	if st == "ok":
		hide_access(); return
	var cloud := _access_cloud
	if access_box and is_instance_valid(access_box):
		access_box.queue_free()
	var vw := get_viewport().get_visible_rect().size if get_viewport() else Vector2(844, 390)
	var kk := clampf(minf(vw.y / 390.0, vw.x / 844.0), 0.7, 2.2)
	var box := Control.new(); box.name = "access"; box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.mouse_filter = Control.MOUSE_FILTER_STOP
	access_box = box
	var dim := ColorRect.new(); dim.color = Color(0.01, 0.04, 0.02, 0.9); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(dim)
	var pc := PanelContainer.new()
	var sb := _sbox(Color(0.035, 0.1, 0.065, 0.98), Color(GOLD, 0.45), int(14 * kk)); sb.set_content_margin_all(18 * kk)
	pc.add_theme_stylebox_override("panel", sb)
	var W := minf(vw.x * 0.7, 620 * kk)
	pc.custom_minimum_size = Vector2(W, 0)
	box.add_child(pc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(8 * kk)); pc.add_child(vb)
	var t := Label.new(); t.add_theme_font_size_override("font_size", int(19 * kk)); t.add_theme_color_override("font_color", GOLD)
	t.text = "Access paused" if st == "off" else "Player access"
	vb.add_child(t)
	var rule := ColorRect.new(); rule.color = Color(GOLD, 0.5); rule.custom_minimum_size = Vector2(0, 1); vb.add_child(rule)
	var txt := Label.new(); txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; txt.custom_minimum_size = Vector2(W - 40 * kk, 0)
	txt.add_theme_font_size_override("font_size", int(13 * kk)); vb.add_child(txt)
	var msg := Label.new(); msg.name = "msg"; msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; msg.custom_minimum_size = Vector2(W - 40 * kk, 0)
	msg.add_theme_font_size_override("font_size", int(12 * kk)); msg.add_theme_color_override("font_color", Color(1.0, 0.62, 0.55)); msg.text = note
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", int(10 * kk))
	var gold_btn := func(label: String) -> Button:
		var b := Button.new(); b.text = label; b.custom_minimum_size = Vector2(130 * kk, 38 * kk)
		b.add_theme_stylebox_override("normal", _sbox(Color(GOLD, 0.95), Color(1, 0.92, 0.7), int(10 * kk)))
		b.add_theme_stylebox_override("hover", _sbox(Color(0.93, 0.81, 0.5), Color(1, 0.95, 0.8), int(10 * kk)))
		b.add_theme_stylebox_override("pressed", _sbox(Color(0.78, 0.64, 0.32), Color(1, 0.9, 0.6), int(10 * kk)))
		b.add_theme_stylebox_override("disabled", _sbox(Color(0.1, 0.16, 0.12, 0.85), Color(GOLD, 0.25), int(10 * kk)))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Color(0.07, 0.12, 0.08))
		_give(b)
		return b
	if st == "new":
		txt.text = "Minhajur Rukhsah is played by invitation. This phone first gets its own Phone ID…" if note == "" else "Minhajur Rukhsah is played by invitation. This phone needs its own Phone ID."
		if note != "":
			var rb: Button = gold_btn.call("Try again")
			rb.pressed.connect(func(): msg.text = "Connecting…"; _access_fetch())
			row.add_child(rb)
	else:
		var idl := HBoxContainer.new(); idl.add_theme_constant_override("separation", int(12 * kk))
		var cap := Label.new(); cap.text = "Phone ID"; cap.add_theme_font_size_override("font_size", int(13 * kk)); cap.modulate.a = 0.7
		var pid := Label.new(); pid.name = "pid"; pid.text = cloud.phone_id(); pid.add_theme_font_size_override("font_size", int(30 * kk)); pid.add_theme_color_override("font_color", GOLD)
		var cp := Button.new(); cp.text = "Copy"; cp.pressed.connect(func(): DisplayServer.clipboard_set(cloud.phone_id().replace(" ", "")); cp.text = "Copied ✓")
		cp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		idl.add_child(cap); idl.add_child(pid); idl.add_child(cp)
		if st == "off":
			txt.text = "Mamu has paused the game on this phone. Ask him, then tap Check again."
			vb.add_child(idl)
			var cb: Button = gold_btn.call("Check again")
			cb.pressed.connect(func(): msg.text = "Checking…"; await cloud.check_in(); if is_instance_valid(msg): msg.text = "Still paused." if cloud.status() == "off" else "")
			row.add_child(cb)
		else:
			txt.text = "Send this Phone ID to Mamu. He makes a password for this phone only. Type it here once:"
			vb.add_child(idl)
			var le := LineEdit.new(); le.name = "pw"; le.placeholder_text = "Password (like ABCD-EFGH)"; le.custom_minimum_size = Vector2(230 * kk, 38 * kk)
			le.add_theme_font_size_override("font_size", int(16 * kk)); le.max_length = 20
			le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
			var ub: Button = gold_btn.call("Unlock")
			var go := func():
				ub.disabled = true; msg.add_theme_color_override("font_color", Color(1, 1, 1, 0.8)); msg.text = "Checking…"
				var err: String = await cloud.redeem(le.text)
				if is_instance_valid(msg):
					ub.disabled = false; msg.add_theme_color_override("font_color", Color(1.0, 0.62, 0.55)); msg.text = err
			ub.pressed.connect(go)
			le.text_submitted.connect(func(_t): go.call())
			row.add_child(le); row.add_child(ub)
	vb.add_child(row)
	vb.add_child(msg)
	root.add_child(box)
	if disc_box and is_instance_valid(disc_box):   # the disclaimer stays on top until it is acknowledged
		root.move_child(box, disc_box.get_index())
	await get_tree().process_frame
	if is_instance_valid(pc):
		pc.position = Vector2((vw.x - pc.size.x) / 2.0, maxf(12.0, vw.y * 0.06))
