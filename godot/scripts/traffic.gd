class_name Traffic
extends RefCounted
## v0.85 TRAFFIC (port of the web's 05-traffic + highway behaviour): cars drive the whole road network — they pick legal
## turns, keep their distance (IDM-style, you included), obey lights, STOP signs and pedestrian-crossing lights, give way
## at give-way lines and roundabouts, wait for oncoming cars before turning left, never drive into a busy junction box,
## slow for bumps, avoid lanes closed by road works and signal before turns. On the freeway they overtake on the left,
## keep right (polite / normal / stubborn drivers), and flash a slow driver in a left lane. A pool is kept around you
## (spawn 120–380 m away, gone past 480 m). Logic only: TrafficView draws the cars. Numbers: data/tuning.json traffic.
##
## Lanes: kr = lane counted from the RIGHT (0 = right lane), like the web; offset from the road centre =
## med/2 + LANE · (lanes − 1 − kr + 0.5).

signal honk(x: float, y: float, kind: String)       # kind: "block" | "crash"
signal banner(text: String, secs: float)

class TCar:
	var id := 0
	var active := false
	var look := "sedan"         # sedan | taxi | pickup | cls
	var color := Color.WHITE
	var len := 4.8
	var width := 1.85
	var e: Dictionary = {}
	var dir := 1
	var s := 0.0
	var kr := 0                 # target lane (from the right)
	var kf := 0.0               # lane right now (moves smoothly on the freeway)
	var mode := "edge"          # edge | node
	var u := 0.0
	var nx: Dictionary = {}     # plan through the next node {n, to, kr, turn, pts, cum, away}
	var v := 0.0
	var v0 := 0.85
	var x := 0.0
	var y := 0.0
	var z := 0.0                # H1: height above the ground (on a bridge / ramp)
	var a := 0.0
	var acc := 0.0
	var stopped := false
	var stop_t := 0.0
	var box_t := 0.0
	var block_t := 0.0
	var crash_t := 0.0
	var honked := false
	var pers := "normal"
	var left_t := 0.0
	var drift_t := 60.0
	var lc_t := 0.0
	var lc_sig := 0
	var told_stub := false
	var flashed := false
	var flash_t := 0.0
	var slow := false
	var rel_p := 99.0           # last distance ahead of you (overtaking-on-the-right check)
	var laps := 0.0             # angle driven round the current roundabout (N4)
	var ring_hold := 0.0
	var pass_t := 0.0
	var go_amber := false
	var vmax := 0.0             # M8: a mission car's own top speed (m/s, 0 = none: the limit × v0) — a truck stays slow
	var parked := false         # M8: a mission car parked at the kerb (kf outside the lanes) — stays put until it pulls out

var net: Net
var world: World
var d: Drive                    # your car (the player); its rules give the light cycles
var cars: Array = []
var on := true
var max_n := 16
var t := 0.0
var spawn_t := 0.0
var ask_t := -99.0              # you flashed / honked (asking the car ahead to move over)
var flash_t := -99.0
var V: Array = []               # vehicles this step (cars + you)
var rng := RandomNumberGenerator.new()
var prng := RandomNumberGenerator.new()   # personalities: own stream
var TU: Dictionary
var max_ring_laps := 0.0        # test: the most anyone went round a roundabout
var ran_red := 0                # test: cars that drove into a junction on red (must stay 0)
var prefer: Array = []          # M6 (mission 7, rush hour): [{e, dir}] your route ahead — new cars favour it (beyond view)

func _init(n: Net, w: World, drive: Drive, density := "normal") -> void:
	net = n; world = w; d = drive
	TU = G.tune("traffic", {})
	rng.seed = 7; prng.seed = 4242
	var mx: Dictionary = TU.get("max", {"pc": 24, "phone": 16})
	var base: float = float(mx.get("phone" if G.is_phone() else "pc", 20))
	max_n = roundi(base * {"off": 0.0, "light": 0.5, "normal": 1.0, "busy": 1.4}.get(density, 1.0))
	on = max_n > 0
	_find_closed()
	for i in max_n:
		var c := TCar.new()
		c.id = i
		cars.append(c)

## g5-b: roads traffic never uses — private (Palace Drive), the practice loop + its access, and any road that only leads
## to them (Palace Road ends at the palace / practice junction: traffic would get stuck there with nowhere to go)
var closed := {}
func _find_closed() -> void:
	for e in net.edges:
		if e.get("private", false) or e.get("practice", false):
			closed[e.id] = true
	for e in net.edges:
		if closed.has(e.id):
			continue
		for m in [e.n0, e.n1]:
			if m.kind != "junction":
				continue
			var other := 0
			for o in m.edges:
				if not is_same(o, e) and not closed.has(o.id):
					other += 1
			if other == 0:
				closed[e.id] = true

static func lane_off(e: Dictionary, kr: float) -> float:
	return float(e.med) / 2.0 + Net.LANE * (float(e.lanes) - 1.0 - kr + 0.5)

static func dn_of(c) -> float:
	return (float(c.e.len) - c.s) if c.dir > 0 else c.s

func _node_ahead(c: TCar) -> Dictionary:
	return c.e.n1 if c.dir > 0 else c.e.n0

func turn_of(n: Dictionary, from: Dictionary, to: Dictionary) -> String:
	var tt := G.wrapA(net.edge_end(to, n).hIn + PI - net.edge_end(from, n).hIn)
	return Net.turn_k(tt, to)

func _player() -> Dictionary:
	if d == null:
		return {}
	return {"is_player": true, "x": d.sim.x, "y": d.sim.y, "z": d.hz, "a": d.sim.a, "v": absf(d.sim.v)}

## H1: height of a vehicle (traffic car or you)
static func z_of(o) -> float:
	return float(o.get("z", 0.0)) if o is Dictionary else float(o.z)

# ---------------------------------------------------------------- paths through a node
static func _cum(P: PackedVector2Array) -> PackedFloat32Array:
	var c := PackedFloat32Array(); c.resize(P.size())
	for i in range(1, P.size()):
		c[i] = c[i - 1] + P[i].distance_to(P[i - 1])
	return c

func _bez(out: PackedVector2Array, a: Vector2, b: Vector2, cc: Vector2, e: Vector2) -> void:
	var L := a.distance_to(e) + 2.0
	var n := maxi(4, ceili(L / 1.5))
	for i in range(1, n + 1):
		var tt := float(i) / n
		var uu := 1.0 - tt
		out.append(a * uu * uu * uu + b * 3.0 * uu * uu * tt + cc * 3.0 * uu * tt * tt + e * tt * tt * tt)

## the line through node n from road e (going dir, lane kin) to road `to` (lane kout); same shapes as the autopilot
func node_path(n: Dictionary, e: Dictionary, dir: int, kin: float, to: Dictionary, kout: float, turn: String) -> PackedVector2Array:
	var P := PackedVector2Array()
	var s_end: float = float(e.len) if dir > 0 else 0.0
	var A := Net.at_dir(e, s_end, dir, lane_off(e, kin))
	var away: int = net.edge_end(to, n).away
	var s_out: float = 0.0 if away > 0 else float(to.len)
	var B := Net.at_dir(to, s_out, away, lane_off(to, kout))
	var h_in := Net.hd_dir(e, s_end, dir)
	var h_out := Net.hd_dir(to, s_out, away)
	P.append(A)
	if n.kind == "ring":
		var Cn := Vector2(n.x, n.y)
		var Rl: float = Net.RING.Rl
		var th_in := atan2((A - Cn).y, (A - Cn).x)
		var th_out := atan2((B - Cn).y, (B - Cn).x)
		var dth := fposmod(th_out - th_in, TAU)
		if dth < 0.6:
			dth += TAU
		var e1 := Cn + Vector2(cos(th_in + 0.35), sin(th_in + 0.35)) * Rl
		_bez(P, A, A + G.F(h_in) * 5.0, e1 - Vector2(-sin(th_in + 0.35), cos(th_in + 0.35)) * 4.0, e1)
		var th := th_in + 0.35
		while th < th_in + dth - 0.35:
			th += 0.08
			P.append(Cn + Vector2(cos(th), sin(th)) * Rl)
		var e2 := Cn + Vector2(cos(th_in + dth - 0.35), sin(th_in + dth - 0.35)) * Rl
		_bez(P, e2, e2 + Vector2(-sin(th_in + dth - 0.35), cos(th_in + dth - 0.35)) * 4.0, B - G.F(h_out) * 5.0, B)
		return P
	var k2: float = A.distance_to(B) * 0.45
	var ka := k2
	var kb := k2
	var fi := G.F(h_in); var fo := G.F(h_out)
	var den := fi.cross(fo)
	var turn_a := absf(G.wrapA(h_out - h_in))
	if (turn == "R" or turn == "L") and absf(den) > 0.2 and absf(turn_a - PI / 2.0) > 0.26:
		var t1 := (B - A).cross(fo) / den
		var t2 := (B - A).cross(fi) / den
		if t1 > 0.0 and t2 > 0.0 and t1 < A.distance_to(B) * 1.6 and t2 < A.distance_to(B) * 1.6:
			ka = t1 * 0.85; kb = t2 * 0.85
	_bez(P, A, A + fi * ka, B - fo * kb, B)
	_clear_corners(P, n)
	return P

func _clear_corners(P: PackedVector2Array, nd: Dictionary) -> void:
	if world == null:
		return
	for c in world.corners:
		if absf(c.c.x - nd.x) > float(nd.B) + 30.0 or absf(c.c.y - nd.y) > float(nd.B) + 30.0:
			continue
		var need: float = float(c.R) + 2.3
		for i in range(1, P.size() - 1):
			var w: Vector2 = P[i] - c.c
			if w.length() < need and w.length() > 0.01:
				P[i] = c.c + w.normalized() * need

## what a car does at the node it drives to: exit road, lane, path (web tfPlan)
func plan(c: TCar, no_exit := false) -> Dictionary:
	var n := _node_ahead(c)
	if n.kind != "junction" and n.kind != "ring":
		return {}
	var opts: Array = []
	var w: Array = []
	for o in n.edges:
		if closed.has(o.id):   # g5-b: private / practice / roads that only lead there
			continue
		if is_same(o, c.e) and not (n.kind == "ring" and n.edges.size() == 1):
			continue
		var away: int = net.edge_end(o, n).away
		if int(o.oneway) != 0 and int(o.oneway) != away:
			continue
		var banned := false
		for b in n.get("bans", []):
			if is_same(b.from, c.e) and is_same(b.to, o):
				banned = true
		if banned:
			continue
		var tk := "ring" if n.kind == "ring" else turn_of(n, c.e, o)
		if tk == "U":
			continue
		if (no_exit or c.vmax > 0.0) and str(o.def.get("ramp", "")) == "exit":   # (a mission's truck stays on)   # H1: missed its exit: carries on
			continue
		opts.append(o)
		w.append(1.0 if n.kind == "ring" else {"S": 3.0, "R": 2.0, "L": 1.4}.get(tk, 0.5))
	if opts.is_empty():
		return {}
	var tot := 0.0
	for x in w:
		tot += x
	var r := rng.randf() * tot
	var to: Dictionary = opts[0]
	for i in opts.size():
		r -= w[i]
		if r <= 0.0:
			to = opts[i]; break
	var turn := "ring" if n.kind == "ring" else turn_of(n, c.e, to)
	var lo: int = int(to.lanes)
	var away2: int = net.edge_end(to, n).away
	var kout := 0
	if turn == "L":
		kout = lo - 1
	elif turn == "S":
		kout = mini(c.kr, lo - 1)
	if lo >= 2:
		for wk in to.get("works", []):
			if int(wk.dir) == away2:
				kout = maxi(kout, 1)
	var P := node_path(n, c.e, c.dir, float(c.kr), to, float(kout), turn)
	return {"n": n, "to": to, "kr": kout, "turn": turn, "pts": P, "cum": _cum(P), "away": away2, "kin": float(c.kr)}

# ---------------------------------------------------------------- who is where
## gap to the nearest vehicle in front (narrow cone ahead), or 99
func gap_ahead(me, V2: Array, x: float, y: float, h: float, half_w := 1.9) -> Dictionary:
	var f := G.F(h); var r := G.RT(h)
	var g := 99.0; var lv := 0.0; var lead = null
	var mz := z_of(me) if me != null else (d.hz if d else 0.0)
	for o in V2:
		if is_same(o, me):
			continue
		if absf(z_of(o) - mz) > 3.0:   # H1: on the bridge over / the road under: not in the way
			continue
		var dx: float = o.x - x; var dy: float = o.y - y
		if absf(dx) > 45.0 or absf(dy) > 45.0:
			continue
		var ov: float = o.v
		if cos(float(o.a) - h) < -0.3 and ov < 1.0:
			continue   # a car facing us and waiting (its own lane) is not in our way
		var al := dx * f.x + dy * f.y
		var lat := dx * r.x + dy * r.y
		var olen: float = 4.6 if (o is Dictionary) else (o.len * 0.5 + 2.35)
		var hw2 := half_w if al > 10.0 else maxf(half_w, 2.3)   # close up: anything that overlaps a little counts
		if al > 0.5 and al < 45.0 and absf(lat) < hw2 and al - olen < g:
			g = al - olen; lv = ov; lead = o
	return {"g": g, "lv": lv, "lead": lead}

## is there a vehicle with priority over someone entering node n from road e? (traffic + autopilot)
func prio_conflict(n: Dictionary, e: Dictionary, me, V2: Array):
	for o in V2:
		if is_same(o, me):
			continue
		var ov: float = o.v
		if z_of(o) > 3.0:   # H1: up on a bridge, never in a junction (they are all on the ground)
			continue
		if n.kind == "ring":
			var dx: float = float(o.x) - n.x; var dy: float = float(o.y) - n.y
			if Vector2(dx, dy).length() > Net.RING.Ro + 0.5:
				continue
			var fe := G.F(net.edge_end(e, n).hIn + PI)
			var thE := atan2(fe.y, fe.x)
			var th := atan2(dy, dx)
			var dl := G.wrapA(thE - th)
			if dl > -0.35 and dl < 1.3:
				return o
			continue
		var oe: Dictionary
		var dn: float
		if o is Dictionary:
			var R := d.rules
			if is_same(R.NP.get("node", {}), n):
				if ov > 1.0:
					return o
				continue
			var ap := R.approach_of()
			if ap.is_empty() or not is_same(ap.n, n):
				continue
			oe = ap.e; dn = ap.dn
		else:
			if o.mode == "node":
				if is_same(o.nx.get("n"), n) and ov > 1.0:
					return o
				continue
			if not is_same(_node_ahead(o), n):
				continue
			oe = o.e; dn = dn_of(o)
		if is_same(oe, e):
			continue
		var ctl: String = n.ctl.get(oe.id, "prio")
		if ctl != "prio" and not (ctl == "light" and d.rules.cycle_st(n, oe) == "green"):
			continue
		if ov > 2.0 and dn < maxf(32.0, ov * 5.5) and dn / maxf(ov, 1.0) < 5.5:
			return o
	return null

## someone from another road is still crossing the junction box: don't drive into it
func box_busy(n: Dictionary, e: Dictionary, me, V2: Array):
	for o in V2:
		if is_same(o, me):
			continue
		var inbox := false
		if o is Dictionary:
			var R := d.rules
			inbox = not R.NP.get("node", {}).is_empty() and is_same(R.NP.node, n) and not is_same(R.NP.get("from", {}), e)
		else:
			inbox = o.mode == "node" and is_same(o.nx.get("n"), n) and not is_same(o.e, e)
		if inbox and float(o.v) > 0.5:
			return o
	return null

## turning left across oncoming traffic: wait for vehicles coming straight from the opposite road
func oncoming(n: Dictionary, e: Dictionary, me, V2: Array):
	for o in V2:
		if is_same(o, me):
			continue
		var oe: Dictionary
		var dn: float
		if o is Dictionary:
			var ap := d.rules.approach_of()
			if ap.is_empty() or not is_same(ap.n, n):
				continue
			oe = ap.e; dn = ap.dn
		elif o.mode == "node":
			if is_same(o.nx.get("n"), n) and not is_same(o.e, e) and turn_of(n, e, o.e) == "S" and o.v > 1.0:
				return o
			continue
		else:
			if not is_same(_node_ahead(o), n):
				continue
			oe = o.e; dn = dn_of(o)
		if is_same(oe, e) or turn_of(n, e, oe) != "S":
			continue
		if float(o.v) > 2.0 and dn < 35.0 and dn / maxf(float(o.v), 1.0) < 4.0:
			return o
	return null

# ---------------------------------------------------------------- spawning
func _pick_look() -> String:
	var mix: Array = TU.get("mix", [["sedan", 1.0]])
	var tot := 0.0
	for m in mix:
		tot += float(m[1])
	var r := rng.randf() * tot
	for m in mix:
		r -= float(m[1])
		if r <= 0.0:
			return m[0]
	return mix[0][0]

func _pick_pers() -> String:
	var H: Dictionary = G.tune("highway", {})
	var r := prng.randf()
	var p := float(H.get("polite", 0.15))
	return "polite" if r < p else ("normal" if r < p + float(H.get("normal", 0.78)) else "stubborn")

func spawn(near: bool) -> void:
	var c: TCar = null
	for q in cars:
		if not q.active:
			c = q; break
	if c == null or d == null:
		return
	var P := Vector2(d.sim.x, d.sim.y)
	var SP: Array = TU.get("spawn", [120, 380])
	var dmin: float = float(TU.get("spawnNear", 40)) if near else float(SP[0])
	var dmax: float = float(SP[1])
	var cand: Array = []
	for e in net.edges:
		if float(e.len) < 30.0 or closed.has(e.id):
			continue
		if (e.bb as Rect2).grow(dmax).has_point(P):
			cand.append(e)
	if cand.is_empty():
		return
	var NPe: Dictionary = d.NP.get("e", {})
	var pref: Array = prefer.filter(func(it): return cand.has(it.e)) if not near else []
	var on_route := not pref.is_empty() and rng.randf() < 0.75
	for tries in (40 if on_route else 14):
		var pick: Dictionary = pref[rng.randi() % pref.size()] if on_route else {}
		var e: Dictionary = pick.e if on_route else (NPe if (not NPe.is_empty() and float(NPe.len) > 1500.0 and rng.randf() < 0.75) else cand[rng.randi() % cand.size()])
		var s := 8.0 + rng.randf() * (float(e.len) - 16.0)
		var dir := (int(pick.dir) if on_route else (1 if rng.randf() < 0.5 else -1))
		if int(e.oneway) != 0:
			dir = int(e.oneway)
		var lanes: int = int(e.lanes)
		var kr := rng.randi() % lanes
		for wk in e.get("works", []):
			if int(wk.dir) == dir and lanes >= 2:
				kr = 1
		var p := Net.at_dir(e, s, dir, lane_off(e, kr))
		var dd := p.distance_to(P)
		if dd < dmin or dd > dmax:
			continue
		if not near and in_view(p):
			continue   # v0.90: never pop up in front of you
		if ((float(e.len) - s) if dir > 0 else s) < 70.0:
			continue   # never appear right before a junction (it might be red and too close to stop)
		var clash := false
		for o in cars:
			if o.active and Vector2(o.x, o.y).distance_to(p) < 14.0:
				clash = true; break
		if clash:
			continue
		var fw: bool = Net.fwy(e.type)
		c.look = _pick_look()
		var key: String = "sedan" if c.look == "taxi" else c.look
		var CD := G.car(key)
		c.len = float(CD.get("len", 4.8)); c.width = float(CD.get("width", 1.85))
		var cols: Array = TU.get("colors", ["#ffffff"])
		c.color = Color.WHITE if c.look == "taxi" else Color.html(cols[rng.randi() % cols.size()])
		c.slow = c.look == "pickup" and fw and rng.randf() < 0.3
		c.active = true; c.e = e; c.s = s; c.dir = dir; c.kr = 0 if c.slow else kr; c.kf = float(c.kr)
		c.mode = "edge"; c.u = 0.0; c.nx = {}; c.stopped = false; c.stop_t = 0.0; c.box_t = 0.0; c.block_t = 0.0
		c.crash_t = 0.0; c.honked = false; c.lc_t = 0.0; c.lc_sig = 0; c.laps = 0.0; c.ring_hold = 0.0; c.go_amber = false
		var li := net.idx_at(e, s)
		c.v = minf(float(e.lim[li]), 130.0) / 3.6 * 0.8
		c.v0 = (0.62 + rng.randf() * 0.08) if c.slow else ((0.82 + rng.randf() * 0.3) if fw else (0.78 + rng.randf() * 0.17))
		if on_route:
			c.v0 = 0.68 + rng.randf() * 0.1   # rush hour: a little slower than you, so you catch up and follow
		c.x = p.x; c.y = p.y; c.a = Net.hd_dir(e, s, dir)
		c.pers = _pick_pers(); c.left_t = 0.0; c.told_stub = false; c.flashed = false; c.rel_p = 99.0
		var dr: Array = G.tune("highway.normalDrift", [45, 90])
		c.drift_t = float(dr[0]) + prng.randf() * (float(dr[1]) - float(dr[0]))
		return

## v0.90 (owner note 14): is this point where you would see a car appear / vanish? (ahead within ±75°, nearer than 330 m,
## or anywhere within 60 m). k widens the cone, far = the distance used
func in_view(p: Vector2, k := 1.0, far := -1.0) -> bool:
	if d == null:
		return false
	var P := Vector2(d.sim.x, d.sim.y)
	var S: Array = TU.get("seen", [330, 75])
	var dd := p.distance_to(P)
	if dd < 60.0:
		return true
	if dd > (far if far > 0.0 else float(S[0])):
		return false
	var f := G.F(d.sim.a)
	return (p - P).normalized().dot(f) > cos(deg_to_rad(float(S[1]) * k))

## test hook: put a traffic car on road e, s metres along, direction dir, lane kr (0 = right), speed km/h
func put(e: Dictionary, s: float, dir: int, kr := 0, kmh := 30.0, pers := "normal", look := "sedan") -> TCar:
	var c: TCar = null
	for q in cars:
		if not q.active:
			c = q; break
	if c == null:
		c = TCar.new(); c.id = cars.size(); cars.append(c)
	var p := Net.at_dir(e, s, dir, lane_off(e, kr))
	c.look = look; var CD := G.car("sedan" if look == "taxi" else look); c.len = float(CD.get("len", 4.8)); c.width = float(CD.get("width", 1.85))
	c.active = true; c.e = e; c.s = s; c.dir = dir; c.kr = kr; c.kf = float(kr); c.mode = "edge"; c.u = 0.0; c.nx = {}
	c.stopped = false; c.stop_t = 0.0; c.box_t = 0.0; c.block_t = 0.0; c.crash_t = 0.0; c.honked = false
	c.v = kmh / 3.6; c.v0 = 0.85; c.x = p.x; c.y = p.y; c.z = Net.z_at(e, s); c.a = Net.hd_dir(e, s, dir); c.pers = pers; c.left_t = 0.0
	c.told_stub = false; c.flashed = false; c.lc_t = 0.0; c.lc_sig = 0; c.rel_p = 99.0; c.laps = 0.0; c.slow = false
	c.color = Color.WHITE; c.parked = false; c.vmax = 0.0
	return c

func reset_all() -> void:
	for c in cars:
		c.active = false
	if not on:
		return
	for i in max_n:
		spawn(true)

func active_count() -> int:
	var n := 0
	for c in cars:
		if c.active:
			n += 1
	return n

# ---------------------------------------------------------------- one update (per frame; long frames in pieces)
func update(dt: float) -> void:
	if not on:
		return
	var left := dt
	while left > 0.0:
		var h := minf(left, 0.05)
		_update(h)
		left -= h

func _update(dt: float) -> void:
	t += dt
	V = []
	for c in cars:
		if c.active:
			V.append(c)
	var pl := _player()
	if not pl.is_empty():
		V.append(pl)
		var R := d.rules
		if R.C.get("flash", false) or R.C.get("horn", false):
			ask_t = t
	spawn_t -= dt
	if spawn_t <= 0.0:
		spawn_t = 0.6
		if active_count() < max_n:
			spawn(false)
	for c in cars:
		if c.active:
			_car(c, dt)

func _car(c: TCar, dt: float) -> void:
	# gridlock breaker: stuck inside a junction box -> quietly leaves (the pool respawns it elsewhere)
	c.box_t = (c.box_t + dt) if (c.mode == "node" and c.v < 0.3) else 0.0
	if c.box_t > float(TU.get("boxLeave", 20)) and not in_view(Vector2(c.x, c.y)):
		c.active = false; return
	var pos := Vector2(c.x, c.y)
	var h := c.a
	var lim := 13.0
	var d_stop := 99.0
	if c.mode == "edge":
		var e := c.e
		var dn := dn_of(c)
		var n := _node_ahead(c)
		if Net.fwy(e.type):
			_highway(c, e, dt)
		elif c.parked:
			c.lc_sig = 0
		elif absf(c.kf - c.kr) > 0.01:
			c.kf += signf(c.kr - c.kf) * minf(absf(c.kr - c.kf), dt * 0.5)   # city lane change (~2 s), signalling
			c.lc_sig = -1 if c.kr > c.kf else 1
		else:
			c.kf = float(c.kr); c.lc_sig = 0
		var li := net.idx_at(e, c.s)
		lim = minf(float(e.lim[li]), 150.0) / 3.6
		# H1: on the expressway a car knows its exit early (it needs the room to get over to the right lane)
		if c.nx.is_empty() and dn < (460.0 if e.type == "carriage" else 70.0):
			c.nx = plan(c)
			if c.nx.is_empty():
				if dn < 4.0 and not in_view(Vector2(c.x, c.y)):
					c.active = false; return
				d_stop = dn
		# pedestrian crossings (own lights + people on the road), bumps
		for cs in e.crossings:
			var dd := (float(cs) - c.s) * c.dir
			if dd > 0.0 and dd < 45.0:
				var cc := d.rules.crossing_cycle(e, float(cs))
				var can := c.v * 0.8 + c.v * c.v / 10.0 < dd - 2.0
				if cc.st == "red" or (cc.st == "amber" and can) or d.rules.walker_on_road(e, float(cs)):
					d_stop = minf(d_stop, dd - 3.0)
		# M6: people crossing in a mission (anywhere on the street): stop short of them
		if d and not d.mission_peds.is_empty():
			var cf := G.F(c.a); var crt := G.RT(c.a)
			for wp in d.mission_peds:
				var rel: Vector2 = wp - pos
				var al := rel.dot(cf)
				if al > 0.0 and al < 45.0 and absf(rel.dot(crt)) < 3.0:
					d_stop = minf(d_stop, al - c.len * 0.5 - 2.5)
		for bs in e.bumps:
			var db := (float(bs) - c.s) * c.dir
			if db > -1.0 and db < 30.0:
				lim = minf(lim, (18.0 + maxf(db, 0.0) * 0.8) / 3.6)
		if not c.nx.is_empty():
			# get into the right lane for the turn: right turns from the right lane, left turns from the inner lane
			var lanes3: int = int(e.lanes)
			if lanes3 >= 2 and not Net.fwy(e.type) and dn > 4.0 and absf(c.kf - c.kr) < 0.01:
				var want_k := c.kr
				if c.nx.turn == "R":
					want_k = 0
				elif c.nx.turn == "L":
					want_k = lanes3 - 1
				if want_k != c.kr:
					var nk := c.kr + (1 if want_k > c.kr else -1)
					if lane_occupied(e, c.dir, c.s, float(nk), 9.0, maxf(16.0, c.v * 1.6 + 6.0), c) == null:
						c.kr = nk   # (ahead: room for its speed, so it never cuts in right behind someone)
				# still in the wrong lane close to the junction: wait for a gap instead of turning across the next lane
				var right_lane: bool = (c.nx.turn == "R" and c.kr == 0) or (c.nx.turn == "L" and c.kr == lanes3 - 1) or c.nx.turn == "S" or c.nx.turn == "ring"
				if not right_lane and dn < 10.0:
					d_stop = minf(d_stop, dn + 0.2)
			if c.nx.turn != "S" and str(c.nx.to.def.get("ramp", "")) == "exit":
				lim = minf(lim, 70.0 / 3.6 + dn * 0.12)   # H1: an exit ramp is taken at ramp speed, not like a street corner
			elif c.nx.turn != "S":
				lim = minf(lim, 25.0 / 3.6 + dn * 0.25)
			var ctl: String = "ring" if n.kind == "ring" else n.ctl.get(e.id, "prio")
			var hold := false
			# a late reason to stop (oncoming car, busy box, car with priority) only counts if it can stop calmly
			var calm := c.v * c.v / (2.0 * maxf(dn - 0.5, 0.1)) < 4.5
			if ctl == "light":
				var st := d.rules.cycle_st(n, e)
				if st == "green":
					c.go_amber = false
				elif st == "amber" and dn <= c.v * c.v / 8.0 + 2.0:
					c.go_amber = true   # too close to stop when it turned amber: goes (commits, even if it turns red)
				hold = not c.go_amber and (st == "red" or st == "amber")
				if not hold and calm and c.nx.turn == "L" and dn < 6.0 and oncoming(n, e, c, V) != null:
					hold = true
				if not hold and calm and dn < 8.0 and box_busy(n, e, c, V) != null:
					hold = true
			elif ctl == "prio" and calm and c.nx.turn == "L" and dn < 6.0 and oncoming(n, e, c, V) != null:
				hold = true
			elif ctl == "stop":
				if not c.stopped:
					hold = true
					if dn < 4.5 and c.v < 0.3:
						c.stop_t += dt
						if c.stop_t > 1.0:
							c.stopped = true
				elif dn < 6.0 and prio_conflict(n, e, c, V) != null:
					hold = true
			elif (ctl == "none" or ctl == "ring") and dn < 16.0 and (calm or c.v < 3.0) and prio_conflict(n, e, c, V) != null:
				hold = true
			if not hold and calm and dn < 8.0 and ctl != "light" and box_busy(n, e, c, V) != null:
				hold = true
			if hold:
				d_stop = minf(d_stop, dn + 0.2)
		var p := Net.at_dir(e, c.s, c.dir, lane_off(e, c.kf))
		pos = p; h = Net.hd_dir(e, c.s, c.dir)
	else:
		lim = (50.0 if c.nx.turn == "S" else 25.0) / 3.6
		if c.nx.turn == "ring":
			lim = 22.0 / 3.6
	# follow: distance to the vehicle ahead and to a stop line
	var G2 := gap_ahead(c, V, pos.x, pos.y, h, 1.9)
	var g: float = G2.g
	var lv: float = G2.lv
	var lead = G2.lead
	# stuck behind someone who doesn't move (you parked in the lane, a crashed car): after 4 s it changes lane to pass
	if c.mode == "edge" and lead != null and lv < 0.3 and g < 12.0 and g < d_stop and c.v < 0.5 and absf(c.kf - c.kr) < 0.01:
		c.pass_t += dt
		if c.pass_t > 4.0 and dn_of(c) > 30.0:
			c.pass_t = 0.0
			var lanes2: int = int(c.e.lanes)
			for kk in [c.kr + 1, c.kr - 1]:
				if kk >= 0 and kk < lanes2 and lane_occupied(c.e, c.dir, c.s, float(kk), 8.0, 25.0, c) == null:
					c.kr = kk; break
	else:
		c.pass_t = 0.0
	# a car held on a roundabout by someone who doesn't move: after 6 s it carries on (N4)
	if c.mode == "node" and c.nx.turn == "ring":
		c.ring_hold = (c.ring_hold + dt) if c.v < 0.3 else 0.0
		if c.ring_hold > 6.0 and not (lead is Dictionary and g < 2.0):
			g = 99.0
	# you are in its way although it could go (you wait at a green light): it honks once in a while
	var blocked: bool = lead is Dictionary and g < 9.0 and d_stop > 60.0 and c.v < 0.5 and float(lead.v) < 0.5
	if blocked:
		c.block_t += dt
	elif c.block_t > 0.0:
		c.block_t = 0.0
	else:
		c.block_t = minf(0.0, c.block_t + dt)
	if c.block_t > float(TU.get("honkAfter", 3)):
		c.block_t = -6.0
		honk.emit(c.x, c.y, "block")
	# after you crash into it: stops dead with its hazards on, honks once, waits while you are close (g6-b: you back
	# out), then drives on ~2 s after you are clear
	if c.crash_t > 0.0:
		c.crash_t -= dt; d_stop = 0.0; c.v = 0.0
		if d and Vector2(d.sim.x, d.sim.y).distance_to(Vector2(c.x, c.y)) < (c.len + 4.8) * 0.5 + 1.5:
			c.crash_t = maxf(c.crash_t, 2.0)
		if not c.honked and c.crash_t < 5.2:
			c.honked = true; honk.emit(c.x, c.y, "crash")
	# M8: nothing ahead (no car within 45 m, no stop) = an open road. It used to count as "something standing 99 m
	# ahead", which held every car under ~70 km/h even on the Desert Highway
	if lead == null and g >= 99.0:
		g = 1000.0
	var gap := minf(g, d_stop if d_stop < 99.0 else 1000.0)
	var v0 := lim * c.v0
	if c.vmax > 0.0:
		v0 = minf(v0, c.vmax)
	var s_star := 2.0 + c.v * 1.1 + (c.v * (c.v - (lv if gap == g else 0.0))) / 6.0
	var acc := 2.2 * (1.0 - pow(c.v / maxf(v0, 0.1), 4.0) - pow(maxf(s_star, 0.0) / maxf(gap, 0.1), 2.0))
	acc = clampf(acc, -8.0, 2.2)
	if gap < 0.3:
		c.v = minf(c.v, 0.2)
	c.v = maxf(0.0, c.v + acc * dt)
	c.acc = acc
	var step := c.v * dt
	if c.mode == "edge":
		var dn2 := dn_of(c)
		if step >= dn2 and not c.nx.is_empty():
			var nn: Dictionary = c.nx.n
			if nn.kind == "junction" and nn.ctl.get(c.e.id, "prio") == "light" and d.rules.cycle_st(nn, c.e) == "red" and not c.go_amber:
				ran_red += 1
			if absf(c.kf - float(c.nx.get("kin", c.kf))) > 0.01:
				# it changed lane after planning: the line through the junction starts from the lane it is in now
				var P2 := node_path(nn, c.e, c.dir, c.kf, c.nx.to, float(c.nx.kr), c.nx.turn)
				c.nx.pts = P2; c.nx.cum = _cum(P2); c.nx.kin = c.kf
			c.mode = "node"; c.u = step - dn2; c.stopped = false; c.stop_t = 0.0; c.laps = 0.0
		else:
			c.s = clampf(c.s + c.dir * step, 0.0, float(c.e.len))
	else:
		c.u += step
		var cum: PackedFloat32Array = c.nx.cum
		if c.u >= cum[cum.size() - 1]:
			var nx := c.nx
			c.e = nx.to; c.dir = nx.away; c.kr = nx.kr; c.kf = float(nx.kr)
			c.s = 0.5 if nx.away > 0 else float(nx.to.len) - 0.5
			c.mode = "edge"; c.nx = {}
	# where it is now
	var q: Vector2
	var qa: float
	if c.mode == "edge":
		q = Net.at_dir(c.e, c.s, c.dir, lane_off(c.e, c.kf)); qa = Net.hd_dir(c.e, c.s, c.dir)
	else:
		var r := _poly_at(c.nx.pts, c.nx.cum, c.u)
		q = r[0]; qa = r[1]
		if c.nx.turn == "ring":
			var n2: Dictionary = c.nx.n
			var th0 := atan2(c.y - n2.y, c.x - n2.x)
			var th1 := atan2(q.y - n2.y, q.x - n2.x)
			c.laps += absf(G.wrapA(th1 - th0)) / TAU
			max_ring_laps = maxf(max_ring_laps, c.laps)
	c.x = q.x; c.y = q.y; c.a = qa
	c.z = Net.z_at(c.e, c.s) if c.mode == "edge" else 0.0
	if d and Vector2(d.sim.x, d.sim.y).distance_to(q) > float(TU.get("despawn", 480)) and not in_view(q, 1.0, 760.0):
		c.active = false

static func _poly_at(P: PackedVector2Array, cum: PackedFloat32Array, u: float) -> Array:
	var i := 0
	while i < cum.size() - 2 and cum[i + 1] < u:
		i += 1
	var seg := cum[i + 1] - cum[i]
	var tt := clampf((u - cum[i]) / seg, 0.0, 1.0) if seg > 0.0 else 0.0
	var p := P[i].lerp(P[i + 1], tt)
	var dv := P[i + 1] - P[i]
	return [p, atan2(dv.x, dv.y)]

## turn signal shown by a car: -1 left, 1 right, 0 none; 2 = hazards (after a crash)
func signal_of(c: TCar) -> int:
	if c.crash_t > 0.0:
		return 2
	if c.lc_sig != 0:
		return c.lc_sig
	if c.nx.is_empty():
		return 0
	if c.mode == "node" or dn_of(c) < 40.0:
		if c.nx.turn == "R":
			return 1
		if c.nx.turn == "L":
			return -1
		if c.nx.turn == "ring" and c.mode == "node":
			var cum: PackedFloat32Array = c.nx.cum
			if cum[cum.size() - 1] - c.u < 14.0:
				return 1   # leaving the roundabout
	return 0

# ---------------------------------------------------------------- freeway: overtake on the left, keep right, personalities
func lane_occupied(e: Dictionary, dir: int, s: float, kk: float, back: float, ahead: float, me):
	for o in cars:
		if not o.active or is_same(o, me) or not is_same(o.e, e) or o.dir != dir or o.mode != "edge":
			continue
		var dd: float = (o.s - s) * dir
		if dd > -back and dd < ahead and absf(o.kf - kk) < 0.75:
			return o
	if d:
		var NP: Dictionary = d.rules.NP
		if is_same(NP.get("e", {}), e) and int(NP.get("dir", 0)) == dir and NP.get("node", {}).is_empty():
			# your lane from where you really are (also between two lanes, changing lane)
			var kpf: float = float(e.lanes) - 0.5 - (float(NP.get("dl", 0.0)) - float(e.med) / 2.0) / Net.LANE
			var dp: float = (float(NP.s) - s) * dir
			if dp > -back - 2.0 and dp < ahead and absf(kpf - kk) < 0.95:
				return {"is_player": true, "v": absf(d.sim.v)}
	return null

func _highway(c: TCar, e: Dictionary, dt: float) -> void:
	c.left_t = (c.left_t + dt) if c.kr > 0 else 0.0
	var lanes: int = int(e.lanes)
	# H1: taking an exit: over to the right lane in time. Most drivers start ~450 m before; a stubborn one stays in its
	# lane and cuts across late (~170 m, a lane a second) — the real road's last-second exits. Still not there 30 m
	# before the ramp: it misses the exit and carries on.
	var exiting: bool = not c.nx.is_empty() and str(c.nx.get("turn", "")) == "R"
	if exiting and c.kr > 0:
		var dn := dn_of(c)
		var late: bool = c.pers == "stubborn"
		if dn < 30.0:
			c.nx = plan(c, true)
			exiting = false
		elif absf(c.kf - c.kr) < 0.01 and dn < (170.0 if late else 450.0) and lane_occupied(e, c.dir, c.s, float(c.kr - 1), 8.0 if late else 14.0, 20.0 if late else 35.0, c) == null:
			c.kr -= 1
	if absf(c.kf - c.kr) > 0.01:
		var rate := 0.75 if (exiting and c.pers == "stubborn") else 0.33
		c.kf += signf(c.kr - c.kf) * minf(absf(c.kr - c.kf), dt * rate)   # ~3 s per lane, signalling
		c.lc_sig = -1 if c.kr > c.kf else 1
		return
	if exiting:
		c.kf = float(c.kr); c.lc_sig = 0
		return   # no overtaking on the way to the exit
	c.kf = float(c.kr); c.lc_sig = 0
	c.lc_t -= dt
	if c.lc_t > 0.0:
		return
	c.lc_t = 0.8 + rng.randf() * 0.6
	var want := minf(float(e.lim[net.idx_at(e, c.s)]), 150.0) / 3.6 * c.v0
	var lead = lane_occupied(e, c.dir, c.s, float(c.kr), 0.1, 45.0, c)
	# you flash / honk behind a car in a left lane: polite + normal drivers move over when there is room
	var NP: Dictionary = d.rules.NP if d else {}
	var asked: bool = d != null and t - ask_t < 2.0 and c.kr > 0 and is_same(NP.get("e", {}), e) and int(NP.get("dir", 0)) == c.dir and NP.get("node", {}).is_empty() and int(NP.get("li", -1)) >= 0
	if asked:
		var dd := (c.s - float(NP.s)) * c.dir
		var kp: int = int(NP.lanes) - 1 - int(NP.li)
		if dd > 3.0 and dd < 70.0 and absf(kp - c.kr) < 0.6:
			if c.pers == "stubborn":
				if not c.told_stub:
					c.told_stub = true
					banner.emit("This driver will not move over. Stay patient and keep your distance: passing on the right is a fine.", 3.5)
			elif lane_occupied(e, c.dir, c.s, float(c.kr - 1), 10.0, 25.0, c) == null:
				c.kr -= 1; c.flashed = true; return
	if lead != null and float(lead.v) < want - 2.0 and c.kr < lanes - 1 and not c.slow and lane_occupied(e, c.dir, c.s, float(c.kr + 1), 18.0, 30.0, c) == null:
		c.kr += 1; return   # overtake on the left
	var keeps_right: bool = c.pers == "polite" or (c.pers == "normal" and c.left_t > c.drift_t)
	if c.kr > 0 and keeps_right and lane_occupied(e, c.dir, c.s, float(c.kr - 1), 14.0, 70.0, c) == null:
		c.kr -= 1; return
	# flash a slow driver sitting in a left lane in front of us
	var pl = lane_occupied(e, c.dir, c.s, float(c.kr), 0.1, 30.0, c)
	if pl is Dictionary and c.kr > 0 and d and absf(d.sim.v) < want - 3.0 and t - flash_t > 25.0:
		flash_t = t; c.flash_t = 1.2
		banner.emit("The car behind is flashing its lights: keep right unless you are overtaking.", 3.0)

# ---------------------------------------------------------------- collision shapes (3 circles along the car)
static func circles(x: float, y: float, a: float, L: float, W: float) -> Array:
	var f := G.F(a)
	var r := W * 0.5
	var off := maxf(L * 0.5 - r, 0.0)
	return [Vector3(x + f.x * off, y + f.y * off, r), Vector3(x, y, r), Vector3(x - f.x * off, y - f.y * off, r)]
