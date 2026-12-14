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

## First Hour (owner): jet black with a distinct gradient edge in the card's colour (UI.card_box)
func _box(edge: Color, alpha := 1.0) -> StyleBox:
	var st := UI.card_box(edge, 12.0 * k)
	st.content_margin_top = 9 * k; st.content_margin_bottom = 10 * k
	return st

## where a small side box (the "Gate opening…" bar) goes while driving: under the objective, top centre
func under_objective(w: float) -> Vector2:
	var vw := size if size.x > 10 else Vector2(844, 390)
	var y := 6 * k + (obj.size.y + 6 * k if obj.visible else 0.0)
	return Vector2((vw.x - w) * 0.5, y)

## chat #06 (less friction): shortcut buttons — walking: Reception desk / My car; in the car at the palace: Missions /
## Get out. items = [[label, Callable]]; rebuilt only when the labels change
var quick: HBoxContainer
var _quick_sig := ""
func set_quick(items: Array) -> void:
	var sig := ",".join(items.map(func(i): return str(i[0])))
	if quick == null:
		quick = HBoxContainer.new(); quick.add_theme_constant_override("separation", int(6 * k)); add_child(quick)
	if sig != _quick_sig:
		_quick_sig = sig
		for c in quick.get_children():
			c.queue_free()
		for it in items:
			var b := Button.new(); b.text = str(it[0]); b.add_theme_font_size_override("font_size", int(12.5 * k))
			b.custom_minimum_size = Vector2(0, 32 * k)
			var stn := UI.card_box(GOLD, 9.0 * k)
			for kk in ["normal", "hover", "pressed", "focus"]:
				b.add_theme_stylebox_override(kk, stn)
			b.pressed.connect(it[1])
			quick.add_child(b)
	quick.visible = not items.is_empty() and not card_open()
	if quick.visible:
		quick.reset_size()
		var vw := size if size.x > 10 else Vector2(844, 390)
		if pad.visible:
			quick.position = Vector2(12 * k, (obj.position.y + obj.size.y + 6 * k) if obj.visible else 12 * k)
		else:
			quick.position = under_objective(quick.size.x)
		move_child(quick, get_child_count() - 2)

func set_objective(t: String) -> void:
	obj.visible = t != "" and not (pad.visible and card_open())   # walking: an open card sits where the objective is
	obj_lbl.text = "▸ " + t if t != "" else ""
	_relayout()

func walking(on: bool) -> void:
	pad.visible = on
	if not on:
		pad.release()
		if pmap_box:
			pmap_box.visible = false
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
	sc.custom_minimum_size = Vector2(0, minf(vw.y * (0.11 if buttons.size() > 8 else (0.30 if buttons.size() > 2 or extra != null else 0.52)), 230 * k))   # chat #06: 9–10 buttons (theory topics) need the room   # M7: 3–4 buttons too; M9: an extra (licence card) too
	var bl := Label.new(); bl.text = body; bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.add_theme_font_size_override("font_size", int(12.5 * k)); bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(bl); vb.add_child(sc)
	if extra:
		vb.add_child(extra)   # M7: e.g. the colour swatches at the key board
	var row: Container
	if buttons.size() > 4:   # M5: long lists (practice menus) in two columns so the card fits a phone screen
		var gr := GridContainer.new(); gr.columns = 3 if buttons.size() > 10 else 2   # chat #06: 12 theory topics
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
	card.custom_minimum_size = Vector2(minf(vw.x * (0.58 if buttons.size() > 10 else 0.40), 620 * k), 0)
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
func fade_through(mid: Callable, secs := 0.18) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, secs)
	tw.tween_callback(mid)
	tw.tween_interval(0.08)
	tw.tween_property(fade, "color:a", 0.0, secs)

# ---------------------------------------------------------------- First Hour: the palace mini-map while you walk
## Top right, north up, centred on you (~110 m across): the palace buildings and drives, labels, a pulsing gold dot on
## where to go next (an arrow at the edge + metres when it is off the map), your own arrow in the middle.
class PalaceMap extends Control:
	var shapes: Array = []      # Rect2 (world)
	var roads: Array = []       # PackedVector2Array (world)
	var labels: Array = []      # [text, Vector2 world]
	var me := Vector2.ZERO
	var yaw := 0.0
	var target = null           # Vector2 or null
	var target_lbl := ""
	var span := 110.0
	var t := 0.0
	var font: Font
	func _process(dt: float) -> void:
		t += dt
		if is_visible_in_tree():
			queue_redraw()
	func _w2s(p: Vector2) -> Vector2:
		var s := size.x / span
		return size * 0.5 + Vector2((p.x - me.x) * s, -(p.y - me.y) * s)
	func _draw() -> void:
		if font == null:
			font = ThemeDB.fallback_font
		var s := size.x / span
		for r in roads:
			var pts := PackedVector2Array()
			for p in r:
				pts.append(_w2s(p))
			draw_polyline(pts, Color(0.42, 0.45, 0.48), maxf(6.0 * s, 2.0))
		for r in shapes:
			var a := _w2s(Vector2(r.position.x, r.end.y)); var b := _w2s(Vector2(r.end.x, r.position.y))
			var rr := Rect2(a, b - a)
			if rr.intersects(Rect2(Vector2.ZERO, size)):
				draw_rect(rr, Color(0.86, 0.8, 0.66, 0.9))
		var fs := int(maxf(size.x * 0.075, 9.0))
		for l in labels:
			var q := _w2s(l[1])
			if Rect2(Vector2.ZERO, size).grow(-4).has_point(q):
				var w := font.get_string_size(str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string_outline(font, q - Vector2(w * 0.5, -fs * 0.35), str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
				draw_string(font, q - Vector2(w * 0.5, -fs * 0.35), str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
		if target != null:
			var q := _w2s(target)
			var inner := Rect2(Vector2.ZERO, size).grow(-10)
			var gold := Color(1.0, 0.8, 0.25)
			if inner.has_point(q):
				var pr := 5.0 + 3.0 * (0.5 + 0.5 * sin(t * 5.0))
				draw_circle(q, pr + 3.0, Color(0, 0, 0, 0.6))
				draw_circle(q, pr, gold)
			else:   # off the map: an arrow on the edge pointing to it, with the distance
				var c := size * 0.5
				var d := (q - c).normalized()
				var k := minf(absf((size.x * 0.5 - 12.0) / maxf(absf(d.x), 1e-3)), absf((size.y * 0.5 - 12.0) / maxf(absf(d.y), 1e-3)))
				var e := c + d * k
				var nrm := Vector2(-d.y, d.x)
				draw_colored_polygon(PackedVector2Array([e + d * 9.0, e - d * 5.0 + nrm * 7.0, e - d * 5.0 - nrm * 7.0]), gold)
				var m := "%d m" % roundi(me.distance_to(target))
				var w2 := font.get_string_size(m, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var lp := e - d * 22.0 - Vector2(w2 * 0.5, -fs * 0.35)
				draw_string_outline(font, lp, m, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
				draw_string(font, lp, m, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, gold)
		# you: a cyan arrow, turned with you (north up)
		var c2 := size * 0.5
		var f := Vector2(sin(yaw), -cos(yaw)); var rt := Vector2(-f.y, f.x)
		var tri := PackedVector2Array([c2 + f * 9.0, c2 - f * 6.0 + rt * 6.5, c2 - f * 3.0, c2 - f * 6.0 - rt * 6.5])
		draw_colored_polygon(tri, Color(0.36, 0.9, 1.0))
		draw_polyline(tri + PackedVector2Array([tri[0]]), Color.BLACK, 1.5)
		var n := Vector2(size.x * 0.5, 9.0)
		draw_string_outline(font, n - Vector2(4, -4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
		draw_string(font, n - Vector2(4, -4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.8, 0.25))

var pmap_box: PanelContainer
var pmap: PalaceMap
var pmap_lbl := Label.new()

## the walking mini-map (made once; main fills shapes / roads / labels)
func palace_map() -> PalaceMap:
	if pmap == null:
		pmap_box = PanelContainer.new(); pmap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := UI.card_box(GOLD, 6.0)
		pmap_box.add_theme_stylebox_override("panel", st)
		var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 2); pmap_box.add_child(vb)
		var clip := Control.new(); clip.clip_contents = true; clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(clip)
		pmap = PalaceMap.new(); pmap.mouse_filter = Control.MOUSE_FILTER_IGNORE; clip.add_child(pmap)
		pmap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pmap_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
		vb.add_child(pmap_lbl)
		add_child(pmap_box)
		move_child(pmap_box, 1)
		pmap_box.visible = false
	return pmap

func palace_map_show(on: bool, target_lbl := "") -> void:
	palace_map()
	pmap_box.visible = on
	if not on:
		return
	var vw := size if size.x > 10 else Vector2(844, 390)
	var side := clampf(vw.y * 0.36, 110.0 * k * 0.8, 170.0 * k)
	var clip: Control = pmap.get_parent()
	clip.custom_minimum_size = Vector2(side, side)
	pmap.size = Vector2(side, side)
	pmap_lbl.add_theme_font_size_override("font_size", int(11 * k))
	pmap_lbl.text = target_lbl
	pmap_box.reset_size()
	pmap_box.position = Vector2(vw.x - pmap_box.size.x - 64 * k, 10 * k)   # left of the pause button

# ---------------------------------------------------------------- First Hour: the reception (mission board) + key pop-up
## the reception: the receptionist's words on top, then one card per mission you can TAP (open ones), grouped by act;
## the one you are going to drive is marked. pick(id) is called for a tapped open mission.
func show_missions(title: String, intro: String, items: Array, acts: Dictionary, pick: Callable) -> void:
	close_card()
	book_pages = []
	card = PanelContainer.new(); card.add_theme_stylebox_override("panel", _box(GOLD))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var vw := size if size.x > 10 else Vector2(844, 390)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(6 * k)); card.add_child(vb)
	var top := HBoxContainer.new(); vb.add_child(top)
	var t := Label.new(); t.text = title; t.add_theme_font_size_override("font_size", int(15 * k)); t.add_theme_color_override("font_color", GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(t)
	var x := Button.new(); x.text = "Close"; x.add_theme_font_size_override("font_size", int(12 * k)); x.custom_minimum_size = Vector2(0, 28 * k)
	x.pressed.connect(close_card); top.add_child(x)
	# the receptionist speaks: a small robot face + his words
	var say := HBoxContainer.new(); say.add_theme_constant_override("separation", int(8 * k)); vb.add_child(say)
	var face := Label.new(); face.text = "◉‿◉"; face.add_theme_font_size_override("font_size", int(14 * k)); face.add_theme_color_override("font_color", CYAN)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; say.add_child(face)
	var il := Label.new(); il.text = intro; il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	il.add_theme_font_size_override("font_size", int(12.5 * k)); il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	say.add_child(il)
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, maxf(vw.y - 150 * k, 110 * k))
	vb.add_child(sc)
	var list := VBoxContainer.new(); list.add_theme_constant_override("separation", int(5 * k)); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	var act := -1
	var focus_btn: Button = null
	for it in items:
		if int(it.act) != act:
			act = int(it.act)
			var h := Label.new(); h.text = "Act %s · %s" % [["", "I", "II", "III", "IV", "V"][clampi(act, 0, 5)], str(acts.get(act, ""))]
			h.add_theme_font_size_override("font_size", int(12 * k)); h.add_theme_color_override("font_color", Color(GOLD, 0.85))
			list.add_child(h)
		var b := Button.new()
		var mark := "✓" if it.state == "done" else ("▶" if it.sel else ("·" if it.state == "open" else "🔒"))
		var tail := ""
		if it.state == "locked":
			tail = "   (" + (str(it.why) if str(it.why) != "" else "pass the one before") + ")"
		elif it.sel:
			tail = "   ← you drive this next"
		b.text = "%s  %d · %s%s\n      %s" % [mark, int(it.n), str(it.title), tail, str(it.skill)]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", int(12 * k))
		b.custom_minimum_size = Vector2(0, 40 * k)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = it.state == "locked"
		var edge := GOLD if it.sel else (Color(0.4, 0.95, 0.55) if it.state == "done" else (CYAN if it.state == "open" else Color(0.45, 0.45, 0.45)))
		var stn := UI.card_box(edge, 8.0 * k)
		for kk in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(kk, stn)
		b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.38))
		var id: String = it.id
		b.pressed.connect(func():
			close_card()
			pick.call(id))
		list.add_child(b)
		if it.sel:
			focus_btn = b
	add_child(card)
	move_child(card, get_child_count() - 2)
	card.custom_minimum_size = Vector2(minf(vw.x * 0.56, 520 * k), 0)
	_place_card()
	if pad.visible:
		obj.visible = false
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.18)
	if focus_btn:   # scroll so the next mission is in view
		(func(): if is_instance_valid(sc) and is_instance_valid(focus_btn): sc.ensure_control_visible(focus_btn)).call_deferred()

## "Key acquired": a gold key drawn on a jet card that pops in at the top centre, stays ~2.6 s and fades away
class KeyIcon extends Control:
	func _draw() -> void:
		var c := size * 0.5; var r := size.y * 0.24
		var g := Color(1.0, 0.8, 0.28)
		draw_arc(c - Vector2(size.x * 0.22, 0), r, 0, TAU, 28, g, r * 0.5)
		draw_rect(Rect2(c.x - size.x * 0.22 + r, c.y - r * 0.22, size.x * 0.58, r * 0.44), g)
		draw_rect(Rect2(c.x + size.x * 0.18, c.y, r * 0.42, r * 0.85), g)
		draw_rect(Rect2(c.x + size.x * 0.3, c.y, r * 0.42, r * 0.65), g)

func key_popup(title: String, sub: String) -> void:
	var vw := size if size.x > 10 else Vector2(844, 390)
	var p := PanelContainer.new(); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UI.card_box(GOLD, 12.0 * k))
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", int(10 * k)); p.add_child(hb)
	var ic := KeyIcon.new(); ic.custom_minimum_size = Vector2(54 * k, 34 * k); hb.add_child(ic)
	var vb := VBoxContainer.new(); hb.add_child(vb)
	var a := Label.new(); a.text = title; a.add_theme_font_size_override("font_size", int(16 * k)); a.add_theme_color_override("font_color", GOLD); vb.add_child(a)
	var b := Label.new(); b.text = sub; b.add_theme_font_size_override("font_size", int(12 * k)); vb.add_child(b)
	add_child(p)
	p.reset_size()
	var w := p.get_combined_minimum_size().x
	p.position = Vector2((vw.x - w) * 0.5, 14 * k)
	p.pivot_offset = Vector2(w * 0.5, 30 * k)
	p.scale = Vector2(0.6, 0.6); p.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(p, "scale", Vector2(1.08, 1.08), 0.22).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(p, "modulate:a", 1.0, 0.18)
	tw.tween_property(p, "scale", Vector2.ONE, 0.12)
	tw.tween_interval(2.6)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)

## M9: one theory-test question — a progress line, the question (with a sign picture), 4 answers that wrap
## (the card stays at the left side while walking: nothing to cover)
func show_quiz(title: String, question: String, tex: Texture2D, answers: Array, pick: Callable, quit: Callable) -> void:
	close_card()
	book_pages = []
	card = PanelContainer.new(); card.add_theme_stylebox_override("panel", _box(GOLD, 0.98))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var vw := size if size.x > 10 else Vector2(844, 390)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(6 * k)); card.add_child(vb)
	var top := HBoxContainer.new(); vb.add_child(top)
	var t := Label.new(); t.text = title; t.add_theme_font_size_override("font_size", int(14 * k)); t.add_theme_color_override("font_color", GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(t)
	var x := Button.new(); x.text = "Stop"; x.add_theme_font_size_override("font_size", int(12 * k)); x.custom_minimum_size = Vector2(0, 26 * k)
	x.pressed.connect(func():
		close_card()
		if quit.is_valid(): quit.call())
	top.add_child(x)
	var qrow := HBoxContainer.new(); qrow.add_theme_constant_override("separation", int(10 * k)); vb.add_child(qrow)
	if tex:
		var tr := TextureRect.new(); tr.texture = tex; tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; tr.custom_minimum_size = Vector2(64 * k, 64 * k)
		qrow.add_child(tr)
	var ql := Label.new(); ql.text = question; ql.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ql.add_theme_font_size_override("font_size", int(13.5 * k)); ql.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ql.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	qrow.add_child(ql)
	for i in answers.size():
		var b := Button.new()
		b.text = "%s   %s" % [["A", "B", "C", "D", "E"][mini(i, 4)], str(answers[i])]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", int(12 * k))
		b.custom_minimum_size = Vector2(0, 32 * k)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var stn := UI.card_box(CYAN, 8.0 * k)
		for kk in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(kk, stn)
		var ii := i
		b.pressed.connect(func():
			close_card()
			pick.call(ii))
		vb.add_child(b)
	add_child(card)
	move_child(card, get_child_count() - 2)
	card.custom_minimum_size = Vector2(minf(vw.x * 0.52, 500 * k), 0)
	_place_card()
	if pad.visible:
		obj.visible = false
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.14)

## M9: the virtual licence card (jet black, gold edge) — for the graduation / licence cards
func licence_view(name: String, no: String, issued: String, note: String) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.0, 0.0, 0.0)
	sb.border_color = GOLD; sb.set_border_width_all(maxi(2, int(2 * k))); sb.set_corner_radius_all(int(12 * k))
	sb.content_margin_left = 14 * k; sb.content_margin_right = 14 * k; sb.content_margin_top = 6 * k; sb.content_margin_bottom = 6 * k
	sb.shadow_color = Color(GOLD, 0.25); sb.shadow_size = int(6 * k)
	p.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 0); p.add_child(vb)
	var lines := [["MINHAJUR RUKHSAH · VIRTUAL DRIVING LICENCE", 9.5, Color(GOLD, 0.9)], [name, 16.0, Color(1, 1, 1)],
		[no, 13.5, GOLD], ["Issued " + issued + " · Qasr Hisan al-Mamu, Jeddah", 10.5, Color(0.75, 0.8, 0.84)], [note, 10.0, Color(1.0, 0.72, 0.3)]]
	for l in lines:
		var lb := Label.new(); lb.text = str(l[0]); lb.add_theme_font_size_override("font_size", int(float(l[1]) * k))
		lb.add_theme_color_override("font_color", l[2]); lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(lb)
	return p

## M9: a one-line text field for a card (the name printed on the licence)
func name_field(text: String) -> LineEdit:
	var le := LineEdit.new(); le.text = text; le.max_length = 40; le.placeholder_text = "Your name as on the licence"
	le.add_theme_font_size_override("font_size", int(14 * k)); le.custom_minimum_size = Vector2(0, 34 * k)
	return le
