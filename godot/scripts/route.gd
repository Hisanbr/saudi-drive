class_name Route
extends RefCounted
## GPS: shortest legal route on the road network (port of js/net.js findRoute: no U-turns at junctions — only round a
## roundabout (M8: any roundabout, a full lap) —, one-way + banned turns respected, small turn penalties), places from places-jeddah.json,
## street addresses ("No. N, Street": N from the distance along the street, odd/even by side), next manoeuvre + distance.

var net: Net
var items: Array = []       # [{e, dir}, {n, from, to}, {e, dir}, ...]
var target := {}            # {e, dir, s}
var label := ""
var on := false

func _init(n: Net) -> void:
	net = n

static func edge_key(e: Dictionary, d: int) -> int:
	return int(e.id) * 2 + (1 if d > 0 else 0)

## start / tgt: {e, dir, s} (tgt.dir may be 0 = either side)
func find(start: Dictionary, tgt: Dictionary) -> Array:
	var se: Dictionary = start.e
	var sd: int = start.dir
	var te: Dictionary = tgt.e
	var tdir: int = tgt.get("dir", 0)
	if is_same(se, te) and (tdir == 0 or tdir == sd) and (float(tgt.s) - float(start.s)) * sd > 5.0:
		return [{"e": se, "dir": sd}]
	var dist := {}
	var prev := {}
	var Q: Array = []
	var to_end := func(e: Dictionary, dd: int, s: float) -> float: return (float(e.len) - s) if dd > 0 else s
	var push := func(e: Dictionary, dd: int, c: float, from) -> void:
		var k := Route.edge_key(e, dd)
		if dist.has(k) and dist[k] <= c:
			return
		dist[k] = c; prev[k] = from; Q.append([c, e, dd])
	push.call(se, sd, to_end.call(se, sd, float(start.s)), null)
	var best := {}
	var start_key := Route.edge_key(se, sd)
	while not Q.is_empty():
		Q.sort_custom(func(p, q): return p[0] < q[0])
		var it: Array = Q.pop_front()
		var c: float = it[0]
		var e: Dictionary = it[1]
		var dd: int = it[2]
		if c > float(dist[Route.edge_key(e, dd)]):
			continue
		if not best.is_empty() and c > float(best.c):
			break
		# #17 (owner: "the GPS ignored an obvious U-turn and sent me round a roundabout far away"): a U-turn opening in the
		# median (zone "uopen") is a legal way back the other way — used when it is shorter (small penalty: the wait)
		if e.oneway == 0 and e.has("uo"):
			var entry: float = float(start.s) if (Route.edge_key(e, dd) == start_key and prev.get(start_key) == null) else (0.0 if dd > 0 else float(e.len))
			for u in uturns(e):
				if (u - entry) * dd < 12.0:
					continue
				var cu: float = c - to_end.call(e, dd, u) + UTURN_PEN
				if is_same(e, te) and (tdir == 0 or tdir == -dd) and (float(tgt.s) - u) * -dd > 5.0:
					var cc0: float = cu + absf(float(tgt.s) - u)
					if best.is_empty() or cc0 < float(best.c):
						best = {"c": cc0, "e": e, "d": -dd, "from": [e, dd, {"kind": "uopen", "u": u, "id": -1, "edges": [], "ctl": {}}]}
				push.call(e, -dd, cu + to_end.call(e, -dd, u), [e, dd, {"kind": "uopen", "u": u, "id": -1, "edges": [], "ctl": {}}])
		var n: Dictionary = e.n1 if dd > 0 else e.n0
		if n.kind != "junction" and n.kind != "ring":
			continue
		for o in n.edges:
			if is_same(o, e) and n.kind != "ring":
				continue   # M8: all the way round any roundabout and back is legal (Makkah Road -> Highway roundabout -> back)
			var away: int = net.edge_end(o, n).away
			if o.oneway != 0 and o.oneway != away:
				continue
			var banned := false
			for b in n.get("bans", []):
				if is_same(b.from, e) and is_same(b.to, o):
					banned = true
			for b in n.get("nogps", []):
				if is_same(b[0], e) and is_same(b[1], o):
					banned = true
			if banned:
				continue
			var t := G.wrapA(net.edge_end(o, n).hIn + PI - net.edge_end(e, n).hIn)
			if n.kind == "junction" and absf(t) > 2.6:
				continue   # v0.80: a hairpin back at a Y junction is a U-turn (real map): the GPS never plans one
			var pen := 15.0 if n.kind == "ring" else (25.0 if t < -0.6 else (10.0 if t > 0.6 else 0.0))
			if is_same(o, e) and n.edges.size() > 1:
				pen += 40.0   # a full lap of a busy roundabout: only when it saves a real detour
			if is_same(o, te) and (tdir == 0 or tdir == away):
				var cc: float = c + pen + (float(tgt.s) if away > 0 else float(o.len) - float(tgt.s))
				if best.is_empty() or cc < float(best.c):
					best = {"c": cc, "e": o, "d": away, "from": [e, dd, n]}
			push.call(o, away, c + pen + float(o.len), [e, dd, n])
	if best.is_empty():
		return []
	var out: Array = [{"e": best.e, "dir": best.d}]
	var cur = best.from
	while cur != null:
		out.push_front({"n": cur[2]})
		out.push_front({"e": cur[0], "dir": cur[1]})
		cur = prev.get(Route.edge_key(cur[0], cur[1]))
	for i in out.size():
		if out[i].has("n"):
			out[i].from = out[i - 1].e; out[i].to = out[i + 1].e
	return out

const UTURN_PEN := 20.0

## #17: the U-turn openings of a road: the middle of each "uopen" zone (metres from n0)
func uturns(e: Dictionary) -> Array:
	if e.has("_uts"):
		return e._uts
	var out: Array = []
	for z in (e.get("def", {}) as Dictionary).get("zones", []):
		if str(z.get("z", "")) == "uopen":
			var u := float(z.at) + float(z.len) / 2.0   # same metres as the zone bits (net.gd)
			if u > 15.0 and u < float(e.len) - 15.0:
				out.append(u)
	e._uts = out
	return out

## #17: where on its road a route item starts and ends (metres from n0): a road before / after a U-turn opening is
## driven only up to / from the opening
func span(i: int, s_now := -1.0) -> Vector2:
	var e: Dictionary = items[i].e
	var dir: int = items[i].dir
	var s0: float = (0.0 if dir > 0 else float(e.len))
	if i > 0 and items[i - 1].has("n") and str(items[i - 1].n.kind) == "uopen":
		s0 = float(items[i - 1].n.u)
	var s1: float = (float(e.len) if dir > 0 else 0.0)
	if i == items.size() - 1:
		s1 = float(target.s)
	elif items[i + 1].has("n") and str(items[i + 1].n.kind) == "uopen":
		s1 = float(items[i + 1].n.u)
	if s_now >= 0.0:
		s0 = s_now
	return Vector2(s0, s1)

## plan a route from where you are to tgt; turns round if the road ahead is a dead end
func go(from: Dictionary, tgt: Dictionary, lbl: String) -> bool:
	target = tgt; label = lbl
	var r := find(from, tgt)
	if r.is_empty() and int(tgt.e.oneway) == 0:
		# v0.80: the spot can't be reached driving that way (e.g. leaving a dead-end street): arrive on the other side
		var t2 := {"e": tgt.e, "dir": -int(tgt.dir), "s": tgt.s}
		r = find(from, t2)
		if not r.is_empty():
			target = t2
	if r.is_empty():
		r = find({"e": from.e, "dir": -int(from.dir), "s": from.s}, tgt)
	on = not r.is_empty()
	items = r
	return on

func clear() -> void:
	on = false; items = []; target = {}; label = ""

## where in the route you are: index of the road item you are on (or -1)
func index_of(e: Dictionary, dir: int, s := -1.0) -> int:
	var first := -1
	for i in items.size():
		if items[i].has("e") and is_same(items[i].e, e) and items[i].dir == dir:
			if s < 0.0:
				return i
			if first < 0:
				first = i
			var sp := span(i)
			if (s - sp.x) * dir >= -3.0 and (sp.y - s) * dir >= -3.0:
				return i
	return first

## next manoeuvre from road item i: {kind: "L"|"R"|"S"|"U"|"ring"|"arrive", exit, dist, name}
func next_step(i: int, s: float) -> Dictionary:
	if i < 0 or i >= items.size():
		return {}
	var e: Dictionary = items[i].e
	var dir: int = items[i].dir
	var left: float = (float(e.len) - s) if dir > 0 else s
	if i == items.size() - 1:
		return {"kind": "arrive", "dist": absf(float(target.s) - s), "name": label}
	var nd: Dictionary = items[i + 1].n
	var to: Dictionary = items[i + 1].to
	var name: String = str(to.get("name", ""))
	if nd.kind == "uopen":   # #17: a U-turn at a median opening
		return {"kind": "U", "dist": maxf((float(nd.u) - s) * dir, 0.0), "name": name}
	if nd.kind == "ring":
		return {"kind": "ring", "exit": ring_exit(nd, e, to), "dist": left, "name": name}
	var t := G.wrapA(net.edge_end(to, nd).hIn + PI - net.edge_end(e, nd).hIn)
	var k := Net.turn_k(t, to)
	# H1: an exit ramp: the GPS names the exit ("Exit 2 · Rest area")
	var ex := str(to.get("def", {}).get("exit", "")) if str(to.get("def", {}).get("ramp", "")) == "exit" else ""
	return {"kind": k, "dist": left, "name": name, "exit": ex}

## roundabout exit number (counted the way you drive round: anticlockwise)
func ring_exit(nd: Dictionary, from: Dictionary, to: Dictionary) -> int:
	var ang := func(e: Dictionary) -> float:
		var f := G.F(net.edge_end(e, nd).hIn + PI)
		return atan2(f.y, f.x)
	var a0: float = ang.call(from)
	var list: Array = []
	for o in nd.edges:
		if o == from:
			continue
		var away: int = net.edge_end(o, nd).away
		if o.oneway != 0 and o.oneway != away:
			continue
		var da := fposmod(float(ang.call(o)) - a0, TAU)
		list.append([da, o])
	list.sort_custom(func(p, q): return p[0] < q[0])
	for k in list.size():
		if list[k][1] == to:
			return k + 1
	return 1

## total metres left on the route
func remaining(i: int, s: float) -> float:
	if i < 0:
		return 0.0
	var tot := 0.0
	for k in range(i, items.size()):
		if not items[k].has("e"):
			continue
		var sp := span(k, s if k == i else -1.0)
		tot += absf(sp.y - sp.x)
	return tot

# ---------------------------------------------------------------- places + addresses
func spot(road: Dictionary) -> Dictionary:
	for e in net.edges:
		if e.n0.id == road.from and e.n1.id == road.to:
			return {"e": e, "dir": 1, "s": clampf(float(road.at), 2.0, float(e.len) - 2.0)}
		if e.n1.id == road.from and e.n0.id == road.to:
			return {"e": e, "dir": -1, "s": clampf(float(e.len) - float(road.at), 2.0, float(e.len) - 2.0)}
	return {}

func places() -> Array:
	var out: Array = []
	if not net.places.is_empty():
		# v0.80 real map: places come with the map (road index + metres from the side you drive in)
		for p in net.places:
			var ri := int(p.road)
			if ri < 0 or ri >= net.edges.size():
				continue
			var e: Dictionary = net.edges[ri]
			var dr := int(p.get("dir", 1))
			var s := clampf(float(p.at) if dr > 0 else float(e.len) - float(p.at), 2.0, float(e.len) - 2.0)
			# v0.80: never stop on a zebra crossing or a speed bump to arrive (15 m clear, on the game's own road length)
			for z in e.crossings + e.bumps:
				if absf(s - float(z)) < 15.0:
					s = float(z) - 15.0 * dr if (float(z) - 15.0 * dr > 2.0 and float(z) - 15.0 * dr < float(e.len) - 2.0) else float(z) + 15.0 * dr
			var q: Dictionary = p.duplicate()
			q.t = {"e": e, "dir": dr, "s": s}
			out.append(q)
		out.sort_custom(func(a, b): return a.get("star", false) and not b.get("star", false))
		return out
	for p in G.data["places-jeddah"]["places"]:
		var sp := spot(p.road)
		if not sp.is_empty():
			var q: Dictionary = p.duplicate()
			q.t = sp
			out.append(q)
	out.sort_custom(func(a, b): return a.get("star", false) and not b.get("star", false))
	return out

static func addr_num(t: Dictionary) -> int:
	var k := floori(float(t.s) / 14.0)
	return 2 * k + 1 if int(t.dir) > 0 else 2 * k + 2

static func addr_of(t: Dictionary) -> String:
	var nm: String = str(t.e.get("name", ""))
	return "No. %d, %s" % [addr_num(t), nm if nm != "" else "Street"]

## world position of a route spot: on its own side of the road, in the right lane
func spot_pos(t: Dictionary) -> Vector2:
	var e: Dictionary = t.e
	return Net.at_dir(e, float(t.s), int(t.dir), float(e.off))
