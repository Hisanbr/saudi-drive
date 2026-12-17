class_name Drive
extends RefCounted
## The drive core: your car (CarSim) on the road network. Works the same in the game and in headless tests.
## G1 part of the web's 07-rules: where you are on the network (NP), sand off the road, kerbs / walls / roundabout
## island stop you (bounce back to where you were 0.3 s ago, no reset), rural roads + highway = sand + chip
## "Return to the road", out of the map / far from every road = back to the last good spot on a road.
## Fines and mistakes come in G2 (they will read NP from here).

signal toast(text: String, secs: float, kind: String)
signal accident(what: String)
signal vib(ms: int)
signal crashed(kmh: float)     # v0.85: you hit a traffic car (sound / shake / vibration in the game)

var net: Net
var world: World
var sim: CarSim
var STEP := 1.0 / 90.0
var t := 0.0
# where you are (web: NP)
var NP := {"node": {}, "e": {}, "s": 0.0, "d": 0.0, "dl": 0.0, "dist": 999.0, "dir": 1, "p_hw": 0.0, "type": "", "lim": 0, "name": ""}
var offroad := false        # rural / highway: off the asphalt in the sand (chip)
var sand := false
var _safe_q: Array = []
var safe := {}              # position 0.3 s ago
var _safe_t := 0.0
var crumb := {}             # last good spot on a road {e, s, dir}
var _crumb_t := 0.0
var _last_acc := -99.0
var shake := 0.0
var hit_log: Array = []     # #17: what stopped you and where (tests: no invisible walls)
var god := false            # practice ground / test: no accidents recorded (walls still stop you)
var rules: Rules
var traffic: Traffic = null   # v0.85: traffic around you (collisions + the rules that need other cars)
var mission_peds: Array = []   # M6: people crossing in front of you in a mission (world points; traffic + autopilot stop)
var hz := 0.0                 # H1: your height above the ground (on a bridge / ramp); every lookup asks for roads on this level
var pitch := 0.0              # H1: the car's nose up (+) / down (−), radians (eased; the picture only)

func _init(n: Net, w: World, car: Dictionary) -> void:
	net = n; world = w
	sim = CarSim.new(car)
	rules = Rules.new(self)

func start_at_spawn() -> void:
	var sp: Dictionary = net.spawn
	place(sp.e, sp.s, float(sp.e.off), sp.dir, 0.0)

## put the car on road e, s metres along it, dl metres right of the centre (in the driving direction), dir +1/-1, speed km/h
func place(e: Dictionary, s: float, dl: float, dir: int, kmh: float) -> void:
	var a: float = Net.hd_dir(e, s, dir)
	var p := Net.at_dir(e, s, dir, dl)
	sim.place(p.x, p.y, a, kmh / 3.6)
	hz = Net.z_at(e, s); pitch = atan(Net.slope_at(e, s) * dir)
	_safe_q.clear(); safe = {}
	crumb = {"e": e, "s": s, "dir": dir}
	locate()
	if rules:
		rules.reset(); rules.net_track()

func locate() -> void:
	var nd := net.node_at(sim.x, sim.y, hz)
	NP.node = nd
	var ne := net.pick_xway(net.nearest_edge(sim.x, sim.y, 60.0, hz), sim.x, sim.y, hz)
	if ne.is_empty():
		NP.e = {}; NP.dist = 1e9
		return
	var e: Dictionary = ne.e
	var ea := Net.hd(e, ne.s)
	var dir := 1 if cos(sim.a - ea) >= 0.0 else -1
	if e.oneway != 0:
		dir = int(e.oneway) if cos(sim.a - ea) * e.oneway >= 0.0 else -int(e.oneway)
	NP.e = e; NP.s = ne.s; NP.d = ne.d; NP.dist = ne.dist; NP.dir = dir
	NP.dl = ne.d * dir
	NP.p_hw = e.hw; NP.type = e.type; NP.name = e.name
	NP.lim = e.lim[ne.i]
	# H1: on the level of the road under you (a junction / roundabout is always on the ground)
	if nd.is_empty():
		hz = Net.z_at(e, ne.s)
		var want := atan(Net.slope_at(e, ne.s) * dir)
		pitch += (want - pitch) * 0.08
	else:
		hz = 0.0; pitch *= 0.9

## one physics step: controls -> car -> where you are -> kerbs, sand, bounds
func step(dt: float, gas: float, brake: float, steer: float) -> void:
	t += dt
	sim.step(dt, gas, brake, steer, sand)
	locate()
	if world and world.palace:   # M2 + g10: the Grand Gate opens when you stop at its line
		world.palace.update_gate(dt, Vector2(sim.x, sim.y), sim.v, sim.a)
	_track_safe(dt)
	if _check_bounds(dt):
		return
	_kerbs()
	_solids(dt)
	if traffic:
		_traffic_hits()
	rules.step(dt, 0.0, {})

func _track_safe(dt: float) -> void:
	_safe_t += dt
	if _safe_t < 0.05:
		return
	_safe_t = 0.0
	_safe_q.append({"x": sim.x, "y": sim.y, "a": sim.a})
	if _safe_q.size() > 6:
		safe = _safe_q.pop_front()

func open_in() -> bool:
	return world != null and world.in_open_ground(sim.x, sim.y)

func _check_bounds(dt: float) -> bool:
	var e: Dictionary = NP.e
	var open := open_in()
	var rural := not e.is_empty() and not Net.urban(e.type)
	sand = NP.node.is_empty() and (NP.dist > (float(e.hw) + 5.0 if not e.is_empty() else 0.0)) and not open
	offroad = rural and NP.node.is_empty() and absf(NP.dl) > e.hw + 2.5 and not open
	# g5-b (owner note 6): next to a town street the ground is packed sand — a light foot still gets you moving
	# (full desert sand stopped the car at part throttle: it felt like an invisible wall)
	sim.sand_k = float(G.tune("view.sandTown", 0.35)) if (not e.is_empty() and Net.urban(e.type)) else 1.0
	_crumb_t -= dt
	if _crumb_t <= 0.0 and not e.is_empty() and NP.node.is_empty() and NP.dist < e.hw and absf(sim.v) > 1.0:
		_crumb_t = 2.0
		crumb = {"e": e, "s": NP.s, "dir": int(e.oneway) if e.oneway != 0 else NP.dir}
	var b := net.bounds
	var out: bool = not b.has_point(Vector2(sim.x, sim.y)) or (NP.node.is_empty() and NP.dist > 60.0 and not open and not rural)
	if not out:
		return false
	var c := crumb if not crumb.is_empty() else {"e": net.spawn.e, "s": net.spawn.s, "dir": net.spawn.dir}
	place(c.e, c.s, float(c.e.off), c.dir, 0.0)
	toast.emit("Back on the road", 1.6, "hint")
	return true

func _kerbs() -> void:
	if open_in():
		return
	var nd: Dictionary = NP.node
	if not nd.is_empty() and nd.kind == "ring":
		var r := Vector2(sim.x - nd.x, sim.y - nd.y).length()
		var rv := Vector2(sim.x - nd.x, sim.y - nd.y) / maxf(r, 0.01)
		# g30-b (owner: "I hit the roundabout 2 feet before the curve"): the island stopped the car's CENTRE at Ri + 0.95,
		# i.e. at the outer edge of the flat paver apron — which looks like road. The wall is now the raised red-white
		# kerb you see (Ri - apron), tested against the car's real outline; the apron is mountable like a real one.
		var Rk: float = Net.RING.Ri - World.APRON + 0.05
		if r < Rk + 3.5:
			var ih := circle_vs_box(Vector2(nd.x, nd.y), Rk, Vector2(sim.x, sim.y), G.F(sim.a), G.RT(sim.a),
				float(sim.C.get("len", 4.6)) / 2.0 - 0.05, float(sim.C.get("width", 1.85)) / 2.0 - 0.03)
			if not ih.is_empty():
				_hit("You hit the roundabout island", ih.n, float(ih.pen))
		elif r > Net.RING.Ro + 1.0 and not _in_ring_wall(nd, r):
			# g30-b: a desert roundabout (no pavement drawn round it) has no wall in the open sand — sand + chip like any
			# road out of town; a city one stops you 1.2 m past its pavement, the same as a city street (was 0.3 m)
			var urban := (nd.edges as Array).any(func(x): return Net.urban(x.type))
			var e: Dictionary = NP.e
			var corridor: bool = not e.is_empty() and absf(NP.d) < e.hw + Net.walk_w(e.type) + 0.5
			if urban and not corridor and _ring_wall_dist(nd) > 0.9:
				_hit("You hit the kerb and a wall", -rv, 0.05)
		return
	if not nd.is_empty() or NP.e.is_empty():
		_corner_kerb(); return
	var e2: Dictionary = NP.e
	var hw: float = e2.hw
	# H1: the expressway and its ramps have crash barriers on both sides (a bridge has nothing else between you and the
	# drop); not where another road joins on the same level (a ramp leaving / merging: its own asphalt goes on)
	if e2.type == "carriage" or e2.type == "ramp":
		var out_b: float = absf(NP.dl) - (hw - 0.45)
		if out_b > 0.0 and not net.on_carriage(Vector2(sim.x, sim.y), e2, 0.6, hz):
			_hit("You hit the crash barrier", _road_right() * (-signf(NP.dl) if NP.dl != 0.0 else -1.0), out_b)
		return
	var near_corner: bool = NP.dist > hw and (NP.s < 1.5 or NP.s > e2.len - 1.5)
	if near_corner:
		_corner_kerb(); return
	if Net.urban(e2.type):
		# g5-b (owner note 6): a kerb only stops you on the way OUT. If you are already past it (a gap, a corner, the
		# desert edge of town), you can always drive back towards the road — it used to be an invisible wall both ways.
		var out_r: float = NP.dl - (hw + Net.walk_w(e2.type) + 1.2)
		var out_l: float = -hw - 4.5 - NP.dl
		var key := str(e2.get("id", e2.name)) + ":" + str(NP.dir)
		var was: Dictionary = _kerb_prev if _kerb_prev.get("k", "") == key else {}
		# v0.95: no kerb where another road's lanes are (the pavement isn't drawn there either: world.gd _walk_runs)
		if (out_r > 0.0 or out_l > 0.0) and net.on_carriage(Vector2(sim.x, sim.y), e2):
			out_r = minf(out_r, 0.0); out_l = minf(out_l, 0.0)
		# (a new nearest road with you already well outside = you were out before: no wall)
		if out_r > 0.0 and (out_r < 1.5 if was.is_empty() else float(was.r) <= 0.0):
			_hit("You hit the kerb and a wall", -_road_right(), out_r)
		elif out_l > 0.0 and (out_l < 1.5 if was.is_empty() else float(was.l) <= 0.0):
			_hit("You hit the kerb on the other side", _road_right(), out_l)
		else:
			_kerb_prev = {"k": key, "r": out_r, "l": out_l}

## g30-b: how far (m) the car's centre is outside the roundabout's wall outline
func _ring_wall_dist(nd: Dictionary) -> float:
	if world == null or not world.ring_wall.has(int(nd.nid)):
		return 99.0
	var P: PackedVector2Array = world.ring_wall[int(nd.nid)]
	var p := Vector2(sim.x, sim.y)
	var best := 1e9
	for i in P.size():
		var q := Geometry2D.get_closest_point_to_segment(p, P[i], P[(i + 1) % P.size()])
		best = minf(best, q.distance_to(p))
	return best

## g10: inside the roundabout's kerb wall (the asphalt outline incl. the arm fillets, grown by 4 m)?
func _in_ring_wall(nd: Dictionary, r: float) -> bool:
	if world == null or not world.ring_wall.has(int(nd.nid)):
		return r <= Net.RING.Ro + 4.0
	return Geometry2D.is_point_in_polygon(Vector2(sim.x, sim.y), world.ring_wall[int(nd.nid)])

## dead-end walls + (M2) the palace walls, buildings, hedges, fountain, gate, parked cars — checked everywhere, open
## ground included. #17 (owner: "the railing is a continent away and it still blocks me — no object owns one inch more
## than its own space"): every box is an exact turned box (centre, heading a, width w across, depth d along) tested
## against your car's own outline (its length and width, turned with it) — before, the car was a fixed 4.6 x 1.9 box
## grown to its upright bounding box (up to 2.3 m extra on each side when driving at an angle) and dead-end walls a
## point test with 2.2 m to spare. Returns the push out along the shortest way.
func _solids(_dt: float) -> void:
	if world == null:
		return
	var hl := float(sim.C.get("len", 4.6)) / 2.0 - 0.05
	var hw := float(sim.C.get("width", 1.85)) / 2.0 - 0.03
	var me := Vector2(sim.x, sim.y)
	var cf := G.F(sim.a); var cr := G.RT(sim.a)
	for s in world.solids:
		if s.get("off", false):
			continue
		if s.get("low", false) and hz > 3.0:   # H1: a bridge pillar is under you, not in your way
			continue
		var c := Vector2(s.x, s.y)
		if absf(c.x - me.x) > 400.0 or absf(c.y - me.y) > 400.0:
			continue
		var hit := {}
		if s.has("r"):   # round (fountain, bollard, pillar)
			hit = circle_vs_box(c, float(s.r), me, cf, cr, hl, hw)
		else:
			var a := float(s.get("a", 0.0))
			hit = box_vs_box(me, cf, cr, hl, hw, c, G.F(a), G.RT(a), float(s.d) / 2.0, float(s.w) / 2.0)
		if not hit.is_empty():
			_hit(str(s.get("what", "You hit the wall")), hit.n, float(hit.pen))

## separating axes: box A (centre ca, forward fa, right ra, half length la, half width wa) vs box B. {} = apart, else
## {n: push direction for A (out of B), pen: metres}
static func box_vs_box(ca: Vector2, fa: Vector2, ra: Vector2, la: float, wa: float, cb: Vector2, fb: Vector2, rb: Vector2, lb: float, wb: float) -> Dictionary:
	var dv := ca - cb
	if dv.length() > la + wa + lb + wb:
		return {}
	var best := 1e9; var bn := Vector2.ZERO
	for ax in [fa, ra, fb, rb]:
		var pa := la * absf(fa.dot(ax)) + wa * absf(ra.dot(ax))
		var pb := lb * absf(fb.dot(ax)) + wb * absf(rb.dot(ax))
		var dist: float = dv.dot(ax)
		var o: float = pa + pb - absf(dist)
		if o <= 0.0:
			return {}
		if o < best:
			best = o; bn = ax * (1.0 if dist >= 0.0 else -1.0)
	return {"n": bn, "pen": best}

## a round post / fountain (centre c, radius r) vs your car box: {} = apart, else {n (out of the post), pen}
static func circle_vs_box(c: Vector2, r: float, cb: Vector2, fb: Vector2, rb: Vector2, lb: float, wb: float) -> Dictionary:
	var q := c - cb
	var lx := clampf(q.dot(fb), -lb, lb); var ly := clampf(q.dot(rb), -wb, wb)
	var near := cb + fb * lx + rb * ly
	var dv := near - c
	var dd := dv.length()
	if dd >= r:
		return {}
	if dd < 1e-4:   # the post's centre is inside the car outline: out the shortest way
		var ox := lb - absf(q.dot(fb)); var oy := wb - absf(q.dot(rb))
		if ox < oy:
			return {"n": -fb * signf(q.dot(fb) + 1e-6), "pen": ox + r}
		return {"n": -rb * signf(q.dot(rb) + 1e-6), "pen": oy + r}
	return {"n": dv / dd, "pen": r - dd}

## your road's right-hand side (in your driving direction) where you are
func _road_right() -> Vector2:
	var e: Dictionary = NP.e
	if e.is_empty():
		return G.RT(sim.a)
	return G.RT(Net.hd_dir(e, NP.s, NP.dir))

func _corner_over(x: float, y: float) -> float:
	var cd := world.corner_depth(x, y)
	return cd.x - cd.y

var _kerb_prev := {}     # g5-b: last kerb distances (a kerb stops you only when you cross it outwards)
var _corner_prev := -1.0
var _corner_t := -99.0
func _corner_kerb() -> void:
	if world == null or hz > 3.0:
		return
	var cd := world.corner_depth(sim.x, sim.y)
	var over := cd.x - cd.y - 1.2
	var fresh := t - _corner_t < 0.1
	_corner_t = t
	if over > 0.0 and (_corner_prev <= 0.0 if fresh else over < 1.5):
		# #17: the push out goes down the slope of the corner depth (measured 0.3 m either way)
		var g := Vector2(_corner_over(sim.x + 0.3, sim.y) - _corner_over(sim.x - 0.3, sim.y), _corner_over(sim.x, sim.y + 0.3) - _corner_over(sim.x, sim.y - 0.3))
		if g.length() > 1e-4:
			_hit("You hit the kerb and a wall", -g.normalized(), over)
		else:
			_hit("You hit the kerb and a wall")
	else:
		_corner_prev = over

## #17 (owner: "hitting stuff physics needs work", "the camera shakes like crazy"): a hit is solid and calm. With a
## contact normal n (pointing from the obstacle to you) and the overlap pen, you are moved out of it by exactly that
## much and the part of your speed that goes INTO it stops ("a crash is a crash": no bounce back, no jump back in time).
## Without a normal (corner kerbs) the old way stays: back to where you were 0.3 s ago, standing still.
## shake = how hard the hit was (0..1); the camera turns it into a short, gentle nudge.
func _hit(what: String, n := Vector2.ZERO, pen := 0.0) -> void:
	if hit_log.size() < 40:
		hit_log.append({"what": what, "x": sim.x, "y": sim.y})
	var fv := G.F(sim.a) * sim.v + sim.push
	var into := -fv.dot(n) if n != Vector2.ZERO else absf(sim.v)
	if n != Vector2.ZERO:
		sim.x += n.x * (pen + 0.01); sim.y += n.y * (pen + 0.01)
		if into > 0.0:
			# the speed into the obstacle is gone; sliding along it is not (a car scraping a wall stops quickly: friction)
			var along := fv - n * fv.dot(n)
			var keep := along.dot(G.F(sim.a))
			sim.v = keep * 0.35 if absf(keep) > 0.3 else 0.0
		sim.push = Vector2.ZERO; sim.spin = 0.0
	else:
		if not safe.is_empty():
			sim.x = safe.x; sim.y = safe.y; sim.a = safe.a
		sim.v = 0.0; sim.push = Vector2.ZERO; sim.spin = 0.0
		_safe_q.clear(); safe = {}
	if t - _last_acc < 0.3:
		_last_acc = t   # still against it (resting / scraping): no new accident, no new shake
		return
	var new_acc := t - _last_acc >= 1.5
	_last_acc = t
	var kmh := into * 3.6
	if kmh < 2.0:
		return   # creeping into it at walking pace: you just stop
	shake = maxf(shake, clampf(kmh / 40.0, 0.12, 1.0))
	if new_acc:
		accident.emit(what)
		vib.emit(200)

# ---------------------------------------------------------------- v0.85 crashes with traffic (P11, web crash())
## g6-b (owner: "a crash is a crash, nobody goes anywhere, someone backs out and we go our own way"): on impact both
## cars stop dead where they are — no bounce, no slide, no spin. You are only moved out of the overlap. The other car
## puts its hazards on, honks once and waits while you are close; you reverse away and ~2 s after you are clear it
## drives on. Under 10 km/h = mistake "tap", harder = an accident (a mistake, not a fine).
var _last_crash := -99.0
func _traffic_hits() -> void:
	var L := float(sim.C.get("len", 4.8)); var W := float(sim.C.get("width", 1.85))
	var me := Traffic.circles(sim.x, sim.y, sim.a, L, W)
	for c in traffic.cars:
		if not c.active or absf(c.x - sim.x) > 12.0 or absf(c.y - sim.y) > 12.0 or absf(float(c.z) - hz) > 3.0:
			continue
		var cs := Traffic.circles(c.x, c.y, c.a, c.len, c.width)
		var hit := {}
		for A in me:
			for B in cs:
				var dv := Vector2(A.x - B.x, A.y - B.y)
				var dist := dv.length()
				var pen: float = A.z + B.z - dist
				if pen > 0.0 and (hit.is_empty() or pen > float(hit.pen)):
					hit = {"A": Vector2(A.x, A.y), "pen": pen, "n": dv / dist if dist > 1e-6 else Vector2(1, 0)}
		if not hit.is_empty():
			_crash(c, hit)
			break

func _crash(o, hit: Dictionary) -> void:
	var f := G.F(sim.a); var r := G.RT(sim.a)
	var nrm: Vector2 = hit.n
	var vm := f * sim.v + sim.push
	var vr := vm - G.F(o.a) * float(o.v)
	var vn := vr.dot(nrm)
	sim.x += nrm.x * (float(hit.pen) + 0.02); sim.y += nrm.y * (float(hit.pen) + 0.02)
	if vn >= -0.05:
		return   # already separating: just resting against it
	sim.v = 0.0
	sim.push = Vector2.ZERO
	sim.spin = 0.0
	var kmh := absf(vn) * 3.6
	o.v = 0.0; o.crash_t = 6.0; o.honked = false
	shake = clampf(kmh / 40.0, 0.15, 0.7)
	if t - _last_crash < 2.0:
		return
	_last_crash = t
	crashed.emit(kmh)
	if kmh < 10.0:
		rules.mistake("tap", {"once": "tap%d" % int(rules.RUN.t / 10.0)})
	else:
		rules.mistake("accident", {"once": "acc%d" % int(rules.RUN.t), "en": "Accident: you crashed into a car at %d km/h" % roundi(kmh)})
