extends Node3D
class_name Rooms
## M3: the two rooms of the first slice, built inside their buildings at the palace (Zone A) and shown only while you are
## in them (the city is hidden then): your GUEST ROOM (bed, study desk with your learner record, window) and the
## RECEPTION hall (desk where the keys and the briefings are, the key board, the Fine Relief Office door).
## Each room = {area: Rect2 (walkable, world), boxes: [Rect2], circles: [{c, r}], spots: [{id, p, r, label}],
## spawn: [Vector2, yaw], exit: [Vector2, yaw] (outside its door), node: Node3D}. Budget: well under 20k triangles each.

const WOOD := Color8(120, 78, 46)
const WOOD_D := Color8(82, 52, 32)
const CREAMW := Color8(238, 230, 212)
const MARBLE := Color8(232, 226, 214)
const GOLD := Color8(214, 170, 70)
const SHEET := Color8(244, 244, 238)
const MAROON := Color8(122, 34, 40)
const SKY := Color8(150, 196, 230)

var P: Palace
var list := {}          # "guest" / "reception" -> room
var mat: ShaderMaterial
var tris := 0

static func shader_code() -> String:
	return """shader_type spatial;
render_mode cull_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * (COLOR.a < 0.5 ? 0.9 : 0.22);
	ROUGHNESS = 0.8;
}
"""

func setup(palace: Palace) -> void:
	P = palace
	mat = ShaderMaterial.new()
	var sh := Shader.new(); sh.code = shader_code(); mat.shader = sh
	list.guest = _guest()
	list.reception = _reception()
	list.office = _office()

func show_room(key: String) -> void:
	for k in list:
		(list[k].node as Node3D).visible = k == key

func _room_node(nm: String) -> Node3D:
	var nd := Node3D.new(); nd.name = nm; nd.visible = false; add_child(nd)
	return nd

## walls of an interior rect r (local palace coords) with a door gap on the south wall (x0..x1); floor + ceiling
func _shell(B: Palace.PB, r: Rect2, h: float, wall: Color, floor_c: Color, door: Vector2, ceil_c := Color8(246, 242, 232)) -> void:
	var W := P.LR(r)
	B.rect(W, 0.0, floor_c)
	B.rect(W, h, ceil_c)
	var a := W.position; var b := Vector2(W.end.x, W.position.y); var c := W.end; var d := Vector2(W.position.x, W.end.y)
	var g0 := P.L(door.x, r.position.y); var g1 := P.L(door.y, r.position.y)
	B.vface(a, g0, 0.0, h, wall)
	B.vface(g1, b, 0.0, h, wall)
	B.vface(g0, g1, 2.4, h, wall)                                     # over the door
	B.vface(b, c, 0.0, h, wall); B.vface(c, d, 0.0, h, wall); B.vface(d, a, 0.0, h, wall)
	B.rect(P.LR(Rect2(r.position.x, r.position.y, r.size.x, 0.12)), 0.012, Color8(120, 100, 80))   # skirting strip
	# the door itself: open doorway with a dark frame, bright outside (emissive: alpha 0)
	B.vface(g0 + Vector2(0, -0.05), g1 + Vector2(0, -0.05), 0.0, 2.4, Color(1.0, 0.95, 0.82, 0.0))

## owner (7 Dec): the receptionist is a simple robot for now — white body, dark visor with cyan eyes, facing the hall
func _robot(B: Palace.PB, c: Vector2) -> void:
	var W := Color8(236, 238, 240); var G2 := Color8(70, 76, 84); var EYE := Color(0.35, 0.9, 1.0, 0.0)
	var o := P.L(c.x, c.y)
	B.cyl(o.x, o.y, 0.34, 0.0, 0.95, 12, G2, true)                                          # base
	B.box(Rect2(o.x - 0.4, o.y - 0.24, 0.8, 0.48), 0.95, 1.7, W)                           # body
	B.box(Rect2(o.x - 0.22, o.y - 0.26, 0.44, 0.03), 1.2, 1.5, EYE)                        # chest light
	B.cyl(o.x, o.y, 0.09, 1.7, 1.82, 8, G2, false)                                         # neck
	B.box(Rect2(o.x - 0.3, o.y - 0.26, 0.6, 0.52), 1.82, 2.32, W)                          # head
	B.box(Rect2(o.x - 0.27, o.y - 0.29, 0.54, 0.04), 1.98, 2.18, Color8(24, 28, 34))       # visor
	for ex in [-0.12, 0.12]:
		B.box(Rect2(o.x + ex - 0.05, o.y - 0.31, 0.1, 0.03), 2.05, 2.12, EYE)              # eyes
	B.cyl(o.x, o.y, 0.025, 2.32, 2.55, 6, G2, false)                                       # antenna
	B.dome(o.x, o.y + 0.0, 0.06, 2.55, 6, 2, GOLD, 1.0)
	for sx in [-0.5, 0.42]:
		B.box(Rect2(o.x + sx, o.y - 0.1, 0.08, 0.2), 1.05, 1.62, W)                         # arms

## a darker wood band along the bottom of the walls (door gap on the south wall)
func _wainscot(B: Palace.PB, r: Rect2, door: Vector2, h: float, col: Color) -> void:
	var i := 0.03
	var a := P.L(r.position.x + i, r.position.y + i); var b := P.L(r.end.x - i, r.position.y + i)
	var c := P.L(r.end.x - i, r.end.y - i); var d := P.L(r.position.x + i, r.end.y - i)
	B.vface(a, P.L(door.x, r.position.y + i), 0.0, h, col); B.vface(P.L(door.y, r.position.y + i), b, 0.0, h, col)
	B.vface(b, c, 0.0, h, col); B.vface(c, d, 0.0, h, col); B.vface(d, a, 0.0, h, col)

func _lab(nd: Node3D, txt: String, p: Vector2, h: float, face: float, size: int, col: Color) -> void:
	var l := Label3D.new(); l.text = txt; l.font_size = size; l.pixel_size = 0.0075; l.modulate = col; l.outline_size = 0
	if ResourceLoader.exists("res://fonts/NotoSansArabic-Bold.woff2"):
		var fv := FontVariation.new(); fv.base_font = load("res://fonts/NotoSansArabic-Bold.woff2"); fv.fallbacks = [ThemeDB.fallback_font]
		l.font = fv
	l.position = G.v3(p.x, p.y, h); l.rotation.y = face; l.double_sided = false
	l.layers = 2   # rooms draw on their own layer: the camera sees only it while you are inside
	nd.add_child(l)

func _finish(nd: Node3D, B: Palace.PB) -> void:
	var mi := B.mesh(mat); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.layers = 2
	nd.add_child(mi); tris += B.tris

func _guest() -> Dictionary:
	var nd := _room_node("GuestRoom")
	var B := Palace.PB.new()
	var r := Rect2(85, 22.5, 14, 8)
	_shell(B, r, 3.2, Color8(232, 214, 186), Color8(196, 170, 132), Vector2(90.8, 93.2))
	_wainscot(B, r, Vector2(90.8, 93.2), 1.0, Color8(150, 104, 66))
	B.box(P.LR(Rect2(91.2, 26.0, 1.6, 1.6)), 3.08, 3.18, Color(1.0, 0.93, 0.75, 0.0))         # ceiling lamp
	B.box(P.LR(Rect2(84.98, 24.0, 0.04, 1.8)), 1.4, 2.5, Color8(46, 80, 64))                  # framed picture (west wall)
	B.box(P.LR(Rect2(84.97, 24.15, 0.05, 1.5)), 1.55, 2.35, Color8(214, 170, 70))
	B.rect(P.LR(Rect2(89, 24.6, 5.2, 3.2)), 0.015, MAROON)                                  # rug
	B.rect(P.LR(Rect2(89.3, 24.9, 4.6, 2.6)), 0.02, Color8(150, 60, 56))
	var bed := Rect2(85.4, 26.4, 2.3, 3.8)
	B.box(P.LR(bed), 0.0, 0.32, WOOD_D)
	B.box(P.LR(bed.grow(-0.08)), 0.32, 0.56, SHEET)
	B.box(P.LR(Rect2(85.55, 29.3, 2.0, 0.7)), 0.56, 0.7, Color8(250, 250, 250))             # pillow
	B.box(P.LR(Rect2(85.4, 27.6, 2.3, 1.6)), 0.565, 0.6, Color8(60, 92, 120))              # blanket
	B.box(P.LR(Rect2(85.3, 30.1, 2.5, 0.3)), 0.0, 1.25, WOOD)                              # headboard
	var desk := Rect2(94.4, 29.3, 3.8, 1.0)
	B.box(P.LR(desk), 0.72, 0.78, WOOD)
	for q in [Vector2(94.5, 29.4), Vector2(98.0, 29.4), Vector2(94.5, 30.2), Vector2(98.0, 30.2)]:
		B.box(P.LR(Rect2(q.x, q.y, 0.08, 0.08)), 0.0, 0.72, WOOD_D)
	B.box(P.LR(Rect2(95.9, 28.3, 0.6, 0.6)), 0.0, 0.46, WOOD_D)                          # chair
	B.box(P.LR(Rect2(95.9, 28.25, 0.6, 0.08)), 0.46, 1.0, WOOD_D)
	B.box(P.LR(Rect2(95.0, 29.5, 0.9, 0.6)), 0.78, 0.84, GOLD)                            # record book
	B.box(P.LR(Rect2(97.3, 29.8, 0.18, 0.18)), 0.78, 1.2, Color8(60, 60, 60))             # lamp
	B.box(P.LR(Rect2(97.1, 29.6, 0.55, 0.55)), 1.2, 1.42, Color(1.0, 0.9, 0.65, 0.0))
	var ward := Rect2(85.2, 22.9, 1.1, 2.7)
	B.box(P.LR(ward), 0.0, 2.25, WOOD)
	for wx in [89.0, 93.6]:                                                                  # two windows (north wall)
		B.box(P.LR(Rect2(wx, 30.42, 2.4, 0.05)), 1.0, 2.3, Color(SKY.r, SKY.g, SKY.b, 0.0))
		B.box(P.LR(Rect2(wx - 0.08, 30.38, 2.56, 0.04)), 0.92, 1.0, Color8(240, 236, 226))
	_finish(nd, B)
	_lab(nd, "Qasr Hisan al-Mamu · Guest room", P.L(92, 30.43), 2.62, 0.0, 22, Color(0.55, 0.42, 0.18))
	return {"key": "guest", "node": nd, "area": P.LR(r).grow(-0.05), "floor": 0.0,
		"boxes": [P.LR(bed), P.LR(desk), P.LR(ward)], "circles": [],
		"spots": [{"id": "desk", "p": P.L(96.2, 28.0), "r": 1.7, "label": "Study desk · your record"},
			{"id": "out", "p": P.L(92, 23.1), "r": 1.5, "label": "Go outside"}],
		"spawn": [P.L(91.5, 24.0), -0.35], "exit": [P.L(92, 20.3), PI]}

## M7: the Fine Relief Office — a small private office behind the reception's east door: the officer (a robot like the
## receptionist, with a gold sash), his desk with the request form, two chairs, a rules board and a window
func _office() -> Dictionary:
	var nd := _room_node("ReliefOffice")
	var B := Palace.PB.new()
	var r := Rect2(55.4, 18.8, 6.6, 7.4)
	_shell(B, r, 3.2, Color8(226, 214, 192), Color8(150, 112, 78), Vector2(57.6, 59.4))
	_wainscot(B, r, Vector2(57.6, 59.4), 1.1, Color8(96, 66, 42))
	B.rect(P.LR(Rect2(56.4, 20.2, 4.6, 3.0)), 0.015, Color8(30, 70, 56))                    # green rug
	B.rect(P.LR(Rect2(56.6, 20.4, 4.2, 2.6)), 0.02, Color8(40, 92, 72))
	var desk := Rect2(56.6, 23.2, 4.2, 1.1)
	B.box(P.LR(desk), 0.0, 0.76, WOOD_D)
	B.box(P.LR(desk.grow(0.05)), 0.76, 0.81, WOOD)
	B.box(P.LR(Rect2(58.2, 23.35, 0.9, 0.62)), 0.81, 0.82, SHEET)                           # the request form
	B.box(P.LR(Rect2(58.35, 23.5, 0.55, 0.05)), 0.82, 0.825, Color8(60, 60, 70))
	B.box(P.LR(Rect2(59.3, 23.5, 0.08, 0.3)), 0.81, 0.85, GOLD)                             # pen
	B.box(P.LR(Rect2(56.9, 23.5, 0.5, 0.4)), 0.81, 1.0, Color8(122, 34, 40))                # stamp box
	var officer := Vector2(58.7, 25.1)
	_robot(B, officer)
	B.box(P.LR(Rect2(officer.x - 0.41, officer.y - 0.25, 0.82, 0.04)), 1.35, 1.48, GOLD)   # his gold sash
	var chairs := [Rect2(57.2, 21.9, 0.6, 0.6), Rect2(59.6, 21.9, 0.6, 0.6)]
	for c in chairs:
		B.box(P.LR(c), 0.0, 0.46, Color8(30, 70, 56))
		B.box(P.LR(Rect2(c.position.x, c.position.y - 0.05, 0.6, 0.08)), 0.46, 0.95, WOOD_D)
	B.box(P.LR(Rect2(55.43, 20.0, 0.05, 3.6)), 1.1, 2.6, Color8(30, 46, 38))               # rules board (west wall)
	B.box(P.LR(Rect2(55.41, 19.9, 0.04, 3.8)), 1.05, 2.65, GOLD)
	B.box(P.LR(Rect2(61.92, 21.0, 0.05, 2.4)), 1.0, 2.3, Color(SKY.r, SKY.g, SKY.b, 0.0))  # window (east wall)
	B.box(P.LR(Rect2(57.8, 22.0, 1.6, 1.6)), 3.08, 3.18, Color(1.0, 0.93, 0.75, 0.0))      # ceiling lamp
	_finish(nd, B)
	_lab(nd, "FINE RELIEF OFFICE · مكتب تخفيف المخالفات", P.L(58.7, 26.15), 2.55, 0.0, 22, Color(0.55, 0.42, 0.18))
	_lab(nd, "Every rule protects someone.\nكل قاعدة تحمي أحدًا", P.L(55.5, 21.8), 1.95, -PI / 2, 16, Color(0.95, 0.85, 0.55))
	return {"key": "office", "node": nd, "area": P.LR(r).grow(-0.05), "floor": 0.0,
		"boxes": [P.LR(desk), P.LR(Rect2(officer.x - 0.5, officer.y - 0.4, 1.0, 0.8))] + chairs.map(func(c): return P.LR(c)), "circles": [],
		"spots": [{"id": "officer", "p": P.L(58.7, 22.6), "r": 1.6, "label": "The officer · Fine Relief"},
			{"id": "out", "p": P.L(58.5, 19.4), "r": 1.4, "label": "Back to the reception"}],
		"spawn": [P.L(58.5, 20.0), 0.0], "back": "reception", "back_at": [P.L(53.2, 22.8), -PI / 2]}

func _reception() -> Dictionary:
	var nd := _room_node("ReceptionHall")
	var B := Palace.PB.new()
	var r := Rect2(25.4, 14.4, 29.2, 17.2)
	_shell(B, r, 6.0, Color8(236, 220, 190), MARBLE, Vector2(38.8, 41.2))
	_wainscot(B, r, Vector2(38.8, 41.2), 1.2, Color8(120, 84, 54))
	B.box(P.LR(Rect2(34.5, 31.33, 11, 0.06)), 2.95, 3.95, Color8(30, 46, 38))                # dark green plaque behind the sign
	B.box(P.LR(Rect2(34.4, 31.42, 11.2, 0.05)), 2.9, 4.0, GOLD)                              # its gold frame
	B.rect(P.LR(Rect2(30, 17, 20, 11.5)), 0.012, Color8(214, 204, 186))                     # floor field + gold border
	for e in [Rect2(30, 17, 20, 0.2), Rect2(30, 28.3, 20, 0.2), Rect2(30, 17, 0.2, 11.5), Rect2(49.8, 17, 0.2, 11.5)]:
		B.rect(P.LR(e), 0.016, GOLD)
	var counter := Rect2(34, 25.6, 12, 1.3)
	B.box(P.LR(counter), 0.0, 1.05, WOOD_D)
	B.box(P.LR(counter.grow(0.08)), 1.05, 1.12, GOLD)
	B.box(P.LR(Rect2(39.6, 25.9, 0.4, 0.4)), 1.12, 1.24, GOLD)                            # service bell
	_robot(B, Vector2(40.0, 28.3))                                                            # the receptionist (a simple robot, for now)
	B.box(P.LR(Rect2(36.5, 31.35, 7, 0.2)), 1.3, 2.7, WOOD)                                # key board
	for i in 12:
		B.box(P.LR(Rect2(37.0 + (i % 6) * 1.05, 31.3, 0.18, 0.08)), 1.65 + floori(i / 6.0) * 0.6, 1.95 + floori(i / 6.0) * 0.6, GOLD)
	var cols := []
	for q in [Vector2(30.5, 19.5), Vector2(49.5, 19.5), Vector2(30.5, 27.5), Vector2(49.5, 27.5)]:
		B.cyl(P.L(q.x, q.y).x, P.L(q.x, q.y).y, 0.42, 0.0, 6.0, 10, Color8(246, 238, 220), false)
		B.cyl(P.L(q.x, q.y).x, P.L(q.x, q.y).y, 0.55, 5.5, 6.0, 10, GOLD, false)
		cols.append({"c": P.L(q.x, q.y), "r": 0.45})
	var benches := [Rect2(26.2, 17.5, 0.9, 3.4), Rect2(26.2, 23.5, 0.9, 3.4)]
	for b in benches:
		B.box(P.LR(b), 0.0, 0.46, Color8(30, 70, 56))
	var relief := Rect2(54.55, 21.6, 0.05, 2.4)                                              # Fine Relief Office door
	B.box(P.LR(relief), 0.0, 2.6, WOOD_D)
	B.box(P.LR(Rect2(54.5, 21.5, 0.08, 2.6)), 2.6, 2.75, GOLD)
	B.dome(P.L(40, 23).x, P.L(40, 23).y, 3.2, 5.98, 12, 3, Color(1.0, 0.92, 0.7, 0.0), 0.25)   # lit ceiling rose
	_finish(nd, B)
	_lab(nd, "RECEPTION · الاستقبال", P.L(40, 31.25), 3.4, 0.0, 48, Color(0.98, 0.84, 0.5))
	_lab(nd, "FINE RELIEF OFFICE\nمكتب تخفيف المخالفات", P.L(54.5, 22.8), 3.15, -PI / 2, 20, Color(0.25, 0.2, 0.12))
	return {"key": "reception", "node": nd, "area": P.LR(r).grow(-0.05), "floor": 0.0,
		"boxes": [P.LR(counter)] + benches.map(func(b): return P.LR(b)), "circles": cols,
		"spots": [{"id": "desk", "p": P.L(40, 24.5), "r": 2.0, "label": "Reception desk"},
			{"id": "relief", "p": P.L(53.4, 22.8), "r": 1.7, "label": "Fine Relief Office"},
			{"id": "out", "p": P.L(40, 15.1), "r": 1.5, "label": "Go outside"}],
		"spawn": [P.L(40, 15.7), 0.0], "exit": [P.L(40, 12.3), PI]}
