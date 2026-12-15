extends Control
class_name SitPic
## chat #07: the theory test's SITUATION PICTURES (the real Saudi computer test shows road scenes as well as signs).
## Each scene is drawn in code (no image files): a top view, north up, traffic keeps right, YOU = the blue car, white /
## grey = other cars, gold arrows = where a car goes. Design space 300 x 216, scaled to the control's size.
## Keys = js/theory.js `pic`.

const W := 300.0
const H := 216.0
const SAND := Color(0.80, 0.72, 0.56)
const GRASS := Color(0.36, 0.55, 0.32)
const ASPH := Color(0.22, 0.235, 0.255)
const LINE := Color(0.96, 0.96, 0.94)
const YEL := Color(1.0, 0.8, 0.12)
const YOU := Color(0.16, 0.48, 0.98)
const CAR := Color(0.95, 0.95, 0.95)
const CAR2 := Color(0.62, 0.64, 0.68)
const ARROW := Color(1.0, 0.78, 0.2)
const RED := Color(0.92, 0.18, 0.15)

var key := ""
var _s := 1.0

static func has_pic(k: String) -> bool:
	return k in ["rbt_enter", "rbt_exit", "cross_unmarked", "t_give", "left_oncoming", "overtake_solid", "overtake_dashed",
		"lane_arrows", "box_junction", "school_bus", "ambulance", "park_spots", "xway_merge", "xway_exit", "rail",
		"uturn_bridge", "zebra_stopped", "stop_line", "follow_gap", "turn_ped"]

static func make(k: String) -> SitPic:
	var p := SitPic.new(); p.key = k; p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.clip_contents = true   # long road lines stop at the frame
	p.resized.connect(p.queue_redraw)
	return p

func _draw() -> void:
	_s = minf(size.x / W, size.y / H)
	var off := (size - Vector2(W, H) * _s) * 0.5
	draw_set_transform(off, 0.0, Vector2(_s, _s))
	draw_rect(Rect2(0, 0, W, H), SAND)
	if has_method("_p_" + key):
		call("_p_" + key)
	draw_set_transform(off, 0.0, Vector2(_s, _s))
	# frame
	draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, 0.5), false, 1.5)

# ---------------------------------------------------------------- helpers (design space)
func _T(p := Vector2.ZERO, a := 0.0) -> void:
	var off := (size - Vector2(W, H) * _s) * 0.5
	draw_set_transform(off + p * _s, a, Vector2(_s, _s))

func road_v(x: float, w: float, y0 := 0.0, y1 := H) -> void:
	draw_rect(Rect2(x - w * 0.5, y0, w, y1 - y0), ASPH)

func road_h(y: float, w: float, x0 := 0.0, x1 := W) -> void:
	draw_rect(Rect2(x0, y - w * 0.5, x1 - x0, w), ASPH)

func dash(a: Vector2, b: Vector2, col := LINE, wd := 1.6, on := 8.0, gap := 7.0) -> void:
	var d := b - a; var L := d.length(); var u := d / maxf(L, 0.001)
	var t := 0.0
	while t < L:
		draw_line(a + u * t, a + u * minf(t + on, L), col, wd)
		t += on + gap

func solid(a: Vector2, b: Vector2, col := LINE, wd := 1.8) -> void:
	draw_line(a, b, col, wd)

## a car: centre p, heading a (0 = pointing up / north, clockwise), colour, label under it
func car(p: Vector2, a: float, col: Color, lbl := "", long := 26.0, wide := 14.0) -> void:
	_T(p, a)
	draw_rect(Rect2(-wide * 0.5 + 1, -long * 0.5 + 2, wide, long), Color(0, 0, 0, 0.3))   # shadow
	_rrect(Rect2(-wide * 0.5, -long * 0.5, wide, long), 3.5, col)
	_rrect(Rect2(-wide * 0.5 + 2, -long * 0.5 + 5, wide - 4, 6), 1.5, Color(0.1, 0.14, 0.2))     # windscreen
	_rrect(Rect2(-wide * 0.5 + 2.5, long * 0.5 - 6, wide - 5, 3.5), 1.0, Color(0.1, 0.14, 0.2))   # rear window
	draw_rect(Rect2(-wide * 0.5, -long * 0.5, wide, long), Color(0, 0, 0, 0.55), false, 1.0)
	_T()
	if lbl != "":
		_pill(p + Vector2(0, long * 0.5 + 10).rotated(a), lbl, col)

## a label as a solid pill (readable on any background)
func _pill(c: Vector2, t: String, col: Color) -> void:
	var f := ThemeDB.fallback_font
	var fs := 11
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 8
	_rrect(Rect2(c.x - w * 0.5, c.y - 7, w, 14), 4, col.darkened(0.15))
	draw_string(f, Vector2(c.x - w * 0.5 + 4, c.y + 4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

func _rrect(r: Rect2, rad: float, col: Color) -> void:
	var sb := StyleBoxFlat.new(); sb.bg_color = col; sb.set_corner_radius_all(int(maxf(1.0, rad)))
	draw_style_box(sb, r)

func _text(c: Vector2, t: String, col := Color.WHITE, fs := 10.0, outline := true) -> void:
	var f := ThemeDB.fallback_font
	fs = roundf(fs * 1.2)
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs)).x
	if outline:   # a dark tag behind the words (outlined text blurred at phone size)
		_rrect(Rect2(c.x - w * 0.5 - 3, c.y - fs * 0.6, w + 6, fs * 1.2), 3, Color(0, 0, 0, 0.72))
	draw_string(f, c + Vector2(-w * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs), col)

## a path arrow through points, with a head at the end
func arrow(pts: PackedVector2Array, col := ARROW, wd := 3.0) -> void:
	draw_polyline(pts, Color(0, 0, 0, 0.45), wd + 2.0, true)
	draw_polyline(pts, col, wd, true)
	var e := pts[pts.size() - 1]; var d := (e - pts[pts.size() - 2]).normalized(); var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([e + d * 7, e - d * 3 + n * 6, e - d * 3 - n * 6]), col)

func arc_pts(c: Vector2, r: float, a0: float, a1: float, n := 20) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out

func zebra(r: Rect2, vertical_bars := true) -> void:
	if vertical_bars:
		var x := r.position.x + 2
		while x < r.end.x - 2:
			draw_rect(Rect2(x, r.position.y, 4, r.size.y), LINE); x += 8
	else:
		var y := r.position.y + 2
		while y < r.end.y - 2:
			draw_rect(Rect2(r.position.x, y, r.size.x, 4), LINE); y += 8

func give_way_line(a: Vector2, b: Vector2) -> void:
	dash(a, b, LINE, 2.2, 4, 3)

func light(p: Vector2, which: String) -> void:
	_rrect(Rect2(p.x - 5, p.y - 14, 10, 28), 2, Color(0.08, 0.08, 0.08))
	for i in 3:
		var c: Color = [Color(0.9, 0.15, 0.1), Color(1, 0.75, 0.1), Color(0.2, 0.9, 0.35)][i]
		var on: bool = ["red", "amber", "green"][i] == which
		draw_circle(p + Vector2(0, -9 + 9 * i), 3.4, c if on else Color(c, 0.18))

func tri_sign(p: Vector2, r := 9.0) -> void:   # give-way triangle (point down)
	var pts := PackedVector2Array([p + Vector2(-r, -r * 0.7), p + Vector2(r, -r * 0.7), p + Vector2(0, r * 0.9)])
	draw_colored_polygon(pts, RED)
	var q := PackedVector2Array([p + Vector2(-r * 0.55, -r * 0.42), p + Vector2(r * 0.55, -r * 0.42), p + Vector2(0, r * 0.45)])
	draw_colored_polygon(q, Color.WHITE)

func stop_sign(p: Vector2, r := 10.0) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := PI / 8 + i * PI / 4
		pts.append(p + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, RED)
	_text(p, "STOP", Color.WHITE, 6.5, false)

## a plain crossroads: vertical + horizontal two-lane roads through the centre
func crossroads(c := Vector2(150, 108), w := 46.0, lines := true) -> void:
	road_v(c.x, w); road_h(c.y, w)
	if lines:
		dash(Vector2(c.x, 0), Vector2(c.x, c.y - w * 0.5)); dash(Vector2(c.x, c.y + w * 0.5), Vector2(c.x, H))
		dash(Vector2(0, c.y), Vector2(c.x - w * 0.5, c.y)); dash(Vector2(c.x + w * 0.5, c.y), Vector2(W, c.y))

func roundabout(c := Vector2(150, 108), ro := 66.0, ri := 30.0) -> void:
	road_v(c.x, 44); road_h(c.y, 44)
	draw_circle(c, ro, ASPH)
	draw_circle(c, ri, GRASS)
	draw_arc(c, ri, 0, TAU, 40, LINE, 1.5)
	for a in [0.0, PI * 0.5, PI, PI * 1.5]:   # give-way lines at each entry (the right half of each arm)
		var d := Vector2(cos(a), sin(a)); var n := Vector2(-d.y, d.x)
		var e := c + d * (ro + 1)
		give_way_line(e, e - n * 21)
		dash(c + d * (ro + 2), c + d * 160)

# ---------------------------------------------------------------- the scenes
func _p_rbt_enter() -> void:
	roundabout()
	var c := Vector2(150, 108)
	var th := deg_to_rad(150.0)
	car(c + Vector2(cos(th), sin(th)) * 48, th, CAR)
	arrow(arc_pts(c, 48, deg_to_rad(165), deg_to_rad(110), 12))
	car(Vector2(161, 192), 0.0, YOU, "YOU")

func _p_rbt_exit() -> void:
	roundabout()
	var c := Vector2(150, 108)
	car(Vector2(161, 186), 0.0, YOU, "YOU")
	var pts := PackedVector2Array([Vector2(161, 172)])
	pts.append_array(arc_pts(c, 48, deg_to_rad(80), deg_to_rad(-178), 26))
	pts.append(Vector2(20, 97))
	arrow(pts)
	_badge(Vector2(272, 94), "1"); _badge(Vector2(138, 14), "2"); _badge(Vector2(28, 124), "3")

func _badge(p: Vector2, t: String) -> void:
	draw_circle(p, 8, Color(0, 0, 0, 0.75)); draw_arc(p, 8, 0, TAU, 20, ARROW, 1.5)
	_text(p, t, ARROW, 10, false)

func _p_cross_unmarked() -> void:
	crossroads(Vector2(150, 108), 46.0, false)
	car(Vector2(161, 168), 0.0, YOU, "YOU")
	car(Vector2(212, 97), -PI * 0.5, CAR)
	arrow(PackedVector2Array([Vector2(161, 150), Vector2(161, 40)]), Color(YOU.lightened(0.3), 0.9), 2.5)
	arrow(PackedVector2Array([Vector2(196, 97), Vector2(90, 97)]))

func _p_t_give() -> void:
	road_h(52, 50); road_v(150, 44, 52, H)
	dash(Vector2(0, 52), Vector2(W, 52))
	give_way_line(Vector2(150, 78), Vector2(172, 78))
	solid(Vector2(150, 78), Vector2(150, H))
	draw_colored_polygon(PackedVector2Array([Vector2(155, 92), Vector2(167, 92), Vector2(161, 104)]), LINE)   # the painted triangle
	tri_sign(Vector2(186, 92))
	car(Vector2(161, 122), 0.0, YOU, "YOU")
	arrow(PackedVector2Array([Vector2(161, 106), Vector2(161, 80), Vector2(172, 66), Vector2(200, 64)]), Color(YOU.lightened(0.3), 0.9), 2.5)
	car(Vector2(70, 64), PI * 0.5, CAR)
	arrow(PackedVector2Array([Vector2(86, 64), Vector2(140, 64)]))

func _p_left_oncoming() -> void:
	crossroads()
	light(Vector2(186, 150), "green")
	car(Vector2(161, 172), 0.0, YOU, "YOU")
	arrow(PackedVector2Array([Vector2(161, 155), Vector2(160, 118), Vector2(146, 100), Vector2(90, 97)]), Color(YOU.lightened(0.3), 0.9), 2.5)
	car(Vector2(139, 40), PI, CAR)
	arrow(PackedVector2Array([Vector2(139, 56), Vector2(139, 170)]))

func _p_overtake_solid() -> void:
	road_v(150, 56)
	solid(Vector2(150, 0), Vector2(150, H), LINE, 2.2)
	solid(Vector2(123, 0), Vector2(123, H), Color(LINE, 0.6), 1.2); solid(Vector2(177, 0), Vector2(177, H), Color(LINE, 0.6), 1.2)
	car(Vector2(164, 92), 0.0, Color(0.85, 0.5, 0.15), "", 46, 17)   # the lorry
	car(Vector2(164, 162), 0.0, YOU, "YOU")
	car(Vector2(136, 24), PI, CAR)
	_text(Vector2(214, 108), "solid line", LINE, 9)

func _p_overtake_dashed() -> void:
	road_v(150, 56)
	dash(Vector2(150, 0), Vector2(150, H), LINE, 2.0, 10, 9)
	solid(Vector2(123, 0), Vector2(123, H), Color(LINE, 0.6), 1.2); solid(Vector2(177, 0), Vector2(177, H), Color(LINE, 0.6), 1.2)
	car(Vector2(164, 96), 0.0, CAR2)
	car(Vector2(164, 166), 0.0, YOU, "YOU")
	arrow(PackedVector2Array([Vector2(164, 148), Vector2(137, 120), Vector2(137, 72), Vector2(164, 44)]), Color(YOU.lightened(0.3), 0.9), 2.5)
	_text(Vector2(214, 108), "broken line", LINE, 9)

func _p_lane_arrows() -> void:
	road_h(36, 44)
	road_v(150, 96, 36, H)
	solid(Vector2(102, 58), Vector2(102, H)); solid(Vector2(198, 58), Vector2(198, H))
	solid(Vector2(134, 58), Vector2(134, 140)); solid(Vector2(166, 58), Vector2(166, 140))
	dash(Vector2(134, 140), Vector2(134, H)); dash(Vector2(166, 140), Vector2(166, H))
	solid(Vector2(102, 58), Vector2(198, 58), LINE, 2.5)
	_lane_arrow(Vector2(118, 100), -1); _lane_arrow(Vector2(150, 100), 0); _lane_arrow(Vector2(182, 100), 1)
	car(Vector2(150, 182), 0.0, YOU, "YOU")
	_text(Vector2(250, 120), "you turn right ›", ARROW, 9)

func _lane_arrow(p: Vector2, turn: int) -> void:
	draw_line(p + Vector2(0, 16), p + Vector2(0, -2), LINE, 3)
	if turn == 0:
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -14), p + Vector2(-6, -3), p + Vector2(6, -3)]), LINE)
	else:
		var d := float(turn)
		draw_line(p + Vector2(0, -2), p + Vector2(7 * d, -8), LINE, 3)
		draw_colored_polygon(PackedVector2Array([p + Vector2(13 * d, -13), p + Vector2(4 * d, -14), p + Vector2(10 * d, -4)]), LINE)

func _p_box_junction() -> void:
	crossroads(Vector2(150, 108), 46.0, false)
	var r := Rect2(127, 85, 46, 46)
	draw_rect(r, YEL, false, 2.2)
	for i in range(-4, 5):
		var o := i * 11.5
		draw_line(Vector2(r.position.x + maxf(0, o), r.position.y + maxf(0, -o)), Vector2(r.end.x - maxf(0, -o), r.end.y - maxf(0, o)), YEL, 1.4)
		draw_line(Vector2(r.end.x - maxf(0, o), r.position.y + maxf(0, -o)), Vector2(r.position.x + maxf(0, -o), r.end.y - maxf(0, o)), YEL, 1.4)
	for y in [70.0, 40.0, 10.0]:
		car(Vector2(161, y), 0.0, CAR2)
	light(Vector2(190, 150), "green")
	car(Vector2(161, 160), 0.0, YOU, "YOU")

func _p_school_bus() -> void:
	road_v(150, 56)
	dash(Vector2(150, 0), Vector2(150, H))
	car(Vector2(164, 80), 0.0, YEL, "", 58, 19)
	stop_sign(Vector2(144, 70), 7)
	_text(Vector2(100, 70), "stop arm out", Color.WHITE, 8)
	draw_rect(Rect2(178, 0, 40, H), Color(0.72, 0.7, 0.66))   # pavement
	for p in [Vector2(196, 66), Vector2(204, 80), Vector2(190, 92)]:
		draw_circle(p, 3.6, Color(0.95, 0.5, 0.2)); draw_circle(p + Vector2(0, -4.5), 2.4, Color(0.55, 0.35, 0.25))
	car(Vector2(164, 168), 0.0, YOU, "YOU")

func _p_ambulance() -> void:
	road_v(150, 80)
	dash(Vector2(150, 0), Vector2(150, H)); solid(Vector2(110, 0), Vector2(110, H), YEL); solid(Vector2(190, 0), Vector2(190, H))
	car(Vector2(130, 92), 0.0, YOU, "YOU")
	arrow(PackedVector2Array([Vector2(130, 76), Vector2(132, 60), Vector2(168, 30)]), Color(YOU.lightened(0.3), 0.9), 2.5)
	car(Vector2(130, 176), 0.0, Color.WHITE, "", 32, 16)
	draw_rect(Rect2(124, 168, 12, 3), RED); draw_rect(Rect2(128.5, 162, 3, 14), RED)
	draw_circle(Vector2(124, 162), 3, Color(0.3, 0.5, 1)); draw_circle(Vector2(136, 162), 3, RED)
	_text(Vector2(84, 190), "siren", RED, 9)

func _p_park_spots() -> void:
	road_h(70, 70)
	dash(Vector2(0, 70), Vector2(W, 70))
	draw_rect(Rect2(0, 105, W, 32), Color(0.66, 0.65, 0.62))   # pavement
	# A: hydrant
	draw_circle(Vector2(46, 112), 5, RED); _spot(Vector2(46, 92), "A")
	# B: zebra
	zebra(Rect2(88, 35, 30, 70), false)
	_spot(Vector2(103, 92), "B")
	# C: yellow and black kerb
	for i in 8:
		draw_rect(Rect2(150 + i * 8, 103, 8, 4), YEL if i % 2 == 0 else Color(0.08, 0.08, 0.08))
	_spot(Vector2(182, 92), "C")
	# D: a marked bay
	draw_rect(Rect2(226, 82, 44, 22), LINE, false, 1.6)
	_spot(Vector2(248, 92), "D")
	car(Vector2(40, 54), PI * 0.5, YOU, "")
	_pill(Vector2(40, 36), "YOU", YOU)
	_text(Vector2(150, 170), "Where may you park?", Color.WHITE, 10)

func _spot(p: Vector2, t: String) -> void:
	draw_circle(p, 9, Color(0, 0, 0, 0.72)); draw_arc(p, 9, 0, TAU, 20, ARROW, 1.6)
	_text(p, t, ARROW, 11, false)

func _p_xway_merge() -> void:
	draw_rect(Rect2(80, 0, 96, H), ASPH)
	solid(Vector2(84, 0), Vector2(84, H), YEL); solid(Vector2(172, 0), Vector2(172, 120))
	dash(Vector2(112, 0), Vector2(112, H)); dash(Vector2(144, 0), Vector2(144, H))
	draw_colored_polygon(PackedVector2Array([Vector2(172, 70), Vector2(204, 216), Vector2(240, 216), Vector2(176, 60)]), ASPH)
	dash(Vector2(172, 120), Vector2(172, 60), LINE, 1.6, 4, 3)
	for p in [Vector2(160, 40), Vector2(128, 110), Vector2(160, 150)]:
		car(p, 0.0, CAR2)
	car(Vector2(205, 176), -0.38, YOU, "YOU")
	arrow(PackedVector2Array([Vector2(199, 160), Vector2(183, 112), Vector2(161, 84)]), Color(YOU.lightened(0.3), 0.9), 2.5)

func _p_xway_exit() -> void:
	draw_rect(Rect2(70, 0, 96, H), ASPH)
	solid(Vector2(74, 0), Vector2(74, H), YEL); solid(Vector2(162, 150), Vector2(162, H)); solid(Vector2(162, 0), Vector2(162, 92))
	dash(Vector2(102, 0), Vector2(102, H)); dash(Vector2(134, 0), Vector2(134, H))
	draw_colored_polygon(PackedVector2Array([Vector2(162, 150), Vector2(162, 92), Vector2(214, 0), Vector2(250, 0), Vector2(190, 108), Vector2(176, 150)]), ASPH)
	dash(Vector2(162, 150), Vector2(162, 92), LINE, 2.0, 4, 3)
	# the gantry
	draw_rect(Rect2(64, 120, 172, 5), Color(0.5, 0.5, 0.52))
	_rrect(Rect2(124, 104, 74, 22), 3, Color(0.05, 0.4, 0.2))
	_text(Vector2(161, 116), "EXIT  500 m ↗", Color.WHITE, 9, false)
	car(Vector2(88, 182), 0.0, YOU, "YOU")
	car(Vector2(120, 150), 0.0, CAR2); car(Vector2(150, 60), 0.0, CAR2)

func _p_rail() -> void:
	road_v(150, 56)
	dash(Vector2(150, 0), Vector2(150, 60)); dash(Vector2(150, 150), Vector2(150, H))
	for y in [84.0, 104.0]:
		draw_rect(Rect2(0, y - 2, W, 4), Color(0.45, 0.42, 0.4))
	for x in range(0, 300, 12):
		draw_rect(Rect2(x, 78, 4, 32), Color(0.4, 0.3, 0.22))
	for y in [84.0, 104.0]:
		draw_rect(Rect2(0, y - 1.5, W, 3), Color(0.75, 0.75, 0.78))
	solid(Vector2(150, 140), Vector2(178, 140), LINE, 3)
	# barrier coming down (red / white)
	for i in 6:
		draw_line(Vector2(182 - i * 5, 128), Vector2(182 - (i + 1) * 5, 128), RED if i % 2 == 0 else Color.WHITE, 3.5)
	draw_circle(Vector2(186, 128), 3.5, Color(0.2, 0.2, 0.2))
	draw_circle(Vector2(196, 120), 4.5, RED); draw_circle(Vector2(206, 120), 4.5, Color(RED, 0.25))
	car(Vector2(164, 176), 0.0, YOU, "YOU")

func _p_uturn_bridge() -> void:
	var c := Vector2(150, 172)
	# the ramps (drawn first: the bridge deck passes over the one going up)
	draw_colored_polygon(PackedVector2Array([Vector2(62, 88), Vector2(84, 88), Vector2(128, 160), Vector2(114, 168)]), ASPH)   # exit, down
	draw_colored_polygon(PackedVector2Array([Vector2(142, 140), Vector2(158, 140), Vector2(158, 40), Vector2(142, 40)]), ASPH)  # up, under the deck
	draw_circle(c, 36, ASPH); draw_circle(c, 15, GRASS)
	# the elevated expressway: shadow, deck, median
	draw_rect(Rect2(0, 46, W, 48), Color(0, 0, 0, 0.28))
	draw_rect(Rect2(0, 40, W, 48), Color(0.31, 0.32, 0.34))
	draw_rect(Rect2(0, 62, W, 4), Color(0.62, 0.62, 0.6))
	dash(Vector2(0, 51), Vector2(W, 51)); dash(Vector2(0, 77), Vector2(W, 77))
	_text(Vector2(250, 30), "expressway (bridge)", Color.WHITE, 8)
	_text(Vector2(232, 172), "roundabout under it", Color.WHITE, 8)
	car(Vector2(34, 77), PI * 0.5, YOU, "")
	_pill(Vector2(34, 100), "YOU", YOU)
	var p := PackedVector2Array([Vector2(48, 77), Vector2(70, 79), Vector2(96, 112), Vector2(118, 150)])
	p.append_array(arc_pts(c, 26, deg_to_rad(200), deg_to_rad(-90), 22))
	p.append(Vector2(150, 120)); p.append(Vector2(150, 70)); p.append(Vector2(138, 54)); p.append(Vector2(30, 51))
	arrow(p)

func _p_zebra_stopped() -> void:
	road_v(150, 70)
	dash(Vector2(150, 0), Vector2(150, H)); solid(Vector2(115, 0), Vector2(115, H), YEL); solid(Vector2(185, 0), Vector2(185, H))
	zebra(Rect2(115, 60, 70, 26), true)
	car(Vector2(168, 106), 0.0, CAR2)
	car(Vector2(132, 152), 0.0, YOU, "YOU")
	draw_circle(Vector2(196, 73), 3.6, Color(0.9, 0.5, 0.25)); draw_circle(Vector2(196, 68.5), 2.4, Color(0.5, 0.34, 0.25))
	_text(Vector2(232, 73), "← walking", Color.WHITE, 8.5)

func _p_stop_line() -> void:
	crossroads(Vector2(150, 70), 46.0, false)
	zebra(Rect2(127, 97, 46, 16), true)
	solid(Vector2(150, 120), Vector2(173, 120), LINE, 3.2)
	stop_sign(Vector2(190, 128))
	_spot(Vector2(161, 132), "1"); _spot(Vector2(161, 105), "2"); _spot(Vector2(161, 72), "3")
	car(Vector2(161, 178), 0.0, YOU, "YOU")

func _p_follow_gap() -> void:
	road_v(150, 56)
	dash(Vector2(150, 0), Vector2(150, H))
	car(Vector2(164, 50), 0.0, CAR2)
	car(Vector2(164, 166), 0.0, YOU, "YOU")
	draw_line(Vector2(196, 64), Vector2(196, 152), ARROW, 1.5)
	draw_line(Vector2(190, 64), Vector2(202, 64), ARROW, 1.5); draw_line(Vector2(190, 152), Vector2(202, 152), ARROW, 1.5)
	_text(Vector2(234, 108), "? seconds", ARROW, 10)
	draw_rect(Rect2(108, 104, 12, 8), Color(0.4, 0.4, 0.42))   # a mark at the roadside
	_text(Vector2(86, 108), "mark", Color.WHITE, 8.5)

func _p_turn_ped() -> void:
	crossroads()
	zebra(Rect2(173, 85, 16, 46), false)
	car(Vector2(161, 172), 0.0, YOU, "YOU")
	arrow(PackedVector2Array([Vector2(161, 155), Vector2(162, 126), Vector2(176, 120), Vector2(236, 119)]), Color(YOU.lightened(0.3), 0.9), 2.5)
	draw_circle(Vector2(181, 102), 4, Color(0.95, 0.5, 0.2)); draw_circle(Vector2(181, 97), 2.6, Color(0.5, 0.34, 0.25))
	_text(Vector2(214, 84), "crossing ↓", Color.WHITE, 8.5)
