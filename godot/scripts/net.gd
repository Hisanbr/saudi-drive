class_name Net
extends RefCounted
## Road network — a port of js/net.js mapToNet() (the web game's free-drive map builder).
## Every Jeddah road is a straight line between two nodes, so an edge keeps its two end points and the per-metre
## rule arrays (lim = km/h, zone = bits, lz = limit-zone key) exactly like the web (one entry per ~1 m point).

const LANE := 3.75
const TYPES := {
	"city": {"lanes": 1, "med": 0.0, "edge": 2.4}, "rural": {"lanes": 1, "med": 0.0, "edge": 0.0},
	"highway": {"lanes": 2, "med": 0.0, "edge": 0.0}, "avenue": {"lanes": 2, "med": 3.0, "edge": 0.6},
	"avenue3": {"lanes": 3, "med": 4.0, "edge": 0.6}, "freeway": {"lanes": 4, "med": 8.0, "edge": 3.2},
}
const DEF_LIM := {"city": 50, "avenue": 70, "avenue3": 80, "rural": 80, "highway": 100, "freeway": 120}
const RING := {"Ro": 17.0, "Ri": 8.5, "Rl": 12.75, "ST": 8.0}
const ZB := {"school": 1, "nouturn": 2, "noovertake": 4, "nostop": 8, "minspeed": 16, "works": 32, "nohorn": 64, "uopen": 128}

var nodes: Array = []   # {id, kind, name, x, y, hw, off, type, B, edges[], ctl{edgeId: stop|light|none|prio}, light, def}
var edges: Array = []   # {id, n0, n1, x0, y0, x1, y1, a, len, n, hw, off, med, type, center, name, oneway, lim, lz, zone, uo, crossings, bumps, works, def}
var by_id := {}
var spawn := {}
var bounds := Rect2()

static func type_of(t: String) -> Dictionary:
	var T: Dictionary = TYPES.get(t, TYPES["city"])
	var hw: float = T.med / 2.0 + T.lanes * LANE + T.edge
	return {"hw": hw, "off": T.med / 2.0 + LANE * (T.lanes - 0.5), "med": T.med, "lanes": T.lanes, "edge": T.edge}

static func corner_r(hw: float) -> float:
	return 12.0 if hw > 8.0 else 9.0

static func urban(t: String) -> bool:
	return t == "city" or t == "avenue" or t == "avenue3"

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
	for n in nodes:
		if n.kind == "junction":
			n.B = n.hw + corner_r(n.hw)
	for ri in M["roads"].size():
		var r: Dictionary = M["roads"][ri]
		var A: Dictionary = by_id[r["from"]]
		var Bn: Dictionary = by_id[r["to"]]
		var typ: String = r.get("type", "city")
		var t := type_of(typ)
		var a := atan2(Bn.x - A.x, Bn.y - A.y)
		var f := G.F(a)
		var L := Vector2(Bn.x - A.x, Bn.y - A.y).length() - _trim(A) - _trim(Bn)
		var np := maxi(1, roundi(L))
		var x0: float = A.x + f.x * _trim(A)
		var y0: float = A.y + f.y * _trim(A)
		var center: String = r.get("center", "double" if typ in ["avenue", "avenue3", "highway", "freeway"] else "broken")
		var e := {"id": edges.size(), "n0": A, "n1": Bn, "x0": x0, "y0": y0, "x1": x0 + f.x * L, "y1": y0 + f.y * L, "a": a, "len": L, "n": np,
			"hw": t.hw, "off": t.off, "med": t.med, "lanes": t.lanes, "type": typ, "center": center, "name": r.get("name", ""),
			"oneway": int(r.get("oneway", 0)), "private": r.get("private", false), "def": r}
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
		e.crossings = (r.get("crossings", []) as Array).map(func(at): return S.call(float(at)))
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
		A.edges.append(e)
		if Bn != A:
			Bn.edges.append(e)
		edges.append(e)
		for pair in [[A, Bn], [Bn, A]]:
			var n: Dictionary = pair[0]
			var other: Dictionary = pair[1]
			if n.kind != "junction":
				continue
			var ns := absf(other.x - n.x) < absf(other.y - n.y)
			var axis := "NS" if ns else "EW"
			var d: Dictionary = n.def
			n.ctl[e.id] = "light" if n.light else ("stop" if d.get("stop", "") == axis else ("none" if d.get("yield", "") == axis else "prio"))
	var sp: Dictionary = M.get("spawn", {"road": 0, "at": 20, "dir": 1})
	spawn = {"e": edges[int(sp.get("road", 0))], "s": float(sp.get("at", 20)), "dir": int(sp.get("dir", 1))}
	var xs := []; var ys := []
	for n in nodes:
		xs.append(n.x); ys.append(n.y)
	bounds = Rect2(xs.min() - 220.0, ys.min() - 220.0, xs.max() - xs.min() + 440.0, ys.max() - ys.min() + 440.0)
	return self

func _trim(n: Dictionary) -> float:
	if n.kind == "junction":
		return n.B
	if n.kind == "ring":
		return RING.Ro + RING.ST
	return 0.0

## point index i on edge e -> world (x, y)
func pt(e: Dictionary, i: int) -> Vector2:
	var t: float = float(i) / e.n
	return Vector2(lerpf(e.x0, e.x1, t), lerpf(e.y0, e.y1, t))

func idx_at(e: Dictionary, s: float) -> int:
	return clampi(roundi(s / e.len * e.n), 0, e.n)

## nearest road: {e, s (along the edge), d (+ = right of the edge direction), dist, i (point index)} or {} if none within 60 m
func nearest_edge(x: float, y: float, maxd := 60.0) -> Dictionary:
	var best := {}
	var bd := maxd
	for e in edges:
		var A := Vector2(e.x0, e.y0)
		var D := Vector2(e.x1, e.y1) - A
		var t := clampf((Vector2(x, y) - A).dot(D) / maxf(D.length_squared(), 1e-6), 0.0, 1.0)
		var q := A + D * t
		var dist := Vector2(x, y).distance_to(q)
		if dist < bd:
			bd = dist
			var r := G.RT(e.a)
			best = {"e": e, "s": t * e.len, "d": (x - q.x) * r.x + (y - q.y) * r.y, "dist": dist, "i": roundi(t * e.n)}
	return best

## node the point is inside (junction box or roundabout disc incl. entry stubs), or {}
func node_at(x: float, y: float) -> Dictionary:
	for n in nodes:
		if n.kind == "junction":
			if absf(x - n.x) <= n.B and absf(y - n.y) <= n.B:
				return n
		elif n.kind == "ring":
			if Vector2(x - n.x, y - n.y).length() < RING.Ro + RING.ST:
				return n
	return {}

## the end of edge e that touches node n: point (x, y), heading INTO the node, direction (+1/-1) that leaves the node
func edge_end(e: Dictionary, n: Dictionary) -> Dictionary:
	if e.n1 == n:
		return {"p": Vector2(e.x1, e.y1), "hIn": e.a, "away": -1}
	return {"p": Vector2(e.x0, e.y0), "hIn": e.a + PI, "away": 1}
