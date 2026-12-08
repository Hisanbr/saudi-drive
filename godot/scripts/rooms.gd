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

## First Hour: the owner's ChatGPT textures (textures/rooms/*.jpg: marble floor, plaster walls, carpet, walnut) put
## on with world-space (triplanar) mapping, so the room geometry needs no UVs: one material per texture
static func tex_shader_code() -> String:
	return """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float scale = 0.5;   // repeats per metre
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = abs(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
}
void fragment() {
	vec3 w = pow(wn, vec3(4.0)); w /= (w.x + w.y + w.z);
	vec3 c = texture(tex, wp.zy * scale).rgb * w.x + texture(tex, wp.xz * scale).rgb * w.y + texture(tex, wp.xy * scale).rgb * w.z;
	c *= COLOR.rgb;
	ALBEDO = c;
	EMISSION = c * 0.24;
	ROUGHNESS = 0.75;
}
"""

const TEX := {"floor": ["floor_marble", 0.32], "wall": ["wall_plaster", 0.4], "wood": ["walnut", 0.6], "carpet": ["carpet", 0.55]}
var tmats := {}

## builders for the textured parts of one room: floor / wall / wood / carpet
func _tb() -> Dictionary:
	var T := {}
	for k in TEX:
		T[k] = Palace.PB.new()
	return T

func setup(palace: Palace) -> void:
	P = palace
	mat = ShaderMaterial.new()
	var sh := Shader.new(); sh.code = shader_code(); mat.shader = sh
	var tsh := Shader.new(); tsh.code = tex_shader_code()
	for k in TEX:
		var m := ShaderMaterial.new(); m.shader = tsh
		var path := "res://textures/rooms/%s.jpg" % TEX[k][0]
		if ResourceLoader.exists(path):
			m.set_shader_parameter("tex", load(path))
		m.set_shader_parameter("scale", float(TEX[k][1]))
		tmats[k] = m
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
func _shell(B: Palace.PB, r: Rect2, h: float, wall: Color, floor_c: Color, door: Vector2, ceil_c := Color8(246, 242, 232), T := {}) -> void:
	var W := P.LR(r)
	var FB: Palace.PB = T.get("floor", B); var WB: Palace.PB = T.get("wall", B)
	var fc := Color.WHITE if T.has("floor") else floor_c
	var wc := Color(1.0, 0.97, 0.93) if T.has("wall") else wall
	FB.rect(W, 0.0, fc)
	B.rect(W, h, ceil_c)
	var a := W.position; var b := Vector2(W.end.x, W.position.y); var c := W.end; var d := Vector2(W.position.x, W.end.y)
	var g0 := P.L(door.x, r.position.y); var g1 := P.L(door.y, r.position.y)
	WB.vface(a, g0, 0.0, h, wc)
	WB.vface(g1, b, 0.0, h, wc)
	WB.vface(g0, g1, 2.6, h, wc)                                     # over the door
	WB.vface(b, c, 0.0, h, wc); WB.vface(c, d, 0.0, h, wc); WB.vface(d, a, 0.0, h, wc)
	B.rect(P.LR(Rect2(r.position.x, r.end.y - 0.18, r.size.x, 0.18)), h - 0.02, Color8(214, 170, 70))   # gold cornice line
	_door(B, T, r, door)

## First Hour (owner: "can't find the door"): every room door is unmistakable — a thick dark walnut frame, two open
## door leaves folded back against the wall, the sunny outside seen through it (sand below, sky above) and a lit green
## EXIT sign over it
func _door(B: Palace.PB, T: Dictionary, r: Rect2, door: Vector2) -> void:
	var WD: Palace.PB = T.get("wood", B)
	var y0 := r.position.y
	var wood := Color.WHITE if T.has("wood") else WOOD_D
	WD.box(P.LR(Rect2(door.x - 0.28, y0 - 0.12, 0.28, 0.36)), 0.0, 2.62, wood)                # jambs
	WD.box(P.LR(Rect2(door.y, y0 - 0.12, 0.28, 0.36)), 0.0, 2.62, wood)
	WD.box(P.LR(Rect2(door.x - 0.28, y0 - 0.12, door.y - door.x + 0.56, 0.36)), 2.48, 2.7, wood)   # lintel
	var lw := (door.y - door.x) * 0.5
	WD.box(P.LR(Rect2(door.x - 0.28 - lw, y0 + 0.06, lw, 0.07)), 0.02, 2.44, wood)             # open leaves, against the wall
	WD.box(P.LR(Rect2(door.y + 0.28, y0 + 0.06, lw, 0.07)), 0.02, 2.44, wood)
	for hx in [door.x - 0.4, door.y + 0.4]:
		B.box(P.LR(Rect2(hx - 0.05, y0 + 0.13, 0.1, 0.05)), 1.0, 1.12, GOLD)                    # handles
	var g0 := P.L(door.x, y0 - 0.1); var g1 := P.L(door.y, y0 - 0.1)
	B.vface(g0, g1, 0.0, 1.05, Color(0.96, 0.86, 0.66, 0.0))                                   # the sunny outside
	B.vface(g0, g1, 1.05, 2.48, Color(0.62, 0.82, 0.98, 0.0))
	var cx := (door.x + door.y) * 0.5
	B.box(P.LR(Rect2(cx - 0.75, y0 + 0.02, 1.5, 0.08)), 2.78, 3.1, Color(0.05, 0.62, 0.28, 0.0))   # lit EXIT sign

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

func _exit_label(nd: Node3D, r: Rect2, door: Vector2) -> void:
	_lab(nd, "EXIT  ·  خروج", P.L((door.x + door.y) * 0.5, r.position.y + 0.11), 2.94, PI, 26, Color(1, 1, 1))

func _lab(nd: Node3D, txt: String, p: Vector2, h: float, face: float, size: int, col: Color) -> void:
	var l := Label3D.new(); l.text = txt; l.font_size = size; l.pixel_size = 0.0075; l.modulate = col; l.outline_size = 0
	if ResourceLoader.exists("res://fonts/NotoSansArabic-Bold.woff2"):
		var fv := FontVariation.new(); fv.base_font = load("res://fonts/NotoSansArabic-Bold.woff2"); fv.fallbacks = [ThemeDB.fallback_font]
		l.font = fv
	l.position = G.v3(p.x, p.y, h); l.rotation.y = face; l.double_sided = false
	l.layers = 2   # rooms draw on their own layer: the camera sees only it while you are inside
	nd.add_child(l)

func _finish(nd: Node3D, B: Palace.PB, T := {}) -> void:
	var mi := B.mesh(mat); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.layers = 2
	nd.add_child(mi); tris += B.tris
	for k in T:
		var tb: Palace.PB = T[k]
		if tb.tris == 0:
			continue
		var tm := tb.mesh(tmats[k]); tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; tm.layers = 2
		tm.name = "Tex_" + k
		nd.add_child(tm); tris += tb.tris

## First Hour (owner): the first place a player sees — marble floor, plaster walls, walnut furniture, a gold-pattern
## carpet; you wake up facing the door (EXIT over it, gold arrows on the floor towards it), the room behind you:
## bed with its headboard on the west wall, desk under the north window, wardrobe in the corner, an armchair
func _guest() -> Dictionary:
	var nd := _room_node("GuestRoom")
	var B := Palace.PB.new()
	var T := _tb()
	var r := Rect2(85, 22.5, 14, 8)
	var door := Vector2(90.8, 93.2)
	_shell(B, r, 3.2, Color8(232, 214, 186), Color8(196, 170, 132), door, Color8(246, 242, 232), T)
	T.wood.box(P.LR(Rect2(85.0, 22.5, 0.05, 8.0)), 0.0, 0.9, Color.WHITE)                    # walnut wainscot, west
	T.wood.box(P.LR(Rect2(98.95, 22.5, 0.05, 8.0)), 0.0, 0.9, Color.WHITE)                   # east
	T.wood.box(P.LR(Rect2(85.0, 30.45, 14.0, 0.05)), 0.0, 0.9, Color.WHITE)                  # north
	B.box(P.LR(Rect2(91.2, 26.0, 1.6, 1.6)), 3.08, 3.18, Color(1.0, 0.93, 0.75, 0.0))       # ceiling lamp
	T.carpet.rect(P.LR(Rect2(88.6, 24.6, 6.4, 3.6)), 0.014, Color.WHITE)                    # the carpet
	for k2 in 3:                                                                               # gold arrows to the door
		var ay := 26.4 - k2 * 0.9
		B.flat([P.L(92.0, ay - 0.5), P.L(92.55, ay + 0.05), P.L(92.25, ay + 0.05), P.L(92.0, ay - 0.22), P.L(91.75, ay + 0.05), P.L(91.45, ay + 0.05)], 0.03, Color(1.0, 0.8, 0.25, 0.0))
	# bed: headboard on the west wall
	var bed := Rect2(85.25, 25.4, 3.0, 2.2)
	T.wood.box(P.LR(bed), 0.0, 0.34, Color.WHITE)
	B.box(P.LR(bed.grow(-0.08)), 0.34, 0.58, SHEET)
	B.box(P.LR(Rect2(85.4, 25.55, 0.62, 0.9)), 0.58, 0.74, Color8(250, 250, 250))           # pillows
	B.box(P.LR(Rect2(85.4, 26.55, 0.62, 0.9)), 0.58, 0.74, Color8(250, 250, 250))
	B.box(P.LR(Rect2(86.5, 25.35, 1.8, 2.3)), 0.585, 0.62, Color8(122, 34, 40))             # maroon blanket
	B.box(P.LR(Rect2(86.5, 25.35, 1.8, 0.1)), 0.62, 0.64, GOLD)
	T.wood.box(P.LR(Rect2(85.05, 25.2, 0.22, 2.6)), 0.0, 1.35, Color.WHITE)                 # headboard
	var night := Rect2(85.25, 27.85, 0.7, 0.6)
	T.wood.box(P.LR(night), 0.0, 0.6, Color.WHITE)                                           # night table + lamp
	B.box(P.LR(Rect2(85.5, 28.05, 0.2, 0.2)), 0.6, 0.85, GOLD)
	B.box(P.LR(Rect2(85.42, 27.97, 0.36, 0.36)), 0.85, 1.08, Color(1.0, 0.9, 0.65, 0.0))
	# desk under the window (north wall), chair, the record book
	var desk := Rect2(92.4, 29.35, 3.4, 0.95)
	T.wood.box(P.LR(desk), 0.72, 0.8, Color.WHITE)
	for q in [Vector2(92.5, 29.45), Vector2(95.62, 29.45), Vector2(92.5, 30.12), Vector2(95.62, 30.12)]:
		T.wood.box(P.LR(Rect2(q.x, q.y, 0.08, 0.08)), 0.0, 0.72, Color.WHITE)
	T.wood.box(P.LR(Rect2(93.8, 28.45, 0.6, 0.6)), 0.0, 0.46, Color.WHITE)                  # chair
	T.wood.box(P.LR(Rect2(93.8, 28.4, 0.6, 0.08)), 0.46, 1.0, Color.WHITE)
	B.box(P.LR(Rect2(93.0, 29.55, 0.9, 0.6)), 0.8, 0.86, GOLD)                             # record book
	B.box(P.LR(Rect2(95.2, 29.8, 0.16, 0.16)), 0.8, 1.2, Color8(40, 40, 40))               # desk lamp
	B.box(P.LR(Rect2(95.02, 29.62, 0.52, 0.52)), 1.2, 1.4, Color(1.0, 0.9, 0.65, 0.0))
	# wardrobe (north-east corner) and an armchair by the east wall
	var ward := Rect2(97.3, 28.9, 1.6, 1.5)
	T.wood.box(P.LR(ward), 0.0, 2.3, Color.WHITE)
	B.box(P.LR(Rect2(98.05, 28.86, 0.04, 0.05)), 1.0, 1.4, GOLD)
	var arm := Rect2(97.7, 24.0, 1.1, 1.1)
	B.box(P.LR(arm), 0.0, 0.45, Color8(30, 70, 56))
	B.box(P.LR(Rect2(98.5, 24.0, 0.3, 1.1)), 0.45, 1.05, Color8(30, 70, 56))
	T.wood.box(P.LR(Rect2(96.6, 24.1, 0.7, 0.7)), 0.0, 0.5, Color.WHITE)                   # side table
	# two windows (north wall) with maroon curtains, a framed picture on the west wall
	for wx in [88.2, 92.9]:
		B.box(P.LR(Rect2(wx, 30.42, 2.4, 0.05)), 1.0, 2.35, Color(SKY.r, SKY.g, SKY.b, 0.0))
		B.box(P.LR(Rect2(wx - 0.08, 30.36, 2.56, 0.06)), 0.92, 1.0, Color8(240, 236, 226))
		for cxx in [wx - 0.45, wx + 2.45]:
			B.box(P.LR(Rect2(cxx, 30.28, 0.4, 0.08)), 0.5, 2.7, Color8(122, 34, 40))
		B.box(P.LR(Rect2(wx - 0.5, 30.3, 3.4, 0.05)), 2.7, 2.78, GOLD)
	B.box(P.LR(Rect2(84.98, 28.6, 0.04, 1.6)), 1.45, 2.45, Color8(46, 80, 64))
	B.box(P.LR(Rect2(84.97, 28.5, 0.05, 1.8)), 1.4, 2.5, GOLD)
	_finish(nd, B, T)
	_exit_label(nd, r, door)
	_lab(nd, "Qasr Hisan al-Mamu · Guest room", P.L(97.0, 30.43), 2.92, 0.0, 22, Color(0.55, 0.42, 0.18))
	return {"key": "guest", "node": nd, "area": P.LR(r).grow(-0.05), "floor": 0.0,
		"boxes": [P.LR(bed), P.LR(desk), P.LR(ward), P.LR(arm), P.LR(night), P.LR(Rect2(96.6, 24.1, 0.7, 0.7))], "circles": [],
		"spots": [{"id": "desk", "p": P.L(94.1, 28.2), "r": 1.6, "label": "Study desk · your record"},
			{"id": "out", "p": P.L(92, 23.1), "r": 1.6, "label": "Go outside"}],
		"spawn": [P.L(92.0, 28.3), PI], "exit": [P.L(92, 20.3), PI]}

## M7: the Fine Relief Office — a small private office behind the reception's east door: the officer (a robot like the
## receptionist, with a gold sash), his desk with the request form, two chairs, a rules board and a window
func _office() -> Dictionary:
	var nd := _room_node("ReliefOffice")
	var B := Palace.PB.new()
	var r := Rect2(55.4, 18.8, 6.6, 7.4)
	var T := _tb()
	_shell(B, r, 3.2, Color8(226, 214, 192), Color8(150, 112, 78), Vector2(57.6, 59.4), Color8(246, 242, 232), T)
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
	_finish(nd, B, T)
	_exit_label(nd, r, Vector2(57.6, 59.4))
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
	var T := _tb()
	_shell(B, r, 6.0, Color8(236, 220, 190), MARBLE, Vector2(38.8, 41.2), Color8(246, 242, 232), T)
	_wainscot(B, r, Vector2(38.8, 41.2), 1.2, Color8(120, 84, 54))
	B.box(P.LR(Rect2(34.5, 31.33, 11, 0.06)), 2.95, 3.95, Color8(30, 46, 38))                # dark green plaque behind the sign
	B.box(P.LR(Rect2(34.4, 31.42, 11.2, 0.05)), 2.9, 4.0, GOLD)                              # its gold frame
	T.carpet.rect(P.LR(Rect2(30, 17, 20, 8.4)), 0.012, Color.WHITE)                           # carpet field + gold border
	for e in [Rect2(30, 17, 20, 0.2), Rect2(30, 25.2, 20, 0.2), Rect2(30, 17, 0.2, 8.4), Rect2(49.8, 17, 0.2, 8.4)]:
		B.rect(P.LR(e), 0.016, GOLD)
	var counter := Rect2(34, 25.6, 12, 1.3)
	T.wood.box(P.LR(counter), 0.0, 1.05, Color.WHITE)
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
	_finish(nd, B, T)
	_exit_label(nd, r, Vector2(38.8, 41.2))
	_lab(nd, "RECEPTION · الاستقبال", P.L(40, 31.25), 3.4, 0.0, 48, Color(0.98, 0.84, 0.5))
	_lab(nd, "FINE RELIEF OFFICE\nمكتب تخفيف المخالفات", P.L(54.5, 22.8), 3.15, -PI / 2, 20, Color(0.25, 0.2, 0.12))
	return {"key": "reception", "node": nd, "area": P.LR(r).grow(-0.05), "floor": 0.0,
		"boxes": [P.LR(counter)] + benches.map(func(b): return P.LR(b)), "circles": cols,
		"spots": [{"id": "desk", "p": P.L(40, 24.5), "r": 2.0, "label": "Reception desk"},
			{"id": "relief", "p": P.L(53.4, 22.8), "r": 1.7, "label": "Fine Relief Office"},
			{"id": "out", "p": P.L(40, 15.1), "r": 1.5, "label": "Go outside"}],
		"spawn": [P.L(40, 15.7), 0.0], "exit": [P.L(40, 12.3), PI]}
