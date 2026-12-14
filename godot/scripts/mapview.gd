class_name MapView
extends Control
## Full-screen map (web v0.36 #mapPanel): every road (incl. the Desert Highway), street names, place icons (stars =
## Al-Habib Press + the palace, listed first), your car, the GPS route. Drag to move, +/− to zoom, tap a place or any
## street -> "Go here".

signal go(tgt: Dictionary, label: String)
signal closed()
signal clear_route()

var net: Net
var route: Route
var places: Array = []
var car := Vector2.ZERO
var car_a := 0.0
var route_pts: Array = []
var center := Vector2.ZERO     # map coords at the screen centre
var scale_k := 0.35            # pixels per metre
var sel := {}                  # {t, label}
var _drag := {}
var info: PanelContainer
var info_lbl := Label.new()
var list: VBoxContainer
var font: Font

func setup(n: Net, r: Route) -> void:
	net = n; route = r
	places = r.places()
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var side := PanelContainer.new(); var st := StyleBoxFlat.new(); st.bg_color = Color(0.05, 0.07, 0.06, 0.92); st.set_content_margin_all(8)
	side.add_theme_stylebox_override("panel", st); side.set_anchors_preset(Control.PRESET_RIGHT_WIDE); side.custom_minimum_size = Vector2(270, 0)
	side.offset_left = -270
	add_child(side)
	var sv := VBoxContainer.new(); sv.add_theme_constant_override("separation", 6); side.add_child(sv)
	var top := HBoxContainer.new(); sv.add_child(top)
	for pr in [["✕ Close", "close"], ["+", "in"], ["−", "out"], ["Me", "me"]]:
		var b := Button.new(); b.text = pr[0]; var k: String = pr[1]; b.custom_minimum_size = Vector2(44 if k != "close" else 90, 40)
		b.pressed.connect(func(): _btn(k)); top.add_child(b)
	if net.credit != "":   # ODbL: the map data credit, always visible on the map
		var cr := Label.new(); cr.text = net.credit; cr.add_theme_font_size_override("font_size", 11); cr.modulate = Color(1, 1, 1, 0.6)
		cr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; cr.custom_minimum_size = Vector2(250, 0); sv.add_child(cr)
	var cl := Button.new(); cl.text = "Clear the GPS route"; cl.pressed.connect(func(): clear_route.emit(); queue_redraw()); sv.add_child(cl)
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sv.add_child(sc)
	list = VBoxContainer.new(); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(list)
	for p in places:
		var b2 := Button.new(); b2.text = ("★ " if p.get("star", false) else "") + str(p.name); b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.clip_text = true; b2.custom_minimum_size = Vector2(250, 38)
		var pp: Dictionary = p
		b2.pressed.connect(func(): _select({"t": pp.t, "label": pp.name}); center = route.spot_pos(pp.t); queue_redraw())
		list.add_child(b2)
	info = PanelContainer.new(); var ist := StyleBoxFlat.new(); ist.bg_color = Color(0.0, 0.42, 0.2, 0.95); ist.set_corner_radius_all(10); ist.set_content_margin_all(10)
	info.add_theme_stylebox_override("panel", ist); info.visible = false
	var ih := HBoxContainer.new(); ih.add_theme_constant_override("separation", 10); info.add_child(ih)
	info_lbl.custom_minimum_size = Vector2(260, 0); info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; ih.add_child(info_lbl)
	var gb := Button.new(); gb.text = "Go here"; gb.custom_minimum_size = Vector2(110, 44); gb.pressed.connect(func():
		if not sel.is_empty():
			go.emit(sel.t, sel.label))
	ih.add_child(gb)
	add_child(info)

func open_at(p: Vector2, a: float, rp: Array) -> void:
	car = p; car_a = a; route_pts = rp; center = p
	visible = true; queue_redraw()

func _btn(k: String) -> void:
	match k:
		"close": visible = false; closed.emit()
		"in": scale_k = minf(scale_k * 1.5, 3.0)
		"out": scale_k = maxf(scale_k / 1.5, 0.02)
		"me": center = car
	queue_redraw()

func to_screen(p: Vector2) -> Vector2:
	var mid := Vector2((size.x - 270.0) / 2.0, size.y / 2.0)
	return mid + Vector2(p.x - center.x, -(p.y - center.y)) * scale_k

func to_map(s: Vector2) -> Vector2:
	var mid := Vector2((size.x - 270.0) / 2.0, size.y / 2.0)
	var d := (s - mid) / scale_k
	return center + Vector2(d.x, -d.y)

func _select(s: Dictionary) -> void:
	sel = s
	info.visible = true
	var addr := Route.addr_of(s.t)
	info_lbl.text = s.label + ("" if s.label == addr else "\n" + addr)
	info.position = Vector2(12, size.y - 90)

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch or (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT):
		if ev.pressed:
			_drag = {"p": ev.position, "c": center, "moved": false}
		else:
			if not _drag.is_empty() and not _drag.moved:
				_tap(ev.position)
			_drag = {}
	elif (ev is InputEventScreenDrag or ev is InputEventMouseMotion) and not _drag.is_empty():
		var dd: Vector2 = ev.position - _drag.p
		if dd.length() > 8.0:
			_drag.moved = true
		center = _drag.c + Vector2(-dd.x, dd.y) / scale_k
		queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and (ev.button_index == MOUSE_BUTTON_WHEEL_UP or ev.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_btn("in" if ev.button_index == MOUSE_BUTTON_WHEEL_UP else "out")
	accept_event()

func _tap(sp: Vector2) -> void:
	for p in places:
		if to_screen(route.spot_pos(p.t)).distance_to(sp) < 22.0:
			_select({"t": p.t, "label": p.name}); queue_redraw(); return
	var m := to_map(sp)
	var ne := net.nearest_edge(m.x, m.y, 40.0 / scale_k)
	if ne.is_empty() or ne.e.get("private", false):
		return
	var e: Dictionary = ne.e
	var dir: int = 1 if ne.d > 0 else -1
	if e.oneway != 0:
		dir = e.oneway
	var t := {"e": e, "dir": dir, "s": clampf(ne.s, 3.0, float(e.len) - 3.0)}
	_select({"t": t, "label": Route.addr_of(t)})
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.86, 0.8, 0.68))
	# H1: ground roads first, then the expressway and its ramps on top (bridges cross over the roads under them)
	var ord: Array = net.edges.filter(func(e): return not (Net.fwy(e.type) or e.type == "ramp"))
	ord.append_array(net.edges.filter(func(e): return e.type == "ramp"))
	ord.append_array(net.edges.filter(func(e): return Net.fwy(e.type)))
	for e in ord:
		var w := maxf(2.0, float(e.hw) * 2.0 * scale_k)
		var col := Color(1, 1, 1) if Net.urban(e.type) else Color(0.98, 0.9, 0.6)
		if Net.fwy(e.type) or e.type == "ramp":
			col = Color(1.0, 0.75, 0.35)
		var pl := PackedVector2Array()
		for k in e.knots:
			pl.append(to_screen(Net.at(e, k)))
		draw_polyline(pl, Color(0.55, 0.52, 0.48), w + 2.0)
		draw_polyline(pl, col, w)
	for n in net.nodes:
		if n.kind == "ring":
			draw_circle(to_screen(Vector2(n.x, n.y)), maxf(3.0, Net.RING.Ro * scale_k), Color(1, 1, 1))
	for i in range(1, route_pts.size()):
		draw_line(to_screen(route_pts[i - 1]), to_screen(route_pts[i]), Color(0.1, 0.65, 0.3), 5.0)
	# g9 (owner: map labels ran over each other): place names first (stars first), each tried right / left / above /
	# below its dot and left out when every spot is taken; street names only where they hit no place name
	var taken: Array = []
	var order: Array = places.duplicate()
	order.sort_custom(func(p, q): return bool(p.get("star", false)) and not bool(q.get("star", false)))
	var labels: Array = []
	for p in order:
		var sp := to_screen(route.spot_pos(p.t))
		var rad := 9.0 if bool(p.get("star", false)) else 6.5
		taken.append(Rect2(sp - Vector2(rad, rad), Vector2(rad, rad) * 2.0))
	for p in order:
		var sp := to_screen(route.spot_pos(p.t))
		var star: bool = p.get("star", false)
		if not (scale_k > 0.15 or star):
			continue
		var nm := str(p.name)
		var sz := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		var hh := 15.0
		for o in [Vector2(11, -hh / 2), Vector2(-11 - sz.x, -hh / 2), Vector2(-sz.x / 2, -hh - 9), Vector2(-sz.x / 2, 9)]:
			var rr := Rect2(sp + o, Vector2(sz.x, hh))
			var free := true
			for t in taken:
				if t.intersects(rr):
					free = false; break
			if free:
				taken.append(rr); labels.append([rr, nm]); break
	if scale_k > 0.25:
		var seen := {}
		for e in net.edges:
			var nm: String = str(e.name)
			if nm == "" or seen.has(nm) or float(e.len) * scale_k < 140.0:
				continue
			var mid := to_screen(Net.at(e, float(e.len) / 2.0))
			var w2 := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var rr := Rect2(mid + Vector2(-w2 / 2, -18), Vector2(w2, 15))
			var free := true
			for t in taken:
				if t.intersects(rr):
					free = false; break
			if not free:
				continue
			seen[nm] = true; taken.append(rr)
			draw_string_outline(font, mid + Vector2(-w2 / 2, -6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(1, 1, 1, 0.9))
			draw_string(font, mid + Vector2(-w2 / 2, -6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.2, 0.2, 0.25))
	for p in places:
		var sp := to_screen(route.spot_pos(p.t))
		var star: bool = p.get("star", false)
		draw_circle(sp, 9.0 if star else 6.5, Color(0.95, 0.72, 0.1) if star else Color(0.15, 0.45, 0.8))
		draw_arc(sp, 9.0 if star else 6.5, 0, TAU, 16, Color.WHITE, 2.0)
	for lb in labels:
		var at: Vector2 = (lb[0] as Rect2).position + Vector2(0, 12)
		draw_string_outline(font, at, lb[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(1, 1, 1, 0.9))
		draw_string(font, at, lb[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.1, 0.1, 0.1))
	if not sel.is_empty():
		draw_circle(to_screen(route.spot_pos(sel.t)), 11.0, Color(0.1, 0.75, 0.35, 0.6))
	var cp := to_screen(car)
	var f := Vector2(sin(car_a), -cos(car_a))
	var r := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([cp + f * 11.0, cp - f * 7.0 + r * 7.0, cp - f * 7.0 - r * 7.0]), Color(0.85, 0.1, 0.1))
