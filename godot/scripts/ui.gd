class_name UI
extends CanvasLayer
## Screens and HUD: main menu (very dark forest green, humble), pause menu with tabs (Drive · Controls · View ·
## Sound & feel · Graphics), the speed box, one side column of toasts (never over the road), FPS box,
## "Return to the road" chip, mirrors, and the Dr.-Driving-style dashboard strip for the cockpit view.

signal action(name: String, arg)

const GREEN := Color("#020806")   # g31: carbon black (a breath of green) behind the menu art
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
var pause_btn := Button.new()   # chat #12: PC only (laptop layout)
const PAUSE_W := 40.0
var tab_box := VBoxContainer.new()
var tabs_row: BoxContainer = VBoxContainer.new()   # chat #07: the tab rail (was a row)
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
var modal_card := false   # #17: a centred story card is open (the mini-map "–" must not sit on top of it)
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
	get_tree().node_added.connect(_touch_scroll_node)   # g21-d: lists scroll by finger, buttons in them do not steal it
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
	var sb := DS.box(bg, border, rad * 0.75, bw, 10); sb.set_content_margin_all(10)   # g31: cut corners
	return sb

func _theme() -> void:
	DS.install()
	theme_.default_font = DS.body()   # g31: one font family (Barlow Semi Condensed + Noto Sans Arabic)
	theme_.default_font_size = 17
	theme_.set_constant("line_spacing", "Label", 1)   # g31: the design-system font has normal line metrics (was -2 for the old tall chain)
	theme_.set_constant("line_spacing", "Button", 0)
	# chat #07: solid kit buttons everywhere (they were see-through green with a faint edge)
	theme_.set_stylebox("normal", "Button", kbox(K_SURF, K_LINE, 10, 1.5, 10))
	theme_.set_stylebox("hover", "Button", kbox(K_SURF_H, GOLD, 10, 1.5, 10))
	theme_.set_stylebox("pressed", "Button", kbox(Color(0.3, 0.25, 0.12), Color(1.0, 0.85, 0.5), 10, 2, 10))
	theme_.set_stylebox("disabled", "Button", kbox(Color(K_SURF, 0.5), Color(K_LINE, 0.3), 10, 1.5, 10))
	theme_.set_stylebox("focus", "Button", focus_ring(10))   # g24: keyboard / controller focus = a gold ring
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

# ---------------------------------------------------------------- chat #07 UI kit (owner: "noobish menus, lack contrast and clarity")
## One kit for every menu, card and dialog: solid jet surfaces (nothing see-through behind text), white text, one clear
## gold PRIMARY action per screen, solid SECONDARY buttons with a visible edge, QUIET text buttons for Close / Back / Stop,
## and real pressed / hover states. StoryUI uses the same statics.
const K_JET := Color(0.0, 0.0, 0.0)
const K_SURF := Color(0.085, 0.095, 0.105)      # button / row surface on jet
const K_SURF_H := Color(0.13, 0.145, 0.16)
const K_LINE := Color(0.38, 0.43, 0.48)          # visible edge
const K_TEXT := Color(0.98, 0.98, 0.96)
const K_MUTED := Color(0.76, 0.8, 0.83)          # secondary text (still readable on jet)
const K_INK := Color(0.06, 0.07, 0.05)           # text on gold
const K_GOOD := Color(0.36, 0.9, 0.5)
const K_BAD := Color(1.0, 0.45, 0.4)
const QUIET_WORDS := ["Close", "Back", "Stop", "Later", "Cancel", "Discard", "Not now", "No", "Skip for now"]
static var _bold: FontVariation = null
static func bold_font() -> Font:
	return DS.heavy()   # g31: the design system's heavy weight (was the engine font made bold)

static func kbox(bg: Color, edge: Color, rad: float, bw := 1.5, pad := 10.0) -> StyleBoxFlat:
	var sb := DS.box(bg, edge, rad * 0.75, bw, pad)   # g31: cut corners (the radius becomes a 45° cut)
	sb.set_border_width_all(int(maxf(1.0, bw)))
	return sb

## role: "primary" (gold), "secondary" (solid jet with an edge), "quiet" (text only), "choice" (answers: left-aligned),
## "good" / "bad" (an answer shown right / wrong), "danger" (red edge)
static func kit_btn(b: Button, role := "secondary", k := 1.0, fs := 14.0) -> Button:
	var r := 10.0 * k
	var n: StyleBoxFlat; var h: StyleBoxFlat; var p: StyleBoxFlat; var d: StyleBoxFlat
	var fc := K_TEXT; var fh := K_TEXT; var fp := K_TEXT
	match role:
		"primary":   # g31: the gold gradient skin (one per screen)
			n = kbox(DS.GOLD, DS.GOLD_HI, r, 1.5 * k, 10 * k)
			h = kbox(Color(0.98, 0.86, 0.56), Color(1, 0.96, 0.84), r, 1.5 * k, 10 * k)
			p = kbox(Color(0.74, 0.6, 0.3), Color(1, 0.88, 0.6), r, 1.5 * k, 10 * k)
			fc = DS.INK; fh = DS.INK; fp = DS.INK
		"quiet":
			n = kbox(Color(0, 0, 0, 0), Color(0, 0, 0, 0), r, 1, 8 * k)
			h = kbox(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.0), r, 1, 8 * k)
			p = kbox(Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.0), r, 1, 8 * k)
			fc = K_MUTED; fh = K_TEXT; fp = Color(1, 0.92, 0.72)
		"good", "bad", "danger":
			var c := K_GOOD if role == "good" else K_BAD
			n = kbox(Color(c.r * 0.16, c.g * 0.16, c.b * 0.16), c, r, 2.0 * k, 10 * k)
			h = n; p = n
		_:   # secondary / choice
			n = kbox(K_SURF, K_LINE, r, 1.5 * k, 10 * k)
			h = kbox(K_SURF_H, Color(0.88, 0.75, 0.42), r, 1.5 * k, 10 * k)
			p = kbox(Color(0.3, 0.25, 0.12), Color(1.0, 0.85, 0.5), r, 2.0 * k, 10 * k)
			fp = Color(1, 0.95, 0.82)
	d = n.duplicate(); d.bg_color = Color(n.bg_color, n.bg_color.a * 0.5); d.border_color = Color(n.border_color, n.border_color.a * 0.35)
	var nn: StyleBox = n; var hh: StyleBox = h; var pp: StyleBox = p
	if role == "primary":
		nn = _gold_skin("ds_gold", n); hh = _gold_skin("ds_gold_h", h); pp = _gold_skin("ds_gold_p", p)
	for pr in [["normal", nn], ["hover", hh], ["pressed", pp], ["hover_pressed", pp], ["disabled", d], ["focus", focus_ring(r, Color(1, 1, 1) if role == "primary" else Color(1.0, 0.8, 0.3))]]:
		b.add_theme_stylebox_override(pr[0], pr[1])
	b.add_theme_color_override("font_color", fc); b.add_theme_color_override("font_hover_color", fh)
	b.add_theme_color_override("font_pressed_color", fp); b.add_theme_color_override("font_hover_pressed_color", fp)
	b.add_theme_color_override("font_focus_color", fc)
	b.add_theme_color_override("font_disabled_color", Color(fc, 0.38))
	b.add_theme_font_size_override("font_size", int(fs * k))
	if role in ["primary", "secondary", "good", "bad", "danger"]:
		b.add_theme_font_override("font", bold_font())
	if role == "choice":
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, (36.0 if role == "quiet" else DS.MIN_TAP) * k)   # g31: 44 px touch targets
	if not b.has_meta("kit"):
		b.set_meta("kit", true)
		b.button_down.connect(func():
			b.pivot_offset = b.size / 2.0
			b.create_tween().tween_property(b, "scale", Vector2(0.97, 0.97), 0.05))
		b.button_up.connect(func():
			var tw := b.create_tween(); tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT); tw.tween_property(b, "scale", Vector2.ONE, 0.14))
	return b

## the gold primary as a textured skin with the flat box's margins (falls back to the flat box)
static func _gold_skin(n: String, flat: StyleBoxFlat) -> StyleBox:
	var t := hud_tex(n)
	if t == null:
		return flat
	var st := StyleBoxTexture.new(); st.texture = t
	st.texture_margin_left = 14; st.texture_margin_right = 14; st.texture_margin_top = 14; st.texture_margin_bottom = 14
	for sd in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		st.set_content_margin(sd, flat.get_content_margin(sd))
	return st

## g24 (owner: "pick up the controller and never touch the keyboard"): the focus ring the keyboard / controller moves.
## Godot draws it only for keyboard / pad focus (a mouse or finger press shows no ring).
static func focus_ring(rad: float, col := Color(1.0, 0.8, 0.3)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.draw_center = false; sb.anti_aliasing = true; sb.corner_detail = 1   # g31: cut like the boxes
	sb.border_color = col; sb.set_border_width_all(3); sb.set_corner_radius_all(int(rad * 0.75) + 3)
	sb.set_expand_margin_all(3)
	return sb

static func is_quiet(label: String) -> bool:
	return label in QUIET_WORDS

## a solid jet panel with an accent edge (dialogs, pickers, the settings screen)
static func kit_panel(accent: Color, k := 1.0, pad := 16.0) -> StyleBoxFlat:
	var sb := kbox(DS.PANEL, Color(accent, 0.8), 14.0 * k, 1.5 * k, pad * k)
	sb.set_content_margin_all(pad * k)
	sb.shadow_color = Color(0, 0, 0, 0.6); sb.shadow_size = int(10 * k)
	return sb

## a title + a short accent rule under it
static func kit_title(text: String, accent: Color, k := 1.0, fs := 17.0) -> VBoxContainer:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", int(5 * k))
	var t := Label.new(); t.name = "title"; t.text = text; t.add_theme_font_size_override("font_size", int(fs * k)); t.add_theme_color_override("font_color", accent)
	t.add_theme_font_override("font", bold_font()); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	v.add_child(DS.rule(k, 40.0, accent))   # g31: the gold rule fades out
	return v

func _kk() -> float:
	var vw := get_viewport().get_visible_rect().size if get_viewport() else Vector2(844, 390)
	return clampf(minf(vw.y / 390.0, vw.x / 844.0), 0.7, 2.2)

func _panel_style(alpha := 0.72) -> StyleBoxFlat:
	var sb := DS.box(Color(0.0, 0.0, 0.0, maxf(alpha, 0.9)), Color(0, 0, 0, 0), 9, 1, 8); sb.set_content_margin_all(8)   # jet, cut (g31: solid)
	return sb

# ---------------------------------------------------------------- g21-d touch scrolling (owner: "the menu does not
## scroll fine, the items catch my touch"). Every list in a ScrollContainer, everywhere in the game:
##  • its buttons let the drag through to the list (mouse_filter PASS), so a swipe that starts ON a button scrolls;
##  • the list only starts scrolling after the finger moves SCROLL_DZ (a tap with a little wobble is still a tap);
##  • once the list has scrolled, letting go does NOT press the button under the finger (the press is swallowed until
##    SCROLL_GRACE ms after the scroll ends). Sliders and text boxes keep their own touch.
const SCROLL_DZ := 14.0
const SCROLL_GRACE := 180
static func _scroll_of(n: Node) -> ScrollContainer:
	var p := n.get_parent()
	while p:
		if p is ScrollContainer:
			return p
		if p is Window or p is CanvasLayer:
			return null
		p = p.get_parent()
	return null

static func scroll_busy(sc: ScrollContainer) -> bool:
	if sc == null or not is_instance_valid(sc):
		return false
	return bool(sc.get_meta("scrolling", false)) or Time.get_ticks_msec() - int(sc.get_meta("scroll_end", -100000)) < SCROLL_GRACE

func _touch_scroll_node(n: Node) -> void:
	if n is ScrollContainer:
		var sc: ScrollContainer = n
		if sc.has_meta("touch_ok"):
			return
		sc.set_meta("touch_ok", true)
		sc.follow_focus = true   # g24: a list scrolls to the row the keyboard / controller moves to
		var dpi_k := clampf(get_viewport().get_visible_rect().size.y / 390.0, 0.8, 3.0) if get_viewport() else 1.0
		sc.scroll_deadzone = int(SCROLL_DZ * dpi_k)
		sc.scroll_started.connect(func():
			sc.set_meta("scrolling", true)
			_guard_buttons(sc))
		sc.scroll_ended.connect(func():
			sc.set_meta("scrolling", false); sc.set_meta("scroll_end", Time.get_ticks_msec()))
	if n is BaseButton and not _in_controls(n):
		DS.feedback(n)   # g31: every menu button gives a little and ticks
	if n is BaseButton:
		var b: BaseButton = n
		b.ready.connect(func():   # after it is in the tree (its list is known); presses are guarded at the first scroll
			if _scroll_of(b) != null and b.mouse_filter == Control.MOUSE_FILTER_STOP:
				b.mouse_filter = Control.MOUSE_FILTER_PASS, CONNECT_ONE_SHOT)

static func _in_controls(n: Node) -> bool:
	var p := n.get_parent()
	while p:
		if p is Controls:
			return true
		p = p.get_parent()
	return false

## put a guard in front of every "pressed" handler of the list's buttons (once per button): a press that ends a scroll
## does nothing
static func _guard_buttons(sc: ScrollContainer) -> void:
	var stack: Array = [sc]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
			if c is BaseButton and not c.has_meta("scroll_guard"):
				c.set_meta("scroll_guard", true)
				for con in c.get_signal_connection_list("pressed"):
					var cb: Callable = con.callable
					if not cb.is_valid():
						continue
					c.disconnect("pressed", cb)
					c.pressed.connect(func():
						if not UI.scroll_busy(sc):
							cb.call())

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
	var sb := DS.box(Color(0.0, 0.0, 0.0, maxf(alpha, 0.9)), Color(0, 0, 0, 0), 9, 1, GAP); sb.set_content_margin_all(GAP)   # jet, cut (g31: solid)
	sb.content_margin_top = 5; sb.content_margin_bottom = 5
	sb.border_color = Color(CYAN, 0.45); sb.set_border_width_all(1)
	return sb

# ---------------------------------------------------------------- g10 HUD skin (art only: layout + contents unchanged)
## Solid, high-contrast panels with a real background, crisp edges, a cyan accent, no glow and nothing live: pre-made
## textures (tools/hud-skin.py -> textures/hud/) drawn as 9-slice boxes.
const CYAN := Color(0.55, 0.6, 0.65)   # g31: the neutral HUD edge is steel now (cyan left the palette)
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

## First Hour: a card / toast box — jet black with a gradient edge in its colour (textures/hud/card_*.png); the colour
## is picked from the accent: cyan, gold, green (good), amber (mistake), red (fine)
static func card_box(accent: Color, margin := 12.0) -> StyleBox:
	var nm := "cyan"
	if accent.r > 0.85 and accent.g < 0.55:
		nm = "red"
	elif accent.g > 0.85 and accent.r < 0.6:
		nm = "green" if accent.b < 0.7 else "cyan"
	elif accent.r > 0.95 and accent.g < 0.8:
		nm = "amber"
	elif accent.r > 0.8 and accent.b < 0.5:
		nm = "gold"
	var sb := skin_box("card_" + nm, 14.0)
	sb.content_margin_left = margin; sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6; sb.content_margin_bottom = margin * 0.7
	return sb

func _skin_panel() -> StyleBox:
	var sb := skin_box("panel")
	sb.content_margin_left = GAP; sb.content_margin_right = GAP; sb.content_margin_top = 5; sb.content_margin_bottom = 7
	return sb

# ---------------------------------------------------------------- chat #11 "prestige" HUD kit
## Owner (16 Dec): "throw away my ideas, I want proper stuff". One modern look: soft charcoal panels with a shadow, no
## coloured frames, one HUD typeface (Barlow Semi Condensed), colour only where it means something (green = route /
## good, amber = mistake, red = fine / over the limit). Two layouts from the same parts: PHONE (thumbs own the bottom
## corners: info top + middle) and PC (no on-screen buttons: map bottom-left, speed bottom-right or bottom-centre,
## turn card top-centre, controller hints only when they help).
const HUD_BG := Color(0.035, 0.04, 0.05, 0.80)
const HUD_ACC := Color(0.30, 0.88, 0.56)
const HUD_RED := Color(1.0, 0.33, 0.29)
const HUD_AMBER := Color(1.0, 0.72, 0.28)
var pc := false          # set by main: no on-screen buttons (laptop / PC, keyboard or controller)
var pad_on := false      # set by main: a game controller is in use
static var _hf := {}
static func hud_font(heavy := false) -> Font:
	return DS.heavy() if heavy else DS.body()   # g31: the same family as every menu

static func hud_panel(rad := 14, pad := 10.0, alpha := 0.8) -> StyleBoxFlat:
	# g31: solid jet (no see-through behind numbers), cut corners, a visible steel edge
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(DS.PANEL, maxf(alpha, 0.92)); sb.set_corner_radius_all(mini(rad, 12)); sb.corner_detail = 1; sb.anti_aliasing = true
	sb.border_color = Color(DS.LINE, 0.7); sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.32); sb.shadow_size = 10; sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = pad; sb.content_margin_right = pad; sb.content_margin_top = pad * 0.55; sb.content_margin_bottom = pad * 0.7
	return sb

func _hl(l: Label, heavy: bool, fs: int, a := 1.0) -> void:
	_lbl(l, fs, a); l.add_theme_font_override("font", hud_font(heavy))

## the PC speed cluster: "gauge" = round gauge bottom-right (Forza-like), "centre" = a bar at the bottom centre
func pc_cluster_rect(W: float, H: float) -> Rect2:
	if str(G.SET.get("hudpc", "gauge")) == "gauge":
		var h := clampf(H * 0.34, 170.0, 280.0)
		var w := h * 1.22
		return Rect2(Vector2(W - w - M, H - h - M), Vector2(w, h))
	var ch := clampf(H * 0.15, 80.0, 128.0)
	var cw := ch * 0.66 * 3.4 / 0.8 + ch * 0.4
	return Rect2(Vector2(W / 2.0 - cw / 2.0, H - ch - M), Vector2(cw, ch))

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
	# g21-d (owner: "the bottom panel looks ugly"): no full-width bar and no notch any more — the road stays in view to
	# the bottom edge; the speed cluster and the keys float on their own (common practice in mobile driving games:
	# a minimal HUD that never covers the play area)
	strip_bar.visible = false
	if true:
		return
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
	var sst := hud_panel(12, 12)
	status = PanelContainer.new(); status.add_theme_stylebox_override("panel", sst); status.position = Vector2(M, M - 4)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); row.alignment = BoxContainer.ALIGNMENT_CENTER; status.add_child(row)
	_lbl(speed_lbl, 27); _lbl(gear_lbl, 11, 0.7)   # kept for callers (not shown: the GT readout has the speed)
	spd_box.add_child(speed_lbl); spd_box.add_child(gear_lbl)
	limit_box = Control.new(); limit_box.custom_minimum_size = Vector2(44, 44); limit_box.size = Vector2(44, 44)
	limit_box.draw.connect(_draw_limit); limit_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hl(fines_lbl, true, 20); _hl(mist_lbl, false, 15, 0.72)
	fines_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; mist_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(fines_lbl); row.add_child(mist_lbl)
	fines_box = status
	hud.add_child(status)
	# GPS (top right, left of the buttons)
	gps = PanelContainer.new(); var gst := hud_panel(14, 10); gst.content_margin_top = 6; gst.content_margin_bottom = 7; gps.add_theme_stylebox_override("panel", gst)
	gps.mouse_filter = Control.MOUSE_FILTER_IGNORE; gps.custom_minimum_size = Vector2(GPS_W, 0)
	var gh := HBoxContainer.new(); gh.add_theme_constant_override("separation", GAP); gps.add_child(gh)
	gh.add_child(limit_box)   # g5-b: the speed limit of the road you are on, next to its name
	gps_icon = Control.new(); gps_icon.custom_minimum_size = Vector2(44, 44); gps_icon.draw.connect(_draw_gps_icon); gh.add_child(gps_icon)
	var gv := VBoxContainer.new(); gv.add_theme_constant_override("separation", -1); gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gv.alignment = BoxContainer.ALIGNMENT_CENTER; gh.add_child(gv)
	_hl(gps_main, true, 22); _hl(gps_sub, false, 15, 0.75)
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
	var hs := hud_panel(15, 0.0, 0.92); hs.set_content_margin_all(0)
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
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE; hints.draw.connect(_draw_hints); hints.visible = false
	dhold.add_child(hints)
	# g5-b: reverse camera picture (bottom centre while in R, every view) with parking guide lines
	rear_cam.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; rear_cam.stretch_mode = TextureRect.STRETCH_SCALE
	rear_cam.visible = false; rear_cam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dhold.add_child(rear_cam)
	rear_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE; rear_lines.draw.connect(_draw_rear_lines)
	rear_cam.add_child(rear_lines)
	hud.visibility_changed.connect(func(): dl.visible = hud.is_visible_in_tree())
	# chat #12 (owner): laptop layout = no on-screen buttons, so a small clickable pause button top-right
	pause_btn.text = "❚❚"; pause_btn.custom_minimum_size = Vector2(PAUSE_W, PAUSE_W); pause_btn.size = Vector2(PAUSE_W, PAUSE_W)
	pause_btn.focus_mode = Control.FOCUS_NONE; pause_btn.tooltip_text = "Pause · settings (Esc / Options)"
	var pst := kbox(Color(0.02, 0.02, 0.02, 0.92), Color(1, 1, 1, 0.22), 10, 1.5, 4)
	pause_btn.add_theme_stylebox_override("normal", pst)
	pause_btn.add_theme_stylebox_override("hover", kbox(Color(0.06, 0.06, 0.06, 0.96), GOLD, 10, 1.5, 4))
	pause_btn.add_theme_stylebox_override("pressed", kbox(Color(0.1, 0.1, 0.1, 0.96), GOLD, 10, 2, 4))
	pause_btn.add_theme_font_size_override("font_size", 15); pause_btn.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	pause_btn.add_theme_color_override("font_hover_color", GOLD)
	pause_btn.pressed.connect(func(): action.emit("pause-btn", null))
	pause_btn.visible = false
	hud.add_child(pause_btn)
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
	gps_sub.visible = sub_t != "" and not (pc and (kind == "free" or kind == ""))
	if kind != gps_kind:
		gps_kind = kind; gps_icon.queue_redraw()

func _draw_gps_icon() -> void:
	var c := gps_icon.size / 2
	gps_icon.draw_circle(c, 21, Color(0.13, 0.62, 0.36))
	var col := Color.WHITE
	var k := gps_kind
	if k == "free" or k == "":
		# compass needle
		gps_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -14), c + Vector2(5, 0), c + Vector2(-5, 0)]), Color(1.0, 0.35, 0.3))
		gps_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 14), c + Vector2(5, 0), c + Vector2(-5, 0)]), Color(0.92, 0.95, 0.95))
		return
	if k == "arrive":
		gps_icon.draw_circle(c + Vector2(0, -4), 9, col); gps_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 0), c + Vector2(8, 0), c + Vector2(0, 16)]), col)
		gps_icon.draw_circle(c + Vector2(0, -4), 4, Color(0.13, 0.62, 0.36)); return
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
	for i in 4:   # chat #11: soft shadow under the disc
		mini.draw_circle(c + Vector2(0, 3), R + 8.0 - i * 2.0, Color(0, 0, 0, 0.06))
	mini.draw_circle(c, R, Color(0.05, 0.06, 0.07, 0.86))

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
var _mini_top_a := 1e9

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
		_mini_route.draw_polyline(pl, HUD_ACC, 5.0 / sc)
	if _mini_target != null:
		_mini_route.draw_circle(Vector2(_mini_target.x, -_mini_target.y), 7.0 / sc, HUD_ACC)

func _draw_mini_top() -> void:
	if not G.SET.get("mini", true):
		return
	var R := mini.size.x / 2.0
	var c := Vector2(R, R)
	var k := R / 56.0
	# you: a white arrow with a dark rim
	var arrow := PackedVector2Array([c + Vector2(0, -10) * k, c + Vector2(7, 8) * k, c + Vector2(0, 4) * k, c + Vector2(-7, 8) * k])
	_mini_top.draw_colored_polygon(arrow, Color.WHITE)
	_mini_top.draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color(0, 0, 0, 0.6), 1.5, true)
	_mini_top.draw_arc(c, R - 1, 0, TAU, 64, Color(1, 1, 1, 0.18), 2.0, true)
	# north on the rim (the map turns with you)
	var a: float = float(mini_data.get("a", 0.0))
	var nv := Vector2(sin(-a), -cos(-a))
	var np := c + nv * (R - 11.0 * k)
	_mini_top.draw_circle(np, 8.0 * k, Color(0.05, 0.06, 0.07, 0.95))
	var f := hud_font(true)
	var nfs := int(11 * k); var nw := f.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
	_mini_top.draw_string(f, np + Vector2(-nw / 2, nfs * 0.36), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, HUD_RED)
	var tr2 := Rect2(Vector2(R - 22, R * 2 - 21), Vector2(44, 16))
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.04, 0.05, 0.06, 0.9); sb.set_corner_radius_all(8)
	_mini_top.draw_style_box(sb, tr2)
	var w := f.get_string_size("MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_mini_top.draw_string(f, tr2.get_center() + Vector2(-w / 2, 4), "MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.85))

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
	if absf(a - _mini_top_a) > 0.01:
		_mini_top_a = a; _mini_top.queue_redraw()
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

## lays out the HUD every frame (cheap: positions only). col_x = left edge of the icon buttons, left_top = top of the wheel group
func layout_hud(col_x := -1.0, left_top := -1.0, gears := Rect2()) -> void:
	var W := root.size.x
	var H := root.size.y
	cockpit_on = G.SET.get("cam", "chase") == "cockpit" or G.SET.get("cam", "chase") == "driver"
	var right := col_x if col_x > 0.0 else W - 100.0
	# chat #11: the speed limit lives in the speed cluster (where the eye lands), not in the GPS card
	limit_box.visible = false
	var free := gps_kind == "free" or gps_kind == ""
	gps_icon.visible = not free
	# contextual: on PC the free-drive card is just the street name (no "tap the map" line: there is no tapping)
	gps_sub.visible = str(_last.get("gs", "")) != "" and not (pc and free)
	var gw := (360.0 if not free else 210.0) if pc else GPS_W
	if gps.custom_minimum_size.x != gw:
		gps.custom_minimum_size.x = gw
		for l in [gps_main, gps_sub]:
			l.custom_minimum_size.x = gw - (70.0 if not free else 24.0)
	gps_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if pc and free else HORIZONTAL_ALIGNMENT_LEFT
	status.position = Vector2(M, M)
	status.size = Vector2.ZERO   # shrink to content
	gps.size = Vector2.ZERO
	var shown: bool = G.SET.get("mini", true)
	var ms := MINI if shown else COMPASS
	if pc and shown:
		ms = roundf(clampf(H * 0.27, 150.0, 220.0))
	if mini.size.x != ms:
		mini.custom_minimum_size = Vector2(ms, ms); mini.size = Vector2(ms, ms)
		mini.queue_redraw()
	if pc:
		# PC: turn card top-centre (top-right in the cockpit, where the mirror owns the centre); map bottom-left
		var gx := W / 2.0 - gps.size.x / 2.0
		if mirror_rect.visible or side_l.visible:
			gx = W - M - PAUSE_W - GAP - gps.size.x   # chat #12: room for the pause button in the corner
		gps.position = Vector2(gx, M)
		mini.position = Vector2(M + 4.0, H - ms - M - 4.0)
	else:
		gps.position = Vector2(right - GAP - gps.size.x, M - 4)
		mini.position = Vector2(gps.position.x + gps.size.x - ms, gps.position.y + gps.size.y + GAP)
	pause_btn.visible = pc and hud.visible
	pause_btn.position = Vector2(W - M - PAUSE_W, M)
	map_btn.position = mini.position; map_btn.size = mini.size
	map_btn.visible = hud.visible
	mini_hide.visible = hud.visible and shown and mini.visible and not modal_card
	mini_hide.position = mini.position + (Vector2(ms - 26, -4) if pc else Vector2(-6, -4))
	var y := status.position.y + status.size.y + GAP
	if gears.size.x > 0.0 and gears.position.x < W / 2 and gears.position.y < H * 0.4:
		y = maxf(y, gears.end.y + GAP)   # v0.90: the gears strip sits under the panel; fps line and cards go below it
	fps_lbl.position = Vector2(M + 2, y - 2)
	if fps_lbl.visible:
		y += 16.0
	toasts.position = Vector2(M, y)
	var bottom := left_top if left_top > 0.0 else H * 0.38
	if pc:
		bottom = mini.position.y - GAP
	toast_room = bottom - GAP - y
	# chip under the mirrors (cockpit) or at the top (chase); on PC under the turn card
	var chip_y := (mirror_rect.position.y + mirror_rect.size.y + GAP) if mirror_rect.visible else M
	if pc and not (mirror_rect.visible or side_l.visible):
		chip_y = gps.position.y + gps.size.y + GAP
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
func _style_for(kind: String) -> StyleBox:
	# chat #11: the HUD's charcoal panel; the kind shows as a coloured bar on the left edge (red fine, amber mistake,
	# green good, white hint)
	var acc := Color(1, 1, 1, 0.55)
	match kind:
		"fine": acc = HUD_RED
		"mistake", "bad": acc = HUD_AMBER
		"good": acc = HUD_ACC
	var st := hud_panel(10, 12.0, 0.88)
	st.set_border_width_all(0); st.border_width_left = 4; st.border_color = acc
	st.content_margin_top = 6; st.content_margin_bottom = 7
	return st

const RANK := {"hint": 0, "sign": 1, "good": 2, "mistake": 3, "bad": 3, "fine": 4}
func _push(p: PanelContainer, kind: String, secs: float, width := TW) -> void:
	var max_n := _max_toasts()
	var live: Array = toasts.get_children().filter(func(h): return not h.get_meta("leaving", false))
	# #18: the same card twice on screen (seen: "Free drive: no fines here" stacked twice) — the copy is not shown
	var sig := kind + "|" + "|".join(p.find_children("*", "Label", true, false).map(func(l): return (l as Label).text))
	for h in live:
		if h.get_meta("sig", "") == sig:
			p.queue_free(); return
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
	var holder := Control.new(); holder.set_meta("kind", kind); holder.set_meta("sig", sig); holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	var st := hud_panel(15, 10.0, 0.85); st.content_margin_top = 3; st.content_margin_bottom = 3; st.content_margin_left = 6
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

## The speed cluster drawn in every view (dash setting "gt"). Phone + PC "centre" = a capsule; PC "gauge" = round gauge.
func _dash_gt(w: float, h: float) -> void:
	if pc and str(G.SET.get("hudpc", "gauge")) == "gauge":
		_dash_gauge(w, h); return
	# chat #11: one soft charcoal capsule with a shadow, no coloured frame: limit sign | big speed + km/h | gear,
	# a thin rev line along its bottom, signal arrows outside both ends, warning lamps in a row above it.
	var d := dash_data
	var fh := hud_font(true); var fs_ := hud_font(false)
	var ph := h * 0.66                      # capsule height
	var pw := minf(w * 0.8, ph * 3.4)       # capsule width
	var cap := Rect2(Vector2((w - pw) / 2.0, h - ph - 2.0), Vector2(pw, ph))
	var kmh := roundi(float(d.kmh))
	var lim := int(d.get("lim", 0))
	var over := lim > 0 and lim < 999 and kmh > lim
	# g31 (A+B): a solid jet plate with cut corners, a gold edge fading along the top (red edge when over the limit)
	var sb := hud_panel(int(ph * 0.26), 0.0, 0.94)
	sb.set_corner_radius_all(int(ph * 0.26))
	if over:
		sb.border_color = Color(HUD_RED, 0.9); sb.set_border_width_all(maxi(2, int(ph * 0.035)))
	dash.draw_style_box(sb, cap)
	if not over:
		_gold_edge(cap.position + Vector2(ph * 0.26, 0.0), cap.size.x - ph * 0.52, maxf(1.5, ph * 0.03))
	var cy := cap.position.y + ph * 0.5
	# speed: big digits, centre
	var label := str(kmh)
	var fs := int(ph * 0.66)
	var tw := fh.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var sx := cap.get_center().x - tw / 2.0 - ph * 0.12
	dash.draw_string(fh, Vector2(sx, cy + fs * 0.34), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HUD_RED if over else Color.WHITE)
	dash.draw_string(fs_, Vector2(sx + tw + ph * 0.06, cy + fs * 0.34), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, int(ph * 0.19), Color(1, 1, 1, 0.55))
	# speed limit: left inside the capsule (the road's rule next to your speed)
	if lim > 0 and lim < 999:
		_limit_sign(Vector2(cap.position.x + ph * 0.5, cy), ph * 0.3)
	# gear letter: right inside the capsule
	var g := str(d.sel)
	var gfs := int(ph * (0.24 if g == "OFF" else 0.42))
	var gw := fh.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs).x
	var gx := cap.end.x - ph * 0.5
	var gbox := DS.box(Color(_gear_col(g), 0.14), Color(_gear_col(g), 0.55), ph * 0.1, 1.0, 0.0)
	dash.draw_style_box(gbox, Rect2(Vector2(gx - ph * 0.3, cy - ph * 0.3), Vector2(ph * 0.6, ph * 0.6)))
	dash.draw_string(fh, Vector2(gx - gw / 2.0, cy + gfs * 0.36), g, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, _gear_col(g))
	# rev line
	var red := clampf(float(d.red) / 8000.0, 0.0, 1.0)
	var fr := clampf(float(d.rpm) / 8000.0, 0.0, 1.0)
	var bx0 := cap.position.x + ph * 0.95; var bx1 := cap.end.x - ph * 0.95
	var by := cap.end.y - ph * 0.11
	_rev_segments(bx0, bx1, by - ph * 0.02, maxf(3.0, ph * 0.075), fr, red)
	# signal arrows outside both ends
	_signals(Vector2(cap.get_center().x, cy), pw / 2.0 + ph * 0.32, ph * 0.2)
	_lamp_row(Vector2(cap.get_center().x, cap.position.y - ph * 0.24), ph * 0.16)

## the PC gauge (Forza-like): a round dial, 0–240 km/h on a 250° arc, the road's limit marked on the dial in red,
## the speed in big digits, gear row P R N D under it, a thin rev arc inside, limit sign beside the dial.
func _dash_gauge(w: float, h: float) -> void:
	var d := dash_data
	var fh := hud_font(true); var fs_ := hud_font(false)
	var R := minf(h * 0.47, w * 0.4)
	var c := Vector2(w - R - 4.0, h - R - 4.0)
	var kmh := float(d.kmh)
	var lim := int(d.get("lim", 0))
	var over := lim > 0 and lim < 999 and roundi(kmh) > lim
	# backdrop: soft shadow + charcoal disc
	for i in 4:
		dash.draw_circle(c + Vector2(0, 3), R + 10.0 - i * 2.5, Color(0, 0, 0, 0.06))
	dash.draw_circle(c, R, Color(DS.PANEL, 0.95))   # g31: solid jet dial, a gold rim
	dash.draw_arc(c, R - 1.0, deg_to_rad(200.0), deg_to_rad(340.0), 48, Color(DS.GOLD, 0.85), maxf(1.5, R * 0.012), true)
	dash.draw_arc(c, R - 1.0, deg_to_rad(-20.0), deg_to_rad(200.0), 64, Color(DS.LINE, 0.5), 1.0, true)
	var VMAX := 240.0
	var a0 := deg_to_rad(145.0); var span := deg_to_rad(250.0)
	var ra := R * 0.86
	dash.draw_arc(c, ra, a0, a0 + span, 64, Color(1, 1, 1, 0.12), R * 0.045, true)
	# ticks every 20, numbers every 40
	for i in 13:
		var v := i * 20.0
		var a := a0 + span * v / VMAX
		var dv := Vector2(cos(a), sin(a))
		var major := i % 2 == 0
		dash.draw_line(c + dv * (ra - R * (0.1 if major else 0.06)), c + dv * (ra - R * 0.03), Color(1, 1, 1, 0.7 if major else 0.35), 1.5, true)
		if major:
			var t := str(int(v)); var tfs := int(R * 0.1)
			var tsz := fs_.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs)
			dash.draw_string(fs_, c + dv * (ra - R * 0.2) + Vector2(-tsz.x / 2.0, tfs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Color(1, 1, 1, 0.5))
	# the limit on the dial: a red notch (the point you must not pass)
	if lim > 0 and lim < 999:
		var la := a0 + span * clampf(lim / VMAX, 0.0, 1.0)
		var lv := Vector2(cos(la), sin(la))
		dash.draw_line(c + lv * (ra - R * 0.12), c + lv * (ra + R * 0.07), HUD_RED, R * 0.04, true)
	# speed arc
	var fk := clampf(kmh / VMAX, 0.0, 1.0)
	if fk > 0.003:
		dash.draw_arc(c, ra, a0, a0 + span * fk, maxi(4, int(64 * fk)), HUD_RED if over else Color.WHITE, R * 0.06, true)
	# rev arc (inside, thin)
	var red := clampf(float(d.red) / 8000.0, 0.0, 1.0)
	var fr := clampf(float(d.rpm) / 8000.0, 0.0, 1.0)
	var rr := R * 0.62
	var nseg := 24   # g31 (B): segmented rev arc
	for i in nseg:
		var u0 := float(i) / nseg
		var aa := a0 + span * u0
		var ab := a0 + span * (u0 + 0.8 / nseg)
		var lit := fr > u0 + 0.5 / nseg
		var col := Color(1, 1, 1, 0.1)
		if lit:
			col = HUD_RED if u0 >= red else (HUD_AMBER if u0 >= red - 0.2 else Color(1, 1, 1, 0.85))
		elif u0 >= red:
			col = Color(HUD_RED, 0.25)
		dash.draw_arc(c, rr, aa, ab, 3, col, R * 0.045, true)
	# speed number + unit
	var label := str(roundi(kmh))
	var fs := int(R * 0.5)
	var tw := fh.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	dash.draw_string(fh, Vector2(c.x - tw / 2.0, c.y + fs * 0.24), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HUD_RED if over else Color.WHITE)
	var ufs := int(R * 0.12); var uw := fs_.get_string_size("km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, ufs).x
	dash.draw_string(fs_, Vector2(c.x - uw / 2.0, c.y + R * 0.3), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, ufs, Color(1, 1, 1, 0.55))
	# gear row: P R N D, the one in use bright (OFF = engine off)
	var g := str(d.sel)
	var gfs := int(R * 0.15)
	var gy := c.y + R * 0.62
	if g == "OFF":
		var ow := fh.get_string_size("ENGINE OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, int(gfs * 0.8)).x
		dash.draw_string(fh, Vector2(c.x - ow / 2.0, gy), "ENGINE OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, int(gfs * 0.8), _gear_col("OFF"))
	else:
		var gs := ["P", "R", "N", "D"]
		var step := R * 0.19
		for i in 4:
			var on: bool = gs[i] == g
			var x := c.x + (i - 1.5) * step
			var gf := int(gfs * (1.25 if on else 1.0))
			var ww := fh.get_string_size(gs[i], HORIZONTAL_ALIGNMENT_LEFT, -1, gf).x
			dash.draw_string(fh, Vector2(x - ww / 2.0, gy), gs[i], HORIZONTAL_ALIGNMENT_LEFT, -1, gf, _gear_col(gs[i]) if on else Color(1, 1, 1, 0.25))
	# signals inside the top of the dial; lamps along the top
	_signals(Vector2(c.x, c.y - R * 0.38), R * 0.22, R * 0.07)
	_lamp_row(Vector2(c.x - R - R * 0.26, c.y + R * 0.12), R * 0.075, true)
	# the road's limit sign left of the dial
	if lim > 0 and lim < 999:
		_limit_sign(Vector2(c.x - R - R * 0.26, c.y + R * 0.58), R * 0.24)

## g31 (B): a segmented rev bar — reads at a glance: white, amber in the last fifth before the red line, red past it
func _rev_segments(x0: float, x1: float, y: float, th: float, fr: float, red: float) -> void:
	var n := 18
	var gap := maxf(1.0, (x1 - x0) * 0.012)
	var sw := ((x1 - x0) - gap * (n - 1)) / n
	for i in n:
		var u0 := float(i) / n
		var x := x0 + i * (sw + gap)
		var lit := fr > u0 + 0.5 / n
		var col := Color(1, 1, 1, 0.1)
		if lit:
			col = HUD_RED if u0 >= red else (HUD_AMBER if u0 >= red - 0.2 else Color(1, 1, 1, 0.85))
		elif u0 >= red:
			col = Color(HUD_RED, 0.22)
		dash.draw_rect(Rect2(Vector2(x, y - th / 2.0), Vector2(sw, th)), col)

## g31 (A): a gold line that fades out to both ends (top edge of the speed plate)
func _gold_edge(p: Vector2, w: float, th: float) -> void:
	var n := 12
	for i in n:
		var u := (float(i) + 0.5) / n
		var a := 1.0 - absf(u - 0.5) * 1.7
		dash.draw_rect(Rect2(p + Vector2(w * float(i) / n, 0.0), Vector2(w / n + 0.5, th)), Color(DS.GOLD, clampf(a, 0.0, 1.0) * 0.95))

func _limit_sign(lc: Vector2, lr: float) -> void:
	var fh := hud_font(true)
	dash.draw_circle(lc + Vector2(0, 2), lr + 2.0, Color(0, 0, 0, 0.3))
	dash.draw_circle(lc, lr, Color.WHITE)
	dash.draw_arc(lc, lr - lr * 0.12, 0, TAU, 40, Color(0.85, 0.1, 0.1), lr * 0.24, true)
	var lim := int(dash_data.get("lim", 0))
	var ls := str(lim); var lfs := int(lr * (1.0 if ls.length() < 3 else 0.8))
	var lw := fh.get_string_size(ls, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
	dash.draw_string(fh, Vector2(lc.x - lw / 2.0, lc.y + lfs * 0.36), ls, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, Color(0.06, 0.06, 0.06))

## turn-signal arrows either side of p (only bright while blinking; faint outline otherwise)
func _signals(p0: Vector2, dx: float, s: float) -> void:
	var d := dash_data
	var bl: bool = d.blink
	for side in [-1, 1]:
		var on: bool = (int(d.ind) == side or d.haz) and bl
		var p := p0 + Vector2(side * dx, 0)
		var col := Color(0.2, 1.0, 0.35) if on else Color(1, 1, 1, 0.1)
		var tip := p + Vector2(side * s * 1.2, 0)
		dash.draw_colored_polygon(PackedVector2Array([tip, p + Vector2(0, -s), p + Vector2(0, -s * 0.4), p + Vector2(-side * s, -s * 0.4), p + Vector2(-side * s, s * 0.4), p + Vector2(0, s * 0.4), p + Vector2(0, s)]), col)

## warning lamps (only those on) in one row centred on p
func _lamp_row(p: Vector2, s: float, column := false) -> void:
	var d := dash_data
	var lamps: Array = []
	if not d.belt:
		lamps.append("belt")
	if int(d.beam) == 2:
		lamps.append("high")
	elif int(d.beam) == 1:
		lamps.append("low")
	if d.haz and d.blink:
		lamps.append("haz")
	if d.park:
		lamps.append("P")
	var step := s * 3.0
	var x0 := p.x - (lamps.size() - 1) * step / 2.0
	for i in lamps.size():
		var lp := Vector2(p.x, p.y - i * step) if column else Vector2(x0 + i * step, p.y)
		dash.draw_circle(lp, s * 1.45, Color(HUD_BG, 0.85))
		_lamp(lamps[i], lp, s)

# ---- controller / keyboard hints (PC only, only when they help: engine off, standing in P)
var hints := Control.new()
var _hint_items: Array = []
func _hints_update(d: Dictionary) -> void:
	var items: Array = []
	var tips_on: bool = G.SET.get("tips", true)
	if pc and hud.visible and tips_on:
		var g := str(d.get("sel", ""))
		var still := float(d.get("kmh", 0.0)) < 1.0
		if g == "OFF":
			items = [["X" if pad_on else "Enter", "Start engine"], ["L2" if pad_on else "S", "hold brake"]]
		else:
			if not bool(d.get("belt", true)) and still:
				items.append(["L3" if pad_on else "B", "Seat belt"])
			if g == "P" and still:
				if pad_on:
					items.append(["T", "Next gear · R N D"])
				else:
					items.append(["4", "Drive (D)"]); items.append(["R", "Next gear"])
	_tips_update(pc and hud.visible and tips_on)
	if items != _hint_items:
		_hint_items = items
		hints.visible = not items.is_empty()
		hints.queue_redraw()
	if hints.visible:
		var W := root.size.x; var H := root.size.y
		hints.size = Vector2(420, 44)
		var cy := H - M - 44.0
		if str(G.SET.get("hudpc", "gauge")) != "gauge" and dash.visible:
			cy = dash.position.y - 52.0
		hints.position = Vector2(W / 2.0 - 210.0, cy)

func _draw_hints() -> void:
	var fs_ := hud_font(false); var fh := hud_font(true)
	var fsz := 17
	var widths: Array = []
	var total := 0.0
	for it in _hint_items:
		var tw := fs_.get_string_size(str(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var kw := 30.0 if pad_on else maxf(30.0, fh.get_string_size(str(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0)
		widths.append([kw, tw]); total += kw + 8.0 + tw + 22.0
	total -= 22.0
	var bg := Rect2(Vector2(210.0 - total / 2.0 - 14.0, 2), Vector2(total + 28.0, 40))
	hints.draw_style_box(hud_panel(20, 0.0, 0.78), bg)
	var x := bg.position.x + 14.0
	for i in _hint_items.size():
		var it: Array = _hint_items[i]
		var kw: float = widths[i][0]
		var kc := Vector2(x + kw / 2.0, 22)
		if pad_on:
			_pad_glyph(str(it[0]), kc, 13.0)
		else:
			var kb := StyleBoxFlat.new(); kb.bg_color = Color(1, 1, 1, 0.92); kb.set_corner_radius_all(5); kb.anti_aliasing = true
			hints.draw_style_box(kb, Rect2(Vector2(x, 9), Vector2(kw, 26)))
			var kt := str(it[0]); var ktw := fh.get_string_size(kt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			hints.draw_string(fh, Vector2(kc.x - ktw / 2.0, 27), kt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.05, 0.05, 0.06))
		hints.draw_string(fs_, Vector2(x + kw + 8.0, 28), str(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(1, 1, 1, 0.92))
		x += kw + 8.0 + float(widths[i][1]) + 22.0

## g24: the tips card (left side, mid-height — never over the road ahead): the keys / buttons for what you can do.
## Tab / Share hide it (with every other tip); it follows the device you used last.
var tips_box: PanelContainer = null
var _tips_dev := ""
const TIPS_PAD := [["R2 · L2", "Gas · brake"], ["L-stick", "Steer"], ["△", "Gear · hold = P"], ["✕", "Engine"],
	["◀ ▶", "Signals"], ["▼ · ▲", "Hazard · lights"], ["□ · ○", "Horn · flash"], ["L3 · R3", "Belt · look back"],
	["Touchpad", "Camera"], ["Share", "Hide tips"]]
const TIPS_KEYS := [["W · S", "Gas · brake"], ["A · D", "Steer (Shift = fine)"], ["R", "Next gear"], ["I", "Engine"],
	["Q · E", "Signals"], ["G · L", "Hazard · lights"], ["H · F", "Horn · flash"], ["B · /", "Belt · look back"],
	["C · V", "Camera · seat"], ["M", "Map"], ["Tab", "Hide tips"]]
func _tips_update(on: bool) -> void:
	var dev := "pad" if pad_on else "keys"
	if not on:
		if tips_box:
			tips_box.visible = false
		return
	if tips_box == null or dev != _tips_dev:
		if tips_box:
			tips_box.queue_free()
		_tips_dev = dev
		tips_box = PanelContainer.new(); tips_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tips_box.add_theme_stylebox_override("panel", hud_panel(12, 10.0, 0.82))
		var gr := GridContainer.new(); gr.columns = 4; gr.mouse_filter = Control.MOUSE_FILTER_IGNORE   # two pairs a row: short card
		gr.add_theme_constant_override("h_separation", 10); gr.add_theme_constant_override("v_separation", 2)
		tips_box.add_child(gr)
		for r in (TIPS_PAD if pad_on else TIPS_KEYS):
			var a := Label.new(); a.text = str(r[0]); _hl(a, true, 13); a.add_theme_color_override("font_color", Color(1.0, 0.84, 0.45))
			var b := Label.new(); b.text = str(r[1]); _hl(b, false, 13, 0.92)
			gr.add_child(a); gr.add_child(b)
		hints.get_parent().add_child(tips_box)
	tips_box.visible = true
	tips_box.reset_size()
	# right side, just above the speed gauge (the left side holds the warning cards and the mini-map)
	var bottom := root.size.y * 0.68
	if dash.visible and dash.position.x > root.size.x * 0.5:
		bottom = minf(bottom, dash.position.y - 12.0)
	tips_box.position = Vector2(root.size.x - M - tips_box.size.x, maxf(M + 90.0, bottom - tips_box.size.y))

## PlayStation-style face / shoulder glyphs: X cross, O circle, T triangle, S square, L2 / R2 text
func _pad_glyph(k: String, c: Vector2, r: float) -> void:
	hints.draw_circle(c, r, Color(1, 1, 1, 0.95))
	var ink := Color(0.06, 0.06, 0.08)
	match k:
		"X":
			hints.draw_line(c + Vector2(-5, -5), c + Vector2(5, 5), Color(0.25, 0.45, 0.95), 2.5, true)
			hints.draw_line(c + Vector2(5, -5), c + Vector2(-5, 5), Color(0.25, 0.45, 0.95), 2.5, true)
		"O":
			hints.draw_arc(c, 5.5, 0, TAU, 20, Color(0.92, 0.25, 0.3), 2.5, true)
		"T":
			hints.draw_polyline(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 4.5), c + Vector2(-6, 4.5), c + Vector2(0, -6)]), Color(0.15, 0.7, 0.55), 2.2, true)
		"S":
			hints.draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), Color(0.85, 0.4, 0.7), false, 2.2)
		_:
			var f := hud_font(true); var tw := f.get_string_size(k, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			hints.draw_string(f, c + Vector2(-tw / 2.0, 4.5), k, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)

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
	dash.visible = dash_style != "hidden"   # g24 (owner: "reverse should not hide the gear"): the dash stays in R; the camera moves clear of it
	if dash.visible:
		var r := dash_rect(dash_span, root.size.x, root.size.y, float(G.SET.get("dashSize", 1.0)), dash_style, G.SET.get("layout", {}).get("dash"))
		if pc and dash_style == "gt":
			r = pc_cluster_rect(root.size.x, root.size.y)
		dash.position = r.position
		dash.size = r.size
		var sig := [roundi(data.kmh), roundi(data.rpm / 100.0), data.sel, data.ind, data.blink, data.beam, data.belt, data.haz, data.get("park", false), dash.size, dash_style, data.get("lim", 0), pc, G.SET.get("hudpc", "gauge")]
		if sig != _dash_sig:
			_dash_sig = sig
			dash_data = data
			dash.queue_redraw()
	_hints_update(data)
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
	var y := H - h - 6.0
	# g24: never over the speed / gear readout — sit just above it (a little smaller if the screen is short)
	if dash.visible and dash.size.x > 0.0 and Rect2(cx - w / 2.0, y, w, h).intersects(Rect2(dash.position, dash.size)):
		var room := dash.position.y - 8.0 - 44.0
		if room < h:
			h = maxf(room, H * 0.2); w = h * 16.0 / 9.0
		y = dash.position.y - h - 8.0
	rear_cam.position = Vector2(cx - w / 2.0, y); rear_cam.size = Vector2(w, h)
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
	var arb: Font = load("res://fonts/NotoSansArabic-UI-Bold.woff2")   # g31: the UI cut (normal line height)
	if arb:
		ar.add_theme_font_override("font", arb)
	# M11: the logo beside the name
	var head := HBoxContainer.new(); head.add_theme_constant_override("separation", int(12 * kk)); col.add_child(head)
	var logo := TextureRect.new(); logo.texture = load("res://icon.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(66 * kk, 66 * kk); logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(logo)
	var names := VBoxContainer.new(); names.add_theme_constant_override("separation", 0); names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(names)
	names.add_child(ar)
	var lat := Label.new(); lat.text = "MINHAJUR RUKHSAH"; lat.add_theme_font_size_override("font_size", int(16 * kk))
	lat.add_theme_font_override("font", DS.spaced(true, int(4 * kk))); lat.add_theme_color_override("font_color", DS.TEXT); names.add_child(lat)
	var rule := DS.rule(kk, 64.0)
	var rr := MarginContainer.new(); rr.add_theme_constant_override("margin_top", int(7 * kk)); rr.add_theme_constant_override("margin_bottom", int(6 * kk))
	rr.add_child(rule); col.add_child(rr)
	var slog := Label.new(); slog.text = "The licence is the beginning, the road is a story."
	slog.add_theme_font_size_override("font_size", int(DS.T_SMALL * kk)); slog.add_theme_color_override("font_color", DS.MUTED); col.add_child(slog)
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 16 * kk); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(sp)
	# --- the Drive button (gold)
	drive_btn = Button.new(); drive_btn.custom_minimum_size = Vector2(CW, 50 * kk)
	kit_btn(drive_btn, "primary", kk, DS.T_LEAD)   # g31: the one gold action of the screen
	var gold_d := _sbox(Color(0.04, 0.04, 0.035, 0.92), Color(GOLD, 0.35), int(11 * kk))
	drive_btn.add_theme_stylebox_override("disabled", gold_d)
	drive_btn.set_meta("nav_first", true)
	drive_btn.add_theme_color_override("font_disabled_color", Color(GOLD, 0.9))
	drive_btn.add_theme_font_override("font", DS.spaced(true, int(2 * kk)))
	drive_btn.pressed.connect(func(): action.emit("story", null))   # M3: the gold button = the story (campaign)
	col.add_child(drive_btn)
	# g8 (owner: "g7-b is slow to load"): while the city is being built, say why it takes a while
	load_note = Label.new(); load_note.text = "The first start after an update builds the whole city — this takes a while. Later starts are quicker."
	load_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; load_note.custom_minimum_size = Vector2(CW, 0)
	load_note.add_theme_font_size_override("font_size", int(DS.T_CAP * kk)); load_note.add_theme_color_override("font_color", DS.MUTED)
	load_note.visible = load_frac < 1.0
	col.add_child(load_note)
	if menu_locked != "":
		drive_btn.disabled = true
	# chat #07 (owner: "noobish, lacks contrast and clarity"): the rows are solid jet tiles now — the name in white, what
	# it opens in gold, a chevron; no hairlines and no tiny gold captions on the picture
	var sp2 := Control.new(); sp2.custom_minimum_size = Vector2(0, 8 * kk); col.add_child(sp2)
	var tiles := VBoxContainer.new(); tiles.add_theme_constant_override("separation", int(6 * kk)); col.add_child(tiles)
	var tile := func(name_t: String, val_t: String, act: Callable) -> Button:
		var b := Button.new(); b.custom_minimum_size = Vector2(CW, DS.MIN_TAP * kk)
		var n := kbox(Color(DS.PANEL, 0.94), Color(DS.LINE, 0.8), 10 * kk, 1, 10 * kk)
		var h := kbox(Color(DS.SURF_H, 0.96), Color(GOLD, 0.9), 10 * kk, 1.5 * kk, 10 * kk)
		var pz := kbox(Color(0.24, 0.19, 0.08), GOLD, 10 * kk, 2 * kk, 10 * kk)
		for pr in [["normal", n], ["hover", h], ["pressed", pz], ["hover_pressed", pz], ["focus", UI.focus_ring(10)]]:
			b.add_theme_stylebox_override(pr[0], pr[1])
		var mg := MarginContainer.new(); mg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mg.add_theme_constant_override("margin_left", int(14 * kk)); mg.add_theme_constant_override("margin_right", int(12 * kk)); b.add_child(mg)
		var hb := HBoxContainer.new(); hb.mouse_filter = Control.MOUSE_FILTER_IGNORE; mg.add_child(hb)
		var l := Label.new(); l.text = name_t; l.add_theme_font_size_override("font_size", int(DS.T_BODY * kk)); l.add_theme_font_override("font", bold_font())
		l.add_theme_color_override("font_color", K_TEXT); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE; hb.add_child(l)
		var v := Label.new(); v.name = "val"; v.text = val_t + "   ›"; v.add_theme_font_size_override("font_size", int(DS.T_SMALL * kk)); v.add_theme_color_override("font_color", DS.GOLD)
		v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; v.mouse_filter = Control.MOUSE_FILTER_IGNORE; hb.add_child(v)
		b.pressed.connect(act)
		_give(b)
		tiles.add_child(b)
		return b
	# M3: free driving (the old DRIVE) stays one tap away under the story button
	tile.call("Free drive", "Jeddah", func(): if load_frac >= 1.0: action.emit("drive", null))
	# chat #06: theory test prep straight from the menu (for someone whose real test is in a few days)
	tile.call("Theory test", "Practise · exam", func(): if load_frac >= 1.0: action.emit("theory", null))
	# M7: the Garage row left the menu — your car (and its colour) is chosen at the key board of the learner garage
	tile.call("Time of day", time.capitalize(), func(): action.emit("time-cycle", null))
	var sp4 := Control.new(); sp4.custom_minimum_size = Vector2(0, 6 * kk); sp4.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(sp4)
	var foot := Label.new(); foot.text = "Test build " + build_label + "   ·   By Hisan Enterprises   ·   Map data © OpenStreetMap contributors"
	foot.add_theme_font_size_override("font_size", int(DS.T_CAP * kk)); foot.add_theme_color_override("font_color", Color(DS.MUTED, 0.85))
	col.add_child(foot)
	# --- corner: Settings · About
	var corner := HBoxContainer.new(); corner.add_theme_constant_override("separation", int(4 * kk))
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	for pr in [["SETTINGS", "menu-settings"], ["ABOUT", "about"]]:
		var b4 := Button.new(); b4.text = pr[0]; var key: String = pr[1]
		var cst := _sbox(Color(DS.PANEL, 0.94), Color(DS.LINE, 0.85), int(10 * kk), maxi(1, int(1.5 * kk))); cst.content_margin_left = 16 * kk; cst.content_margin_right = 16 * kk
		cst.content_margin_top = 8 * kk; cst.content_margin_bottom = 8 * kk
		b4.custom_minimum_size.y = DS.MIN_TAP * kk
		b4.add_theme_stylebox_override("normal", cst)
		var csh := cst.duplicate(); csh.border_color = GOLD; b4.add_theme_stylebox_override("hover", csh); b4.add_theme_stylebox_override("pressed", csh)
		b4.add_theme_stylebox_override("focus", UI.focus_ring(10))
		b4.add_theme_color_override("font_color", K_TEXT)
		b4.add_theme_font_size_override("font_size", int(11.5 * kk))
		b4.add_theme_font_override("font", DS.spaced(true, int(1.5 * kk)))
		b4.pressed.connect(func(): action.emit(key, null))
		_give(b4)
		corner.add_child(b4)
	menu.add_child(corner)
	corner.reset_size()
	corner.position = Vector2(vw.x - corner.get_combined_minimum_size().x - 16 * kk, 14 * kk)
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
	b.set_meta("give", true)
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
## chat #07 rebuild (owner: "noobish, lacks contrast and clarity"; the old screen was see-through, so the menu and the
## disclaimer showed through the options): a SOLID jet screen; a tab rail on the left (selected = gold bar + white),
## Back / Resume at the top of the rail; on the right the tab's title, the version, the gold Save; every option is one
## full-width row (name left, value right, the whole row is the button); changed rows get a gold edge + dot.
var tab_title := Label.new()
func _build_pause() -> void:
	var kk := _kk()
	var bg := ColorRect.new(); bg.color = Color(0.012, 0.016, 0.018, 1.0); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP; pause.add_child(bg)
	var mc := MarginContainer.new(); mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s0 in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + s0, int(14 * kk))
	pause.add_child(mc)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", int(16 * kk)); mc.add_child(hb)
	# --- the rail
	var rail := PanelContainer.new()
	var rs := kbox(Color(0.045, 0.05, 0.055), Color(1, 1, 1, 0.08), 14 * kk, 1, 10 * kk); rs.set_content_margin_all(8 * kk)
	rail.add_theme_stylebox_override("panel", rs); rail.custom_minimum_size = Vector2(168 * kk, 0)
	hb.add_child(rail)
	var rv := VBoxContainer.new(); rv.add_theme_constant_override("separation", int(4 * kk)); rail.add_child(rv)
	var res := Button.new(); res.name = "res"; res.text = "‹  Resume"; res.set_meta("nav_back", true)
	kit_btn(res, "secondary", kk, 14); res.alignment = HORIZONTAL_ALIGNMENT_LEFT
	res.pressed.connect(func(): leave_options(func(): action.emit("resume", null)))
	rv.add_child(res)
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 6 * kk); rv.add_child(gap)
	var cap := Label.new(); cap.text = "SETTINGS"; cap.add_theme_font_size_override("font_size", int(10.5 * kk)); cap.add_theme_color_override("font_color", Color(GOLD, 0.9))
	var fv := FontVariation.new(); fv.base_font = bold_font(); fv.spacing_glyph = int(2 * kk); cap.add_theme_font_override("font", fv)
	var capm := MarginContainer.new(); capm.add_theme_constant_override("margin_left", int(10 * kk)); capm.add_child(cap); rv.add_child(capm)
	tabs_row.add_theme_constant_override("separation", int(3 * kk)); rv.add_child(tabs_row)
	for pr in [["drive", "Drive"], ["controls", "Controls"], ["pad", "Controller"], ["view", "View"], ["sound", "Sound & feel"], ["graphics", "Graphics"]]:
		var b := Button.new(); b.text = pr[1]; b.toggle_mode = true; var key: String = pr[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var nst := kbox(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 8 * kk, 1, 10 * kk)
		var hst := kbox(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 8 * kk, 1, 10 * kk)
		var sel := kbox(Color(GOLD, 0.14), Color(0, 0, 0, 0), 8 * kk, 1, 10 * kk)
		sel.border_color = GOLD; sel.border_width_left = int(maxf(3, 3 * kk)); sel.border_width_top = 0; sel.border_width_right = 0; sel.border_width_bottom = 0
		for pr2 in [["normal", nst], ["hover", hst], ["pressed", sel], ["hover_pressed", sel], ["focus", UI.focus_ring(10)]]:
			b.add_theme_stylebox_override(pr2[0], pr2[1])
		b.add_theme_color_override("font_color", K_MUTED); b.add_theme_color_override("font_hover_color", K_TEXT)
		b.add_theme_color_override("font_pressed_color", K_TEXT); b.add_theme_color_override("font_hover_pressed_color", K_TEXT)
		b.add_theme_font_size_override("font_size", int(14 * kk)); b.custom_minimum_size = Vector2(0, 36 * kk)
		b.pressed.connect(func(): show_tab(key))
		b.name = key
		tabs_row.add_child(b)
	# --- the page
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(10 * kk)); vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", int(10 * kk)); vb.add_child(top)
	var tv := VBoxContainer.new(); tv.add_theme_constant_override("separation", 0); tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(tv)
	tab_title.add_theme_font_size_override("font_size", int(20 * kk)); tab_title.add_theme_font_override("font", bold_font())
	tab_title.add_theme_color_override("font_color", K_TEXT); tv.add_child(tab_title)
	var ver := Label.new(); ver.name = "ver"; ver.add_theme_color_override("font_color", K_MUTED); ver.add_theme_font_size_override("font_size", int(11 * kk))
	tv.add_child(ver)
	save_btn = Button.new(); save_btn.name = "save"; save_btn.custom_minimum_size = Vector2(132 * kk, 40 * kk)
	kit_btn(save_btn, "primary", kk, 15)
	save_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	save_btn.pressed.connect(func(): save_pending())
	# chat #12b (owner: "seat adjustment and angle setting everywhere"): one tap to the seat / camera-angle panel from
	# every settings tab while driving (next to Save, so it fits phones too)
	seat_rail_btn = Button.new(); seat_rail_btn.text = "Seat & angle"; kit_btn(seat_rail_btn, "secondary", kk, 13.5)
	seat_rail_btn.custom_minimum_size = Vector2(120 * kk, 40 * kk)
	seat_rail_btn.pressed.connect(func(): action.emit("seat", null))
	seat_rail_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(seat_rail_btn)
	top.add_child(save_btn)
	_save_state()
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tab_box.add_theme_constant_override("separation", int(6 * kk)); sc.add_child(tab_box)

var free_drive := false   # g31: set by main while in Free drive (the pause menu offers the palace garage)
var from_menu := false   # g6-b: the options opened from the main menu (Back returns there; no drive buttons)
func show_pause(ver: String, menu_mode := false) -> void:
	from_menu = menu_mode
	pause.visible = true
	pause.move_to_front()   # g8 (owner: "Settings on the main menu does not work"): the menu was drawn over the options
	(pause.find_child("res", true, false) as Button).text = "‹  Back" if menu_mode else "‹  Resume"
	if seat_rail_btn:
		seat_rail_btn.visible = not menu_mode
	(pause.find_child("ver", true, false) as Label).text = "Minhajur Rukhsah · " + ver + ("  ·  " + car_name if car_name != "" else "")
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
	"quality": [["auto", "Auto"], ["high", "High (PC: + effects)"], ["medium", "Medium"], ["low", "Low"], ["lowest", "Lowest"], ["minimum", "Minimum"]],
	"tex": [["auto", "Auto (phone 1K, PC 2K)"], ["low", "Low (no download)"], ["medium", "Medium 1K"], ["high", "High 2K"]],
	"carDetail": [["auto", "Auto (phone light)"], ["light", "Light"], ["full", "Full"]],
	"time": [["day", "Day"], ["sunset", "Sunset"], ["night", "Night"]],
	"fps": [[false, "Hidden"], [true, "Shown"]],
	"cardLang": [["en", "English"], ["ar", "العربية (Arabic)"]],
	"map": [["real", "Real Jeddah · Al-Rawdah"], ["district", "Practice district"]],
	"traffic": [["normal", "Normal"], ["busy", "Busy"], ["light", "Light"], ["off", "Off"]],
	"hudpc": [["gauge", "Round gauge, bottom right"], ["centre", "Speed bar, bottom centre"]],
	"dash": [["gt", "GT (speed number)"], ["round", "Round (cockpit)"], ["twin", "Twin gauges (cockpit)"], ["bar", "Digital bar (cockpit)"], ["hidden", "Hidden"]],
	"speedFeel": [["normal", "Normal"], ["strong", "Strong"], ["off", "Off (still camera)"]],
	"chase": [[0.7, "Very close"], [0.85, "Close"], [1.0, "Medium"], [1.15, "Far"]],
	"padSens": [[0.6, "Very fine (more stick)"], [0.8, "Fine"], [1.0, "Normal"], [1.2, "Quick"], [1.4, "Very quick"]],
	"sPreset": [["gentle", "Gentle (easy at speed)"], ["normal", "Normal"], ["sharp", "Sharp (quick, no speed help)"], ["custom", "Custom"]],
	"wspd": [[0.6, "Slow"], [1.0, "Normal"], [1.6, "Quick"], [3.0, "Very quick"], [99, "Instant (stick = wheel)"]],
	"kret": [[0.6, "Gentle"], [1.0, "Normal"], [1.6, "Quick"]],
	"sspd": [[true, "On (full stick = what the tyres hold)"], [false, "Off (sharper, easy to slide)"]],
	"tips": [[true, "Shown"], [false, "Hidden"]],
	"padDz": [[0.05, "5 % (tight)"], [0.1, "10 %"], [0.14, "14 % (default)"], [0.2, "20 %"], [0.28, "28 % (worn stick)"]],
	"mini": [[true, "Shown"], [false, "Compass only"]],
	"updates": [["auto", "Automatic"], ["off", "Off"]],
	"pace": [["auto", "Auto (smooth + cool)"], ["vsync", "Vsync (full screen speed)"], ["cap60", "Steady 60"], ["cap30", "Steady 30 (battery)"], ["free60", "Vsync off · 60 cap"], ["adaptive", "Adaptive vsync"]],
}

## g9 (owner: "a Save button; show me the choices, I choose, then save — and ask before reloading"): tapping an option
## opens its choices; a choice is only marked (gold "changed") until SAVE; options that rebuild the city ask first.
const RELOAD_KEYS := ["tex", "carDetail", "map"]
var pending := {}            # key -> chosen value, not saved yet
var save_btn: Button

const OPT_DEF := {"padSens": 1.0, "padDz": 0.14, "sPreset": "normal", "wspd": 1.0, "kret": 1.0, "sspd": true, "tips": true}   # chat #12: options that have no saved value yet
func _opt_val(key: String):
	return pending[key] if pending.has(key) else G.SET.get(key, OPT_DEF.get(key))

func _opt_label(key: String, v) -> String:
	for it in OPTS[key]:
		if str(it[0]) == str(v):
			return str(it[1])
	return str(v)

func _opt_row(label: String, key: String) -> void:
	var kk := _kk()
	var b := Button.new(); b.custom_minimum_size = Vector2(0, 44 * kk); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var changed := pending.has(key)
	kit_btn(b, "secondary", kk, 14)
	if changed:
		var cst := kbox(Color(GOLD, 0.1), GOLD, 10 * kk, 2 * kk, 10 * kk)
		b.add_theme_stylebox_override("normal", cst); b.add_theme_stylebox_override("hover", cst)
	var h := HBoxContainer.new(); h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", int(8 * kk))
	var mg := MarginContainer.new(); mg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mg.add_theme_constant_override("margin_left", int(14 * kk)); mg.add_theme_constant_override("margin_right", int(12 * kk))
	mg.add_child(h); b.add_child(mg)
	var l := Label.new(); l.text = label; l.add_theme_font_size_override("font_size", int(14 * kk)); l.add_theme_color_override("font_color", K_TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	if changed:
		var dot := Label.new(); dot.text = "● changed"; dot.add_theme_font_size_override("font_size", int(11 * kk)); dot.add_theme_color_override("font_color", GOLD)
		dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; dot.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(dot)
	var v := Label.new(); v.text = _opt_label(key, _opt_val(key)) + "  ›"; v.add_theme_font_size_override("font_size", int(14 * kk))
	v.add_theme_font_override("font", bold_font()); v.add_theme_color_override("font_color", GOLD if changed else Color(0.93, 0.85, 0.62))
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	b.pressed.connect(func(): _opt_choices(label, key))
	tab_box.add_child(b)

## the list of choices for one option (the current one gold and ticked); tap outside = cancel
func _opt_choices(label: String, key: String) -> void:
	var kk := _kk()
	var box := Control.new(); box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_to_group("nav_modal"); box.set_meta("nav_back_free", true)   # g24: ○ / Esc = cancel (like a tap outside)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.7); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(dim)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed or ev is InputEventScreenTouch and ev.pressed:
			box.queue_free())
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); cc.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(cc)
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", kit_panel(GOLD, kk, 14))
	cc.add_child(pc)
	var outer := VBoxContainer.new(); outer.add_theme_constant_override("separation", int(8 * kk)); pc.add_child(outer)
	outer.add_child(kit_title(label, GOLD, kk, 16))
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(340 * kk, minf(root.size.y * 0.8 - 70 * kk, 46.0 * kk * OPTS[key].size()))
	outer.add_child(sc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(6 * kk)); vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(vb)
	var cur = _opt_val(key)
	for it in OPTS[key]:
		var ob := Button.new(); ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mine := str(it[0]) == str(cur)
		ob.text = ("✓   " if mine else "      ") + str(it[1])
		kit_btn(ob, "choice", kk, 14)
		if mine:
			ob.set_meta("nav_first", true)
			var ms := kbox(Color(GOLD, 0.16), GOLD, 10 * kk, 2 * kk, 10 * kk)
			ob.add_theme_stylebox_override("normal", ms); ob.add_theme_stylebox_override("hover", ms)
			ob.add_theme_color_override("font_color", GOLD); ob.add_theme_color_override("font_hover_color", GOLD)
			ob.add_theme_font_override("font", bold_font())
		var v = it[0]
		ob.pressed.connect(func():
			if str(v) == str(G.SET.get(key, OPT_DEF.get(key))):
				pending.erase(key)
			else:
				pending[key] = v
			_preset_follow(key, v)
			box.queue_free()
			_save_state(); show_tab(cur_tab))
		vb.add_child(ob)
	root.add_child(box)

const STEER_PRESETS := {"gentle": {"padSens": 0.8, "wspd": 0.6, "kret": 0.6, "sspd": true},
	"normal": {"padSens": 1.0, "wspd": 1.0, "kret": 1.0, "sspd": true},
	"sharp": {"padSens": 1.2, "wspd": 1.6, "kret": 1.6, "sspd": false}}
## g24: a steering preset fills its rows; changing one of those rows by hand makes the preset "Custom"
func _preset_follow(key: String, v) -> void:
	var ps: Dictionary = STEER_PRESETS
	if key == "sPreset" and ps.has(str(v)):
		for k in ps[str(v)]:
			var nv = ps[str(v)][k]
			if str(nv) == str(G.SET.get(k, OPT_DEF.get(k))):
				pending.erase(k)
			else:
				pending[k] = nv
	elif key in ["padSens", "wspd", "kret", "sspd"]:
		var cur := {}
		for k in ["padSens", "wspd", "kret", "sspd"]:
			cur[k] = str(_opt_val(k))
		var hit := "custom"
		for pn in ps:
			var same := true
			for k in ps[pn]:
				if str(ps[pn][k]) != cur[k]:
					same = false
			if same:
				hit = pn
		if hit == str(G.SET.get("sPreset", "normal")):
			pending.erase("sPreset")
		else:
			pending["sPreset"] = hit

func _save_state() -> void:
	if save_btn:
		save_btn.disabled = pending.is_empty()
		save_btn.text = "Saved ✓" if pending.is_empty() else "Save  (%d)" % pending.size()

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
	var kk := _kk()
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", int(8 * kk))
	for it in items:
		if from_menu and it[1] == "edit":   # g6-b: moving the controls needs the drive screen
			continue
		var b := Button.new(); b.text = it[0]; var k: String = it[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kit_btn(b, "danger" if k in ["fines-clear"] else "secondary", kk, 13.5)
		b.custom_minimum_size.y = 42 * kk
		b.pressed.connect(func(): action.emit(k, null))
		h.add_child(b)
	if h.get_child_count() > 0:
		tab_box.add_child(h)

## a small heading between groups of rows
func _sect(t: String) -> void:
	var kk := _kk()
	var l := Label.new(); l.text = t.to_upper(); l.add_theme_font_size_override("font_size", int(10.5 * kk)); l.add_theme_color_override("font_color", Color(GOLD, 0.9))
	var fv := FontVariation.new(); fv.base_font = bold_font(); fv.spacing_glyph = int(1.5 * kk); l.add_theme_font_override("font", fv)
	var m := MarginContainer.new(); m.add_theme_constant_override("margin_top", int(6 * kk)); m.add_theme_constant_override("margin_left", int(4 * kk)); m.add_child(l)
	tab_box.add_child(m)

func show_tab(t: String) -> void:
	cur_tab = t
	G.SET.ptab = t
	for b in tabs_row.get_children():
		(b as Button).button_pressed = b.name == t
	for c in tab_box.get_children():
		c.queue_free()
	tab_title.text = {"drive": "Drive", "controls": "Controls", "pad": "Controller & keys", "view": "View", "sound": "Sound & feel", "graphics": "Graphics"}.get(t, t.capitalize())
	match t:
		"drive":
			if not from_menu:
				_sect("This drive")
				_btn_row([["Back on the road", "reset"], ["Restart", "restart"]])
				_btn_row([["End drive · see my fines", "end-drive"], ["Speed test (80 s)", "speedtest"]])
				_btn_row([["Main menu", "menu"], ["Clear my saved fines", "fines-clear"]])
				if free_drive:   # g31 (owner #18): switch to any car earned in the Story
					_btn_row([["Palace garage · switch car", "free-garage"]])
			_sect("Game")
			_opt_row("Traffic", "traffic")
			_opt_row("Updates", "updates")
			_btn_row([["Check for updates", "update-check"], ["About this game", "about"]])
		"controls":
			_sect("Steering")
			_opt_row("Steering control", "ctl"); _opt_row("Steering lock", "wlock"); _opt_row("Sensitivity", "steer")
			_opt_row("Wheel return", "ret"); _opt_row("Wheel side", "side"); _opt_row("Tilt direction", "tiltInv")
			_btn_row([["Edit controls (move, size)", "edit"]])
		"pad":
			_sect("Steering · controller and keyboard")
			_opt_row("Steering preset", "sPreset"); _opt_row("Sensitivity (stick)", "padSens"); _opt_row("Wheel speed", "wspd")
			_opt_row("Return to centre", "kret"); _opt_row("Speed steering", "sspd")
			_sect("Stick")
			_opt_row("Stick dead zone", "padDz")
			_opt_row("Key / button tips while driving", "tips")
			_pad_status()
			_sect("Buttons (PlayStation layout · Xbox in brackets)")
			_pad_map()
			_sect("Keyboard")
			_key_map()
		"view":
			_sect("Camera")
			_opt_row("Camera", "cam"); _opt_row("Chase distance", "chase"); _opt_row("Speed feel (inside the car)", "speedFeel")
			if not from_menu:
				_btn_row([["Seat & camera angle (live)", "seat"]])
			_sect("On screen")
			_opt_row("Mini-map", "mini"); _opt_row("Rear-view mirror", "mirror"); _opt_row("Side mirrors", "sidemir"); _opt_row("Driving aids", "aids")
			_opt_row("Card language", "cardLang"); _opt_row("Speed display", "dash"); _opt_row("PC speed display", "hudpc")
			_btn_row([["Move / size the dash", "edit"]])
		"sound":
			_opt_row("Sound", "snd"); _opt_row("Vibration", "vib")
		"graphics":
			_sect("Look")
			_opt_row("Quality", "quality"); _opt_row("Time of day", "time")
			_sect("Restarts the game")
			_opt_row("Textures", "tex"); _opt_row("Your car detail", "carDetail")
			_sect("Advanced")
			_opt_row("Show FPS", "fps"); _opt_row("Frame pacing", "pace")

## chat #12: Settings > Controller — the button map (read from Controls' own tables, so it never goes out of date)
const PAD_NAMES := {JOY_BUTTON_A: "✕  (A)", JOY_BUTTON_B: "○  (B)", JOY_BUTTON_X: "□  (X)", JOY_BUTTON_Y: "△  (Y)",
	JOY_BUTTON_DPAD_LEFT: "D-pad ◀", JOY_BUTTON_DPAD_RIGHT: "D-pad ▶", JOY_BUTTON_DPAD_UP: "D-pad ▲", JOY_BUTTON_DPAD_DOWN: "D-pad ▼",
	JOY_BUTTON_LEFT_STICK: "L3 (press left stick)", JOY_BUTTON_RIGHT_STICK: "R3 (press right stick)", JOY_BUTTON_BACK: "Share (View)",
	JOY_BUTTON_TOUCHPAD: "Touchpad", JOY_BUTTON_START: "Options (Menu)"}
const PAD_DOES := {"shift:K": "Engine on / off", "padGear": "D from P / N / R · R from D", "shift:P": "Park (P)", "tips": "Show / hide the button tips", "lookB": "Look back (hold)", "indL": "Left signal",
	"indR": "Right signal", "lights": "Headlights", "haz": "Hazard lights", "belt": "Seat belt", "cam": "Change camera", "pause": "Pause / settings",
	"horn": "Horn (hold)", "flash": "Flash high beam (hold)"}
func _pad_map() -> void:
	var rows: Array = [["R2  (RT)", "Gas — how far you press = how much"], ["L2  (LT)", "Brake — how far you press = how hard"],
		["R1 / L1  (RB / LB)", "Gas / brake that build up while held"], ["Left stick", "Steering"], ["Right stick", "Look around (back to the front on release)"]]
	rows.append([PAD_NAMES[JOY_BUTTON_Y], "Next gear P → R → N → D → P · hold = P (Park)"])
	for b in Controls.PAD_TAPS:
		var a: Array = Controls.PAD_TAPS[b]
		var key := str(a[0]) + (":" + str(a[1]) if a[1] != null else "")
		rows.append([PAD_NAMES.get(b, "Button %d" % b), PAD_DOES.get(key, key)])
	for b in Controls.PAD_HOLDS:
		rows.append([PAD_NAMES.get(b, "Button %d" % b), PAD_DOES.get(Controls.PAD_HOLDS[b], Controls.PAD_HOLDS[b])])
	rows.append(["Menus", "D-pad / left stick move · ✕ select · ○ back · L1 / R1 change tab"])
	rows.append(["Map", "Right stick moves it · R1 / L1 zoom · ○ close"])
	rows.append(["On foot", "Left stick walks · right stick looks · ✕ = the action"])
	_map_grid(rows)

## g24: Settings > Controller & keys — the keyboard (from Controls.KEY_LIST)
func _key_map() -> void:
	_map_grid(Controls.KEY_LIST)

func _map_grid(rows: Array) -> void:
	var kk := _kk()
	var gr := GridContainer.new(); gr.columns = 2
	gr.add_theme_constant_override("h_separation", int(18 * kk)); gr.add_theme_constant_override("v_separation", int(5 * kk))
	for r in rows:
		var a := Label.new(); a.text = str(r[0]); a.add_theme_font_size_override("font_size", int(13.5 * kk))
		a.add_theme_color_override("font_color", GOLD); a.add_theme_font_override("font", bold_font())
		var b2 := Label.new(); b2.text = str(r[1]); b2.add_theme_font_size_override("font_size", int(13.5 * kk))
		b2.add_theme_color_override("font_color", K_TEXT); b2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gr.add_child(a); gr.add_child(b2)
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", kbox(K_SURF, K_LINE, 10 * kk, 1, 12 * kk)); pc.add_child(gr)
	tab_box.add_child(pc)

func _pad_status() -> void:
	var d := Controls.pad_dev()
	var l := Label.new(); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = ("Connected: %s" % (Input.get_joy_name(d) if Input.get_joy_name(d) != "" else "controller")) if d >= 0 else "No controller found. Plug it in (or pair it) and press any button."
	l.add_theme_font_size_override("font_size", int(12.5 * _kk())); l.add_theme_color_override("font_color", K_GOOD if d >= 0 else K_MUTED)
	tab_box.add_child(l)

# ---------------------------------------------------------------- driver's seat panel (chat #12)
var seat_bar: PanelContainer = null
var _seat_vals := {}
const SEAT_ROWS := [["h", "Seat height", "Lower", "Higher"], ["f", "Back · forward", "Back", "Forward"], ["x", "Left · right", "Left", "Right"],
	["tilt", "Look down · up", "Down", "Up"], ["fov", "Field of view", "Narrow", "Wide"]]
var seat_rail_btn: Button = null   # chat #12b: the rail's "Seat & camera angle" (every settings tab, while driving)
const SEAT_LAB := {"chase": ["Camera height", "Closer · further", "Left · right", "Look down · up", "Field of view"]}
func seat_open(vals: Dictionary, view := "driver") -> void:
	if seat_bar == null:
		var kk := _kk()
		var sh := root.size.y < 680.0 * kk   # short screen (phone landscape): a compact panel that fits
		var rh := (28.0 if sh else 36.0) * kk
		seat_bar = PanelContainer.new(); seat_bar.add_theme_stylebox_override("panel", kit_panel(GOLD, kk, 8 if sh else 14))
		# right edge, centred vertically; it grows left and both ways from its own content size
		seat_bar.anchor_left = 1.0; seat_bar.anchor_right = 1.0; seat_bar.anchor_top = 0.5; seat_bar.anchor_bottom = 0.5
		seat_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN; seat_bar.grow_vertical = Control.GROW_DIRECTION_BOTH
		seat_bar.offset_right = -16 * kk; seat_bar.offset_left = -16 * kk; seat_bar.offset_top = 0; seat_bar.offset_bottom = 0
		var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int((4 if sh else 8) * kk)); seat_bar.add_child(vb)
		if not sh:
			var tt := kit_title("Seat & camera angle", GOLD, kk, 17); tt.name = "title"; vb.add_child(tt)
		var vr := HBoxContainer.new(); vr.add_theme_constant_override("separation", int(6 * kk)); vb.add_child(vr)
		for pv in [["chase", "Chase"], ["cockpit", "Cockpit"], ["driver", "Driver's eye"]]:
			var vbn := Button.new(); vbn.text = pv[1]; vbn.name = "view_" + pv[0]; vbn.toggle_mode = true
			kit_btn(vbn, "choice", kk, 13); vbn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vbn.custom_minimum_size.y = rh
			var pk: String = pv[0]
			vbn.pressed.connect(func(): action.emit("seat-view", pk)); vr.add_child(vbn)
		var gr := GridContainer.new(); gr.columns = 4; vb.add_child(gr)
		gr.add_theme_constant_override("h_separation", int(6 * kk)); gr.add_theme_constant_override("v_separation", int((3 if sh else 6) * kk))
		for r in SEAT_ROWS:
			var k: String = r[0]
			var lab := Label.new(); lab.add_theme_font_size_override("font_size", int(13 * kk)); lab.add_theme_color_override("font_color", K_TEXT)
			lab.text = str(r[1]); lab.name = "l_" + k; lab.custom_minimum_size.x = 150 * kk; gr.add_child(lab)
			var mb := Button.new(); mb.text = "‹"; mb.tooltip_text = str(r[2]); kit_btn(mb, "secondary", kk, 16); mb.custom_minimum_size = Vector2(44 * kk, rh)
			mb.pressed.connect(func(): action.emit("seat-nudge", [k, -1])); gr.add_child(mb)
			var v := Label.new(); v.name = "v_" + k; v.custom_minimum_size.x = 66 * kk; v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_theme_font_size_override("font_size", int(14 * kk)); v.add_theme_color_override("font_color", GOLD); v.add_theme_font_override("font", bold_font())
			gr.add_child(v)
			var pb := Button.new(); pb.text = "›"; pb.tooltip_text = str(r[3]); kit_btn(pb, "secondary", kk, 16); pb.custom_minimum_size = Vector2(44 * kk, rh)
			pb.pressed.connect(func(): action.emit("seat-nudge", [k, 1])); gr.add_child(pb)
			if k == "h":
				mb.name = "first"
		var hint := Label.new(); hint.text = "Shows live · saved for this car and this view"; hint.add_theme_font_size_override("font_size", int(11.5 * kk))
		hint.add_theme_color_override("font_color", K_MUTED); hint.visible = not sh; vb.add_child(hint)
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", int(8 * kk)); vb.add_child(row)
		var rb := Button.new(); rb.text = "Reset"; kit_btn(rb, "quiet", kk, 13.5); rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.pressed.connect(func(): action.emit("seat-reset", null)); row.add_child(rb)
		var db := Button.new(); db.text = "Done"; kit_btn(db, "primary", kk, 14); db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.custom_minimum_size.y = rh if sh else 40 * kk
		db.pressed.connect(func(): action.emit("seat-done", null)); row.add_child(db)
		root.add_child(seat_bar)
	seat_bar.visible = true
	seat_show(vals, view)
	var fb := seat_bar.find_child("first", true, false) as Button
	if fb:
		fb.grab_focus()   # a controller can work the panel with the D-pad + ✕

func seat_show(vals: Dictionary, view := "driver") -> void:
	if seat_bar == null:
		return
	for pv in ["chase", "cockpit", "driver"]:
		(seat_bar.find_child("view_" + pv, true, false) as Button).button_pressed = pv == view
	var labs: Array = SEAT_LAB.get(view, [])
	for i in SEAT_ROWS.size():
		var k: String = SEAT_ROWS[i][0]
		(seat_bar.find_child("l_" + k, true, false) as Label).text = str(labs[i]) if not labs.is_empty() else str(SEAT_ROWS[i][1])
	for r in SEAT_ROWS:
		var k: String = r[0]
		var v := float(vals.get(k, 0.0))
		var t := ""
		match k:
			"tilt": t = "%+d°" % roundi(v)
			"fov": t = "%d°" % roundi(v)
			_: t = "%+d cm" % roundi(v * 100.0 * ((6.0 if k != "x" else 5.0) if view == "chase" else 1.0))   # chase rows move x6 / x5
		(seat_bar.find_child("v_" + k, true, false) as Label).text = t

func seat_close() -> void:
	if seat_bar:
		seat_bar.visible = false

## v0.90: a question with two buttons (updates); on_yes runs on the first button
func ask(title: String, text: String, yes: String, no: String, on_yes: Callable, on_no := Callable()) -> void:
	var kk := _kk()
	var box := Control.new(); box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.mouse_filter = Control.MOUSE_FILTER_STOP
	var cc := CenterContainer.new()
	var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", kit_panel(GOLD, kk, 18))
	p.custom_minimum_size = Vector2(minf(root.size.x * 0.62, 560 * kk), 0)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(12 * kk)); p.add_child(vb)
	vb.add_child(kit_title(title, GOLD, kk, 18))
	var tx := Label.new(); tx.text = text; tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; tx.add_theme_font_size_override("font_size", int(14 * kk))
	tx.add_theme_color_override("font_color", K_TEXT); vb.add_child(tx)
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_END; row.add_theme_constant_override("separation", int(10 * kk)); vb.add_child(row)
	box.add_to_group("nav_modal")
	var nb := Button.new(); nb.text = no; kit_btn(nb, "secondary", kk, 14); nb.custom_minimum_size.x = 120 * kk
	nb.set_meta("nav_back", true); nb.set_meta("nav_first", true)
	nb.pressed.connect(func():
		box.queue_free()
		if on_no.is_valid(): on_no.call()); row.add_child(nb)
	var yb := Button.new(); yb.text = yes; kit_btn(yb, "primary", kk, 14); yb.custom_minimum_size.x = 150 * kk
	yb.pressed.connect(func(): box.queue_free(); on_yes.call()); row.add_child(yb)
	# g9: centred by a container at its real height (it used to keep empty space under the buttons); blocks taps behind
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.62); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(dim); box.add_child(cc)
	cc.add_child(p)
	root.add_child(box)

## a result box with selectable text (so the line can be copied) and an OK button
func show_result(title: String, text: String) -> void:
	var p := PanelContainer.new()
	var st := kit_panel(GOLD, _kk(), 16); p.add_theme_stylebox_override("panel", st)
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
	var st := kit_panel(GOLD, _kk(), 16); st.shadow_size = 0; p.add_theme_stylebox_override("panel", st)   # chat #07: solid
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
		kit_btn(b, "primary" if k == "restart" else "secondary", _kk(), 15)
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

## g31 ABOUT (owner #18: "the About texts are boring / outdated"): the header art (owner's banner, its dark left side
## holds the name), then four short sections on one scrolling page — what the game is, how to play, credits, version —
## and two actions: the disclaimer (secondary) and Close (quiet). Controller / keyboard: Close is "back".
const ABOUT := [
	["WHAT THIS IS", [
		"A practice game for driving in Saudi Arabia — signs, lanes, roundabouts, right of way, the theory test — set in Jeddah.",
		"It trains habits, not lap times: patience, signals, the right lane, a full stop when the sign says stop.",
		"Made as a family project for someone whose real test is a few days away. Free, never sold."]],
	["HOW TO PLAY", [
		"Story (the gold button): you are a guest at Qasr Hisan al-Mamu. Get your learner key at reception, then take the missions in order; finishing an act earns the key to another car.",
		"Free drive: the whole city, no fines. Stop in the marked palace garage bay to switch to any car you have earned.",
		"Theory test: practise by topic or sit a mock exam with the real exam's pictures and timing.",
		"Phone: wheel on the left, pedals on the right — move and resize them in Settings › Controls. PC: keyboard or a controller; Settings › Controller shows every button.",
		"A fine card tells you what went wrong and why. At the palace's Fine Relief Office you can take a short lesson for a fine and win back half of it."]],
	["CREDITS", [
		"Created by Hisan — Hisan Enterprises. Built with Claude (Anthropic); art help from ChatGPT.",
		"Engine: Godot 4 with Jolt Physics. Map data © OpenStreetMap contributors.",
		"Cars: Mercedes CLS 63 by Nic / vecarz (CC BY-SA 4.0), Toyota Camry by tonielpro520 (CC BY 4.0), Chevrolet Colorado ZR2 by Outlaw Games (CC BY-NC 4.0).",
		"Skies + road, pavement and sand textures: Poly Haven (CC0). Sounds: Kenney, muted.io and Freesound authors (CC0).",
		"Fonts: Barlow Semi Condensed and Noto Sans Arabic (SIL Open Font Licence).",
		"Full list: docs/CREDITS.md in the game's repository."]],
]
func show_about() -> void:
	if disc_box and is_instance_valid(disc_box):
		disc_box.queue_free()
	var vw := get_viewport().get_visible_rect().size if get_viewport() else Vector2(844, 390)
	var kk := clampf(minf(vw.y / 390.0, vw.x / 844.0), 0.7, 2.2)
	var box := Control.new(); box.name = "about"; box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.mouse_filter = Control.MOUSE_FILTER_STOP
	disc_box = box
	var bg := ColorRect.new(); bg.color = DS.JET; bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(bg)
	# the header art, full width, the top 42 % of the screen (its own dark left side carries the name)
	var hh := roundf(vw.y * 0.44)
	var tp := "res://textures/ui/about-hero.jpg"
	if ResourceLoader.exists(tp):
		var art := TextureRect.new(); art.texture = load(tp); art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; art.position = Vector2.ZERO; art.size = Vector2(vw.x, hh)
		art.clip_contents = true; art.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(art)
	var fade := TextureRect.new(); var gt := GradientTexture2D.new(); var gr := Gradient.new()
	gr.set_color(0, Color(0, 0, 0, 0)); gr.set_color(1, DS.JET); gt.gradient = gr; gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1); gt.width = 4; gt.height = 64
	fade.texture = gt; fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.position = Vector2(0, hh * 0.55); fade.size = Vector2(vw.x, hh * 0.45 + 2.0); fade.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(fade)
	var mx := roundf(vw.x * 0.06)
	var head := VBoxContainer.new(); head.add_theme_constant_override("separation", int(2 * kk))
	head.position = Vector2(mx, hh * 0.12); head.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(head)
	var ar := Label.new(); ar.text = "منهاج الرخصة"; ar.add_theme_font_size_override("font_size", int(DS.T_HERO * kk)); ar.add_theme_color_override("font_color", DS.GOLD)
	var arb: Font = load("res://fonts/NotoSansArabic-UI-Bold.woff2")
	if arb:
		ar.add_theme_font_override("font", arb)
	head.add_child(ar)
	var lat := DS.label("MINHAJUR RUKHSAH", DS.T_LEAD, kk, DS.TEXT); lat.add_theme_font_override("font", DS.spaced(true, int(4 * kk))); head.add_child(lat)
	head.add_child(DS.rule(kk, 64.0))
	var slog := DS.label("The licence is the beginning, the road is a story.", DS.T_SMALL, kk, DS.MUTED); head.add_child(slog)
	# close (top right, always on screen)
	var close := Button.new(); close.text = "Close"; kit_btn(close, "secondary", kk, DS.T_SMALL); close.set_meta("nav_back", true)
	close.custom_minimum_size = Vector2(96 * kk, DS.MIN_TAP * kk)
	close.position = Vector2(vw.x - 96 * kk - 14 * kk, 12 * kk); close.size = close.custom_minimum_size
	close.pressed.connect(func():
		if is_instance_valid(box):
			box.queue_free()
		disc_box = null)
	# the page
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.position = Vector2(mx, hh + 6 * kk); sc.size = Vector2(vw.x - mx * 2.0, vw.y - hh - 10 * kk)
	box.add_child(sc)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", int(DS.S3 * kk)); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.custom_minimum_size.x = sc.size.x - 10 * kk
	sc.add_child(col)
	var cw := minf(sc.size.x - 10 * kk, 760 * kk)
	for sec in ABOUT:
		var v := VBoxContainer.new(); v.add_theme_constant_override("separation", int(DS.S1 * kk)); col.add_child(v)
		var cap := DS.label(sec[0], DS.T_CAP, kk, DS.GOLD); cap.add_theme_font_override("font", DS.spaced(true, int(2 * kk))); v.add_child(cap)
		for ln in sec[1]:
			var l := DS.label(ln, DS.T_BODY, kk, DS.TEXT if sec[0] != "CREDITS" else DS.MUTED)
			if sec[0] == "CREDITS":
				l.add_theme_font_size_override("font_size", int(DS.T_SMALL * kk))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(cw, 0); v.add_child(l)
	var ver := VBoxContainer.new(); ver.add_theme_constant_override("separation", int(DS.S1 * kk)); col.add_child(ver)
	var vc := DS.label("VERSION", DS.T_CAP, kk, DS.GOLD); vc.add_theme_font_override("font", DS.spaced(true, int(2 * kk))); ver.add_child(vc)
	ver.add_child(DS.label(("Build " + build_label) if build_label != "" else "Test build", DS.T_BODY, kk, DS.TEXT))
	ver.add_child(DS.label("Updates arrive by themselves when you have internet (Settings › Graphics › Check for updates).", DS.T_SMALL, kk, DS.MUTED))
	var acts := HBoxContainer.new(); acts.add_theme_constant_override("separation", int(DS.S2 * kk)); col.add_child(acts)
	var dsc := Button.new(); dsc.text = "Read the disclaimer"; kit_btn(dsc, "secondary", kk, DS.T_SMALL)
	dsc.pressed.connect(func(): show_disclaimer(false))
	acts.add_child(dsc)
	var pad := Control.new(); pad.custom_minimum_size = Vector2(0, 10 * kk); col.add_child(pad)
	box.add_child(close)
	root.add_child(box)
	box.move_to_front()
	close.grab_focus.call_deferred()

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
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.84); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(dim)
	var pc := PanelContainer.new()
	var st := kit_panel(GOLD, kk, 18); st.content_margin_top = 14 * kk; st.content_margin_bottom = 14 * kk   # chat #07: the kit look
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
	var sw := Button.new(); sw.text = T.switch; kit_btn(sw, "secondary", kk, 12.5)
	if lang == "en" and arf:
		sw.add_theme_font_override("font", arf)
	sw.pressed.connect(func(): show_disclaimer(required, "en" if rtl else "ar"))
	if rtl:
		head.add_child(sw); head.add_child(t)
	else:
		head.add_child(t); head.add_child(sw)
	var rule := ColorRect.new(); rule.color = Color(GOLD, 0.5); rule.custom_minimum_size = Vector2(0, 1); vb.add_child(rule)
	# chat #08 (owner: "the game goes dead here"): on a phone held sideways the 8 lines were taller than the screen, so
	# the tick box and Continue sat BELOW the screen and nobody could go on. The lines now scroll in their own box and
	# the tick + Continue row is always on screen (the box is as tall as the text, at most what the screen leaves).
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lines_box := VBoxContainer.new(); lines_box.add_theme_constant_override("separation", int(3 * kk))
	lines_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(lines_box); vb.add_child(sc)
	var cap_h := maxf(80.0 * kk, vw.y - 150.0 * kk)   # screen minus title, tick row and the panel's own edges
	sc.custom_minimum_size = Vector2(0, cap_h)
	for ln in T.lines:
		var l := Label.new(); l.text = "•  " + ln
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(W - 40 * kk, 0)
		l.add_theme_font_size_override("font_size", int(12.5 * kk)); l.add_theme_color_override("font_color", K_TEXT)
		l.add_theme_constant_override("line_spacing", int(-5 * kk) if rtl else int(1 * kk))   # the Arabic font makes lines tall (g31: Latin lines are normal now)
		if rtl:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; l.text_direction = Control.TEXT_DIRECTION_RTL
			if arf:
				l.add_theme_font_override("font", arf)
		if ln == T.lines[T.lines.size() - 1]:
			l.add_theme_color_override("font_color", Color(1, 0.78, 0.55))
		lines_box.add_child(l)
	var foot := HBoxContainer.new(); foot.add_theme_constant_override("separation", int(10 * kk)); vb.add_child(foot)
	var go := Button.new(); go.custom_minimum_size = Vector2(150 * kk, 40 * kk)
	kit_btn(go, "primary", kk, 14.5)
	go.add_theme_stylebox_override("disabled", kbox(Color(0.12, 0.11, 0.08), Color(GOLD, 0.35), 10 * kk, 1.5 * kk, 10 * kk))
	go.add_theme_color_override("font_disabled_color", Color(GOLD, 0.55))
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
	# once the text is laid out: the scroll box shrinks to the text when it fits (no empty space on a big screen)
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(sc) and is_instance_valid(lines_box):
		sc.custom_minimum_size.y = minf(cap_h, lines_box.get_combined_minimum_size().y + 2.0)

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
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.9); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); box.add_child(dim)
	var pc := PanelContainer.new()
	var sb := kit_panel(GOLD, kk, 18)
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
		var b := Button.new(); b.text = label; b.custom_minimum_size = Vector2(130 * kk, 40 * kk)
		kit_btn(b, "primary", kk, 14.5)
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
	if OS.has_feature("web"):   # chat #09: the browser game: "this phone" -> "this browser" (its ID is kept by the browser)
		for l in [txt, msg]:
			l.text = l.text.replace("this phone", "this browser").replace("This phone", "This browser").replace("the game on this phone", "the game in this browser")
		if st == "wait":
			txt.text += "\n(The ID belongs to this browser on this laptop. Do not clear the browser's site data, or a new ID is needed.)"
	root.add_child(box)
	if disc_box and is_instance_valid(disc_box):   # the disclaimer stays on top until it is acknowledged
		root.move_child(box, disc_box.get_index())
	await get_tree().process_frame
	if is_instance_valid(pc):
		pc.position = Vector2((vw.x - pc.size.x) / 2.0, maxf(12.0, vw.y * 0.06))
