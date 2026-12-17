extends Node3D
class_name Press
## M3: Al-Habib Digital Printing Press — the owner's press as a findable landmark on Mohammed Shalhoub Street, with the
## kerb-side customer parking that mission 4 ("Errand to Al-Habib Press") is about: a marked parking strip in front of
## the shop (legal), red-and-white kerbs elsewhere on the block (no parking), a blue P sign.
## Local frame: a Node3D at the kerb point in front of the shop, turned to the driving direction; PB coordinates
## x = metres to the RIGHT (outward, across the pavement), y = metres AHEAD along the street.

const ORANGE := Color8(232, 110, 24)
const BLACK := Color8(24, 22, 22)
const CREAM := Color8(236, 226, 206)
const GLASS := Color8(38, 52, 60)
const BAYS := 4              # parallel bays of 6.5 m
const BAY_L := 6.5
const ZONE_L := BAYS * BAY_L  # 26 m of legal kerb in front of the shop

var world: World
var e: Dictionary = {}
var dir := 1
var at := 52.0
var heading := 0.0
var K := Vector2.ZERO        # kerb point (world) in front of the shop centre
var hw := 5.9
var zone := Vector2.ZERO     # legal parking: s range (game road length) on e, driving dir
var bounds := Rect2()        # world box kept free of ordinary buildings
var tris := 0

func setup(w: World, place: Dictionary) -> void:
	world = w
	var net := w.net
	var ri := int(place.road)
	if ri < 0 or ri >= net.edges.size():
		return
	e = net.edges[ri]
	dir = int(place.get("dir", 1))
	var L: float = e.len
	# the place's metres count from the side you drive in; keep the zone clear of both junction mouths
	at = clampf(float(place.at) if dir > 0 else L - float(place.at), ZONE_L / 2 + 16.0, L - ZONE_L / 2 - 12.0)
	hw = float(e.hw)
	heading = Net.hd_dir(e, at, dir)
	K = Net.at_dir(e, at, dir, hw)
	zone = Vector2(at - ZONE_L / 2 * dir, at + ZONE_L / 2 * dir)
	if zone.x > zone.y:
		zone = Vector2(zone.y, zone.x)
	var pts := []
	for q in [Vector2(3.0, -13.0), Vector2(18.0, -13.0), Vector2(18.0, 13.0), Vector2(3.0, 13.0)]:
		pts.append(W(q.x, q.y))
	bounds = Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		bounds = bounds.expand(p)
	# g30-b audit: the shop building was drawn but had no collision box (you could drive through Al-Habib Press)
	var f0 := Net.walk_w(e.type) + 0.6
	var bc := W(f0 + 7.0, 0.0)
	w.solids.append({"x": bc.x, "y": bc.y, "a": heading, "w": 14.0, "d": 22.0, "pal": true, "draw": false, "what": "You hit Al-Habib Press", "h": 7.6})

## local (right, ahead) -> world
func W(rx: float, ay: float) -> Vector2:
	return K + G.RT(heading) * rx + G.F(heading) * ay

## where a car stands against the shop's kerb: {on: on this street going our way, s, gap (m from its right side to the
## kerb), ang (rad off the street), legal (the whole car inside the marked strip), red (any part on a red kerb)}
func parking_check(x: float, y: float, a: float) -> Dictionary:
	var out := {"on": false, "s": 0.0, "gap": 99.0, "ang": PI, "legal": false, "red": false}
	if e.is_empty():
		return out
	var p := Vector2(x, y)
	var ne := world.net.nearest_edge(x, y, 20.0)
	if ne.is_empty() or not is_same(ne.e, e):
		return out
	var s: float = ne.s
	var hd := Net.hd_dir(e, s, dir)
	var ang := absf(G.wrapA(a - hd))
	var right := (p - Net.at(e, s)).dot(G.RT(hd))      # metres right of the centre line (driving our way)
	out.on = right > 0.0 and ang < 0.6
	out.s = s
	out.ang = ang
	out.gap = hw - (right + 0.95)                       # car half width 0.95 (drive.gd)
	var s0 := s - 2.3 * dir; var s1 := s + 2.3 * dir    # car half length 2.3
	out.legal = minf(s0, s1) >= zone.x - 0.3 and maxf(s0, s1) <= zone.y + 0.3
	out.red = not out.legal and out.gap < 1.2
	return out

# ---------------------------------------------------------------- meshes
func build_meshes() -> void:
	if e.is_empty():
		return
	var nd := Node3D.new(); nd.name = "PressFrame"
	nd.position = G.v3(K.x, K.y)
	nd.rotation.y = -heading
	add_child(nd)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	var S := Palace.PB.new()
	var walk := Net.walk_w(e.type)
	var f0 := walk + 0.6            # shop front, metres from the kerb
	var f1 := f0 + 14.0
	# the building: two floors, cream, a deep orange band with the black sign panel, glass shop front
	S.box(Rect2(f0, -11.0, f1 - f0, 22.0), 0.0, 7.6, CREAM, Color8(214, 204, 186))
	S.box(Rect2(f0 - 0.35, -11.2, 0.35, 22.4), 3.3, 4.7, ORANGE)                         # orange band (front)
	S.box(Rect2(f0 - 0.5, -8.2, 0.15, 16.4), 3.45, 4.55, BLACK)                          # black sign panel
	S.box(Rect2(f0 - 0.05, -9.6, 0.05, 19.2), 0.15, 3.0, GLASS)                          # shop window
	for yy in [-9.6, -4.8, 0.0, 4.8, 9.6]:
		S.box(Rect2(f0 - 0.12, yy - 0.08, 0.12, 0.16), 0.0, 3.1, BLACK)                  # black mullions
	S.box(Rect2(f0 - 0.1, -1.3, 0.06, 2.6), 0.0, 2.6, Color8(60, 44, 30))                # door
	S.box(Rect2(f0 - 1.6, -10.0, 1.6, 20.0), 2.95, 3.15, ORANGE)                         # awning
	for yy in [-8.0, -3.0, 2.0, 7.0]:                                                    # upper windows
		S.box(Rect2(f0 - 0.04, yy, 0.04, 2.6), 5.2, 6.7, GLASS)
	S.box(Rect2(f0 - 0.3, -11.2, 0.3, 22.4), 7.4, 7.9, BLACK)                            # roof edge
	# rooftop sign frame (seen from the main road)
	S.box(Rect2(f0 + 3.0, -6.0, 0.4, 12.0), 7.6, 10.4, BLACK)
	S.box(Rect2(f0 + 2.85, -6.2, 0.15, 12.4), 9.9, 10.4, ORANGE)
	# legal parking: a marked strip on the street's parking edge, bays every 6.5 m (white), P on each bay
	var z0 := -ZONE_L / 2.0; var z1 := ZONE_L / 2.0
	var lane_edge := -2.3             # inner line of the parking strip (2.3 m wide strip at the kerb)
	S.rect(Rect2(lane_edge - 0.06, z0, 0.12, ZONE_L), 0.035, Color(0.95, 0.95, 0.92))
	for i in BAYS + 1:
		S.rect(Rect2(lane_edge, z0 + i * BAY_L - 0.06, 2.25, 0.12), 0.035, Color(0.95, 0.95, 0.92))
	# kerb paint: red / white blocks on the rest of the block (no parking), plain grey kerb along the strip
	var L: float = e.len
	var s_from := 6.0 - at * dir if dir > 0 else at - (L - 6.0)
	var s_to := (L - 6.0) - at if dir > 0 else at - 6.0
	var y := minf(s_from, s_to)
	var k := 0
	while y < maxf(s_from, s_to) - 1.0:
		var y1 := y + 1.0
		if not (y1 > z0 - 0.5 and y < z1 + 0.5):
			S.box(Rect2(-0.05, y, 0.3, 1.0), 0.0, 0.19, Color8(196, 30, 30) if k % 2 == 0 else Color(0.95, 0.95, 0.95))
		y = y1; k += 1
	# blue P sign at the start of the strip (on the pavement)
	S.box(Rect2(0.8, z0 - 0.05, 0.1, 0.1), 0.0, 2.6, Color8(140, 140, 140))
	S.box(Rect2(0.76, z0 - 0.45, 0.04, 0.9), 2.0, 2.9, Color8(20, 70, 160))
	var mi := S.mesh(mat)
	mi.visibility_range_end = 900.0
	nd.add_child(mi)
	tris += S.tris
	# the name: big sign panel + rooftop sign (English + Arabic), P on the parking sign
	var lab := func(txt: String, pos: Vector3, size: int, col: Color, font: Font) -> void:
		var l := Label3D.new(); l.text = txt; l.font_size = size; l.pixel_size = 0.01; l.modulate = col
		l.outline_size = 0; l.position = pos; l.rotation.y = -PI / 2   # face the street (local -x)
		l.double_sided = false; l.visibility_range_end = 600.0
		if font:
			l.font = font
		nd.add_child(l)
	var arb: Font = load("res://fonts/NotoSansArabic-Bold.woff2") if ResourceLoader.exists("res://fonts/NotoSansArabic-Bold.woff2") else null
	lab.call("AL-HABIB", Vector3(f0 - 0.53, 4.25, 0.0), 64, ORANGE, null)
	lab.call("DIGITAL PRINTING PRESS  ·  مطبعة الحبيب الرقمية", Vector3(f0 - 0.53, 3.72, 0.0), 26, Color(1, 1, 1), arb)
	lab.call("AL-HABIB PRESS", Vector3(f0 + 2.8, 10.15 - 1.4, 0.0), 120, ORANGE, null)
	lab.call("مطبعة الحبيب", Vector3(f0 + 2.8, 8.25, 0.0), 80, Color(1, 1, 1), arb)
	lab.call("P", Vector3(0.73, 2.55, -z0), 56, Color(1, 1, 1), null)
	var cust := Label3D.new(); cust.text = "Customers · 15 min"; cust.font_size = 14; cust.pixel_size = 0.01
	cust.position = Vector3(0.73, 2.15, -z0); cust.rotation.y = -PI / 2; nd.add_child(cust)
