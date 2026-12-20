extends Control
class_name StoryUI
## M3: what the story puts on screen — a slim objective line (top left), cards at the SIDE (briefings, results, the
## reception, your record: never over the middle of the view), a fade for doors and getting in / out of the car, and the
## walking controls (WalkPad) while you are on foot. Same look as the HUD skin (solid slate, cyan / gold edge).

const SLATE := Color(0.08, 0.1, 0.12)
const EDGE := Color(0.29, 0.34, 0.39)
const CYAN := Color(0.36, 0.84, 0.95)
const GOLD := Color(0.88, 0.75, 0.42)

signal obj_pressed()       # #22: the objective line was tapped (main opens the mission box)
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
	obj = PanelContainer.new(); obj.add_theme_stylebox_override("panel", _box(CYAN)); obj.mouse_filter = Control.MOUSE_FILTER_STOP
	obj.gui_input.connect(_obj_tap)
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
	# chat #07: the fallback font's lines sit far apart (body text looked double-spaced): tighter for every card
	if theme == null:
		theme = Theme.new()
	theme.set_constant("line_spacing", "Label", int(1 * k))   # g31: the design-system font has normal line metrics
	theme.set_constant("line_spacing", "Button", 0)
	var folded := not _obj_open and not pad.visible
	obj_lbl.add_theme_font_size_override("font_size", int((11.5 if folded else 12.5) * k))
	var ow := minf(vw.x * (0.34 if pad.visible else 0.28), 330 * k)
	if folded:   # one slim line, only as wide as it needs
		var fnt := obj_lbl.get_theme_font("font")
		var tw := fnt.get_string_size(obj_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.5 * k)).x + 30 * k
		ow = clampf(tw, 120 * k, minf(vw.x * 0.42, 420 * k))
	obj_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF if folded else TextServer.AUTOWRAP_WORD_SMART
	obj_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if folded else TextServer.OVERRUN_NO_TRIMMING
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

## #17 (owner: "large instructions hang on my screen"): a new objective shows in full for a few seconds, then folds to
## one short line (its first sentence, no brackets). Tap the line to read it all again.
const OBJ_FULL_T := 7.0
var _obj_full := ""
var _obj_t := 0.0
var _obj_open := true
func set_objective(t: String) -> void:
	# walking: an open card sits where the objective is; #17: a centred report / briefing card is never covered by it
	obj.visible = t != "" and not (card_open() and (pad.visible or card.has_meta("center")))
	if t != _obj_full:
		_obj_full = t; _obj_t = OBJ_FULL_T; _obj_open = true
	_obj_show()

static func short_of(t: String) -> String:
	var x := t
	var p := x.find(" (")
	if p > 0:
		var q := x.find(")", p)
		x = x.substr(0, p) + (x.substr(q + 1) if q > p else "")
	for sep in [". ", " — ", ": "]:
		var i := x.find(sep)
		if i > 12:
			x = x.substr(0, i)
	return x.trim_suffix(".").strip_edges()

func _obj_show() -> void:
	var t := _obj_full
	if t == "":
		obj_lbl.text = ""
	elif _obj_open or pad.visible:
		obj_lbl.text = "▸ " + t
	else:
		obj_lbl.text = "▸ " + short_of(t) + ("  ⋯" if short_of(t) != t.trim_suffix(".") else "")
	_relayout()

func _obj_fold(dt: float) -> void:
	if _obj_open and _obj_t > 0.0:
		_obj_t -= dt
		if _obj_t <= 0.0:
			_obj_open = false; _obj_show()

func _obj_tap(ev: InputEvent) -> void:
	# #22: a phone sends the touch AND the mouse click made from it: act once per tap
	if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
		var now := Time.get_ticks_msec()
		if now - _obj_last < 350:
			return
		_obj_last = now
		_obj_open = true; _obj_t = OBJ_FULL_T; _obj_show()
		obj_pressed.emit()
var _obj_last := -1000

func walking(on: bool) -> void:
	pad.visible = on
	if not on:
		pad.release()
		if pmap_box:
			pmap_box.visible = false
	_relayout()

## a card at the left side: title, text or lines, buttons [[label, Callable], …]. One card at a time.
## chat #07 (owner: "menus lack contrast and clarity"): the kit look — bold title with an accent rule, white body text
## at a readable size, the box only as tall as its text, ONE gold primary button, Close / Back / Stop as quiet text
## buttons (left), the rest solid. Two buttons in a row: quiet left, the action right. A list: the first action is gold.
func show_card(title: String, body: String, buttons: Array, accent := GOLD, extra: Control = null) -> void:
	close_card()
	book_pages = []
	card = PanelContainer.new(); card.add_theme_stylebox_override("panel", _box(accent, 0.97))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var vw := size if size.x > 10 else Vector2(844, 390)
	var cw := minf(vw.x * (0.58 if buttons.size() > 10 or (extra != null and extra.has_meta("wide")) else (0.5 if buttons.size() > 4 else 0.42)), 640 * k)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(9 * k)); card.add_child(vb)
	vb.add_child(UI.kit_title(title, accent, k, 16.5))
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bl := Label.new(); bl.text = body; bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.add_theme_font_size_override("font_size", int(13.5 * k)); bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bl.add_theme_color_override("font_color", UI.K_TEXT); bl.add_theme_constant_override("line_spacing", int(0 * k))
	sc.add_child(bl); vb.add_child(sc)
	# the text box is as tall as its text (no empty black space), up to what the screen has room for
	var cap := minf(vw.y * (0.16 if buttons.size() > 8 else (0.36 if buttons.size() > 2 or extra != null else 0.56)), 240 * k)   # chat #06: 9–10 buttons (theory topics) need the room   # M7: 3–4 buttons too; M9: an extra (licence card) too
	var fnt := bl.get_theme_font("font")
	var fsz := int(13.5 * k)
	var lh := fnt.get_height(fsz) - 4 * k
	var est := fnt.get_multiline_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, cw - 40 * k, fsz)
	var need := (est.y / maxf(1.0, fnt.get_height(fsz))) * lh + lh * 0.6 if body != "" else 0.0
	sc.custom_minimum_size = Vector2(0, clampf(need, 0.0, cap))
	sc.visible = body != ""
	if extra:
		vb.add_child(extra)   # M7: e.g. the colour swatches at the key board
		if extra.has_meta("first"):   # chat #07: the answer boxes come before the explanation
			vb.move_child(extra, 1)
	var row: Container
	var grid := buttons.size() > 4
	var listed := buttons.size() > 2 and not grid
	if grid:   # M5: long lists (practice menus) in two columns so the card fits a phone screen
		var gr := GridContainer.new(); gr.columns = 3 if buttons.size() > 10 else 2   # chat #06: 12 theory topics
		gr.add_theme_constant_override("h_separation", int(6 * k)); gr.add_theme_constant_override("v_separation", int(6 * k))
		row = gr
	else:
		var bx: BoxContainer = VBoxContainer.new() if listed else HBoxContainer.new()   # many choices: one per line
		bx.alignment = BoxContainer.ALIGNMENT_END; bx.add_theme_constant_override("separation", int(7 * k))
		row = bx
	vb.add_child(row)
	# which button is the gold one: two in a row = the last action; a list = the first action; a grid = none
	var prim := -1
	if not grid:
		var acts: Array = []
		for i in buttons.size():
			if not UI.is_quiet(str(buttons[i][0])):
				acts.append(i)
		if not acts.is_empty():
			prim = acts[0] if listed else acts[-1]
	var order: Array = range(buttons.size())
	if not grid:   # a list: Close / Back at the end; a row: quiet left, actions right
		var qi: Array = []; var ai: Array = []
		for i in buttons.size():
			(qi if UI.is_quiet(str(buttons[i][0])) else ai).append(i)
		order = ai + qi if listed else qi + ai
	for i in order:
		var b: Array = buttons[i]
		var bt := Button.new(); bt.text = str(b[0])
		var role := "primary" if i == prim else ("quiet" if UI.is_quiet(str(b[0])) else "secondary")
		UI.kit_btn(bt, role, k, 13.5 if not grid else 13.0)
		if row is GridContainer:
			bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bt.clip_text = true
			bt.custom_minimum_size.y = 36 * k
		elif listed:
			bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			bt.custom_minimum_size.x = maxf(bt.custom_minimum_size.x, (110.0 if role == "primary" else 80.0) * k)
		var cb: Callable = b[1]
		bt.pressed.connect(func():
			close_card()
			if cb.is_valid(): cb.call())
		row.add_child(bt)
	add_child(card)
	move_child(card, get_child_count() - 2)   # under the fade
	card.custom_minimum_size = Vector2(cw, 0)
	_place_card()
	if pad.visible:
		obj.visible = false   # walking: the card sits where the objective line is
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.18)

## #17 (owner: "the mission brief and report card are stupid — one line at a time, how much scrolling? make it organised
## and presentable"): a wide card that shows EVERYTHING at once, no scrolling. spec:
##   eyebrow (small caps line), title, accent,
##   text (the task, for a briefing)  and / or  rows [[icon, text, colour], …] (a result checklist),
##   stats [[label, value, colour], …] (tiles on the right), quote (the mentor's line), buttons [[label, Callable], …]
## The type shrinks until the card fits the screen. Shown in the middle: you are parked when it comes.
func show_report(spec: Dictionary) -> void:
	close_card()
	book_pages = []
	var accent: Color = spec.get("accent", GOLD)
	var vw := size if size.x > 10 else Vector2(844, 390)
	var cw := minf(vw.x * 0.7, 780 * k)
	var maxh := vw.y - 20 * k
	var fs := float(spec.get("_fs", 14.0))
	var built := _report_body(spec, accent, cw, fs)
	card = PanelContainer.new(); card.add_theme_stylebox_override("panel", _box(accent, 0.98))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.set_meta("center", true)
	card.add_child(built)
	add_child(card)
	move_child(card, get_child_count() - 2)
	card.custom_minimum_size = Vector2(cw, 0)
	_place_card()
	obj.visible = false
	card.modulate.a = 0.0
	# wrapped text only knows its height once laid out: measure a frame later and, if it is taller than the screen,
	# build it again with smaller type (down to 10.5)
	var c0 := card
	get_tree().process_frame.connect(func():
		await get_tree().process_frame
		if not is_instance_valid(c0) or c0 != card:
			return
		var h := c0.get_combined_minimum_size().y
		if h > maxh and fs > 10.6:
			var sp2 := spec.duplicate(); sp2["_fs"] = maxf(10.5, fs * clampf(sqrt(maxh / h), 0.7, 0.95))
			show_report(sp2)
		else:
			create_tween().tween_property(c0, "modulate:a", 1.0, 0.16), CONNECT_ONE_SHOT)

func _report_body(spec: Dictionary, accent: Color, cw: float, fs: float) -> Control:
	var inner := cw - 28 * k
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(10 * k))
	vb.custom_minimum_size.x = inner
	# head: eyebrow + title + accent rule
	var head := VBoxContainer.new(); head.add_theme_constant_override("separation", int(2 * k)); vb.add_child(head)
	if str(spec.get("eyebrow", "")) != "":
		var eb := Label.new(); eb.text = str(spec.eyebrow).to_upper()
		eb.add_theme_font_size_override("font_size", int(10.5 * k)); eb.add_theme_color_override("font_color", accent)
		eb.add_theme_font_override("font", UI.bold_font()); head.add_child(eb)
	var tl := Label.new(); tl.text = str(spec.get("title", "")); tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.add_theme_font_size_override("font_size", int((fs + 4.5) * k)); tl.add_theme_color_override("font_color", UI.K_TEXT)
	tl.add_theme_font_override("font", UI.bold_font()); tl.custom_minimum_size.x = inner; head.add_child(tl)
	var rule := ColorRect.new(); rule.color = accent; rule.custom_minimum_size = Vector2(46 * k, 3 * k); head.add_child(rule)
	# body: left = task / checklist, right = tiles + mentor
	var stats: Array = spec.get("stats", [])
	var quote := str(spec.get("quote", ""))
	var side := not stats.is_empty() or quote != ""
	var body := HBoxContainer.new(); body.add_theme_constant_override("separation", int(14 * k)); vb.add_child(body)
	var lw := inner * (0.56 if side else 1.0)
	var rw := inner - lw - 14 * k
	var left := VBoxContainer.new(); left.add_theme_constant_override("separation", int(5 * k)); left.custom_minimum_size.x = lw
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; body.add_child(left)
	var txt := str(spec.get("text", ""))
	if txt != "":
		for para in txt.split("\n\n", false):
			var l := Label.new(); l.text = para.strip_edges(); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override("font_size", int(fs * k)); l.add_theme_color_override("font_color", UI.K_TEXT)
			l.add_theme_constant_override("line_spacing", int(0 * k)); l.custom_minimum_size.x = lw
			left.add_child(l)
	for r in spec.get("rows", []):
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", int(7 * k)); left.add_child(row)
		var ic := Label.new(); ic.text = str(r[0]); ic.add_theme_font_size_override("font_size", int(fs * k))
		ic.add_theme_color_override("font_color", r[2]); ic.add_theme_font_override("font", UI.bold_font())
		ic.custom_minimum_size.x = 16 * k; ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(ic)
		var tx := Label.new(); tx.text = str(r[1]); tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tx.add_theme_font_size_override("font_size", int(fs * k)); tx.add_theme_color_override("font_color", UI.K_TEXT)
		tx.add_theme_constant_override("line_spacing", int(0 * k))
		tx.custom_minimum_size.x = lw - 23 * k; tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(tx)
	if side:
		var right := VBoxContainer.new(); right.add_theme_constant_override("separation", int(8 * k)); right.custom_minimum_size.x = rw
		body.add_child(right)
		if not stats.is_empty():
			var gr := GridContainer.new(); gr.columns = 2
			gr.add_theme_constant_override("h_separation", int(6 * k)); gr.add_theme_constant_override("v_separation", int(6 * k))
			right.add_child(gr)
			for st in stats:
				var tile := PanelContainer.new()
				tile.add_theme_stylebox_override("panel", UI.kbox(UI.K_SURF, UI.K_LINE, 8 * k, 1.0 * k, 7 * k))
				tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var tv := VBoxContainer.new(); tv.add_theme_constant_override("separation", 0); tile.add_child(tv)
				var tlab := Label.new(); tlab.text = str(st[0]).to_upper(); tlab.add_theme_font_size_override("font_size", int(9.5 * k))
				tlab.add_theme_color_override("font_color", UI.K_MUTED); tv.add_child(tlab)
				var tval := Label.new(); tval.text = str(st[1]); tval.add_theme_font_size_override("font_size", int((fs + 2.0) * k))
				tval.add_theme_color_override("font_color", st[2] if st.size() > 2 else UI.K_TEXT); tval.add_theme_font_override("font", UI.bold_font())
				tv.add_child(tval)
				gr.add_child(tile)
		if quote != "":
			var qp := PanelContainer.new()
			var qs := UI.kbox(Color(0.05, 0.055, 0.05), Color(0, 0, 0, 0), 6 * k, 0.0, 9 * k)
			qs.border_width_left = int(3 * k); qs.border_color = GOLD
			qp.add_theme_stylebox_override("panel", qs); right.add_child(qp)
			var ql := Label.new(); ql.text = quote; ql.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ql.add_theme_font_size_override("font_size", int((fs - 1.0) * k)); ql.add_theme_color_override("font_color", Color(0.96, 0.9, 0.74))
			ql.add_theme_constant_override("line_spacing", int(0 * k)); ql.custom_minimum_size.x = rw - 24 * k
			qp.add_child(ql)
	# buttons: quiet left, actions right, the last action gold
	var buttons: Array = spec.get("buttons", [])
	var row2 := HBoxContainer.new(); row2.alignment = BoxContainer.ALIGNMENT_END; row2.add_theme_constant_override("separation", int(8 * k))
	vb.add_child(row2)
	var qi: Array = []; var ai: Array = []
	for i in buttons.size():
		(qi if UI.is_quiet(str(buttons[i][0])) else ai).append(i)
	for i in qi + ai:
		var bd: Array = buttons[i]
		var bt := Button.new(); bt.text = str(bd[0])
		var role := "primary" if (not ai.is_empty() and i == ai[-1]) else ("quiet" if UI.is_quiet(str(bd[0])) else "secondary")
		UI.kit_btn(bt, role, k, 13.5)
		bt.custom_minimum_size.x = maxf(bt.custom_minimum_size.x, (130.0 if role == "primary" else 90.0) * k)
		var cb: Callable = bd[1]
		bt.pressed.connect(func():
			close_card()
			if cb.is_valid(): cb.call())
		row2.add_child(bt)
	return vb

## chat #07: a practice answer — your answer (red edge) and the right one (green edge) as boxes, then why it is so
func show_answer(ok: bool, yours: String, right: String, why: String, pic: Control, buttons: Array) -> void:
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(6 * k))
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", int(10 * k)); vb.add_child(hb)
	if pic:
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hb.add_child(pic)
	var boxes := VBoxContainer.new(); boxes.add_theme_constant_override("separation", int(6 * k)); boxes.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(boxes)
	var ab := func(cap: String, txt: String, good: bool) -> void:
		var pc := PanelContainer.new()
		var c := UI.K_GOOD if good else UI.K_BAD
		var st := UI.kbox(Color(c.r * 0.14, c.g * 0.14, c.b * 0.14), c, 9 * k, 2 * k, 9 * k); pc.add_theme_stylebox_override("panel", st)
		var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0); pc.add_child(v)
		var l1 := Label.new(); l1.text = cap; l1.add_theme_font_size_override("font_size", int(10.5 * k)); l1.add_theme_color_override("font_color", c)
		l1.add_theme_font_override("font", UI.bold_font()); v.add_child(l1)
		var l2 := Label.new(); l2.text = txt; l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l2.add_theme_font_size_override("font_size", int(13.5 * k))
		l2.add_theme_color_override("font_color", UI.K_TEXT); l2.add_theme_font_override("font", UI.bold_font()); v.add_child(l2)
		boxes.add_child(pc)
	if not ok:
		ab.call("YOUR ANSWER  ✗", yours, false)
	ab.call("RIGHT ANSWER  ✓", right, true)
	vb.set_meta("first", true); vb.set_meta("wide", true)
	show_card("Right ✓" if ok else "Not quite", why, buttons, UI.K_GOOD if ok else Color(1.0, 0.72, 0.3), vb)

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
		b.add_theme_stylebox_override("focus", UI.focus_ring(14))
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
	var x := Button.new(); x.text = "Close"; UI.kit_btn(x, "quiet", k, 12.5); x.custom_minimum_size.y = 30 * k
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
	if not card_open():
		return
	var vw := size if size.x > 10 else Vector2(844, 390)
	card.reset_size()
	if not card.has_meta("settle"):   # chat #07: once more after layout (wrapped text is too tall before it knows its width)
		card.set_meta("settle", true)
		var c0 := card
		get_tree().process_frame.connect(func():
			if is_instance_valid(c0) and c0 == card:
				c0.set_meta("pass2", true)
				_place_card(), CONNECT_ONE_SHOT)
	# #22 (owner: "why do half the instructions hide beneath a scroller?"): once the text knows its width, its box grows
	# to the whole text; only when the screen really has no room left does it shrink back below (and scroll)
	if card.has_meta("pass2") and not card.has_meta("grown"):
		var gsc := _first_scroll(card)
		if gsc and gsc.get_child_count() > 0 and gsc.get_child(0) is Label:
			var lb: Label = gsc.get_child(0)
			if lb.get_line_count() > 0:
				card.set_meta("grown", true)
				var full := float(lb.get_line_count()) * (lb.get_line_height() + lb.get_theme_constant("line_spacing")) + 6 * k
				if full > float(gsc.get_meta("want", gsc.custom_minimum_size.y)):
					gsc.set_meta("want", full)
	# #22 (the mission list showed ONE mission in a tiny scroller): the first pass measures wrapped text before it knows
	# its width (far too tall) and squeezed the scroll box; every pass now starts again from the box's wanted height
	var wsc := _first_scroll(card)
	if wsc:
		if not wsc.has_meta("want"):
			wsc.set_meta("want", wsc.custom_minimum_size.y)
		elif absf(wsc.custom_minimum_size.y - float(wsc.get_meta("want"))) > 0.5:
			wsc.custom_minimum_size.y = float(wsc.get_meta("want"))
			card.reset_size()
	var h := card.get_combined_minimum_size().y
	# chat #08 (owner: "no hanging anywhere"): on a short screen a card with several buttons was taller than the screen and
	# its last button (often Close) hung off the bottom edge. The text box gives up height first, so every button stays on
	# screen; the text still scrolls.
	var over := h - (vw.y - 16 * k)
	if over > 0.5:
		var tsc := _first_scroll(card)
		if tsc:
			tsc.custom_minimum_size.y = maxf(34 * k, tsc.custom_minimum_size.y - over)
			card.reset_size()
			h = card.get_combined_minimum_size().y
	var cx := (vw.x - card.size.x) * 0.5 if card.has_meta("center") else 12 * k
	card.position = Vector2(cx, clampf((vw.y - h) * 0.5, 8 * k, maxf(8 * k, vw.y - h - 8 * k)) if h <= vw.y - 16 * k else vw.y - h - 8 * k)

static func _first_scroll(n: Node) -> ScrollContainer:
	for c in n.get_children():
		if c is ScrollContainer:
			return c
		var r := _first_scroll(c)
		if r:
			return r
	return null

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
	var x := Button.new(); x.text = "Close"; UI.kit_btn(x, "quiet", k, 12.5); x.custom_minimum_size.y = 30 * k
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
		b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
		b.add_theme_color_override("font_color", UI.K_TEXT)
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
## chat #07: kit look (progress bar, bold question, solid answer buttons with a gold letter); `pic` may be a texture
## (a sign) or a Control (a drawn road situation, SitPic: shown big, answers beside it); opts: "skip" (Callable, a
## Skip button), "clock" (msec start: a running clock, not enforced)
var _clock_lbl: Label = null
var _clock_from := 0
func show_quiz(title: String, question: String, pic, answers: Array, pick: Callable, quit: Callable, opts := {}) -> void:
	close_card()
	book_pages = []
	card = PanelContainer.new(); card.add_theme_stylebox_override("panel", _box(GOLD, 0.98))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var vw := size if size.x > 10 else Vector2(844, 390)
	var scene := pic is Control
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", int(7 * k)); card.add_child(vb)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", int(8 * k)); vb.add_child(top)
	var t := Label.new(); t.text = title; t.add_theme_font_size_override("font_size", int(14 * k)); t.add_theme_color_override("font_color", GOLD)
	t.add_theme_font_override("font", UI.bold_font())
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; top.add_child(t)
	_clock_lbl = null
	if opts.has("clock"):
		_clock_from = int(opts.clock)
		_clock_lbl = Label.new(); _clock_lbl.add_theme_font_size_override("font_size", int(13 * k)); _clock_lbl.add_theme_color_override("font_color", UI.K_MUTED)
		_clock_lbl.add_theme_font_override("font", UI.bold_font()); _clock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(_clock_lbl); _tick_clock()
	if opts.has("skip"):
		var sk := Button.new(); sk.text = "Skip ›"; UI.kit_btn(sk, "secondary", k, 12); sk.custom_minimum_size.y = 30 * k
		var skc: Callable = opts.skip
		sk.pressed.connect(func():
			close_card()
			skc.call())
		top.add_child(sk)
	var x := Button.new(); x.text = "Stop"; UI.kit_btn(x, "quiet", k, 12.5); x.custom_minimum_size.y = 30 * k
	x.pressed.connect(func():
		close_card()
		if quit.is_valid(): quit.call())
	top.add_child(x)
	# progress: "… 3 / 20" in the title
	var rx := RegEx.create_from_string("(\\d+) / (\\d+)")
	var m := rx.search(title)
	if m:
		var frac := clampf(float(m.get_string(1)) / maxf(1.0, float(m.get_string(2))), 0.0, 1.0)
		var bar := Control.new(); bar.custom_minimum_size = Vector2(0, maxf(3.0, 3 * k)); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.draw.connect(func():
			bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(1, 1, 1, 0.12))
			bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * frac, bar.size.y)), GOLD))
		vb.add_child(bar)
	var body := HBoxContainer.new(); body.add_theme_constant_override("separation", int(12 * k)); vb.add_child(body)
	var right := VBoxContainer.new(); right.add_theme_constant_override("separation", int(6 * k)); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var qrow := HBoxContainer.new(); qrow.add_theme_constant_override("separation", int(10 * k))
	if scene:
		var pc: Control = pic
		pc.custom_minimum_size = Vector2(minf(vw.x * 0.3, 270 * k), minf(vw.x * 0.3, 270 * k) * 0.72)
		pc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		body.add_child(pc)
	elif pic is Texture2D:
		var tr := TextureRect.new(); tr.texture = pic; tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; tr.custom_minimum_size = Vector2(70 * k, 70 * k)
		qrow.add_child(tr)
	body.add_child(right)
	right.add_child(qrow)
	var ql := Label.new(); ql.text = question; ql.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ql.add_theme_font_size_override("font_size", int(14.5 * k)); ql.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ql.add_theme_color_override("font_color", UI.K_TEXT); ql.add_theme_font_override("font", UI.bold_font())
	ql.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	qrow.add_child(ql)
	for i in answers.size():
		var b := Button.new()
		b.text = "%s    %s" % [["A", "B", "C", "D", "E"][mini(i, 4)], str(answers[i])]
		UI.kit_btn(b, "choice", k, 13)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.y = 36 * k
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ii := i
		b.pressed.connect(func():
			close_card()
			pick.call(ii))
		right.add_child(b)
	add_child(card)
	move_child(card, get_child_count() - 2)
	card.custom_minimum_size = Vector2(minf(vw.x * (0.7 if scene else 0.54), (680 if scene else 520) * k), 0)
	_place_card()
	if pad.visible:
		obj.visible = false
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.14)

func _tick_clock() -> void:
	if _clock_lbl and is_instance_valid(_clock_lbl):
		var sec := maxi(0, int((Time.get_ticks_msec() - _clock_from) / 1000))
		_clock_lbl.text = "⏱ %d:%02d" % [sec / 60, sec % 60]

func _process(dt: float) -> void:
	if _clock_lbl and is_instance_valid(_clock_lbl) and Engine.get_process_frames() % 15 == 0:
		_tick_clock()
	_obj_fold(dt)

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
