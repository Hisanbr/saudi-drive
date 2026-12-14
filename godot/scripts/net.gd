class_name Net
extends RefCounted
## Road network — started as a port of js/net.js mapToNet() (the web game's free-drive map builder).
## v0.70: roads may bend. A road is `from` → optional `via` points → `to`; every via corner becomes an arc of radius `r`
## (default 60 m), so roads are straights + arcs. Each edge keeps its centre line as points ~1 m apart (`pts`) with a
## heading per point (`hds`), plus the per-metre rule arrays (lim = km/h, zone = bits, lz = limit-zone key) like the web.
## Straight roads give exactly the web's numbers (tests: net). Junctions may have arms at any angle: each arm is set back
## (`n.trim[edge id]`) far enough for the rounded kerb corners between it and its neighbours; a pure 90° junction keeps
## the web's square box of half-size B.
## Use at(e, s, off) / hd(e, s) for positions and headings along a road — never assume a road is straight.

const LANE := 3.75
const TYPES := {
	"city": {"lanes": 1, "med": 0.0, "edge": 2.4}, "rural": {"lanes": 1, "med": 0.0, "edge": 0.0},
	"highway": {"lanes": 2, "med": 0.0, "edge": 0.0}, "avenue": {"lanes": 2, "med": 3.0, "edge": 0.6},
	"avenue3": {"lanes": 3, "med": 4.0, "edge": 0.6}, "freeway": {"lanes": 4, "med": 8.0, "edge": 3.2},
	# H1 (owner, Dec 2026: "the Jeddah–Makkah road looks different: exits, ramps, an elevated expressway"): ONE carriageway
	# of the expressway (always one-way, 4 lanes) and a one-lane ramp. A negative median puts the lanes centred on the
	# centre line (lane_off / hw / off all stay the same formulas): med = −lanes · LANE.
	"carriage": {"lanes": 4, "med": -15.0, "edge": 2.5}, "ramp": {"lanes": 1, "med": -3.75, "edge": 1.6},
}
const DEF_LIM := {"city": 50, "avenue": 70, "avenue3": 80, "rural": 80, "highway": 100, "freeway": 120, "carriage": 120, "ramp": 60}
const RING := {"Ro": 17.0, "Ri": 8.5, "Rl": 12.75, "ST": 8.0}
const ZB := {"school": 1, "nouturn": 2, "noovertake": 4, "nostop": 8, "minspeed": 16, "works": 32, "nohorn": 64, "uopen": 128}

var nodes: Array = []   # {id, kind, name, x, y, hw, off, type, B, edges[], ctl{edgeId: stop|light|none|prio}, light, def}
var edges: Array = []   # {id, n0, n1, x0, y0, x1, y1, a, len, n, hw, off, med, type, center, name, oneway, lim, lz, zone, uo, crossings, bumps, works, def}
var by_id := {}
var spawn := {}
var bounds := Rect2()
var places: Array = []      # v0.80: map.places (road index + at + dir), real map only
var reserved: Array = []    # v0.80: map.reserved — plots kept free of buildings ({kind, x, y, w, h})
var credit := ""
var gantries: Array = []
var cameras: Array = []
const CELL := 100.0         # v0.80 spatial grid (the real map has ~250 roads: nearest_edge / node_at no longer loop them all)
var grid_e := {}            # cell -> [edge]
var grid_n := {}            # cell -> [node]

static func type_of(t: String) -> Dictionary:
	var T: Dictionary = TYPES.get(t, TYPES["city"])
	var hw: float = T.med / 2.0 + T.lanes * LANE + T.edge
	return {"hw": hw, "off": T.med / 2.0 + LANE * (T.lanes - 0.5), "med": T.med, "lanes": T.lanes, "edge": T.edge}

static func corner_r(hw: float) -> float:
	return 12.0 if hw > 8.0 else 9.0

static func urban(t: String) -> bool:
	return t == "city" or t == "avenue" or t == "avenue3"

## the kind of turn from road `from` into road `to` at a junction (t = the angle turned, + = right). H1: taking an exit
## ramp (it leaves the carriageway at a small angle) counts as a right turn: signal right, keep right, the GPS says "Exit"
static func turn_k(t: float, to: Dictionary) -> String:
	if absf(t) <= 0.6 and str(to.get("def", {}).get("ramp", "")) == "exit":
		return "R"
	return "U" if absf(t) > 2.6 else ("R" if t > 0.6 else ("L" if t < -0.6 else "S"))

## H1: a motorway carriageway (the old 2-way freeway or one carriageway of the expressway): keep right, overtake on the
## left, flashing, no stopping — the freeway rules and the freeway traffic behaviour
static func fwy(t: String) -> bool:
	return t == "freeway" or t == "carriage"

## H1: the edge's height above the ground at s (bridges, ramps up to them); 0 on every ordinary road
static func z_at(e: Dictionary, s: float) -> float:
	var zs: PackedFloat32Array = e.get("zs", PackedFloat32Array())
	if zs.is_empty():
		return 0.0
	var f: float = clampf(s / e.len, 0.0, 1.0) * e.n
	var i := mini(floori(f), e.n - 1)
	return lerpf(zs[i], zs[i + 1], f - i)

## H1: the road's slope (rise per metre along its own direction) at s
static func slope_at(e: Dictionary, s: float) -> float:
	var zs: PackedFloat32Array = e.get("zs", PackedFloat32Array())
	if zs.is_empty():
		return 0.0
	return (z_at(e, s + 2.0) - z_at(e, s - 2.0)) / 4.0

## H1: is something at height h on the level of edge e at s? (a car on the bridge is not on the ring under it)
static func level_ok(e: Dictionary, s: float, h: float) -> bool:
	return is_nan(h) or absf(z_at(e, s) - h) < 3.0

static func median(t: String) -> bool:
	return t == "avenue" or t == "avenue3" or t == "freeway"

static func walk_w(t: String) -> float:
	return 4.5 if (t == "avenue" or t == "avenue3") else 3.5

func build(M: Dictionary) -> Net:
	for d in M["nodes"]:
		var n := {"id": d["id"], "kind": d.get("kind", "junction"), "name": d.get("name", ""), "x": float(d["x"]), "y": float(d["y"]),
			"hw": 0.0, "off": 0.0, "type": "city", "B": 0.0, "edges": [], "ctl": {}, "light": d.has("light") and d["light"],
			"wall": d.get("kind", "") == "end" and not d.get("nowall", false), "def": d, "nid": nodes.size()}
		nodes.append(n)
		by_id[d["id"]] = n
	for r in M["roads"]:
		var t := type_of(r.get("type", "city"))
		for k in [r["from"], r["to"]]:
			var n: Dictionary = by_id[k]
			n.hw = maxf(n.hw, t.hw)
			n.off = maxf(n.off, t.off)
			n.type = r.get("type", "city")
	# control polygons + the direction each road leaves its end nodes (the arms)
	var polys: Array = []
	for r in M["roads"]:
		var A: Dictionary = by_id[r["from"]]
		var Bn: Dictionary = by_id[r["to"]]
		var P: Array = [Vector2(A.x, A.y)]
		for v in r.get("via", []):
			P.append(Vector2(float(v[0]), float(v[1])))
		P.append(Vector2(Bn.x, Bn.y))
		# H1: a ramp meets its carriageway in the carriageway's right lane, not on its centre line: "aoff" / "boff" =
		# metres to the right of the road's own direction at its from / to end
		if r.has("aoff"):
			var d0: Vector2 = P[1] - P[0]
			P[0] = P[0] + G.RT(atan2(d0.x, d0.y)) * float(r["aoff"])
		if r.has("boff"):
			var d1: Vector2 = P[P.size() - 1] - P[P.size() - 2]
			P[P.size() - 1] = P[P.size() - 1] + G.RT(atan2(d1.x, d1.y)) * float(r["boff"])
		polys.append(P)
		A.get_or_add("arms", []).append({"ri": polys.size() - 1, "u": (P[1] - P[0]).normalized(), "hw": type_of(r.get("type", "city")).hw})
		Bn.get_or_add("arms", []).append({"ri": polys.size() - 1, "u": (P[P.size() - 2] - P[P.size() - 1]).normalized(), "hw": type_of(r.get("type", "city")).hw, "end": true})
	for n in nodes:
		n.trim = {}
		if n.kind == "junction":
			n.B = n.hw + corner_r(n.hw)
			_arm_trims(n)
	for ri in M["roads"].size():
		var r: Dictionary = M["roads"][ri]
		var A: Dictionary = by_id[r["from"]]
		var Bn: Dictionary = by_id[r["to"]]
		var typ: String = r.get("type", "city")
		var t := type_of(typ)
		var tA := _trim_of(A, ri, false)
		var tB := _trim_of(Bn, ri, true)
		var P: Array = polys[ri]
		# v0.80 guard: set-backs never eat the whole road (odd OSM junctions close together)
		var plen := 0.0
		for pi in range(1, P.size()):
			plen += (P[pi] - P[pi - 1]).length()
		if tA + tB > plen - 10.0:
			var k := maxf(plen - 10.0, 2.0) / maxf(tA + tB, 0.01)
			tA *= k; tB *= k
		var geo := _geometry(P, tA, tB, float(r.get("r", 60.0)))
		var L: float = geo.len
		var np: int = geo.n
		var center: String = r.get("center", "double" if typ in ["avenue", "avenue3", "highway", "freeway"] else "broken")
		var pts: PackedVector2Array = geo.pts
		var hds: PackedFloat32Array = geo.hds
		var e := {"id": edges.size(), "n0": A, "n1": Bn, "x0": pts[0].x, "y0": pts[0].y, "x1": pts[np].x, "y1": pts[np].y, "a": hds[0], "a1": hds[np],
			"len": L, "n": np, "pts": pts, "hds": hds, "straight": P.size() == 2, "knots": geo.knots, "bb": geo.bb,
			"hw": t.hw, "off": t.off, "med": t.med, "lanes": t.lanes, "type": typ, "center": center, "name": r.get("name", ""),
			"oneway": int(r.get("oneway", 0)), "private": r.get("private", false), "practice": r.get("practice", false), "bare": r.get("bare", false), "def": r}
		var lim0: int = int(r.get("limit", DEF_LIM.get(typ, 50)))
		var lim := PackedInt32Array(); lim.resize(np + 1); lim.fill(lim0)
		var zone := PackedByteArray(); zone.resize(np + 1)
		var lz := PackedStringArray(); lz.resize(np + 1); lz.fill("e%d" % e.id)
		var uo := PackedByteArray(); uo.resize(np + 1)
		var zones: Array = r.get("zones", [])
		for zi in zones.size():
			var z: Dictionary = zones[zi]
			for i in np + 1:
				var s := L * i / np
				if s >= float(z["at"]) and s <= float(z["at"]) + float(z["len"]):
					zone[i] |= int(ZB.get(z["z"], 0))
					if z["z"] == "uopen":
						uo[i] = 1
					if z.has("limit") and z["limit"]:
						lim[i] = int(z["limit"]); lz[i] = "e%dz%d" % [e.id, zi]
		var S := func(at: float) -> float: return clampf(at, 3.0, L - 3.0)
		# v0.80: a zebra crossing is never inside a junction mouth (real-map set-backs are long): at least 20 m in
		var SC := func(at: float) -> float: return clampf(at, minf(20.0, L / 2.0), L - minf(20.0, L / 2.0))
		e.crossings = (r.get("crossings", []) as Array).map(func(at): return SC.call(float(at)))
		e.bumps = (r.get("bumps", []) as Array).map(func(at): return S.call(float(at)))
		e.works = (r.get("works", []) as Array).map(func(w): return {"s0": S.call(float(w["at"])), "s1": S.call(float(w["at"]) + float(w["len"])), "dir": int(w.get("dir", 1))})
		for w in e.works:
			for i in np + 1:
				var s := L * i / np
				if s >= w.s0 - 40.0 and s <= w.s1 + 20.0:
					zone[i] |= ZB.works
					if lim[i] > 50:
						lim[i] = 50; lz[i] = "e%dw" % e.id
		e.lim = lim; e.zone = zone; e.lz = lz; e.uo = uo
		# H1: height profile "zp": [[s, z], ...] (s = metres from the `from` node, before its set-back; z = metres above the
		# ground), eased between the points (smoothstep: no kink where a ramp starts or tops out)
		if r.has("zp"):
			var zp: Array = r["zp"]
			var zs := PackedFloat32Array(); zs.resize(np + 1)
			for i in np + 1:
				var s0 := L * i / np + tA
				var z := float(zp[0][1])
				for k in range(zp.size() - 1):
					var a0 := float(zp[k][0]); var a1 := float(zp[k + 1][0])
					if s0 >= a0 and s0 <= a1:
						z = lerpf(float(zp[k][1]), float(zp[k + 1][1]), smoothstep(a0, a1, s0)); break
					if s0 > a1:
						z = float(zp[k + 1][1])
				zs[i] = z
			e.zs = zs
			e.zmax = Array(zs).max()
		A.edges.append(e)
		if Bn != A:
			Bn.edges.append(e)
		edges.append(e)
		for pair in [[A, Bn], [Bn, A]]:
			var n: Dictionary = pair[0]
			var other: Dictionary = pair[1]
			if n.kind != "junction":
				continue
			var u := _arm_u(n, ri, n == Bn and A != Bn)
			var ns := absf(u.x) < absf(u.y)
			var axis := "NS" if ns else "EW"
			var d: Dictionary = n.def
			n.ctl[e.id] = "light" if n.light else ("stop" if d.get("stop", "") == axis else ("none" if d.get("yield", "") == axis else "prio"))
			# v0.80 real map: per-approach control by road index (odd-angle junctions have no NS / EW axis)
			if not n.light and d.has("ctl") and (d["ctl"] as Dictionary).has(str(ri)):
				n.ctl[e.id] = str(d["ctl"][str(ri)])
	for n in nodes:   # odd-angle junction: its box = the hull of the arm mouths
		if n.kind == "junction" and not n.axis:
			var q: Array = []
			for e in n.edges:
				var E := edge_end(e, n)
				var rt := G.RT(E.hIn)
				q.append(E.p - rt * float(e.hw)); q.append(E.p + rt * float(e.hw))
			n.poly = Geometry2D.convex_hull(PackedVector2Array(q))
	# v0.80: Y-forks (two arms less than 35° apart): the GPS never plans the hairpin between them (its kerb corner is
	# too tight to drive); a driver may still try it
	for n in nodes:
		n.nogps = []
		if n.kind != "junction":
			continue
		for e1 in n.edges:
			for e2 in n.edges:
				if e1 == e2:
					continue
				var h1: float = edge_end(e1, n).hIn
				var h2: float = edge_end(e2, n).hIn
				if absf(G.wrapA(h1 - h2)) < deg_to_rad(35.0):
					n.nogps.append([e1, e2])
	places = M.get("places", [])
	gantries = M.get("gantries", [])   # H1: overhead exit signs {road, at, k, en, ar, dist}
	cameras = M.get("cameras", [])     # H1: speed cameras {road, at}
	reserved = M.get("reserved", [])
	credit = str(M.get("credit", ""))
	_build_grid()
	var sp: Dictionary = M.get("spawn", {"road": 0, "at": 20, "dir": 1})
	spawn = {"e": edges[int(sp.get("road", 0))], "s": float(sp.get("at", 20)), "dir": int(sp.get("dir", 1))}
	var xs := []; var ys := []
	for n in nodes:
		xs.append(n.x); ys.append(n.y)
	bounds = Rect2(xs.min() - 220.0, ys.min() - 220.0, xs.max() - xs.min() + 440.0, ys.max() - ys.min() + 440.0)
	return self

## the direction road ri leaves node n (end = the road's `to` end)
func _arm_u(n: Dictionary, ri: int, end: bool) -> Vector2:
	for arm in n.arms:
		if arm.ri == ri and arm.get("end", false) == end:
			return arm.u
	return Vector2.UP

## junction arm set-backs: a pure 90° grid junction keeps the web's square box (every arm = B); otherwise each arm is set
## back so the rounded kerb (radius corner_r) between it and each neighbour fits: (hw + R) / tan(gap / 2)
func _arm_trims(n: Dictionary) -> void:
	var arms: Array = n.get("arms", [])
	n.axis = arms.all(func(a): return absf(a.u.x) < 1e-3 or absf(a.u.y) < 1e-3)
	# H1: an expressway diverge / merge (a ramp leaving or joining a carriageway at a small angle): no junction box —
	# the roads just run on from the point (a Y-junction's kerb-corner set-backs would be 70 m of blank asphalt)
	if n.def.get("fork", false):
		n.axis = false
		for a in arms:
			a.h = atan2(a.u.x, a.u.y)
			n.trim["%d%s" % [a.ri, "b" if a.get("end", false) else "a"]] = 3.0
		n.B = n.hw + 4.0
		return
	for a in arms:
		a.h = atan2(a.u.x, a.u.y)
	if n.axis:
		for a in arms:
			n.trim["%d%s" % [a.ri, "b" if a.get("end", false) else "a"]] = n.B
		return
	var srt := arms.duplicate()
	srt.sort_custom(func(p, q): return p.h < q.h)
	var R := corner_r(n.hw)
	var need := func(gap: float) -> float:
		return 0.0 if gap > 2.7 else minf(70.0, (n.hw + R) / tan(maxf(gap, 0.25) / 2.0))
	var big := 0.0
	for i in srt.size():
		var a: Dictionary = srt[i]
		var nx: Dictionary = srt[(i + 1) % srt.size()]
		var pv: Dictionary = srt[(i - 1 + srt.size()) % srt.size()]
		var g1 := fposmod(nx.h - a.h, TAU) if srt.size() > 1 else TAU
		var g0 := fposmod(a.h - pv.h, TAU) if srt.size() > 1 else TAU
		var t: float = maxf(n.hw + 3.0, maxf(need.call(g1), need.call(g0)))
		n.trim["%d%s" % [a.ri, "b" if a.get("end", false) else "a"]] = t
		big = maxf(big, t)
	n.B = big

func _trim_of(n: Dictionary, ri: int, end: bool) -> float:
	if n.kind == "junction":
		return float(n.trim.get("%d%s" % [ri, "b" if end else "a"], n.B))
	if n.kind == "ring":
		return RING.Ro + RING.ST
	return 0.0

## centre line of a road: control polygon P (node, via..., node), corners filleted with radius r, the first tA and last tB
## metres cut off (junction set-backs), sampled every ~1 m. Straight roads reproduce the web's numbers exactly.
static func _geometry(P: Array, tA: float, tB: float, r: float) -> Dictionary:
	var pts := PackedVector2Array()
	var hds := PackedFloat32Array()
	if P.size() == 2:
		var a := atan2(P[1].x - P[0].x, P[1].y - P[0].y)
		var f := G.F(a)
		var L: float = (P[1] - P[0]).length() - tA - tB
		var np := maxi(1, roundi(L))
		var x0: Vector2 = P[0] + f * tA
		for i in np + 1:
			pts.append(x0 + f * (L * i / np)); hds.append(a)
		var knots := PackedFloat32Array()
		var k := 0.0
		while k < L:
			knots.append(k); k += 25.0
		knots.append(L)
		return {"len": L, "n": np, "pts": pts, "hds": hds, "knots": knots, "bb": Rect2(pts[0], Vector2.ZERO).expand(pts[np])}
	# fillet every via corner
	var Q := PackedVector2Array([P[0]])
	var last := P.size() - 1
	for i in range(1, last):
		var u: Vector2 = (P[i] - P[i - 1]).normalized()
		var v: Vector2 = (P[i + 1] - P[i]).normalized()
		var turn := u.angle_to(v)
		if absf(turn) < 0.002:
			Q.append(P[i]); continue
		var l0: float = (P[i] - P[i - 1]).length() - (tA + 4.0 if i == 1 else 0.0)
		var l1: float = (P[i + 1] - P[i]).length() - (tB + 4.0 if i + 1 == last else 0.0)
		var maxT := maxf(0.0, minf(l0 * (1.0 if i == 1 else 0.5), l1 * (1.0 if i + 1 == last else 0.5)))
		var ht := tan(absf(turn) / 2.0)
		var rr := minf(r, maxT / maxf(ht, 1e-4))
		var T := rr * ht
		var t0: Vector2 = P[i] - u * T
		var side := signf(turn)   # + = turning towards +angle (counter-clockwise in x/y)
		var nrm := Vector2(-u.y, u.x) * side
		var c: Vector2 = t0 + nrm * rr
		var k := maxi(2, ceili(absf(turn) * rr / 1.0))
		var a0 := (t0 - c).angle()
		for j in k + 1:
			Q.append(c + Vector2.from_angle(a0 + turn * float(j) / k) * rr)
	Q.append(P[last])
	# arc length, cut the set-backs, resample ~1 m
	var cum := PackedFloat32Array([0.0])
	for i in range(1, Q.size()):
		cum.append(cum[i - 1] + Q[i].distance_to(Q[i - 1]))
	var tot: float = cum[cum.size() - 1]
	var L2: float = maxf(1.0, tot - tA - tB)
	var n2 := maxi(1, roundi(L2))
	var j2 := 0
	for i in n2 + 1:
		var s: float = tA + L2 * i / n2
		while j2 < Q.size() - 2 and cum[j2 + 1] < s:
			j2 += 1
		var seg: float = maxf(cum[j2 + 1] - cum[j2], 1e-6)
		pts.append(Q[j2].lerp(Q[j2 + 1], clampf((s - cum[j2]) / seg, 0.0, 1.0)))
	for i in n2 + 1:
		var a2: Vector2 = pts[mini(i + 1, n2)] - pts[maxi(i - 1, 0)]
		hds.append(atan2(a2.x, a2.y))
	# drawing stations: a new one every 2° of turn or 25 m
	var kn := PackedFloat32Array([0.0])
	var lh: float = hds[0]
	var ls := 0.0
	for i in range(1, n2):
		var s2: float = L2 * i / n2
		if absf(G.wrapA(hds[i] - lh)) > 0.035 or s2 - ls >= 25.0:
			kn.append(s2); lh = hds[i]; ls = s2
	kn.append(L2)
	var bb := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		bb = bb.expand(p)
	return {"len": L2, "n": n2, "pts": pts, "hds": hds, "knots": kn, "bb": bb}

## point index i on edge e -> world (x, y)
func pt(e: Dictionary, i: int) -> Vector2:
	return e.pts[clampi(i, 0, e.n)]

func idx_at(e: Dictionary, s: float) -> int:
	return clampi(roundi(s / e.len * e.n), 0, e.n)

## heading of edge e (its own direction, from -> to) at distance s
static func hd(e: Dictionary, s: float) -> float:
	if e.straight:
		return e.a
	var f: float = clampf(s / e.len, 0.0, 1.0) * e.n
	var i := mini(floori(f), e.n - 1)
	return lerp_angle(e.hds[i], e.hds[i + 1], f - i)

## point on edge e at distance s, `off` metres to the right of the edge's own direction
static func at(e: Dictionary, s: float, off := 0.0) -> Vector2:
	var f: float = clampf(s / e.len, 0.0, 1.0) * e.n
	var i := mini(floori(f), e.n - 1)
	var p: Vector2 = e.pts[i].lerp(e.pts[i + 1], f - i)
	if off == 0.0:
		return p
	return p + G.RT(hd(e, s)) * off

## point at s seen by a driver going dir (+1 = from -> to), `off` metres to the driver's right; and the driver's heading
static func at_dir(e: Dictionary, s: float, dir: int, off := 0.0) -> Vector2:
	return at(e, s, off * dir)
static func hd_dir(e: Dictionary, s: float, dir: int) -> float:
	return hd(e, s) + (0.0 if dir > 0 else PI)

static func _cell(x: float, y: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(y / CELL))

## every edge goes in the cells its bounding box (+ half width + 60 m) covers; every node in the cells of its box
func _build_grid() -> void:
	grid_e.clear(); grid_n.clear()
	for e in edges:
		var bb: Rect2 = e.bb.grow(float(e.hw) + 61.0)
		var c0 := _cell(bb.position.x, bb.position.y)
		var c1 := _cell(bb.end.x, bb.end.y)
		for cx in range(c0.x, c1.x + 1):
			for cy in range(c0.y, c1.y + 1):
				grid_e.get_or_add(Vector2i(cx, cy), []).append(e)
	for n in nodes:
		var r: float = (float(n.B) if n.kind == "junction" else RING.Ro + RING.ST) + 1.0
		var c0 := _cell(n.x - r, n.y - r)
		var c1 := _cell(n.x + r, n.y + r)
		for cx in range(c0.x, c1.x + 1):
			for cy in range(c0.y, c1.y + 1):
				grid_n.get_or_add(Vector2i(cx, cy), []).append(n)

## nearest road: {e, s (along the edge), d (+ = right of the edge direction), dist, i (point index)} or {} if none within 60 m
func nearest_edge(x: float, y: float, maxd := 60.0, h := NAN) -> Dictionary:
	var best := {}
	var bd := maxd
	var X := Vector2(x, y)
	var cand: Array = grid_e.get(_cell(x, y), []) if maxd <= 60.0 and not grid_e.is_empty() else edges
	for e in cand:
		# H1: with a height h, roads on another level (the bridge over you / the road under you) don't count
		if not is_nan(h) and (e.has("zs") or h > 3.0):
			var ne2 := _nearest_on(e, X, bd)
			if not ne2.is_empty() and level_ok(e, float(ne2.s), h):
				bd = ne2.dist; best = ne2
			continue
		if e.straight:
			var A := Vector2(e.x0, e.y0)
			var D := Vector2(e.x1, e.y1) - A
			var t := clampf((X - A).dot(D) / maxf(D.length_squared(), 1e-6), 0.0, 1.0)
			var q := A + D * t
			var dist := X.distance_to(q)
			if dist < bd:
				bd = dist
				var r := G.RT(e.a)
				best = {"e": e, "s": t * e.len, "d": (x - q.x) * r.x + (y - q.y) * r.y, "dist": dist, "i": roundi(t * e.n)}
			continue
		var bb: Rect2 = e.bb
		if not bb.grow(bd).has_point(X):
			continue
		var pts: PackedVector2Array = e.pts
		var step: float = e.len / e.n
		for i in e.n:
			var A2: Vector2 = pts[i]
			var D2: Vector2 = pts[i + 1] - A2
			var t2 := clampf((X - A2).dot(D2) / maxf(D2.length_squared(), 1e-6), 0.0, 1.0)
			var q2 := A2 + D2 * t2
			var dist2 := X.distance_to(q2)
			if dist2 < bd:
				bd = dist2
				var r2 := G.RT(atan2(D2.x, D2.y))
				best = {"e": e, "s": (i + t2) * step, "d": (X - q2).dot(r2), "dist": dist2, "i": roundi(i + t2)}
	return best

## H1: where a ramp leaves / joins a carriageway the two roads overlap: the nearest CENTRE LINE is then often the other
## road's (a car in the right lane is closer to the ramp's centre than to the carriageway's). Among the expressway roads
## on your level that you are inside, the one you are deepest inside (half width − distance from its centre) is yours.
## Ordinary roads keep the plain nearest road (nothing changes in town).
static func xway(e: Dictionary) -> bool:
	return e.type == "carriage" or e.type == "ramp"

func pick_xway(ne: Dictionary, x: float, y: float, h: float) -> Dictionary:
	if ne.is_empty() or not xway(ne.e):
		return ne
	var X := Vector2(x, y)
	var best := ne
	var bm: float = float(ne.e.hw) - absf(float(ne.d))
	for e in grid_e.get(_cell(x, y), []):
		if is_same(e, ne.e) or not xway(e):
			continue
		var q := _nearest_on(e, X, float(e.hw) + 1.0)
		if q.is_empty() or (not is_nan(h) and not level_ok(e, float(q.s), h)):
			continue
		var m: float = float(e.hw) - absf(float(q.d))
		if m > bm + 0.05:
			bm = m; best = q
	return best

## H1: nearest point of one edge (within maxd) — {e, s, d, dist, i} or {}
func _nearest_on(e: Dictionary, X: Vector2, maxd: float) -> Dictionary:
	var best := {}
	var bd := maxd
	if not e.bb.grow(bd).has_point(X):
		return best
	var pts: PackedVector2Array = e.pts
	var step: float = e.len / e.n
	var stride := 1 if e.n < 400 else 4
	var i0 := 0
	var i1: int = e.n
	if stride > 1:   # long roads: coarse pass, then the best stretch at 1 m
		var bi := -1; var bdc := INF
		for i in range(0, e.n + 1, stride):
			var dc := X.distance_squared_to(pts[i])
			if dc < bdc:
				bdc = dc; bi = i
		if sqrt(bdc) > bd + stride * step:
			return best
		i0 = maxi(0, bi - stride - 1); i1 = mini(e.n, bi + stride + 1)
	for i in range(i0, i1):
		var A2: Vector2 = pts[i]
		var D2: Vector2 = pts[i + 1] - A2
		var t2 := clampf((X - A2).dot(D2) / maxf(D2.length_squared(), 1e-6), 0.0, 1.0)
		var q2 := A2 + D2 * t2
		var dist2 := X.distance_to(q2)
		if dist2 < bd:
			bd = dist2
			var r2 := G.RT(atan2(D2.x, D2.y))
			best = {"e": e, "s": (i + t2) * step, "d": (X - q2).dot(r2), "dist": dist2, "i": roundi(i + t2)}
	return best

## v0.95 (owner photos 5 Dec): is p on the driving surface of a road other than `skip` (inside its length, `margin` m in
## from its edge) or on a roundabout's asphalt? Pavements and kerbs are never drawn there, and a kerb never stops you
## there (world.gd draw_road / drive.gd _kerbs use the same test, so what you see is what stops you).
func on_carriage(p: Vector2, skip = null, margin := 0.05, h := NAN) -> bool:
	for e in grid_e.get(_cell(p.x, p.y), []):
		if skip != null and is_same(e, skip):
			continue
		if not is_nan(h) and (e.has("zs") or h > 3.0):   # H1: only roads on the same level
			var ne2 := _nearest_on(e, p, float(e.hw))
			if ne2.is_empty() or not level_ok(e, float(ne2.s), h):
				continue
		var hw: float = float(e.hw) - margin
		if not e.bb.grow(hw).has_point(p):
			continue
		if e.straight:
			var A := Vector2(e.x0, e.y0)
			var D := Vector2(e.x1, e.y1) - A
			var t := (p - A).dot(D) / maxf(D.length_squared(), 1e-6)
			var L: float = e.len
			if t * L > 0.3 and t * L < L - 0.3 and absf((p - A).dot(G.RT(e.a))) < hw:
				return true
			continue
		var pts: PackedVector2Array = e.pts
		var n: int = e.n
		var step: float = float(e.len) / n
		var hw2 := hw * hw
		for i in n:
			var A2: Vector2 = pts[i]
			if A2.distance_squared_to(p) > (hw + step + 1.0) * (hw + step + 1.0):
				continue
			var D2: Vector2 = pts[i + 1] - A2
			var t2 := clampf((p - A2).dot(D2) / maxf(D2.length_squared(), 1e-6), 0.0, 1.0)
			var s := (i + t2) * step
			if s > 0.3 and s < float(e.len) - 0.3 and p.distance_squared_to(A2 + D2 * t2) < hw2:
				return true
	for nd in grid_n.get(_cell(p.x, p.y), []):
		if not is_nan(h) and h > 3.0:   # H1: every junction / roundabout is on the ground
			break
		if nd.kind == "ring":
			var rr := Vector2(nd.x, nd.y).distance_to(p)
			if rr < RING.Ro + 0.3:
				return true
			# g10: a roundabout MOUTH (between the ring and the road's trimmed end) is carriageway too — a neighbouring
			# road's pavement was drawn across it (the owner's "slab and red kerb across Palace Road")
			if rr < RING.Ro + RING.ST + 0.5:
				for e in nd.edges:
					if skip != null and is_same(e, skip):
						continue
					var E := edge_end(e, nd)
					var f := G.F(E.hIn)
					var q: Vector2 = p - E.p
					var along := q.dot(f)
					if along > -0.3 and along < RING.ST + 1.0 and absf(q.dot(G.RT(E.hIn))) < float(e.hw) - margin:
						return true
	return false

## node the point is inside (junction box or roundabout disc incl. entry stubs), or {}
func node_at(x: float, y: float, h := NAN) -> Dictionary:
	if not is_nan(h) and h > 3.0:   # H1: up on a bridge, never in a junction (they are all on the ground)
		return {}
	for n in (grid_n.get(_cell(x, y), []) if not grid_n.is_empty() else nodes):
		if n.kind == "junction":
			if absf(x - n.x) <= n.B and absf(y - n.y) <= n.B:
				if n.axis or Geometry2D.is_point_in_polygon(Vector2(x, y), n.poly):
					return n
		elif n.kind == "ring":
			if Vector2(x - n.x, y - n.y).length() < RING.Ro + RING.ST:
				return n
	return {}

## the end of edge e that touches node n: point (x, y), heading INTO the node, direction (+1/-1) that leaves the node
func edge_end(e: Dictionary, n: Dictionary) -> Dictionary:
	# v0.85: by reference (fast; traffic calls this a lot); a node from a copy falls back to comparing contents
	if is_same(e.n1, n) or (not is_same(e.n0, n) and e.n1 == n):
		return {"p": Vector2(e.x1, e.y1), "hIn": e.a1, "away": -1}
	return {"p": Vector2(e.x0, e.y0), "hIn": e.a + PI, "away": 1}
