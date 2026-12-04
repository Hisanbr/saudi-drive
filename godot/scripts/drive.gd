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

func _init(n: Net, w: World, car: Dictionary) -> void:
	net = n; world = w
	sim = CarSim.new(car)
	rules = Rules.new(self)

func start_at_spawn() -> void:
	var sp: Dictionary = net.spawn
	place(sp.e, sp.s, float(sp.e.off), sp.dir, 0.0)

## put the car on road e, s metres along it, dl metres right of the centre (in the driving direction), dir +1/-1, speed km/h
func place(e: Dictionary, s: float, dl: float, dir: int, kmh: float) -> void:
	var a: float = e.a + (0.0 if dir > 0 else PI)
	var p := Vector2(e.x0, e.y0).lerp(Vector2(e.x1, e.y1), clampf(s / e.len, 0.0, 1.0))
	var r := G.RT(a)
	sim.place(p.x + r.x * dl, p.y + r.y * dl, a, kmh / 3.6)
	_safe_q.clear(); safe = {}
	crumb = {"e": e, "s": s, "dir": dir}
	locate()
	if rules:
		rules.reset(); rules.net_track()

func locate() -> void:
	var nd := net.node_at(sim.x, sim.y)
	NP.node = nd
	var ne := net.nearest_edge(sim.x, sim.y)
	if ne.is_empty():
		NP.e = {}; NP.dist = 1e9
		return
	var e: Dictionary = ne.e
	var dir := 1 if cos(sim.a - e.a) >= 0.0 else -1
	if e.oneway != 0:
		dir = int(e.oneway) if cos(sim.a - e.a) * e.oneway >= 0.0 else -int(e.oneway)
	NP.e = e; NP.s = ne.s; NP.d = ne.d; NP.dist = ne.dist; NP.dir = dir
	NP.dl = ne.d * dir
	NP.p_hw = e.hw; NP.type = e.type; NP.name = e.name
	NP.lim = e.lim[ne.i]

## one physics step: controls -> car -> where you are -> kerbs, sand, bounds
func step(dt: float, gas: float, brake: float, steer: float) -> void:
	t += dt
	sim.step(dt, gas, brake, steer, sand)
	locate()
	_track_safe(dt)
	if _check_bounds(dt):
		return
	_kerbs()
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
		elif r > Net.RING.Ro + 4.0:
			var e: Dictionary = NP.e
			var corridor: bool = not e.is_empty() and absf(NP.d) < e.hw + Net.walk_w(e.type) + 0.5
			if not corridor:
				_hit("You hit the kerb and a wall")
		return
	if not nd.is_empty() or NP.e.is_empty():
		_corner_kerb(); return
	var e2: Dictionary = NP.e
	var hw: float = e2.hw
	var near_corner: bool = NP.dist > hw and (NP.s < 1.5 or NP.s > e2.len - 1.5)
	if near_corner:
		_corner_kerb(); return
	if Net.urban(e2.type):
		if NP.dl > hw + Net.walk_w(e2.type) + 1.2:
			_hit("You hit the kerb and a wall")
		elif NP.dl < -hw - 4.5:
			_hit("You hit the kerb on the other side")
	# dead-end walls
	for s in world.solids if world else []:
		var rel := Vector2(sim.x - s.x, sim.y - s.y)
		var f := G.F(s.a); var rr := G.RT(s.a)
		if absf(rel.dot(rr)) < s.w / 2 and absf(rel.dot(f)) < s.d / 2 + 2.2:
			_hit("You hit the wall")

func _corner_kerb() -> void:
	if world == null:
		return
	var cd := world.corner_depth(sim.x, sim.y)
	if cd.x > cd.y + 1.2:
		_hit("You hit the kerb and a wall")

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
