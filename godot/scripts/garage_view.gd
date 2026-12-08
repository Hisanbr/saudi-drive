extends Node3D
class_name GarageView
## M7: the learner garage at the palace (Zone A). Your car stands in bay 1 (the real car); the other garage cars stand in
## bays 2, 3, … in front of their doors, each with a small sign: "Key earned" or what earns its key. A key board on the
## garage front (walk to it: car choice + colour). Parked cars are solids for your car (palace boxes, not drawn).

const BAY := Rect2(22.0, -34.0, 6.0, 5.6)   # bay 1 (local palace coords); bay i is 6 m further east
const BOARD := Vector2(46.0, -28.02)        # the key board on the garage front (local)

var P: Palace
var st: Story
var solids: Array = []
var _cars: Array = []
var _shown := ""

func setup(palace: Palace, story: Story) -> void:
	P = palace; st = story
	_board()

func bay_rect(i: int) -> Rect2:
	return P.LR(Rect2(BAY.position.x + 6.0 * i, BAY.position.y, BAY.size.x, BAY.size.y))

func bay_pose(i: int) -> Dictionary:
	var c := bay_rect(i).get_center()
	return {"x": c.x, "y": c.y + 0.2, "a": PI}   # First Hour: nose out, like your own car

## where you stand to use the key board (world)
func board_spot() -> Vector2:
	return P.L(BOARD.x, BOARD.y - 1.1)

## the cars parked in bays 2, 3, … : every garage car except the one you drive now
func parked(cur: String) -> Array:
	var out: Array = []
	for c in st.key_cars():
		if c != cur:
			out.append(c)
	return out

func refresh(cur: String) -> void:
	var key := cur + "|" + ",".join(st.key_cars().map(func(c): return "1" if st.earned(c) else "0"))
	if key == _shown:
		return
	_shown = key
	for n in _cars:
		n.queue_free()
	_cars.clear()
	if P.world:
		for s in solids:
			P.world.solids.erase(s)
	solids.clear()
	var cols: Array = G.data["cars"]["colors"]
	var i := 1
	for c in parked(cur):
		var pose := bay_pose(i)
		var nd := Node3D.new(); nd.name = "GarageCar_" + c; add_child(nd)
		if not G.testing:
			var car := PlayerCar.new(); nd.add_child(car)
			car.setup(G.car(c), Color.html(cols[(i * 2) % cols.size()]), "auto", true)
			for g in car.find_children("*", "GeometryInstance3D", true, false):
				(g as GeometryInstance3D).visibility_range_end = 260.0
		nd.position = G.v3(float(pose.x), float(pose.y)); nd.rotation.y = -float(pose.a)
		var ok := st.earned(c)
		var lab := Label3D.new(); lab.font_size = 26; lab.pixel_size = 0.01; lab.outline_size = 8
		lab.text = "%s\n%s" % [str(G.car(c).get("name", c)), "Key earned ✓" if ok else _cap(st.key_why(c))]
		lab.modulate = Color(0.45, 1.0, 0.6) if ok else Color(1.0, 0.86, 0.5)
		lab.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		lab.position = Vector3(0, 2.0, 0); lab.visibility_range_end = 7.0   # First Hour: only read when you walk up to it
		nd.add_child(lab)
		_cars.append(nd)
		var s := {"x": float(pose.x), "y": float(pose.y), "a": 0.0, "w": 1.9, "d": 4.8, "pal": true, "draw": false, "what": "You touched a parked car", "garage": true}
		solids.append(s)
		if P.world:
			P.world.solids.append(s)
		i += 1

static func _cap(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1)

## the key board: a dark green panel with gold hooks and a sign, on the garage front beside bay 4
func _board() -> void:
	var B := Palace.PB.new()
	var b := BOARD
	B.box(P.LR(Rect2(b.x - 1.4, b.y - 0.08, 2.8, 0.08)), 0.85, 2.35, Color(0.62, 0.48, 0.2, 1.0))      # gold frame (behind)
	B.box(P.LR(Rect2(b.x - 1.3, b.y - 0.16, 2.6, 0.08)), 0.92, 2.28, Color(0.1, 0.2, 0.15, 1.0))       # dark green panel
	for k in 6:
		var hx := b.x - 0.95 + (k % 3) * 0.95; var hy := 1.3 + floori(k / 3.0) * 0.5
		B.box(P.LR(Rect2(hx, b.y - 0.26, 0.08, 0.1)), hy + 0.12, hy + 0.2, Color(0.85, 0.7, 0.3, 1.0))   # hook
		B.box(P.LR(Rect2(hx - 0.06, b.y - 0.22, 0.2, 0.05)), hy - 0.18, hy + 0.1, Color(0.55, 0.57, 0.6, 1.0))  # key tag
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.7
	G.lite_mat(m)
	var mi := B.mesh(m); mi.name = "KeyBoard"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 300.0
	add_child(mi)
	var l := Label3D.new(); l.text = "KEY BOARD · لوحة المفاتيح"; l.font_size = 22; l.pixel_size = 0.01
	if ResourceLoader.exists("res://fonts/NotoSansArabic-Bold.woff2"):
		var fv := FontVariation.new(); fv.base_font = load("res://fonts/NotoSansArabic-Bold.woff2"); fv.fallbacks = [ThemeDB.fallback_font]
		l.font = fv
	l.modulate = Color(0.95, 0.82, 0.45)
	var w := P.L(b.x, b.y - 0.15)
	l.position = G.v3(w.x, w.y, 2.55)   # a Label3D faces +Z = south (towards the apron)
	l.visibility_range_end = 120.0
	add_child(l)
