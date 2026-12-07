extends Control
class_name StoryUI
## M3: what the story puts on screen — a slim objective line (top left), cards at the SIDE (briefings, results, the
## reception, your record: never over the middle of the view), a fade for doors and getting in / out of the car, and the
## walking controls (WalkPad) while you are on foot. Same look as the HUD skin (solid slate, cyan / gold edge).

const SLATE := Color(0.08, 0.1, 0.12)
const EDGE := Color(0.29, 0.34, 0.39)
const CYAN := Color(0.36, 0.84, 0.95)
const GOLD := Color(0.88, 0.75, 0.42)

var pad: WalkPad
var obj: PanelContainer
var obj_lbl := Label.new()
var card: PanelContainer = null
var fade := ColorRect.new()
var k := 1.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad = WalkPad.new(); add_child(pad); pad.visible = false
	obj = PanelContainer.new(); obj.add_theme_stylebox_override("panel", _box(CYAN)); obj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obj_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	obj.add_child(obj_lbl); add_child(obj); obj.visible = false
	fade.color = Color(0, 0, 0, 0); fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	resized.connect(_relayout)
	_relayout()

func _relayout() -> void:
	var vw := size if size.x > 10 else Vector2(844, 390)
	k = clampf(minf(vw.y / 390.0, vw.x / 844.0), 0.7, 2.2)
	pad.k = k
	obj_lbl.add_theme_font_size_override("font_size", int(12.5 * k))
	var ow := minf(vw.x * (0.34 if pad.visible else 0.28), 330 * k)
	obj.custom_minimum_size = Vector2(ow, 0)
	obj.size = Vector2(ow, 0)
	# walking: top left; driving: top centre, between the status block and the GPS card (never over the road)
	obj.position = Vector2(12 * k, 12 * k) if pad.visible else Vector2((vw.x - ow) * 0.5, 6 * k)
	if card and is_instance_valid(card):
		_place_card()

func _box(edge: Color, alpha := 1.0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(SLATE, alpha); st.border_color = EDGE; st.set_border_width_all(1)
	st.border_width_left = 3; st.border_color = edge
	st.set_corner_radius_all(int(10 * k))
	st.content_margin_left = 12 * k; st.content_margin_right = 12 * k; st.content_margin_top = 8 * k; st.content_margin_bottom = 9 * k
	return st

## where a small side box (the "Gate opening…" bar) goes while driving: under the objective, top centre
func under_objective(w: float) -> Vector2:
	var vw := size if size.x > 10 else Vector2(844, 390)
	var y := 6 * k + (obj.size.y + 6 * k if obj.visible else 0.0)
	return Vector2((vw.x - w) * 0.5, y)

func set_objective(t: String) -> void:
	obj.visible = t != "" and not (pad.visible and card_open())   # walking: an open card sits where the objective is
	obj_lbl.text = "▸ " + t if t != "" else ""
	_relayout()

func walking(on: bool) -> void:
	pad.visible = on
	if not on:
		pad.release()
	_relayout()

## a card at the left side: title, text or lines, buttons [[label, Callable], …]. One card at a time.
func show_card(title: String, body: String, buttons: Array, accent := GOLD, extra: Control = null) -> void:
	close_card()
	book_pages = []
	card = PanelContainer.new(); card.add_theme_stylebox_override("panel", _box(accent, 0.97))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(8 * k)); card.add_child(vb)
	var t := Label.new(); t.text = title; t.add_theme_font_size_override("font_size", int(16 * k)); t.add_theme_color_override("font_color", accent)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; vb.add_child(t)
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vw := size if size.x > 10 else Vector2(844, 390)
	sc.custom_minimum_size = Vector2(0, minf(vw.y * (0.30 if buttons.size() > 2 else 0.52), 230 * k))   # M7: 3–4 buttons too
	var bl := Label.new(); bl.text = body; bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.add_theme_font_size_override("font_size", int(12.5 * k)); bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(bl); vb.add_child(sc)
	if extra:
		vb.add_child(extra)   # M7: e.g. the colour swatches at the key board
	var row: Container
	if buttons.size() > 4:   # M5: long lists (practice menus) in two columns so the card fits a phone screen
		var gr := GridContainer.new(); gr.columns = 2
		gr.add_theme_constant_override("h_separation", int(6 * k)); gr.add_theme_constant_override("v_separation", int(6 * k))
		row = gr
	else:
		var bx: BoxContainer = VBoxContainer.new() if buttons.size() > 2 else HBoxContainer.new()   # many choices: one per line
		bx.alignment = BoxContainer.ALIGNMENT_END; bx.add_theme_constant_override("separation", int(6 * k))
		row = bx
	vb.add_child(row)
	for b in buttons:
		var bt := Button.new(); bt.text = str(b[0]); bt.add_theme_font_size_override("font_size", int(13 * k))
		bt.custom_minimum_size = Vector2(0, 34 * k)
		if row is GridContainer:
			bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bt.clip_text = true
		var cb: Callable = b[1]
		bt.pressed.connect(func():
			close_card()
			if cb.is_valid(): cb.call())
		row.add_child(bt)
	add_child(card)
	move_child(card, get_child_count() - 2)   # under the fade
	card.custom_minimum_size = Vector2(minf(vw.x * 0.40, 420 * k), 0)
	_place_card()
	if pad.visible:
		obj.visible = false   # walking: the card sits where the objective line is
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.18)

## M7: colour swatches (round buttons) for a card; the chosen one has a gold ring
func swatches(cols: Array, sel: int, pick: Callable) -> Control:
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", int(8 * k))
	var dot := 26.0 * k
	for i in cols.size():
		var b := Button.new(); b.custom_minimum_size = Vector2(dot, dot)
		var st := StyleBoxFlat.new(); st.bg_color = cols[i]; st.set_corner_radius_all(int(dot))
		st.border_color = GOLD if i == sel else Color(1, 1, 1, 0.35); st.set_border_width_all(3 if i == sel else 1)
		for kk in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(kk, st)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var ii := i
		b.pressed.connect(func(): pick.call(ii))
		hb.add_child(b)
	return hb

## M7: the learner record — a wider card with tabs along the top (BBCode pages with tables), Close at the bottom.
## Walking only (study desk): nothing to cover then, so it may take ~62 % of the width.
var book_pages: Array = []
var book_sel := 0
func show_book(title: String, pages: Array, sel := 0) -> void:
	close_card()
	book_pages = pages; book_sel = clampi(sel, 0, pages.size() - 1)
	card = PanelContainer.new(); card.add_theme_stylebox_override("panel", _box(GOLD, 0.98))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var vw := size if size.x > 10 else Vector2(844, 390)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(6 * k)); card.add_child(vb)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", int(6 * k)); vb.add_child(top)
	var t := Label.new(); t.text = title; t.add_theme_font_size_override("font_size", int(15 * k)); t.add_theme_color_override("font_color", GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(t)
	var x := Button.new(); x.text = "Close"; x.add_theme_font_size_override("font_size", int(12 * k)); x.custom_minimum_size = Vector2(0, 28 * k)
	x.pressed.connect(close_card); top.add_child(x)
	var tabs := HBoxContainer.new(); tabs.add_theme_constant_override("separation", int(4 * k)); vb.add_child(tabs)
	for i in pages.size():
		var b := Button.new(); b.text = str(pages[i][0]); b.toggle_mode = true; b.button_pressed = i == book_sel
		b.add_theme_font_size_override("font_size", int(12 * k)); b.custom_minimum_size = Vector2(0, 30 * k)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var on := StyleBoxFlat.new(); on.bg_color = Color(GOLD, 0.92); on.set_corner_radius_all(int(7 * k))
		var off := StyleBoxFlat.new(); off.bg_color = Color(0.16, 0.19, 0.22); off.set_corner_radius_all(int(7 * k)); off.border_color = EDGE; off.set_border_width_all(1)
		b.add_theme_stylebox_override("pressed", on); b.add_theme_stylebox_override("hover_pressed", on)
		b.add_theme_stylebox_override("normal", off); b.add_theme_stylebox_override("hover", off)
		b.add_theme_color_override("font_pressed_color", Color(0.07, 0.1, 0.08)); b.add_theme_color_override("font_hover_pressed_color", Color(0.07, 0.1, 0.08))
		var ii := i
		b.pressed.connect(func(): show_book(title, book_pages, ii))
		tabs.add_child(b)
	var rt := RichTextLabel.new(); rt.bbcode_enabled = true; rt.fit_content = false; rt.scroll_active = true
	rt.text = str(pages[book_sel][1]); rt.add_theme_font_size_override("normal_font_size", int(12.5 * k))
	rt.add_theme_font_size_override("bold_font_size", int(13 * k))
	rt.add_theme_constant_override("table_h_separation", int(10 * k))
	rt.custom_minimum_size = Vector2(0, vw.y - 120 * k)
	rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(rt)
	add_child(card)
	move_child(card, get_child_count() - 2)
	card.custom_minimum_size = Vector2(minf(vw.x * 0.62, 640 * k), 0)
	_place_card()
	if pad.visible:
		obj.visible = false

func book_text() -> String:
	return str(book_pages[book_sel][1]) if card_open() and not book_pages.is_empty() else ""

func _place_card() -> void:
	var vw := size if size.x > 10 else Vector2(844, 390)
	card.reset_size()
	var h := card.get_combined_minimum_size().y
	card.position = Vector2(12 * k, clampf((vw.y - h) * 0.5, 8 * k, vw.y - h - 8 * k))

func close_card() -> void:
	if card and is_instance_valid(card):
		card.queue_free()
	card = null
	obj.visible = obj_lbl.text != ""

func card_open() -> bool:
	return card != null and is_instance_valid(card)

## black out, call `mid`, fade back in (doors, getting in / out of the car)
func fade_through(mid: Callable, secs := 0.35) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, secs)
	tw.tween_callback(mid)
	tw.tween_interval(0.08)
	tw.tween_property(fade, "color:a", 0.0, secs)
