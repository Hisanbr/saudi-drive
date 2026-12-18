class_name DS
## g31 DESIGN SYSTEM — one look for every screen, card and HUD part (owner's pick #19: A "Jet & Gold" identity +
## B "Carbon & Saudi green" structure; "go with design principles and UI bibles").
##
##  • ONE FONT FAMILY: Barlow Semi Condensed (SemiBold = text, ExtraBold = titles, numbers, buttons), Noto Sans Arabic
##    behind it for Arabic, the engine font behind that for symbols. Installed as the game's default font (install()).
##  • ONE TYPE SCALE (px at the 844x390 phone, times k): T_CAP 11 · T_SMALL 13 · T_BODY 15 · T_LEAD 18 · T_TITLE 22 ·
##    T_HERO 30. ONE SPACING GRID: 4 / 8 / 16 / 24.
##  • SURFACES: jet black, solid (nothing see-through behind text); CUT corners (45° chamfer) everywhere; a gradient
##    edge on cards / HUD panels (textures/hud/*, tools/ds-skin.py).
##  • COLOUR = MEANING, one accent each: GOLD = the main action / selection / focus; GREEN = go, OK, clean driving;
##    AMBER = mistake / warning; RED = fine / danger. Text white (≥ 15:1 on jet), secondary text MUTED (≥ 9:1).
##  • STATES: normal / hover / focus (gold ring) / pressed (shrinks 3 %, tick sound) / disabled (38 %).
##  • TOUCH: every button ≥ 44 px tall at k = 1 (MIN_TAP).

const JET := Color(0.0, 0.0, 0.0)
const PANEL := Color(0.025, 0.027, 0.03)
const SURF := Color(0.075, 0.08, 0.088)
const SURF_H := Color(0.12, 0.125, 0.135)
const LINE := Color(0.36, 0.39, 0.42)
const TEXT := Color(0.97, 0.97, 0.95)
const MUTED := Color(0.74, 0.77, 0.8)
const GOLD := Color(0.93, 0.78, 0.44)
const GOLD_HI := Color(1.0, 0.9, 0.64)
const GOLD_DK := Color(0.55, 0.43, 0.2)
const INK := Color(0.07, 0.06, 0.03)          # text on gold
const GREEN := Color(0.24, 0.86, 0.5)
const AMBER := Color(1.0, 0.72, 0.28)
const RED := Color(1.0, 0.36, 0.32)

const T_CAP := 11.0
const T_SMALL := 13.0
const T_BODY := 15.0
const T_LEAD := 18.0
const T_TITLE := 22.0
const T_HERO := 30.0
const S1 := 4.0
const S2 := 8.0
const S3 := 16.0
const S4 := 24.0
const MIN_TAP := 44.0
const CUT := 8.0

static var orig_font: Font = null     # the engine's own font (3D world text keeps it; symbol fallback)
static var _body: Font = null
static var _heavy: Font = null
static var installed := false

## make the design-system font the game's default (every Label / Button that sets no font of its own)
static func install() -> void:
	if installed:
		return
	installed = true
	orig_font = ThemeDB.fallback_font
	var b := body(); var h := heavy()
	if b != orig_font:
		ThemeDB.fallback_font = b
		var dt := ThemeDB.get_default_theme()
		if dt:
			dt.default_font = b
	if h == null:
		pass

static func _load(p: String, ar_p: String) -> Font:
	var f: Font = load(p) if ResourceLoader.exists(p) else null
	if f == null:
		return null
	# ONLY the Arabic UI cut behind it: Godot sizes every line by the TALLEST font in the fallback chain, and stock Noto
	# Sans Arabic (1.37 + 0.74 em) made every Latin line ~1.8x as tall (the old "line_spacing -5" hacks). The UI cut
	# (tools/ui-fonts.py) has Barlow-like line metrics; the engine font adds no glyph Barlow lacks (the rest — ✓ △ 🔒 —
	# comes from the system fallback).
	var fb: Array[Font] = []
	var ar: Font = load(ar_p) if ResourceLoader.exists(ar_p) else null
	if ar:
		fb.append(ar)
	if f is FontFile:
		(f as FontFile).fallbacks = fb
	return f

static func body() -> Font:
	if _body == null:
		_body = _load("res://fonts/BarlowSC-SemiBold.woff2", "res://fonts/NotoSansArabic-UI-Regular.woff2")
		if _body == null:
			_body = orig_font if orig_font else ThemeDB.fallback_font
	return _body

static func heavy() -> Font:
	if _heavy == null:
		_heavy = _load("res://fonts/BarlowSC-ExtraBold.woff2", "res://fonts/NotoSansArabic-UI-Bold.woff2")
		if _heavy == null:
			var fv := FontVariation.new(); fv.base_font = body(); fv.variation_embolden = 0.6
			_heavy = fv
	return _heavy

## letter-spaced caps (section captions, the Latin game name)
static func spaced(heavy_ := true, sp := 2) -> Font:
	var fv := FontVariation.new(); fv.base_font = heavy() if heavy_ else body(); fv.spacing_glyph = sp
	return fv

## a cut-corner flat box (the shape of every button / row / dialog)
static func box(bg: Color, edge: Color, cut := CUT, bw := 1.5, pad := 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = bg; sb.anti_aliasing = true
	sb.set_corner_radius_all(int(maxf(0.0, cut))); sb.corner_detail = 1
	sb.border_color = edge; sb.set_border_width_all(int(maxf(1.0, bw)) if edge.a > 0.0 else 0)
	sb.content_margin_left = pad * 1.2; sb.content_margin_right = pad * 1.2
	sb.content_margin_top = pad * 0.55; sb.content_margin_bottom = pad * 0.55
	return sb

## a 9-slice skin from textures/hud (cards, HUD panels, the gold primary), with content margins
static func skin(n: String, pad := 10.0, margin := 14.0) -> StyleBox:
	var t: Texture2D = UI.hud_tex(n)
	if t == null:
		return box(PANEL, LINE, CUT, 1.5, pad)
	var st := StyleBoxTexture.new(); st.texture = t
	st.texture_margin_left = margin; st.texture_margin_right = margin; st.texture_margin_top = margin; st.texture_margin_bottom = margin
	st.content_margin_left = pad * 1.2; st.content_margin_right = pad * 1.2
	st.content_margin_top = pad * 0.55; st.content_margin_bottom = pad * 0.55
	return st

## a short gold rule with a fading tail (under titles)
static func rule(k := 1.0, w := 48.0, col := GOLD) -> TextureRect:
	var gt := GradientTexture2D.new(); var gr := Gradient.new()
	gr.set_color(0, col); gr.set_color(1, Color(col, 0.0))
	gt.gradient = gr; gt.width = 64; gt.height = 2
	var tr := TextureRect.new(); tr.texture = gt; tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.custom_minimum_size = Vector2(w * k, maxf(2.0, 2.0 * k)); tr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

## a label in the type scale
static func label(text: String, size := T_BODY, k := 1.0, col := TEXT, heavy_ := false) -> Label:
	var l := Label.new(); l.text = text
	l.add_theme_font_size_override("font_size", int(size * k)); l.add_theme_color_override("font_color", col)
	if heavy_:
		l.add_theme_font_override("font", heavy())
	return l

# ---------------------------------------------------------------- tap feedback (every button in the game's menus)
static var _snd: AudioStreamPlayer = null
static var _last_tick := 0
static func tick() -> void:
	if not bool(G.SET.get("snd", true)) or G.testing:
		return
	var now := Time.get_ticks_msec()
	if now - _last_tick < 40:
		return
	_last_tick = now
	if _snd == null or not is_instance_valid(_snd):
		var ml := Engine.get_main_loop()
		if not (ml is SceneTree):
			return
		_snd = AudioStreamPlayer.new(); _snd.stream = _click(); _snd.volume_db = -14.0; _snd.bus = "Master"
		(ml as SceneTree).root.add_child.call_deferred(_snd)
		return
	if _snd.is_inside_tree():
		_snd.play()

## a soft, short UI click (two damped partials, ~35 ms) made in code
static func _click() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.035)
	var data := PackedByteArray(); data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * 140.0)
		var v := (sin(TAU * 1450.0 * t) * 0.6 + sin(TAU * 2900.0 * t) * 0.25) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 20000.0))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = rate; w.stereo = false; w.data = data
	return w

## press feedback for a button that has none yet: shrink 3 % on press, spring back, tick
static func feedback(b: BaseButton) -> void:
	if b.has_meta("ds_fb"):
		return
	b.set_meta("ds_fb", true)
	b.button_down.connect(func():
		DS.tick()
		if b is Control and not b.has_meta("kit") and not b.has_meta("give"):
			var c: Control = b
			c.pivot_offset = c.size / 2.0
			c.create_tween().tween_property(c, "scale", Vector2(0.97, 0.97), 0.05))
	b.button_up.connect(func():
		if b is Control and not b.has_meta("kit") and not b.has_meta("give"):
			var c: Control = b
			var tw := c.create_tween(); tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT); tw.tween_property(c, "scale", Vector2.ONE, 0.14))
