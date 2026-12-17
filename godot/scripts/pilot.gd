class_name Pilot
extends RefCounted
## Autopilot (test mode + headless tests): turns a GPS route into a driving line (lane centres, curves through junctions,
## anticlockwise round roundabouts), then drives it legally: under the limit, signals before turns and lane changes, left
## turns from the inner lane, full stop at STOP lines, stops for red / amber it can stop for (junctions + pedestrian
## crossings), right signal before leaving a roundabout. Traffic cars come in G3.

var d: Drive
var net: Net
var R: Route
var pts: Array = []        # [{p: Vector2, s: float, v: float (m/s cap), off: float}]
var events: Array = []     # [{s, kind: stop|light|cross|ind, ...}]
var idx := 0
var done := false
var ind := 0
var _stop_t := 0.0
var _passed := {}
var target_s := 0.0
var _tp := Vector2.ZERO
var kerb_park := 0.0       # M3: metres to move right over the last 30 m (park at the kerb at the end of the route)
var gap_s := 1.2           # M6: time gap kept to the car ahead (mission 7 tests drive with 2.2 s)

func _init(drive: Drive, route: Route) -> void:
	d = drive; net = drive.net; R = route

static func hd(e: Dictionary, dir: int, s := -1.0) -> float:
	return Net.hd_dir(e, s if s >= 0.0 else (0.0 if dir > 0 else float(e.len)), dir)

func _edge_pt(e: Dictionary, dir: int, s: float, off: float) -> Vector2:
	return Net.at_dir(e, s, dir, off)

func _add(p: Vector2, vcap: float) -> void:
	if not pts.is_empty():
		var last: Dictionary = pts[pts.size() - 1]
		var L: float = last.p.distance_to(p)
		if L < 0.3:
			return
		pts.append({"p": p, "s": float(last.s) + L, "v": vcap})
	else:
		pts.append({"p": p, "s": 0.0, "v": vcap})

func _lane_off(e: Dictionary, k: int) -> float:
	## lane k from the centre/median (0 = inner), in metres right of the road centre
	return float(e.med) / 2.0 + Net.LANE * (k + 0.5)

## build the driving line from the route (starting where the car is)
func build(start_s: float) -> void:
	pts.clear(); events.clear(); idx = 0; done = false; _passed.clear()
	var items: Array = R.items
	for i in items.size():
		var it: Dictionary = items[i]
		if it.has("n"):
			continue
		var e: Dictionary = it.e
		var dir: int = it.dir
		var L: float = e.len
		# #17: a road before / after a U-turn opening is driven only up to / from the opening (Route.span)
		var sp: Vector2 = R.span(i, start_s if i == 0 else -1.0)
		var s0: float = sp.x
		var s1: float = sp.y
		var lanes: int = e.lanes
		var right_off := _lane_off(e, lanes - 1)
		var nxt: Dictionary = items[i + 1] if i + 1 < items.size() else {}
		var turn := ""
		if not nxt.is_empty():
			var nd: Dictionary = nxt.n
			if nd.kind == "uopen":
				turn = "U"
			elif nd.kind == "junction":
				var t := G.wrapA(net.edge_end(nxt.to, nd).hIn + PI - net.edge_end(e, nd).hIn)
				turn = Net.turn_k(t, nxt.to)
			else:
				turn = "ring"
		var lim_cap := func(s: float) -> float:
			return maxf(float(e.lim[net.idx_at(e, s)]) - 4.0, 15.0) / 3.6
		var travel := absf(s1 - s0)
		var step := 2.0
		var n := maxi(1, ceili(travel / step))
		var inner := lanes >= 2 and (turn == "L" or turn == "U")
		var base := pts.size()
		# M8: road works on this road in our direction close the right lane: one lane left around the cones
		# M8: a short road (< 66 m) after a left turn, going straight on at its end: stay in the inner lane (moving back right
		# there would cross the solid lines of the next junction)
		var stay_in: bool = travel < 66.0 and turn == "S"
		var wk: Array = []
		if lanes >= 2:
			for w in e.get("works", []):
				if int(w.dir) == dir:
					var wa := (float(w.s0) - s0) * dir; var wb := (float(w.s1) - s0) * dir
					if maxf(wa, wb) > 0.0 and minf(wa, wb) < travel:
						wk.append([minf(wa, wb), maxf(wa, wb)])
		for k in n + 1:
			var dist := travel * k / n          # metres travelled along this road
			var s := s0 + dist * dir
			var left_to_end := travel - dist
			var off := right_off
			# after a turn from the inner lane: back to the right lane 15–35 m in
			if i > 0 and lanes >= 2 and items[i - 1].has("n") and items[i - 1].n.kind == "junction" and (dist < 35.0 or stay_in):
				var pk: Dictionary = items[i - 1]
				var t2 := G.wrapA(net.edge_end(e, pk.n).hIn + PI - net.edge_end(pk.from, pk.n).hIn)
				if t2 < -0.6:
					off = _lane_off(e, 0) if stay_in else lerpf(_lane_off(e, 0), right_off, smoothstep(15.0, 35.0, dist))
			if i > 0 and lanes >= 2 and items[i - 1].has("n") and str(items[i - 1].n.kind) == "uopen":
				off = lerpf(_lane_off(e, 0), right_off, smoothstep(15.0, 40.0, dist))   # #17: out of the U-turn in the inner lane
			for w in wk:
				var k_in := smoothstep(float(w[0]) - 70.0, float(w[0]) - 35.0, dist) * (1.0 - smoothstep(float(w[1]) + 15.0, float(w[1]) + 45.0, dist))
				off = lerpf(off, _lane_off(e, lanes - 2), k_in)
			if inner:
				# into the inner lane 85–60 m before the junction (v0.80 fix: from wherever the line already is — after a left
				# turn it starts in the inner lane; it used to jump straight to the right lane, off the road on wide avenues)
				off = lerpf(off, _lane_off(e, 0), smoothstep(85.0, 60.0, left_to_end))
			var vcap: float = lim_cap.call(s)
			for bs in e.bumps:
				if absf(float(bs) - s) < 5.0:
					vcap = minf(vcap, 5.0)   # speed bump: about 18 km/h
			_add(_edge_pt(e, dir, s, off), vcap)
		# events on this road: zebra crossings (own lights), STOP / lights at the end, signals
		for cs in e.crossings:
			var at: float = (cs - s0) * dir
			if at > 4.0 and at < travel + 12.0:   # v0.80: also a crossing just past where the route ends (a place by a zebra)
				# stop 3 m short of the stop line: on a curved road the lane path is a little longer / shorter than the
				# centre line the crossing is measured on (v0.80)
				events.append({"s": float(pts[base].s) + at - 6.0, "kind": "cross", "e": e, "cs": cs})
		for w in wk:
			for ev in [[float(w[0]) - 95.0, -1], [float(w[0]) - 30.0, 0], [float(w[1]), 1], [float(w[1]) + 50.0, 0]]:
				events.append({"s": float(pts[base].s) + maxf(float(ev[0]), 0.0), "kind": "ind", "ind": int(ev[1])})
		if inner:
			events.append({"s": float(pts[base].s) + maxf(travel - 92.0, 0.0), "kind": "ind", "ind": -1})
		if i > 0 and lanes >= 2 and items[i - 1].has("n") and items[i - 1].n.kind == "junction":
			var pk2: Dictionary = items[i - 1]
			if G.wrapA(net.edge_end(e, pk2.n).hIn + PI - net.edge_end(pk2.from, pk2.n).hIn) < -0.6 and not stay_in:
				# (after the junction's own "signal off" 10 m in — M8: it used to switch this one off again at once)
				events.append({"s": float(pts[base].s) + 11.0, "kind": "ind", "ind": 1})
				events.append({"s": float(pts[base].s) + 40.0, "kind": "ind", "ind": 0})
		if nxt.is_empty():
			target_s = float(pts[pts.size() - 1].s)
			continue
		var nd2: Dictionary = nxt.n
		var end_s := float(pts[pts.size() - 1].s)
		if turn == "U":
			# #17: U-turn through the median opening: signal left, slow, a half circle into the far side's inner lane
			events.append({"s": end_s - 55.0, "kind": "ind", "ind": -1})
			var Au: Vector2 = pts[pts.size() - 1].p
			var hu := hd(e, dir, s1)
			var Bu := _edge_pt(e, -dir, s1, _lane_off(e, 0))
			var ku := maxf(Au.distance_to(Bu) * 0.7, 4.0)
			_bez(Au, Au + G.F(hu) * ku, Bu + G.F(hu) * ku, Bu, 3.5)
			# out of the turn in the inner lane, then signal right and move over to the right lane (15–40 m on)
			var ue := float(pts[pts.size() - 1].s)
			events.append({"s": ue + 4.0, "kind": "ind", "ind": 0})
			if lanes >= 2:
				events.append({"s": ue + 9.0, "kind": "ind", "ind": 1})
				events.append({"s": ue + 46.0, "kind": "ind", "ind": 0})
			continue
		if turn == "R" or turn == "L":
			events.append({"s": end_s - 55.0, "kind": "ind", "ind": 1 if turn == "R" else -1})
		var ctl: String = nd2.ctl.get(e.id, "")
		if ctl == "stop":
			events.append({"s": end_s - 1.6, "kind": "stop", "n": nd2})
		elif ctl == "light":
			events.append({"s": end_s - 1.6, "kind": "light", "n": nd2, "e": e})
		# through the node
		var to: Dictionary = nxt.to
		var to_dir: int = net.edge_end(to, nd2).away
		var A: Vector2 = pts[pts.size() - 1].p
		var h_in := hd(e, dir, float(e.len) if dir > 0 else 0.0)
		var out_lanes: int = to.lanes
		var out_off := _lane_off(to, 0) if (turn == "L" and out_lanes >= 2) else _lane_off(to, out_lanes - 1)
		var s_out: float = 0.0 if to_dir > 0 else float(to.len)
		var Bp := _edge_pt(to, to_dir, s_out, out_off)
		var h_out := hd(to, to_dir, s_out)
		if nd2.kind == "ring":
			var Cn := Vector2(nd2.x, nd2.y)
			var Rl: float = Net.RING.Rl
			var th_in := atan2((A - Cn).y, (A - Cn).x)
			var th_out := atan2((Bp - Cn).y, (Bp - Cn).x)
			var dth := fposmod(th_out - th_in, TAU)
			if dth < 0.6:
				dth += TAU
			var e1 := Cn + Vector2(cos(th_in + 0.35), sin(th_in + 0.35)) * Rl
			_bez(A, A + G.F(h_in) * 5.0, e1 - Vector2(-sin(th_in + 0.35), cos(th_in + 0.35)) * 4.0, e1, 7.0)
			var th := th_in + 0.35
			var ring_start := float(pts[pts.size() - 1].s)
			while th < th_in + dth - 0.35:
				th += 0.08
				_add(Cn + Vector2(cos(th), sin(th)) * Rl, 7.0)
			var e2 := Cn + Vector2(cos(th_in + dth - 0.35), sin(th_in + dth - 0.35)) * Rl
			var exit_s := float(pts[pts.size() - 1].s)
			events.append({"s": maxf(ring_start, exit_s - 13.0), "kind": "ind", "ind": 1})
			_bez(e2, e2 + Vector2(-sin(th_in + dth - 0.35), cos(th_in + dth - 0.35)) * 4.0, Bp - G.F(h_out) * 5.0, Bp, 7.0)
			events.append({"s": float(pts[pts.size() - 1].s) + 8.0, "kind": "ind", "ind": 0})
		else:
			var k2: float = A.distance_to(Bp) * 0.45
			var ka := k2
			var kb := k2
			# v0.80: odd-angle turns follow the two lane lines towards where they meet (a short bezier cut the inside
			# kerb at sharp real-map corners); 90° grid turns keep the old shape
			var fi := G.F(h_in); var fo := G.F(h_out)
			var den := fi.cross(fo)
			var turn_a := absf(G.wrapA(h_out - h_in))
			if (turn == "R" or turn == "L") and absf(den) > 0.2 and absf(turn_a - PI / 2.0) > 0.26:
				var t1 := (Bp - A).cross(fo) / den
				var t2 := (Bp - A).cross(fi) / den
				if t1 > 0.0 and t2 > 0.0 and t1 < A.distance_to(Bp) * 1.6 and t2 < A.distance_to(Bp) * 1.6:
					ka = t1 * 0.85; kb = t2 * 0.85
			var vt := 5.5 if turn == "R" else (7.0 if turn == "L" else 14.0)
			if turn == "S":   # v0.80: straight through at no more than the bigger limit of the two roads (minus the usual 4)
				var l_in := float(e.lim[e.n if dir > 0 else 0])
				var l_out := float(to.lim[0 if to_dir > 0 else to.n])
				vt = minf(vt, maxf(maxf(l_in, l_out) - 4.0, 15.0) / 3.6)
			var base_turn := pts.size()
			_bez(A, A + fi * ka, Bp - fo * kb, Bp, vt)
			_clear_corners(base_turn, nd2)
			if turn == "R" or turn == "L":
				events.append({"s": float(pts[pts.size() - 1].s) + 10.0, "kind": "ind", "ind": 0})
	if kerb_park > 0.0 and not pts.is_empty() and not items.is_empty():
		var last: Dictionary = items[items.size() - 1]
		var hdg := Net.hd_dir(last.e, float(R.target.s), int(last.dir))
		var end_s := float(pts[pts.size() - 1].s)
		for q in pts:
			var rem := end_s - float(q.s)
			if rem < 30.0:
				var k := smoothstep(30.0, 8.0, rem)
				q.p = q.p + G.RT(hdg) * kerb_park * k
				q.v = minf(float(q.v), lerpf(float(q.v), 3.0, k))
	_curve_caps()
	events.sort_custom(func(a, b): return a.s < b.s)

## v0.80: keep a turn path clear of the junction's kerb corners (centre of the car >= R + 2.3 m from a fillet centre;
## real-map corners at odd angles sat inside the bezier); arc lengths are recounted after the push
func _clear_corners(from_i: int, nd: Dictionary) -> void:
	if d.world == null:
		return
	var near: Array = d.world.corners.filter(func(c): return absf(c.c.x - nd.x) < float(nd.B) + 30.0 and absf(c.c.y - nd.y) < float(nd.B) + 30.0)
	if near.is_empty():
		return
	var moved := false
	for i in range(from_i, pts.size()):
		var p: Vector2 = pts[i].p
		for c in near:
			var v: Vector2 = p - c.c
			var need: float = float(c.R) + 2.3
			if v.length() < need and v.length() > 0.01:
				p = c.c + v.normalized() * need; moved = true
		pts[i].p = p
	if moved:
		for i in range(maxi(from_i, 1), pts.size()):
			pts[i].s = float(pts[i - 1].s) + pts[i].p.distance_to(pts[i - 1].p)

## v0.80: bends in a road (real-map via arcs, some over 100°) are taken at a speed the car can hold: lateral grip about
## 3.5 m/s² (v = sqrt(a · r), r from the heading change over ±6 m of the line). Junction turns already go slower.
func _curve_caps() -> void:
	var n := pts.size()
	if n < 3:
		return
	var j0 := 0
	var j1 := 0
	for i in n:
		while float(pts[i].s) - float(pts[j0].s) > 6.0:
			j0 += 1
		j1 = maxi(j1, i)
		while j1 < n - 1 and float(pts[j1].s) - float(pts[i].s) < 6.0:
			j1 += 1
		if j0 >= i or j1 <= i:
			continue
		var h0: Vector2 = pts[i].p - pts[j0].p
		var h1: Vector2 = pts[j1].p - pts[i].p
		var dth := absf(h0.angle_to(h1))
		var ds: float = float(pts[j1].s) - float(pts[j0].s)
		if dth < 0.05 or ds < 2.0:
			continue
		var r := ds / dth
		pts[i].v = minf(float(pts[i].v), maxf(sqrt(3.5 * r), 4.0))

## v0.85: with traffic around, the autopilot keeps its distance to the car ahead, gives way where it must (give-way
## lines, roundabouts, after its STOP), waits for oncoming cars before turning left and never drives into a busy box
func _traffic_cap(v: float) -> float:
	var tf: Traffic = d.traffic
	if tf == null:
		return 99.0
	var sim := d.sim
	var cars_v: Array = tf.cars.filter(func(c): return c.active)
	var cap := 99.0
	var G2 := tf.gap_ahead(null, cars_v, sim.x, sim.y, sim.a, 1.7)
	if float(G2.g) < 60.0:
		var g: float = float(G2.g) - 1.0
		cap = minf(cap, float(G2.lv) + sqrt(2.0 * 3.0 * maxf(g - 2.5 - v * gap_s, 0.0)))   # ~gap_s (1.2 s) + 2.5 m behind
		if gap_s > 1.5 and g < 2.5 + v * gap_s:
			cap = minf(cap, maxf(float(G2.lv) - (2.5 + v * gap_s - g) * 0.4, 0.0))   # a patient driver drops back
	# g5-b: in and near a junction a car turning in from a side street can cut in close ahead of you — watch a wider
	# cone there (a careful driver covers the brake when a car is about to pull out in front)
	var near_j: bool = not d.rules.NP.node.is_empty() or float(d.rules.approach_of().get("dn", 99.0)) < 14.0
	if near_j:
		var G3 := tf.gap_ahead(null, cars_v, sim.x, sim.y, sim.a, 3.4)
		if float(G3.g) < 25.0:
			cap = minf(cap, float(G3.lv) + sqrt(2.0 * 3.0 * maxf(float(G3.g) - 3.0 - v * 1.0, 0.0)))
	# moving across into the next lane (the driving line bends to one side): a car beside us on that side has the lane —
	# let it go first
	var side := signf(G.wrapA(atan2(_tp.x - sim.x, _tp.y - sim.y) - sim.a))
	if absf(G.wrapA(atan2(_tp.x - sim.x, _tp.y - sim.y) - sim.a)) > 0.04:
		var f := G.F(sim.a); var rt := G.RT(sim.a)
		for c in cars_v:
			var rel := Vector2(c.x - sim.x, c.y - sim.y)
			var al := rel.dot(f); var lat := rel.dot(rt)
			if al > -7.0 and al < 9.0 and lat * side > 0.8 and absf(lat) < 4.8 and cos(c.a - sim.a) > 0.5:
				cap = minf(cap, maxf(float(c.v) - 2.0, 0.0))
	var ap := d.rules.approach_of()
	if ap.is_empty():
		return cap
	var n: Dictionary = ap.n
	var e: Dictionary = ap.e
	var dn: float = ap.dn
	var ctl: String = "ring" if n.kind == "ring" else n.ctl.get(e.id, "prio")
	var i := R.index_of(e, d.rules.NP.dir)
	var turn := ""
	if i >= 0 and i + 2 < R.items.size() and R.items[i + 1].has("n"):
		turn = tf.turn_of(n, e, R.items[i + 2].e) if n.kind == "junction" else "ring"
	var hold := false
	if (ctl == "none" or ctl == "ring") and dn < 18.0 and tf.prio_conflict(n, e, null, cars_v) != null:
		hold = true
	elif ctl == "stop" and dn < 6.0 and v < 1.0 and tf.prio_conflict(n, e, null, cars_v) != null:
		hold = true
	if not hold and turn == "L" and dn < 8.0 and ctl != "stop" and tf.oncoming(n, e, null, cars_v) != null:
		hold = true
	if not hold and dn < 9.0 and tf.box_busy(n, e, null, cars_v) != null:
		hold = true
	if hold:
		cap = minf(cap, sqrt(2.0 * 2.6 * maxf(dn - 1.8, 0.0)))
	return cap

func _bez(a: Vector2, b: Vector2, c: Vector2, e: Vector2, vcap: float) -> void:
	var L := a.distance_to(e) + 2.0
	var n := maxi(4, ceili(L / 1.5))
	for i in range(1, n + 1):
		var t := float(i) / n
		var u := 1.0 - t
		_add(a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + e * t * t * t, vcap)

## one step: returns {gas, brake, steer, ind}
func step(dt: float) -> Dictionary:
	var sim := d.sim
	if pts.is_empty() or done:
		return {"gas": 0.0, "brake": 1.0, "steer": 0.0, "ind": 0}
	var P := Vector2(sim.x, sim.y)
	# nearest point (search forward)
	var best := idx
	var bd := 1e9
	for k in range(idx, mini(idx + 40, pts.size())):
		var dd: float = pts[k].p.distance_squared_to(P)
		if dd < bd:
			bd = dd; best = k
	idx = best
	var my_s: float = pts[idx].s
	var v := absf(sim.v)
	# pure pursuit
	var look := 5.0 + v * 0.5
	var ti := idx
	while ti < pts.size() - 1 and float(pts[ti].s) - my_s < look:
		ti += 1
	var tp: Vector2 = pts[ti].p
	_tp = tp
	var alpha := G.wrapA(atan2(tp.x - P.x, tp.y - P.y) - sim.a)
	var Ld := maxf(P.distance_to(tp), 1.0)
	var k := 2.0 * sin(alpha) / Ld
	var av := maxf(v, 1.5)
	var g := CarSim.steer_gain(av) * float(sim.C.steer)
	var steer := clampf(k * av / maxf(g, 0.01), -1.0, 1.0)
	# speed: the lowest cap ahead within braking distance, and stops
	var vt := 99.0
	var bdec := 2.6
	for j in range(idx, pts.size()):
		var ds: float = float(pts[j].s) - my_s
		if ds > 90.0:
			break
		vt = minf(vt, sqrt(float(pts[j].v) * float(pts[j].v) + 2.0 * bdec * maxf(ds - 2.0, 0.0)))
	# arrive
	var to_end := target_s - my_s
	vt = minf(vt, sqrt(2.0 * bdec * maxf(to_end - 0.5, 0.0)))
	if to_end < 1.0:
		done = to_end < 1.0 and v < 0.3
	# events
	var need_dec := 0.0   # v0.85: braking a stop line needs right now (feed-forward: the brake no longer lags behind)
	var ap0 := d.rules.approach_of()
	for ev in events:
		var ds2: float = float(ev.s) - my_s
		# v0.85: a light / STOP line we are driving up to is measured on the road itself (the line's own distance could
		# jump ahead on a bendy approach and the light was dropped 35 m before it: a red light on Sari Road)
		if (ev.kind == "light" or ev.kind == "stop") and not ap0.is_empty() and is_same(ap0.n, ev.n) and (not ev.has("e") or is_same(ap0.e, ev.e)) and absf(ds2 - (float(ap0.dn) - 1.6)) < 80.0:
			ds2 = float(ap0.dn) - 1.6   # (only for this very approach: a route can pass the same junction twice)
		var key := "%d_%d" % [ev.kind.hash(), roundi(float(ev.s) * 10.0)]
		if _passed.has(key):
			continue
		if ev.kind == "ind":
			if ds2 <= 0.0:
				ind = ev.ind; _passed[key] = true
			continue
		if ds2 < -2.0:
			if (ev.kind == "light" or ev.kind == "stop") and (Vector2(sim.x - float(ev.n.x), sim.y - float(ev.n.y)).length() > 60.0 or (not ap0.is_empty() and is_same(ap0.n, ev.n) and (not ev.has("e") or is_same(ap0.e, ev.e)))):
				continue   # not at that junction yet (the line's own distance ran ahead): keep the event
			_passed[key] = true; continue
		if ds2 > maxf(70.0, v * v / 3.0 + 25.0):   # v0.80: look as far as a calm stop needs (fast avenues)
			break
		var must_stop := false
		match ev.kind:
			"stop":
				must_stop = true
			"light":
				var st := d.rules.cycle_st(ev.n, ev.e)
				# same test as the rules' amber "could you stop" (0.8 s + 5 m/s²), a little more careful
				var can_stop := v * 0.8 + v * v / 10.0 < ds2 + 0.7
				must_stop = st == "red" or (st == "amber" and can_stop)
				if st == "green" and ds2 < 25.0:
					var t_left := 12.0 - d.rules.cycle_phase(ev.n, ev.e)
					if t_left * maxf(v, 3.0) < ds2 + 8.0 and can_stop:
						must_stop = true    # would only reach it on amber
			"cross":
				var c := d.rules.crossing_cycle(ev.e, ev.cs)
				var can_stop2 := v * 0.8 + v * v / 10.0 < ds2 + 0.7
				must_stop = c.st == "red" or (c.st == "amber" and can_stop2) or d.rules.walker_on_road(ev.e, ev.cs)
		if must_stop:
			# gentle 2.2 m/s² when there is room, firm 4.5 m/s² when the light changed late (v0.80)
			# v0.85 fix: the firm curve is 3.2 (it was 4.5: it waited too long, the brake lagged and it rolled over the line)
			var dec := 2.2 if v * v / (2.0 * 2.2) < ds2 - 1.0 else 3.2
			vt = minf(vt, sqrt(2.0 * dec * maxf(ds2 - 0.6, 0.0)))
			need_dec = maxf(need_dec, v * v / (2.0 * maxf(ds2 - 0.8, 0.2)))
			if ds2 < 1.2 and v < 0.2:
				vt = 0.0
				if ev.kind == "stop":
					_stop_t += dt
					if _stop_t > 1.0:
						_passed[key] = true; _stop_t = 0.0
			break
	vt = minf(vt, _traffic_cap(v))
	# M6: people crossing in front of you (a mission's walkers): stop short of them, wait until they are clear
	for wp in d.mission_peds:
		var rel: Vector2 = wp - P
		var al := rel.dot(G.F(sim.a))
		if al > -1.0 and al < 45.0 and absf(rel.dot(G.RT(sim.a))) < 4.6:
			vt = minf(vt, sqrt(2.0 * 3.0 * maxf(al - 2.3 - 3.5, 0.0)))
	if d.world and d.world.palace:   # g10: the Grand Gate opens only for a car stopped at its line
		vt = minf(vt, d.world.palace.pilot_cap(Vector2(sim.x, sim.y), sim.a))
	var gas := 0.0
	var br := 0.0
	if vt < 0.05 and v < 0.6:
		br = 1.0
	elif v < vt - 0.3:
		gas = clampf((vt - v) * 0.35 + 0.12, 0.0, 1.0)
	elif v > vt + 0.3:
		br = clampf((v - vt) * 0.6, 0.06, 1.0)   # v0.80: firmer (it lagged behind its stopping curve from avenue speeds)
	if need_dec > 0.3 and v > 0.2:
		gas = 0.0
		br = maxf(br, clampf(need_dec * 1.15 / maxf(float(sim.C.brake), 1.0), 0.0, 1.0))
	return {"gas": gas, "brake": br, "steer": steer, "ind": ind}
