class_name Rules
extends RefCounted
## Road rules — a port of the web's js/src/07-rules.js (networkRules + checkRules + lineCheck + onEnterNode/onExitNode)
## and 06-lights.js (light cycles), without the traffic-car parts (G3). Rules read the road network, not a route.
## Plus (owner notes, Dec 2026): pedestrian crossings have their own lights (N7), no fines inside the palace grounds (N6),
## licence points counted per fine, and the total that makes the screen pulse (N9).

signal fined(rec: Dictionary)          # {key, en, ar, min, max, sign, where, points}
signal mistaken(rec: Dictionary)       # {key, en, tip, where}
signal gooded(text: String, ar: String)
signal habit(key: String)           # M7: every good habit (not rate-limited) — the learner record counts them
signal bumped(amp: float)

var d: Drive
var net: Net
var FINES: Dictionary
var MIST: Dictionary
var SPEED: Dictionary
var RUN := {"fines": [], "mistakes": [], "good": 0, "goodT": {}, "done": {}, "spd": {}, "t": 0.0, "points": 0}
var T := {"over": 0.0, "shoulder": 0.0, "cross": 0.0, "left": 0.0, "wrong": 0.0, "opp": 0.0, "nostop": 0.0, "min": 0.0, "dark": 0.0, "hb": 0.0, "tail": 0.0, "keep": 0.0}
var free_drive := true
var roam := false                  # chat #10 (owner): Free drive = drive freely — no fines, no mistake cards, no buzz (crashes still stop you)
var relaxed := false               # owner's admin page, per player: "Fines off" = drive freely, no fines or mistakes
var god := false                    # practice / tests: rules run, nothing is recorded
# where you are (web NP)
var NP := {}
# controls the rules read (set by the game each step)
var C := {"ind": 0, "haz": false, "beam": 0, "belt": false, "horn": false, "flash": false, "night": false}
var ind_cancel := false             # the rules switched your indicator off after a turn (the game reads + clears it)

func _init(drive: Drive) -> void:
	d = drive
	net = drive.net
	FINES = G.data["rules"]["fines"]
	MIST = G.data["rules"]["mistakes"]
	SPEED = G.data["rules"]["speed_table"]
	reset()

func reset() -> void:
	NP = {"e": {}, "node": {}, "from": {}, "pend": {}, "ap": {}, "s": 0.0, "d": 0.0, "dl": 0.0, "dir": 1, "dist": 1e9, "lim": 50, "lz": "", "zone": 0,
		"flip": false, "cancel": 0.0, "ringT": 0.0, "ringSig": -1e9, "r": 99.0, "li": -1, "lanes": 1, "liE": {}, "liDir": 0, "liIn": -1, "lanesIn": 1,
		"side": 0, "sideE": {}, "settleT": -99.0, "sigT": {1: -99.0, -1: -99.0}, "i": 0}
	for k in T:
		T[k] = 0.0

# ---------------------------------------------------------------- v0.90 fines stay (owner, 4 Dec): the open-world debt is saved
## carry = fines of earlier drives (restarting the drive or the app keeps them). It shrinks only by clean driving:
## every clean kilometre (no fine, no mistake) takes 50 SAR off (tuning fines.cleanKmSar). persist is off in tests.
var persist := false
var carry := {"min": 0, "max": 0}
var clean_m := 0.0
signal cleaned(sar: int)

func load_carry() -> void:
	var c: Dictionary = G.career()
	carry = {"min": int(c.get("debtMin", 0)), "max": int(c.get("debtMax", 0))}

func save_carry() -> void:
	if not persist:
		return
	var c: Dictionary = G.career()
	c.debtMin = total_min(); c.debtMax = total_max()
	G.save_career()

## main calls this every step while driving in the open world
func clean_tick(dist: float) -> void:
	if not persist or god or not free_drive or roam:   # Free drive gives no benefits (no clean-km discount either)
		return
	clean_m += absf(dist)
	if clean_m >= 1000.0:
		clean_m = 0.0
		var k := int(G.tune("fines.cleanKmSar", 50))
		var tm := total_min()
		if tm > 0:
			var cut := mini(k, tm)
			carry.min -= cut
			carry.max = maxi(carry.max - cut, -_run_sum("max"))
			save_carry()
			cleaned.emit(cut)

func _run_sum(k: String) -> int:
	var s := 0
	for f in RUN.fines:
		s += int(f[k])
	return s

func clear_run() -> void:
	if persist and free_drive:   # the fines of this drive join the debt
		carry = {"min": total_min(), "max": total_max()}
	RUN = {"fines": [], "mistakes": [], "good": 0, "goodT": {}, "done": {}, "spd": {}, "t": 0.0, "points": 0}
	reset()

# ---------------------------------------------------------------- recording
func _seen(once: String) -> bool:
	if not RUN.done.has(once):
		return false
	return not (free_drive and RUN.t - float(RUN.done[once]) > 45.0)   # free drive: the same fine at the same place again after 45 s

func no_fine_zone() -> bool:
	## owner N6: nothing is fined inside the palace grounds, Palace Drive included
	if d.world and d.world.in_open_ground(d.sim.x, d.sim.y):
		return true
	var e: Dictionary = NP.get("e", {})
	# g5-b (owner note 1): the practice loop + its access road are for practice — no fines, no mistakes there
	# g10 (owner): Palace Road (Makkah Road roundabout -> the Grand Gate) is ceremonial — no fines on it either
	return not e.is_empty() and (e.get("private", false) or e.get("practice", false) or str(e.get("name", "")) == "Palace Road")

func fine(key: String, extra := {}) -> void:
	var once: String = extra.get("once", key)
	if _seen(once) or god or relaxed or roam or no_fine_zone():
		return
	RUN.done[once] = RUN.t
	if not FINES.has(key):
		return
	var fz: Dictionary = FINES[key]
	var mx: int = int(extra.get("max", fz.max))
	var rec := {"key": key, "en": extra.get("en", fz.en), "ar": extra.get("ar", fz.ar), "min": int(extra.get("min", fz.min)), "max": mx,
		"sign": extra.get("sign", fz.sign if fz.sign != null else ""), "where": place_name(), "points": points_for(mx), "t": RUN.t}
	RUN.fines.append(rec)
	RUN.points += rec.points
	clean_m = 0.0
	fined.emit(rec)
	save_carry()

func mistake(key: String, extra := {}) -> void:
	var once: String = extra.get("once", key)
	if _seen(once) or god or relaxed or roam or no_fine_zone():
		return
	RUN.done[once] = RUN.t
	if not MIST.has(key):
		return
	var m: Dictionary = MIST[key]
	var rec := {"key": key, "en": extra.get("en", m.en), "tip": m.tip, "ar": m.get("ar", ""), "tipAr": m.get("tipAr", ""), "where": place_name(), "t": RUN.t}
	RUN.mistakes.append(rec)
	clean_m = 0.0
	mistaken.emit(rec)

func good(key: String, text: String, ar := "") -> void:
	if god or no_fine_zone():
		return
	RUN.good += 1
	habit.emit(key)
	if RUN.t - float(RUN.goodT.get(key, -99.0)) < 50.0:
		return
	RUN.goodT[key] = RUN.t
	gooded.emit(text, ar)

func points_for(max_sar: int) -> int:
	var P: Dictionary = G.tune("fines.points", {"small": 2, "medium": 4, "big": 8})
	return int(P.small) if max_sar <= 500 else (int(P.medium) if max_sar <= 2000 else int(P.big))

## total of the lowest amounts of all fines so far (what you will pay at least)
func total_min() -> int:
	return maxi(0, int(carry.min) + _run_sum("min"))

func total_max() -> int:
	return maxi(0, int(carry.max) + _run_sum("max"))

func place_name() -> String:
	var n: Dictionary = NP.get("node", {})
	if not n.is_empty() and str(n.get("name", "")) != "":
		return n.name
	var e: Dictionary = NP.get("e", {})
	return str(e.get("name", "")) if not e.is_empty() else ""

# ---------------------------------------------------------------- traffic lights (web 06-lights): 34 s cycle, green 12, amber 3,
# then red; north-south and east-west roads take turns (offset 17 s), each junction shifted by 7 s × its number
func cycle_phase(n: Dictionary, e: Dictionary) -> float:
	# v0.85 (traffic on the real map): the two light groups are the junction's own two axes, not north-south / east-west
	# (two roads crossing at 45° were both "north-south" and got green together). Grid junctions keep the old timing.
	var a0 := 0.0
	if not n.edges.is_empty():
		var h0: float = net.edge_end(n.edges[0], n).hIn
		if absf(sin(h0)) > 0.2 and absf(cos(h0)) > 0.2:
			a0 = h0
	var ns := absf(sin(net.edge_end(e, n).hIn - a0)) < 0.7
	return fmod(RUN.t + int(n.nid) * 7.0 + (0.0 if ns else 17.0), 34.0)

func cycle_st(n: Dictionary, e: Dictionary) -> String:
	var t := cycle_phase(n, e)
	return "green" if t < 12.0 else ("amber" if t < 15.0 else "red")

func amber_age(n: Dictionary, e: Dictionary) -> float:
	return cycle_phase(n, e) - 12.0

# ---------------------------------------------------------------- pedestrian crossing lights (owner N7)
## every zebra has its own light: cars green, amber, then red while people walk across; seeded per crossing
func crossing_cycle(e: Dictionary, s: float) -> Dictionary:
	var g := float(G.tune("crossings.green", 26)); var a := float(G.tune("crossings.amber", 3)); var ws := float(G.tune("crossings.walkSpeed", 1.3))
	var red: float = (2.0 * float(e.hw) + 2.0) / ws + 3.0
	var total := g + a + red
	var off := fmod(float(e.id) * 13.7 + s * 0.91, total)
	var ph := fmod(RUN.t + off, total)
	var st := "green" if ph < g else ("amber" if ph < g + a else "red")
	return {"st": st, "ph": ph, "g": g, "a": a, "red": red, "walk": (ph - g - a) if st == "red" else -1.0, "ws": ws}

## the walker on crossing (e, s): metres across from the right kerb of +dir (−hw-1 .. hw+1), or null when nobody is on it
func walker_at(e: Dictionary, s: float):
	var c := crossing_cycle(e, s)
	if c.walk < 0.0:
		return null
	var x: float = -float(e.hw) - 1.0 + c.walk * c.ws
	return x if x < float(e.hw) + 1.0 else null

func walker_on_road(e: Dictionary, s: float) -> bool:
	var x = walker_at(e, s)
	return x != null and absf(float(x)) < float(e.hw)

# ---------------------------------------------------------------- where you are (web netTrack, with hysteresis)
func _touches(e: Dictionary, n: Dictionary) -> bool:
	return not e.is_empty() and (e.n0 == n or e.n1 == n)

func net_track() -> Dictionary:
	var prev: Dictionary = NP.node
	var n := net.node_at(d.sim.x, d.sim.y, d.hz)
	NP.node = n
	NP.flip = false
	if n.is_empty():
		var L := net.pick_xway(net.nearest_edge(d.sim.x, d.sim.y, 60.0, d.hz), d.sim.x, d.sim.y, d.hz)
		if not L.is_empty():
			var e: Dictionary = L.e
			var c := cos(d.sim.a - Net.hd(e, float(L.s)))
			var dir: int = NP.dir if NP.e == e else (1 if c >= 0.0 else -1)
			if c > 0.3:
				dir = 1
			elif c < -0.3:
				dir = -1
			NP.flip = NP.e == e and dir != NP.dir
			NP.e = e; NP.i = L.i; NP.s = L.s; NP.d = L.d; NP.dist = L.dist; NP.dir = dir; NP.dl = float(L.d) * dir
			NP.lim = e.lim[L.i]; NP.lz = e.lz[L.i]; NP.zone = e.zone[L.i]
		else:
			NP.dist = 1e9
	return prev

func approach_of() -> Dictionary:
	if NP.e.is_empty() or not NP.node.is_empty():
		return {}
	var e: Dictionary = NP.e
	var n: Dictionary = e.n1 if NP.dir > 0 else e.n0
	if n.kind != "junction" and n.kind != "ring":
		return {}
	return {"n": n, "e": e, "dn": (e.len - NP.s) if NP.dir > 0 else NP.s}

func turn_of(n: Dictionary, from: Dictionary, to: Dictionary) -> String:
	var t := G.wrapA(net.edge_end(to, n).hIn + PI - net.edge_end(from, n).hIn)
	return Net.turn_k(t, to)

# ---------------------------------------------------------------- stop line, entering / leaving a junction or roundabout
func line_check(n: Dictionary, e: Dictionary) -> void:
	var ctl: String = n.ctl.get(e.id, "")
	if ctl == "stop" and float(n.get("minV", 99.0)) > 1.5:
		fine("stop", {"once": "stop%d" % n.nid})
	elif ctl == "stop":
		good("stop", "Full stop at the STOP sign", "توقف كامل عند إشارة قف")
	if ctl == "light":
		var st := cycle_st(n, e)
		if st == "red":
			fine("redlight", {"once": "rl%d" % n.nid})
		elif st == "amber":
			var v := absf(d.sim.v)
			var d_when_amber := 1.2 + v * amber_age(n, e)
			var need := v * 0.8 + v * v / 10.0
			if d_when_amber > need:
				mistake("amber", {"once": "am%d" % n.nid})

func on_enter_node(n: Dictionary) -> void:
	NP.side = 0; NP.sideE = {}
	NP.liIn = NP.li; NP.lanesIn = NP.lanes
	if NP.pend != n:
		NP.from = NP.e if _touches(NP.e, n) else {}
	NP.pend = {}
	if not NP.ap.is_empty() and NP.ap.n == n and not NP.ap.line:
		NP.ap.line = true; line_check(n, NP.ap.e)
	if n.kind == "ring":
		NP.ringT = 0.0; NP.ringSig = -1e9
	if d.traffic and n.kind == "junction" and not NP.from.is_empty() and n.ctl.get(NP.from.id, "prio") in ["stop", "none"]:
		_giveway(n, NP.from)

## v0.85 R3: at a STOP / give-way line, a car with priority whose path meets yours, less than ~2 s away (web onEnterNode)
func _giveway(n: Dictionary, from: Dictionary) -> void:
	var tf: Traffic = d.traffic
	var turn := "R" if C.ind == 1 else ("L" if C.ind == -1 else "S")
	var to: Dictionary = {}
	for o in n.edges:
		if not is_same(o, from) and turn_of(n, from, o) == turn and not (int(o.oneway) != 0 and int(o.oneway) != net.edge_end(o, n).away):
			to = o; break
	if to.is_empty():
		return
	var dir: int = -int(net.edge_end(from, n).away)
	var kin := float(int(from.lanes) - 1) if turn == "L" else 0.0
	var kout := float(int(to.lanes) - 1) if turn == "L" else 0.0
	var mine := tf.node_path(n, from, dir, kin, to, kout, turn)
	for c in tf.cars:
		if not c.active or c.nx.is_empty() or not is_same(c.nx.n, n):
			continue
		if c.mode == "node":
			if c.v < 1.0:
				continue
		else:
			var ctl: String = n.ctl.get(c.e.id, "prio")
			var dn := Traffic.dn_of(c)
			if not (ctl == "prio" or (ctl == "light" and cycle_st(n, c.e) == "green")) or c.v < 2.0 or dn > 22.0 or dn / c.v > 2.0:
				continue
		var meet := false
		for a in c.nx.pts:
			for b in mine:
				if absf(a.x - b.x) < 2.2 and absf(a.y - b.y) < 2.2:
					meet = true; break
			if meet:
				break
		if meet:
			fine("giveway", {"once": "gw%d" % n.nid, "en": "Did not give way to a car with priority", "ar": "عدم إعطاء الأولوية لسيارة لها الأولوية"})
			return

func on_exit_node(n: Dictionary, E: Dictionary) -> void:
	NP.pend = {}
	NP.settleT = RUN.t
	var from: Dictionary = NP.from
	var away: int = net.edge_end(E, n).away
	if n.kind == "junction" and not from.is_empty():
		var tk := turn_of(n, from, E)
		if (tk == "R" and not n.get("sigR", false)) or (tk == "L" and not n.get("sigL", false)):
			fine("signal", {"once": "sg%d" % n.nid, "en": "No %s signal before turning" % ("right" if tk == "R" else "left"), "ar": "عدم استخدام الإشارة قبل الانعطاف %s" % ("يمينًا" if tk == "R" else "يسارًا")})
		elif tk == "R" or tk == "L":
			good("turnsig", "Signalled before the turn", "استخدمت الإشارة قبل الانعطاف")
		if int(NP.lanesIn) >= 2 and int(NP.liIn) >= 0 and ((tk == "L" and NP.liIn != 0) or (tk == "R" and NP.liIn != NP.lanesIn - 1)):
			mistake("wronglane", {"once": "wl%d:%d" % [n.nid, int(RUN.t)]})
		if tk != "S":
			NP.cancel = 6.0
	if n.kind == "ring":
		if not from.is_empty() and NP.ringT - NP.ringSig > 16.0:
			fine("signal", {"once": "rs%d" % n.nid, "en": "No right signal when leaving the roundabout", "ar": "عدم استخدام الإشارة اليمنى عند الخروج من الدوار"})
		elif not from.is_empty():
			good("ringsig", "Signalled out of the roundabout", "استخدمت الإشارة عند الخروج من الدوار")
		NP.cancel = 2.0
	if E.oneway != 0 and E.oneway != away:
		fine("noentry", {"once": "ne%d" % E.id}); return
	if not from.is_empty():
		for b in n.get("bans", []):
			if b.from == from and b.to == E:
				fine("noturn", {"once": "nt%d" % n.nid}); return

# ---------------------------------------------------------------- one step (after the car moved)
func step(dt: float, prev_s: float, prev_e: Dictionary) -> void:
	RUN.t += dt
	var sim := d.sim
	var kmh := absf(sim.v) * 3.6
	if d.open_in():
		net_track(); T.shoulder = 0.0; T.cross = 0.0; T.left = 0.0; T.wrong = 0.0; T.opp = 0.0
		return
	if not C.belt and kmh > 5.0:
		fine("seatbelt")
	T.dark = (T.dark + dt) if (C.night and C.beam == 0 and kmh > 10.0) else 0.0
	if T.dark > 4.0:
		mistake("lightsoff", {"once": "lo%d" % int(RUN.t / 60.0)})
	_network(dt, kmh)
	if d.traffic:
		_traffic_rules(dt, kmh)
	_speed(dt, kmh)
	if C.horn and (int(NP.zone) & Net.ZB.nohorn):
		fine("horn", {"once": "hn%d" % (NP.e.id if not NP.e.is_empty() else 0)})
	T.nostop = (T.nostop + dt) if ((int(NP.zone) & Net.ZB.nostop) and NP.node.is_empty() and kmh < 1.0) else 0.0
	if T.nostop > 2.5:
		fine("nostop", {"once": "ns%d:%d" % [NP.e.id if not NP.e.is_empty() else 0, int(NP.s / 50.0)]})
	_cones()
	T["min"] = (T["min"] + dt) if ((int(NP.zone) & Net.ZB.minspeed) and not d.offroad and kmh < 60.0 and kmh > 0.0) else 0.0
	if T["min"] > 6.0:
		mistake("minspeed", {"once": "ms"})

func _speed(dt: float, kmh: float) -> void:
	var lim: int = int(NP.lim)
	# v0.80: inside a junction the limit of the road you are turning into counts too (real-map junctions at odd angles
	# are long: speeding up for the avenue you enter is not "over the limit" of the side street you left)
	var nd: Dictionary = NP.node
	if not nd.is_empty() and nd.kind == "junction":
		for e in nd.edges:
			lim = maxi(lim, int(e.lim[0] if e.n0 == nd else e.lim[e.n]))
	if lim >= 999:
		T.over = 0.0; return
	if lim < int(T.get("limPrev", lim)) and kmh > lim + 3:
		T.drop = RUN.t; T.dropv = kmh
	T.limPrev = lim
	if T.has("drop") and T.drop != null:
		if kmh <= lim + 1:
			good("slowdown", "Slowed down for the %d limit" % lim, "خففت السرعة إلى الحد %d" % lim); T.drop = null
		elif RUN.t - float(T.drop) > 10.0:
			T.drop = null
		else:
			# g8 (owner: "going 100, suddenly an 80 sign and I get fined — let me slow down"): after a lower limit starts you
			# get the time a calm driver needs — 2.5 s to react + braking at 2 m/s² — as long as you are slowing, not
			# speeding up. Still over the limit after that = fined as before.
			var grace := 2.5 + (float(T.dropv) - lim) / 3.6 / 2.0
			if RUN.t - float(T.drop) < grace and kmh <= float(T.dropv) + 2.0:
				T.over = 0.0
				return
	var over := kmh - lim
	# fix #6: one speeding fine per street + limit until you drop under the limit (each road piece used to fine again)
	var en: Dictionary = NP.e
	var street: String = str(en.get("name", "")) if not en.is_empty() else ""
	var zk: String = (street if street != "" else str(NP.lz)) + ":%d" % lim
	if kmh <= lim:
		RUN.spd.erase(zk)
	T.over = (T.over + dt) if over > 2.0 else 0.0
	if T.over > 1.2:
		var tier := speed_tier(lim, over)
		if not tier.is_empty():
			var old = RUN.spd.get(zk)
			if old == null:
				var n0: int = RUN.fines.size()
				fine("speed", {"once": "spd" + zk, "en": "Speeding: %d in a %d zone" % [roundi(kmh), lim], "ar": "تجاوز السرعة: %d في منطقة %d" % [roundi(kmh), lim], "min": tier.min, "max": tier.max, "sign": "speed:%d" % lim})
				if RUN.fines.size() > n0:
					RUN.spd[zk] = RUN.fines[RUN.fines.size() - 1]
			elif old.key == "speed" and int(tier.min) > int(old.min):
				old.min = int(tier.min); old.max = int(tier.max); old.en = "Speeding: %d in a %d zone" % [roundi(kmh), lim]
				fined.emit(old)
		elif over > 5.0 and not RUN.spd.has(zk):
			mistake("overlimit", {"once": "ovl" + zk})

func speed_tier(lim: int, over: float) -> Dictionary:
	var tab: Array = SPEED.B if lim >= 140 else SPEED.A
	var t := {}
	for r in tab:
		if over >= float(r.over):
			t = r
	return t

func _network(dt: float, kmh: float) -> void:
	var sim := d.sim
	var pe: Dictionary = NP.e
	var ps: float = NP.s
	var pn: Dictionary = NP.node
	var prev_node := net_track()
	# zebra crossings (own lights) and speed bumps on this road
	if not NP.e.is_empty() and NP.e == pe and NP.node.is_empty() and pn.is_empty() and ps != NP.s:
		var e: Dictionary = NP.e
		for cs in e.crossings:
			var line: float = cs - NP.dir * 3.0
			if (ps - line) * (NP.s - line) <= 0.0 and (NP.s - ps) * NP.dir > 0.0:
				var c := crossing_cycle(e, cs)
				if c.st == "red":
					fine("redlight", {"once": "pr%d:%d" % [e.id, roundi(cs)], "en": "Ran the red light at a pedestrian crossing", "ar": "قطع الإشارة الحمراء عند ممر المشاة"})
				elif c.st == "amber":
					var v := absf(sim.v)
					if 1.2 + v * (c.ph - c.g) > v * 0.8 + v * v / 10.0:
						mistake("amber", {"once": "pa%d:%d" % [e.id, roundi(cs)]})
			if (ps - cs) * (NP.s - cs) <= 0.0 and walker_on_road(e, cs):
				fine("pedestrian", {"once": "pd%d:%d" % [e.id, roundi(cs)]})
		for b in e.bumps:
			if (ps - b) * (NP.s - b) <= 0.0:
				var amp := clampf((kmh - 6.0) / 30.0, 0.0, 1.4)
				bumped.emit(amp)
				if kmh > 30.0:
					mistake("bump", {"once": "bp%d:%d" % [e.id, roundi(b)]})
	if not NP.node.is_empty() and NP.node != prev_node:
		on_enter_node(NP.node)
	if NP.node.is_empty() and not prev_node.is_empty():
		NP.pend = prev_node
	if not NP.pend.is_empty() and not NP.e.is_empty():
		var n: Dictionary = NP.pend
		if _touches(NP.e, n) and NP.dist < float(NP.e.hw) + 1.5 and net.edge_end(NP.e, n).away == NP.dir:
			on_exit_node(n, NP.e)
		elif Vector2(sim.x - n.x, sim.y - n.y).length() > 60.0:
			NP.pend = {}
	var ap := approach_of()
	if not ap.is_empty() and ap.dn < 60.0:
		var n2: Dictionary = ap.n
		if NP.ap.is_empty() or NP.ap.n != n2 or NP.ap.e != ap.e:
			NP.ap = {"n": n2, "e": ap.e, "line": false, "dn": ap.dn}
			n2.minV = 99.0; n2.sigL = false; n2.sigR = false
		if ap.dn >= 0.7 and ap.dn < 13.2:
			n2.minV = minf(float(n2.get("minV", 99.0)), kmh)
		if NP.ap.dn > 1.2 and ap.dn <= 1.2 and not NP.ap.line:
			NP.ap.line = true; line_check(n2, ap.e)
		NP.ap.dn = ap.dn
	var sig_node: Dictionary = NP.node if not NP.node.is_empty() else (ap.n if not ap.is_empty() and ap.dn < 50.0 else {})
	if not sig_node.is_empty():
		if C.ind == 1:
			sig_node.sigR = true
		if C.ind == -1:
			sig_node.sigL = true
	if NP.cancel > 0.0 and NP.node.is_empty():
		NP.cancel -= absf(sim.v) * dt
		if NP.cancel <= 0.0:
			ind_cancel = true
	var fwd := sim.gear > 0 and absf(sim.v) > 0.3
	# ---- inside a roundabout
	if not NP.node.is_empty() and NP.node.kind == "ring":
		var Gn: Dictionary = NP.node
		var dx: float = sim.x - Gn.x
		var dy: float = sim.y - Gn.y
		var r := Vector2(dx, dy).length()
		# v0.85 R3: entering the circle while a car on it is coming to your entry (web: ringway)
		if d.traffic and float(NP.get("r", 99.0)) > Net.RING.Ro + 0.8 and r <= Net.RING.Ro + 0.8 and not NP.from.is_empty():
			var fe := G.F(net.edge_end(NP.from, Gn).hIn + PI)
			var thE := atan2(fe.y, fe.x)
			for c in d.traffic.cars:
				if not c.active or c.mode != "node" or c.nx.is_empty() or not is_same(c.nx.n, Gn) or c.v < 1.0:
					continue
				var oc := Vector2(c.x - Gn.x, c.y - Gn.y)
				if oc.length() > Net.RING.Ro:
					continue
				var dl := G.wrapA(thE - atan2(oc.y, oc.x))
				if dl > -0.2 and dl < 0.9:
					fine("ringway", {"once": "rg%d" % Gn.nid}); break
		NP.r = r
		if r < Net.RING.Ro + 0.5:
			NP.ringT += absf(sim.v) * dt
			if C.ind == 1:
				NP.ringSig = NP.ringT
		var corridor := false
		for e in Gn.edges:
			var hi: float = net.edge_end(e, Gn).hIn
			var f := G.F(hi + PI); var rr := G.RT(hi)
			var al := dx * f.x + dy * f.y
			# M8: a road wider than the ring (the 4-lane Desert Highway) meets it in a wide mouth: its outer lanes join the
			# ring there, so that corner is road too (a car waiting there to enter was fined for "the shoulder")
			var wide_mouth: bool = float(e.hw) > Net.RING.Ro - 2.0 and al > 2.0 and r < float(e.hw) + 3.0
			# #21 owner ("drive on shoulder is becoming very cheap, especially in roundabouts"): the rounded asphalt where an
			# arm flares into the ring counts as road too (was the arm's width + 1 m only)
			if (al > Net.RING.Ro - 3.0 or wide_mouth) and absf(dx * rr.x + dy * rr.y) < float(Gn.hw) + 4.0:
				corridor = true
		T.shoulder = (T.shoulder + dt) if (not corridor and r > Net.RING.Ro + SH_OVER and absf(sim.v) > 0.5) else 0.0
		if T.shoulder > SH_SECS:
			fine("shoulder", {"once": "sh%d" % Gn.nid})
		var ht := atan2(dx, dy) - PI / 2.0   # anticlockwise travel direction here
		T.wrong = (T.wrong + dt) if (r < Net.RING.Ro + 0.5 and fwd and absf(sim.v) > 1.5 and cos(sim.a - ht) < -0.3) else 0.0
		if T.wrong > 1.4:
			fine("wrongway", {"once": "ww%d" % Gn.nid})
		return
	NP.r = 99.0
	if not NP.node.is_empty() or NP.e.is_empty() or NP.dist > 1e8:
		T.cross = 0.0; T.left = 0.0; T.wrong = 0.0
		_corner_kerb(dt)
		return
	# ---- on a road (either direction)
	var e2: Dictionary = NP.e
	var dl: float = NP.dl
	var hw: float = e2.hw
	var pid: int = e2.id
	var near_corner: bool = NP.dist > hw and (NP.s < 1.5 or NP.s > e2.len - 1.5)
	if near_corner:
		_corner_kerb(dt)
	else:
		# H1: the expressway's shoulders are asphalt inside the barriers: more than a little over the edge line (either side)
		# = driving on the shoulder
		var sh_lim := hw + SH_OVER
		if Net.xway(e2):
			sh_lim = Net.LANE * float(e2.lanes) / 2.0 + 1.3
		T.shoulder = (T.shoulder + dt) if ((dl > sh_lim or (Net.xway(e2) and dl < -sh_lim)) and absf(d.sim.v) > 0.5) else 0.0
		if T.shoulder > SH_SECS:
			fine("shoulder", {"once": "sh_e%d" % pid})
	T.wrong = (T.wrong + dt) if (e2.oneway != 0 and e2.oneway != NP.dir and fwd) else 0.0
	var over_line := fwd and dl < -0.15
	var deep := dl < -1.0
	var uo := (int(NP.zone) & Net.ZB.uopen) != 0
	var banned: bool = not uo and ((int(NP.zone) & Net.ZB.noovertake) != 0 or e2.center == "solid" or e2.center == "double" or e2.type == "highway")
	T.cross = (T.cross + dt) if (over_line and banned) else 0.0
	if T.cross > 0.5:
		fine("overtake", {"once": "ov%d" % pid})
	T.left = (T.left + dt) if (over_line and not banned and not uo) else 0.0
	if T.left > 3.0:
		mistake("keepright2", {"once": "kr%d" % pid})
	var side := 1 if NP.d > 0.4 else (-1 if NP.d < -0.4 else 0)
	if side != 0 and NP.sideE == e2 and NP.side != 0 and side != NP.side and fwd and absf(sim.v) > 0.5 and not uo and (e2.center == "solid" or e2.center == "double" or (int(NP.zone) & Net.ZB.noovertake) != 0):
		if Net.median(e2.type):
			fine("uturn", {"once": "md%d" % pid, "en": "Crossed the median (U-turn only at openings)", "ar": "عبور الجزيرة الوسطى (الدوران عند الفتحات فقط)", "sign": "r_nou"})
		else:
			fine("overtake", {"once": "ov%d" % pid})
	if side != 0:
		NP.side = side; NP.sideE = e2
	T.opp = (T.opp + dt) if (over_line and deep and not uo) else 0.0
	if T.wrong > 1.0 or T.opp > (1.4 if (e2.type == "highway" or Net.median(e2.type)) else 6.0):
		fine("wrongway", {"once": "ww_e%d" % pid})
	# lanes (2+ each way): signal before a lane change; no change over the solid lines in the last 30 m before a junction
	var lanes: int = e2.lanes
	var m2: float = float(e2.med) / 2.0
	if C.ind != 0:
		NP.sigT[C.ind] = RUN.t
	if lanes >= 2 and (absf(cos(sim.a - Net.hd(e2, float(NP.s)))) < 0.96 or RUN.t - float(NP.settleT) < 4.0):
		NP.li = -1
	elif lanes >= 2 and dl > 0.0 and dl < hw and fwd and not uo:
		var li := clampi(floori((dl - m2) / Net.LANE), 0, lanes - 1)
		if NP.liE == e2 and NP.liDir == NP.dir and NP.li >= 0 and li != NP.li:
			var edge_l: float = m2 + ((NP.li + 1) * Net.LANE if li > NP.li else NP.li * Net.LANE)
			if absf(dl - edge_l) < 0.5:
				li = NP.li
			else:
				var sd := 1 if li > NP.li else -1
				if RUN.t - float(NP.sigT[sd]) > 3.0:
					fine("signal", {"once": "lc%d:%d" % [e2.id, roundi(NP.s / 80.0)], "en": "No signal when changing lanes", "ar": "عدم استخدام الإشارة عند تغيير المسار"})
				elif Net.fwy(e2.type) and li > NP.li and li == lanes - 1:
					good("keepright", "Back to the right lane, signalled", "عدت إلى المسار الأيمن مع الإشارة")
				else:
					good("lanesig", "Signalled the lane change", "استخدمت الإشارة عند تغيير المسار")
				var ap2 := approach_of()
				if not ap2.is_empty() and ap2.dn < 30.0 and ap2.n.kind == "junction":
					mistake("solidlane", {"once": "sl%d:%d" % [ap2.n.nid, int(RUN.t)]})
		NP.li = li; NP.liE = e2; NP.liDir = NP.dir; NP.lanes = lanes
	elif lanes < 2:
		NP.li = -1; NP.lanes = 1
	if NP.flip and fwd and absf(sim.v) > 1.0 and (int(NP.zone) & Net.ZB.nouturn) != 0:
		fine("uturn", {"once": "ut%d" % pid})
	if NP.flip:
		NP.settleT = RUN.t

## #21 (owner: "it says I drive on the shoulder / kerb but I don't — be more forgiving"): the car's centre must be
## clearly over the edge (1.1 m = the near wheels well up on it, was 0.55) for 1.2 s (was 0.7) while moving
const SH_OVER := 1.1
const SH_SECS := 1.2
func _corner_kerb(dt: float) -> void:
	if d.world == null:
		return
	var cd := d.world.corner_depth(d.sim.x, d.sim.y)
	T.shoulder = (T.shoulder + dt) if (cd.x > SH_OVER and absf(d.sim.v) > 0.5) else 0.0
	if T.shoulder > SH_SECS:
		fine("shoulder", {"once": "shc%d_%d" % [roundi(d.sim.x / 20.0), roundi(d.sim.y / 20.0)]})

## road-works cones: knocking one over is a mistake (web: cone)
func _cones() -> void:
	if d.world == null or d.world.cones.is_empty():
		return
	var f := G.F(d.sim.a)
	var hl := float(d.sim.C.len) / 2.0 - 0.5
	var r := float(d.sim.C.width) / 2.0
	for i in d.world.cones.size():
		var c: Dictionary = d.world.cones[i]
		if c.hit or absf(c.x - d.sim.x) > 5.0 or absf(c.y - d.sim.y) > 5.0:
			continue
		for k in [-1.0, 0.0, 1.0]:
			var p: Vector2 = Vector2(d.sim.x, d.sim.y) + f * hl * float(k)
			if p.distance_to(Vector2(c.x, c.y)) < r + 0.25:
				d.world.knock_cone(i)
				mistake("cone", {"once": "cone%d" % i})
				break

# ---------------------------------------------------------------- v0.85 rules that need other cars
## R12 high beam at an oncoming car; R13 freeway: overtaking on the right (fine), < 1 s behind the car ahead for 3 s,
## dawdling in a left lane with the right lanes free (web highwayRules)
func _traffic_rules(dt: float, kmh: float) -> void:
	var tf: Traffic = d.traffic
	var sim := d.sim
	if C.night and int(C.beam) == 2 and not C.flash:
		var f := G.F(sim.a); var rr := G.RT(sim.a)
		var dazzle := false
		for c in tf.cars:
			if not c.active:
				continue
			var dx: float = c.x - sim.x; var dy: float = c.y - sim.y
			var al := dx * f.x + dy * f.y
			if al > 5.0 and al < 150.0 and absf(dx * rr.x + dy * rr.y) < 18.0 and cos(c.a - sim.a) < -0.7:   # 18 m: across a wide avenue
				dazzle = true; break
		T.hb = (T.hb + dt) if dazzle else 0.0
		if T.hb > 3.0:
			mistake("highbeam", {"once": "hb%d" % int(RUN.t / 30.0)}); T.hb = 0.0
	else:
		T.hb = 0.0
	var e: Dictionary = NP.get("e", {})
	if e.is_empty() or not NP.node.is_empty() or not Net.fwy(e.type) or int(NP.get("li", -1)) < 0:
		T.keep = 0.0; T.tail = 0.0
		return
	var dir: int = NP.dir
	var kp: int = int(NP.lanes) - 1 - int(NP.li)
	var v := absf(sim.v)
	var ahead_d := 1e9
	var passing := false
	var right_free := kp > 0
	for c in tf.cars:
		if not c.active or not is_same(c.e, e) or c.dir != dir or c.mode != "edge":
			c.rel_p = 99.0
			continue
		var dd: float = (c.s - NP.s) * dir
		if absf(c.kf - kp) < 0.6 and dd > 0.0 and dd < ahead_d:
			ahead_d = dd
		if c.kf < kp - 0.4 and dd > -15.0 and dd < 90.0:
			right_free = false
			if dd < 40.0 and c.v < v:
				passing = true
		var prev: float = c.rel_p
		c.rel_p = dd
		if c.kf > kp + 0.6 and prev > 1.0 and prev < 90.0 and dd <= 1.0 and v > c.v + 1.0 and v > 12.0:
			fine("rightpass", {"once": "rp%d:%d" % [c.id, int(RUN.t / 30.0)]})
	if ahead_d < 1e8 and v > 16.0:
		var gap := ahead_d - float(sim.C.get("len", 4.8)) / 2.0 - 2.3
		T.tail = (T.tail + dt) if gap / v < 1.0 else 0.0
	else:
		T.tail = 0.0
	if T.tail > 3.0:
		T.tail = -20.0; mistake("tailgate", {"once": "tg%d" % int(RUN.t / 20.0)})
	T.keep = (T.keep + dt) if (right_free and not passing and v > 15.0) else 0.0
	if T.keep > 20.0:
		T.keep = -40.0; mistake("keepright", {"once": "kr%d" % int(RUN.t / 60.0)})
