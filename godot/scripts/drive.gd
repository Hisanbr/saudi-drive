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
		if r < Net.RING.Ri + 0.95:
			_hit("You hit the roundabout island")
		elif r > Net.RING.Ro + 1.0 and not _in_ring_wall(nd, r):
			var e: Dictionary = NP.e
			var corridor: bool = not e.is_empty() and absf(NP.d) < e.hw + Net.walk_w(e.type) + 0.5
			if not corridor:
				_hit("You hit the kerb and a wall")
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
			_hit("You hit the crash barrier")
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
			_hit("You hit the kerb and a wall")
		elif out_l > 0.0 and (out_l < 1.5 if was.is_empty() else float(was.l) <= 0.0):
			_hit("You hit the kerb on the other side")
		else:
			_kerb_prev = {"k": key, "r": out_r, "l": out_l}

## g10: inside the roundabout's kerb wall (the asphalt outline incl. the arm fillets, grown by 4 m)?
func _in_ring_wall(nd: Dictionary, r: float) -> bool:
	if world == null or not world.ring_wall.has(int(nd.nid)):
		return r <= Net.RING.Ro + 4.0
	return Geometry2D.is_point_in_polygon(Vector2(sim.x, sim.y), world.ring_wall[int(nd.nid)])

## dead-end walls + (M2) the palace walls, buildings, hedges, fountain, gate — checked everywhere, open ground included
func _solids(dt: float) -> void:
	if world == null:
		return
	var cf := G.F(sim.a); var cr := G.RT(sim.a)
	for s in world.solids:
		var rel := Vector2(sim.x - s.x, sim.y - s.y)
		if not s.get("pal", false):
			var f0 := G.F(s.a); var r0 := G.RT(s.a)
			if absf(rel.dot(r0)) < s.w / 2 and absf(rel.dot(f0)) < s.d / 2 + 2.2:
				_hit("You hit the wall")
			continue
		if s.get("off", false):
			continue
		if s.get("low", false) and hz > 3.0:   # H1: a bridge pillar is under you, not in your way
			continue
		if s.has("r"):   # round (fountain, bollard)
			if rel.length() < float(s.r) + 1.15:
				_hit(s.what)
			continue
		# box vs your car (2.3 m half length, 0.95 m half width), axis-aligned palace boxes
		var ex := absf(cf.x) * 2.3 + absf(cr.x) * 0.95
		var ey := absf(cf.y) * 2.3 + absf(cr.y) * 0.95
		if absf(rel.x) < s.w / 2 + ex and absf(rel.y) < s.d / 2 + ey:
			_hit(s.what)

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
		_hit("You hit the kerb and a wall")
	else:
		_corner_prev = over

func _hit(what: String) -> void:
	if t - _last_acc < 0.3:
		# still against it: keep the car out
		if not safe.is_empty():
			sim.x = safe.x; sim.y = safe.y; sim.a = safe.a
		return
	var new_acc := t - _last_acc >= 1.5
	_last_acc = t
	if not safe.is_empty():
		sim.x = safe.x; sim.y = safe.y; sim.a = safe.a
		sim.v = -signf(sim.v) * minf(1.5, absf(sim.v) * 0.15)
	else:
		sim.v = 0.0
	_safe_q.clear(); safe = {}
	shake = 0.6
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
