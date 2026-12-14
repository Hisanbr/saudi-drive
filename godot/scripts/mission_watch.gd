extends RefCounted
class_name MissionWatch
## M6 (Act II): what a mission watches while you drive — its `checks` in data/missions.json:
##   box      no stopping inside a junction while going straight (blocks the cross traffic)  -> mistake "blockbox"
##   sig30    the turn signal on at least 30 m before each turn at a junction                  -> mistake "latesignal"
##   gap2     a 2-second gap to the car ahead (share of the time you follow someone)         -> result line + pass
##   slowleft the owner's lesson: a slow driver holds up your lane on one road — stay behind, flash or signal left, wait;
##            he moves over (if he can) and you pass on the left. Passing him on the right = fine "rightpass"
##   peds     people who cross in front of you (shops, the mosque at prayer time): stop and let them across.
##            Driving past someone crossing in front of you = fine "pedestrian"
##   park     the mall car park (legs "lot"): moves / touches are counted by the story
## M8 (Act III):
##   merge    every lane change on Makkah Road / the Desert Highway: the car behind in the new lane must be 2 s away
##            -> else mistake "cutin". On the way out: a slow truck in the right lane, faster cars coming up on the left
##   overtake the Desert Highway: a slow truck to pass on the LEFT, then back to the right lane
##   brake    a car ahead brakes hard to a stop (emergency stop is fine, touching it is an accident)
##   pullout  a parked car pulls out from the kerb in front of you
##   lights   headlights on from dusk; high beam on dark roads counted (the rules fine dazzling: "highbeam")
## Pure logic: the game draws the walkers from `walkers()`; the traffic and the autopilot stop for `d.mission_peds`.

signal note(kind: String, title: String, text: String)

var st: Story
var d: Drive
var W: Dictionary            # data/missions.json watch (numbers)
var M: Dictionary = {}       # the mission (data)
var on := false
var checks: Array = []
var X := {}                  # per-check state
var lines_good: Array = []
var _tf_n := -1              # traffic pool size before a busy mission

func _init(story: Story) -> void:
	st = story
	W = st.DATA.get("watch", {})

func has(c: String) -> bool:
	return on and c in checks

func begin(m: Dictionary) -> void:
	d = st.d
	M = m; on = true
	checks = m.get("checks", [])
	X = {"box_t": 0.0, "box_n": {}, "sig_dir": 0, "sig_m": 0.0, "sig_in": {}, "node": {}, "late": 0, "turns": 0,
		"gap_ok": 0.0, "gap_bad": 0.0, "tail_t": 0.0, "slow": {"state": "wait"}, "peds": [], "ped_fined": 0, "ped_waited": 0,
		"mg": {"truck": false, "li": -1, "e": {}, "dir": 0, "ok": 0, "bad": 0}, "ov": {"state": "wait"}, "bk": {"state": "wait"},
		"po": {"state": "wait"}, "lt": {"t": 0.0, "dark": 0.0, "hb": 0.0, "bad": false}}
	lines_good = []
	d.mission_peds = []
	if has("gap2") and d.traffic != null:
		_tf_n = d.traffic.max_n
		d.traffic.max_n = roundi(float(_tf_n) * float(W.get("busy", 1.6)))
		while d.traffic.cars.size() < d.traffic.max_n:   # a bigger pool (the view makes a car's picture when first seen)
			var c := Traffic.TCar.new(); c.id = d.traffic.cars.size(); d.traffic.cars.append(c)
	if has("peds"):
		for ev in m.get("peds", []):
			var sp := Route.new(d.net).spot({"from": ev.from, "to": ev.to_node, "at": ev.at})
			if sp.is_empty():
				continue
			var e: Dictionary = sp.e
			var c := Net.at(e, float(sp.s))
			X.peds.append({"id": ev.id, "e": e, "s": float(sp.s), "c": c, "h": Net.hd(e, float(sp.s)), "hw": float(e.hw),
				"n": int(ev.get("n", 1)), "title": str(ev.get("title", "")), "text": str(ev.get("text", "")),
				"state": "wait", "t": 0.0, "side": 1, "fined": false, "waited": false, "x": []})

func stop() -> void:
	if not on:
		return
	on = false
	if _tf_n >= 0 and d and d.traffic:
		d.traffic.max_n = _tf_n
		d.traffic.prefer = []
	_tf_n = -1
	var sl: Dictionary = X.get("slow", {})
	if sl.has("car") and sl.car != null:
		sl.car.v0 = 0.85
	if d:
		d.mission_peds = []
	for k in ["ov", "bk", "po"]:   # M8: mission cars go back to normal driving
		var ev: Dictionary = X.get(k, {})
		if ev.has("car") and ev.car != null:
			ev.car.v0 = 0.85
			ev.car.vmax = 0.0
			ev.car.parked = false
	st.time_to("")

## at the end: {ok, lines} (lines start with ✓ / ✗ / "To improve")
func finish() -> Dictionary:
	var ok := true
	var lines: Array = []
	if has("gap2"):
		var tot := float(X.gap_ok) + float(X.gap_bad)
		var share := float(X.gap_ok) / tot if tot > 0.0 else 1.0
		if tot < float(W.get("gapMinSecs", 20)):
			lines.append("✓ Little traffic to follow today (%d s) — the 2-second gap counts when you follow someone." % roundi(tot))
		elif share >= float(W.get("gapShare", 0.9)):
			lines.append("✓ 2-second gap %d %% of the time you followed someone." % roundi(share * 100.0))
		else:
			ok = false
			lines.append("✗ 2-second gap only %d %% of the time (90 %% needed). Drop back: count \"one thousand one, one thousand two\"." % roundi(share * 100.0))
	if has("sig30") and int(X.turns) > 0 and int(X.late) == 0:
		lines.append("✓ Signals on in time before all %d turns." % int(X.turns))
	if has("slowleft"):
		var sl: Dictionary = X.slow
		match str(sl.state):
			"done":
				if bool(sl.get("passed_left", false)):
					lines.append("✓ The slow driver: you waited, asked politely and passed on the left.")
				else:
					lines.append("✓ The slow driver: you stayed patient behind him.")
			"wait":
				lines.append("The slow driver on Medina Road didn't meet you this time.")
			_:
				lines.append("✓ The slow driver: you stayed behind him.")
	if has("peds"):
		var met: Array = X.peds.filter(func(p): return p.state != "wait")
		if not met.is_empty() and int(X.ped_fined) == 0:
			lines.append("✓ You let everyone cross (%d time%s)." % [met.size(), "" if met.size() == 1 else "s"])
	if has("merge"):
		var mg: Dictionary = X.mg
		if int(mg.bad) > 0:
			lines.append("✗ Cut in close %d time%s: wait until the car behind in that lane is 2 seconds away." % [int(mg.bad), "" if int(mg.bad) == 1 else "s"])
		elif int(mg.ok) > 0:
			lines.append("✓ %d lane change%s at speed, every one through a safe gap." % [int(mg.ok), "" if int(mg.ok) == 1 else "s"])
		else:
			lines.append("✓ You kept your lane on the open road (no lane change needed).")
	if has("overtake"):
		var ov: Dictionary = X.ov
		match str(ov.state):
			"done":
				if bool(ov.get("passed", false)) and bool(ov.get("back", false)):
					lines.append("✓ Overtook the truck on the left and came back to the right lane.")
				elif bool(ov.get("passed", false)):
					lines.append("To improve: after overtaking, signal right and come back to the right lane.")
				else:
					lines.append("✓ You stayed patiently behind the truck. (Overtake on the left when the left lane is clear.)")
			"wait":
				lines.append("The slow truck didn't meet you this time.")
			_:
				lines.append("✓ You stayed patiently behind the truck.")
	if has("brake"):
		var bk: Dictionary = X.bk
		if str(bk.state) in ["braking", "done"] and not bool(bk.get("hit", false)):
			lines.append("✓ The car ahead braked hard: you stopped in time%s." % (" (an emergency stop is never a fault)" if bool(bk.get("hard", false)) else ""))
	if has("pullout"):
		var po: Dictionary = X.po
		if str(po.state) in ["out", "done"] and not bool(po.get("hit", false)):
			lines.append("✓ A car pulled out in front of you: you let it in safely.")
	if has("lights"):
		var lt: Dictionary = X.lt
		if not bool(lt.bad):
			lines.append("✓ Headlights on from dusk to the end of the drive.")
		if float(lt.dark) > 20.0:
			if float(lt.hb) > 5.0:
				lines.append("✓ High beam used on the dark road (%d s)." % roundi(float(lt.hb)))
			else:
				lines.append("To improve: on a dark road with nobody ahead or coming, switch to the high beam — dip it for others.")
	return {"ok": ok, "lines": lines}

# ---------------------------------------------------------------- every frame while a mission runs
func tick(dt: float) -> void:
	if not on or d == null:
		return
	var R := d.rules
	var NP: Dictionary = R.NP
	var sim := d.sim
	var v := absf(sim.v)
	var nd: Dictionary = NP.node
	# junction entry / exit (for box + sig30)
	if not is_same(nd, X.node):
		if not nd.is_empty() and nd.kind == "junction":
			X.sig_in = {"n": nd, "from": NP.get("from", {}), "dir": int(X.sig_dir), "m": float(X.sig_m)}
		elif nd.is_empty() and not (X.node as Dictionary).is_empty() and not (X.sig_in as Dictionary).is_empty() and has("sig30"):
			_turn_done(X.sig_in, NP.e)
			X.sig_in = {}
		X.node = nd
	# how long the signal has been on (metres driven with it)
	var ind := int(R.C.get("ind", 0))
	if ind != 0 and ind == int(X.sig_dir):
		X.sig_m = float(X.sig_m) + v * dt
	elif ind != 0:
		X.sig_dir = ind; X.sig_m = 0.0
	elif nd.is_empty():
		X.sig_dir = 0; X.sig_m = 0.0
	if has("box"):
		_box(dt, nd, v, ind)
	if has("gap2"):
		_gap(dt, v)
	if has("slowleft"):
		_slow(dt)
	if has("peds"):
		_peds(dt)
	if has("merge"):
		_merge(dt)
	if has("overtake"):
		_overtake(dt)
	if has("brake") and int(M.get("events", {}).get("brake", -1)) == int(st.M.get("leg", -9)):
		_brake(dt)
	if has("pullout") and int(M.get("events", {}).get("pullout", -1)) == int(st.M.get("leg", -9)):
		_pullout(dt)
	if has("lights"):
		_lights(dt)

func _turn_done(si: Dictionary, to: Dictionary) -> void:
	var n: Dictionary = si.n
	var from: Dictionary = si.from
	if from.is_empty() or to.is_empty() or is_same(from, to):
		return
	var tk := d.rules.turn_of(n, from, to)
	if tk != "L" and tk != "R":
		return
	X.turns = int(X.turns) + 1
	var want := 1 if tk == "R" else -1
	if int(si.dir) == want and float(si.m) < float(W.get("sigM", 30)):
		X.late = int(X.late) + 1
		d.rules.mistake("latesignal", {"once": "ls%d:%d" % [int(n.nid), int(d.rules.RUN.t)]})

func _box(dt: float, nd: Dictionary, v: float, ind: int) -> void:
	if nd.is_empty() or nd.kind != "junction" or v > 0.3 or ind != 0:
		X.box_t = 0.0
		return
	var from: Dictionary = d.rules.NP.get("from", {})
	var lit: bool = not from.is_empty() and str(nd.ctl.get(from.id, "")) == "light"
	X.box_t = float(X.box_t) + dt
	if float(X.box_t) > float(W.get("boxSecs", 2.5)) and lit and not X.box_n.has(nd.nid):
		X.box_n[nd.nid] = true
		d.rules.mistake("blockbox", {"once": "bx%d" % int(nd.nid)})

## the car ahead of you in your lane (traffic), up to `gapLook` m: {g (m, bumper to bumper), lv}
func _ahead(half_w := 1.7) -> Dictionary:
	var tf: Traffic = d.traffic
	var out := {"g": 999.0, "lv": 0.0, "lead": null}
	if tf == null:
		return out
	var P := Vector2(d.sim.x, d.sim.y)
	var f := G.F(d.sim.a); var r := G.RT(d.sim.a)
	var look := float(W.get("gapLook", 60)) + 10.0
	for c in tf.cars:
		if not c.active:
			continue
		var rel := Vector2(c.x, c.y) - P
		var al := rel.dot(f)
		if al < 1.0 or al > look or absf(rel.dot(r)) > half_w or cos(c.a - d.sim.a) < 0.7:
			continue
		var g: float = al - c.len * 0.5 - 2.3
		if g < float(out.g):
			out = {"g": g, "lv": c.v, "lead": c}
	return out

func _gap(dt: float, v: float) -> void:
	# rush hour: new cars favour your route ahead (they appear beyond view, a little slower than you)
	X.pref_t = float(X.get("pref_t", 0.0)) - dt
	if float(X.pref_t) <= 0.0 and d.traffic:
		X.pref_t = 5.0
		var lg := st.leg()
		var t: Dictionary = st.target_of(lg) if str(lg.get("to", "")) != "bay" else {}   # (the way out only: home stays calm)
		var NP: Dictionary = d.rules.NP
		var r := Route.new(d.net)
		d.traffic.prefer = []
		if not t.is_empty() and not NP.e.is_empty() and r.go({"e": NP.e, "dir": NP.dir, "s": NP.s}, t, ""):
			d.traffic.prefer = r.items.filter(func(it): return it.has("e") and float(it.e.len) > 60.0)
	if v < 4.0:
		X.grace = 5.0   # pulling away from a stop together: 5 s for the gap to open
		return
	var G2 := _ahead()
	if float(G2.g) > float(W.get("gapLook", 60)):
		X.tail_t = 0.0
		return
	var hs := float(G2.g) / v
	# someone cut in / turned in close in front of you: 4 s to drop back before the gap counts again
	if not is_same(G2.lead, X.get("lead")):
		X.lead = G2.lead
		X.grace = 4.0 if hs < float(W.get("gapS", 2.0)) else 0.0
	X.grace = float(X.get("grace", 0.0)) - dt
	if float(X.grace) > 0.0:
		return
	if hs >= float(W.get("gapS", 2.0)) * 0.95:
		X.gap_ok = float(X.gap_ok) + dt
	else:
		X.gap_bad = float(X.gap_bad) + dt
	_tail(dt, hs)

func _tail(dt: float, hs: float) -> void:
	X.tail_t = (float(X.tail_t) + dt) if hs < float(W.get("tailS", 1.0)) else 0.0
	if float(X.tail_t) > float(W.get("tailSecs", 3.0)):
		X.tail_t = -20.0
		d.rules.mistake("tailgate", {"once": "mtg%d" % int(d.rules.RUN.t / 20.0)})

# ---------------------------------------------------------------- the slow driver holding up your lane
func slow_edge() -> Dictionary:
	var sd: Dictionary = M.get("slow", {})
	for e in d.net.edges:
		if (str(e.n0.id) == str(sd.get("from", "")) and str(e.n1.id) == str(sd.get("to_node", ""))) or (str(e.n1.id) == str(sd.get("from", "")) and str(e.n0.id) == str(sd.get("to_node", ""))):
			return e
	return {}

func _slow(dt: float) -> void:
	var sl: Dictionary = X.slow
	var S: Dictionary = W.get("slow", {})
	var tf: Traffic = d.traffic
	var R := d.rules
	var NP: Dictionary = R.NP
	if str(sl.state) == "wait":
		if tf == null or not NP.node.is_empty() or int(NP.get("li", -1)) < 0:
			return
		var e := slow_edge()
		if e.is_empty() or not is_same(NP.e, e):
			return
		var dir := int(NP.dir)
		var left: float = (float(e.len) - float(NP.s)) if dir > 0 else float(NP.s)
		if left < float(S.get("minLeft", 260)):
			return
		var kr: int = int(NP.lanes) - 1 - int(NP.li)
		var s_car: float = float(NP.s) + float(S.get("ahead", 45)) * dir
		var c := tf.put(e, s_car, dir, kr, float(S.get("kmh", 35)), "normal", "pickup")
		var lim: float = float(e.lim[d.net.idx_at(e, s_car)]) / 3.6
		c.v0 = float(S.get("kmh", 35)) / 3.6 / maxf(lim, 1.0)
		c.color = Color(0.85, 0.82, 0.74)
		X.slow = {"state": "on", "car": c, "t": 0.0, "ask": 0.0, "asked_t": -1.0, "prev_al": 99.0, "moved": false, "passed_left": false}
		note.emit("hint", "A slow driver ahead", "He is holding up your lane. Stay 2–3 seconds behind. Flash your lights once (or signal left) and wait until he moves over. Then pass on the LEFT. Never overtake on the right.")
		return
	if str(sl.state) != "on":
		return
	var c: Traffic.TCar = sl.car
	sl.t = float(sl.t) + dt
	if not c.active:
		sl.state = "done"; return
	var P := Vector2(d.sim.x, d.sim.y)
	var rel := Vector2(c.x, c.y) - P
	var al := rel.dot(G.F(d.sim.a)); var lat := rel.dot(G.RT(d.sim.a))
	var same_lane := absf(lat) < 1.8
	var v := absf(d.sim.v)
	# tailgating him
	if same_lane and al > 0.0 and al < 60.0 and v > 3.0:
		_tail(dt, (al - 4.6) / v)
	# asking: one flash / horn (traffic.ask_t) or the left signal held while behind him
	var asking := false
	if same_lane and al > 4.0 and al < 50.0:
		if tf and tf.t - tf.ask_t < 0.3:
			asking = true
		if int(d.rules.C.get("ind", 0)) == -1:
			sl.ask = float(sl.ask) + dt
			asking = asking or float(sl.ask) > float(S.get("askSecs", 1.0))
		else:
			sl.ask = 0.0
	if asking and float(sl.asked_t) < 0.0:
		sl.asked_t = float(sl.t)
	var can_move: bool = c.kr > 0
	if not bool(sl.moved) and ((float(sl.asked_t) >= 0.0 and float(sl.t) - float(sl.asked_t) > float(S.get("moveAfter", 1.5))) or float(sl.t) > float(S.get("giveUp", 40))):
		sl.moved = true
		if can_move:
			c.kr -= 1
			note.emit("good", "He moves over", "Thank him with a short hazard blink if you like. Signal left, pass on the left, then signal right and come back." if float(sl.asked_t) >= 0.0 else "He finally moved over. Pass on the left when it is clear.")
		else:
			note.emit("hint", "He stays in the right lane", "Overtake on the LEFT when the left lane is clear (signal first), or simply stay behind.")
	# passing him: on his left (legal) or on his right (fine)
	var prev := float(sl.prev_al)
	if prev > 1.0 and al <= 1.0 and v > float(c.v) + 0.5:
		if lat < -1.6:
			d.rules.fine("rightpass", {"once": "srp%d" % int(d.rules.RUN.t / 30.0), "en": "Overtook on the right", "ar": "التجاوز من جهة اليمين"})
			note.emit("mistake", "Never pass on the right", "He was on your LEFT: you overtook on the right. Wait, ask him to move over, and pass on the left.")
		elif lat > 1.6:
			sl.passed_left = true
	sl.prev_al = al
	if al < -12.0 or al > 140.0 or float(sl.t) > float(S.get("endSecs", 80)):
		sl.state = "done"
		c.v0 = 0.85

# ---------------------------------------------------------------- people crossing
func walkers() -> Array:
	## [{p: Vector2, a: heading (walking direction)}] for the game to draw
	var out: Array = []
	if not has("peds"):
		return out
	for ev in X.peds:
		if ev.state != "walk":
			continue
		for w in ev.x:
			if bool(w.on):
				out.append({"p": _wpos(ev, float(w.x)), "a": float(ev.h) + PI / 2.0 * float(ev.side) * -1.0})
	return out

func _wpos(ev: Dictionary, x: float) -> Vector2:
	## x = metres right of the road centre (in the road's +dir), along the event line
	return (ev.c as Vector2) + G.RT(float(ev.h)) * x

func _peds(dt: float) -> void:
	var P: Dictionary = W.get("ped", {})
	var ws := float(P.get("walk", 1.3))
	var sim := d.sim
	var Pp := Vector2(sim.x, sim.y)
	var f := G.F(sim.a); var r := G.RT(sim.a)
	var v := absf(sim.v)
	var on_road: Array = []
	for ev in X.peds:
		var rel: Vector2 = (ev.c as Vector2) - Pp
		var al := rel.dot(f); var lat := rel.dot(r)
		var hw := float(ev.hw)
		match str(ev.state):
			"wait":
				var trig := v * v / (2.0 * 3.0) + v * 1.5 + 14.0
				var along_road := absf(cos(sim.a - float(ev.h))) > 0.8
				if along_road and absf(lat) < hw + 3.0 and al > 8.0 and al < trig and v > 1.0:
					# they step out from YOUR side of the road (your right kerb), walk across to the far kerb
					var my_side := 1.0 if cos(sim.a - float(ev.h)) > 0.0 else -1.0
					ev.side = my_side
					ev.state = "walk"; ev.t = 0.0
					ev.x = []
					for k in int(ev.n):
						ev.x.append({"x": (hw + 1.0) * my_side, "t0": k * float(P.get("gap", 1.4)), "on": false, "done": false})
					note.emit("hint", str(ev.title), str(ev.text))
			"walk":
				ev.t = float(ev.t) + dt
				var all_done := true
				for w in ev.x:
					if bool(w.done):
						continue
					all_done = false
					if float(ev.t) < float(w.t0):
						continue
					w.on = true
					w.x = float(w.x) - ws * dt * float(ev.side)
					if absf(float(w.x)) > hw + 1.0 and signf(float(w.x)) != float(ev.side):
						w.done = true; w.on = false
				# fine: driving past / into someone crossing in front of you
				var fwd := G.F(sim.a)
				for w in ev.x:
					if not bool(w.on):
						continue
					var wp := _wpos(ev, float(w.x))
					if absf(float(w.x)) < hw + 0.3:
						on_road.append(wp)
					var wr := wp - Pp
					var wal := wr.dot(fwd); var wlat := wr.dot(r)
					var hit := absf(wal) < 2.6 and absf(wlat) < 1.4 and v > 0.3
					var passing := wal < 0.5 and wal > -2.5 and absf(wlat) < float(P.get("look", 4.0)) and v > 0.5 and absf(float(w.x)) < hw + 0.3
					if (hit or passing) and not bool(ev.fined):
						ev.fined = true
						X.ped_fined = int(X.ped_fined) + 1
						d.rules.fine("pedestrian", {"once": "mp_%s_%d" % [ev.id, int(d.rules.RUN.t)]})
						note.emit("mistake", "Someone was crossing", "Stop and let people cross: wait until they are clear of your path.")
					if v < 0.3 and wal > 0.0 and wal < 30.0:
						ev.waited = true
				if all_done:
					ev.state = "done"
					if bool(ev.waited) and not bool(ev.fined):
						note.emit("good", "Thank you ✓", "You let them cross.")
	d.mission_peds = on_road

# ---------------------------------------------------------------- M8: Act III
## your lane (from the right: 0 = right lane) on a multi-lane road, -1 while changing / on a node
func _my_kr() -> int:
	var NP: Dictionary = d.rules.NP
	if not NP.node.is_empty() or int(NP.get("li", -1)) < 0:
		return -1
	return int(NP.lanes) - 1 - int(NP.li)

## metres ahead of you along your road (+ = in front), lateral metres (+ = right)
func _rel(c) -> Vector2:
	var rel := Vector2(c.x, c.y) - Vector2(d.sim.x, d.sim.y)
	return Vector2(rel.dot(G.F(d.sim.a)), rel.dot(G.RT(d.sim.a)))

## the road you are on, going away from your start (for the out-bound events): {e, dir, s, left}
func _on_road() -> Dictionary:
	var NP: Dictionary = d.rules.NP
	if NP.e.is_empty() or not NP.node.is_empty():
		return {}
	var e: Dictionary = NP.e
	var dir := int(NP.dir)
	var s := float(NP.s)
	return {"e": e, "dir": dir, "s": s, "left": (float(e.len) - s) if dir > 0 else s, "done": s if dir > 0 else float(e.len) - s}

## a car put on your road `ahead` metres in front of you (negative = behind), in lane kr (from the right)
func _put(o: Dictionary, ahead: float, kr: float, kmh: float, look := "sedan"):
	var tf: Traffic = d.traffic
	if tf == null:
		return null
	var s_car := clampf(float(o.s) + ahead * int(o.dir), 1.0, float(o.e.len) - 1.0)
	var c = tf.put(o.e, s_car, int(o.dir), maxi(roundi(kr), 0), kmh, "normal", look)
	c.kf = kr
	c.parked = kr < -0.01
	c.v0 = 1.0
	c.vmax = kmh / 3.6   # (its own steady speed, whatever the limit does)
	return c

func _merge(dt: float) -> void:
	var mg: Dictionary = X.mg
	var W2: Dictionary = W.get("merge", {})
	var NP: Dictionary = d.rules.NP
	var o := _on_road()
	var fast: bool = not o.is_empty() and (str(o.e.type) == "highway" or Net.fwy(str(o.e.type)))
	# the set piece: a slow truck in the right lane, faster cars coming up behind in the left lane (once, on the way out)
	var T: Dictionary = W2.get("truck", {})
	if fast and str(o.e.type) == "highway" and not has("overtake") and not bool(mg.truck) and st.phase == "go" and d.traffic != null and int(o.e.lanes) >= 2 \
			and float(o.done) > float(T.get("minS", 300)) and float(o.left) > float(T.get("minLeft", 900)):
		mg.truck = true
		var tk = _put(o, float(T.get("ahead", 110)), 0.0, float(T.get("kmh", 70)), "pickup")
		if tk:
			tk.color = Color(0.88, 0.86, 0.8)
		for sc in W2.get("stream", []):
			var cc = _put(o, -float(sc[0]), 1.0, float(sc[1]))
		note.emit("hint", "A slow truck ahead", "Faster cars are coming up in the left lane. To overtake: mirror, signal left and wait until the car behind in that lane is at least 2 seconds away. Or stay behind — patience is never a mistake.")
	# every lane change on the fast road is judged by the gap behind in the new lane
	var kr := _my_kr()
	if not fast or kr < 0:
		if not fast:
			mg.li = -1
		return
	if int(mg.li) >= 0 and is_same(mg.e, o.e) and int(mg.dir) == int(o.dir) and kr != int(mg.li):
		var v := absf(d.sim.v)
		var worst := 999.0
		var bad := false
		if d.traffic:
			for c in d.traffic.cars:
				if not c.active or c.mode != "edge" or not is_same(c.e, o.e) or c.dir != int(o.dir) or absf(c.kf - kr) > 0.6:
					continue
				var behind: float = (float(o.s) - c.s) * int(o.dir) - (c.len + float(d.sim.C.get("len", 4.8))) * 0.5
				if behind < -2.0 or behind > 200.0:
					continue
				var need: float = maxf(float(W2.get("minGap", 8)), c.v * float(W2.get("gapS", 2.0))) if c.v > v - 2.0 else float(W2.get("minGap", 8))
				worst = minf(worst, behind)
				if behind < need:
					bad = true
		if bad:
			mg.bad = int(mg.bad) + 1
			d.rules.mistake("cutin", {"once": "ci%d" % int(d.rules.RUN.t), "en": "Cut in too close (the car behind was %d m away)" % maxi(roundi(worst), 0)})
		else:
			mg.ok = int(mg.ok) + 1
	mg.li = kr; mg.e = o.e; mg.dir = int(o.dir)

func _overtake(dt: float) -> void:
	var ov: Dictionary = X.ov
	var W2: Dictionary = W.get("overtake", {})
	if str(ov.state) == "wait":
		var o := _on_road()
		if o.is_empty() or not Net.fwy(str(o.e.type)) or st.phase != "go" or d.traffic == null:
			return
		if float(o.done) < float(W2.get("minS", 1500)) or float(o.left) < float(W2.get("minLeft", 3000)):
			return
		var c = _put(o, float(W2.get("ahead", 170)), 0.0, float(W2.get("kmh", 80)), "pickup")
		if c == null:
			return
		c.color = Color(0.9, 0.88, 0.82)
		c.slow = true   # (keeps the right lane: never overtakes, never drifts)
		X.ov = {"state": "on", "car": c, "t": 0.0, "passed": false, "back": false, "pass_t": -1.0, "prev_al": 99.0}
		note.emit("hint", "A slow truck", "Overtake on the LEFT: mirror, signal left, wait for a 2-second gap behind, pass, then signal right and come back to the right lane.")
		return
	if str(ov.state) == "done":
		# on the way back the truck has done its job: it turns off out of sight (it would lead you all the way home)
		var c0 = ov.get("car")
		if c0 != null and c0.active and st.phase == "home" and d.traffic and not d.traffic.in_view(Vector2(c0.x, c0.y)):
			c0.active = false
		return
	if str(ov.state) != "on":
		return
	var c = ov.car
	ov.t = float(ov.t) + dt
	if not c.active:
		ov.state = "done"; return
	var r := _rel(c)
	var prev := float(ov.prev_al)
	if prev > 1.0 and r.x <= 1.0 and absf(d.sim.v) > c.v + 0.5 and r.y > 1.6:
		ov.passed = true; ov.pass_t = float(ov.t)   # it is on your RIGHT: you passed on the left
	ov.prev_al = r.x
	if bool(ov.passed) and not bool(ov.back) and _my_kr() == 0 and r.x < -8.0:
		ov.back = true
		note.emit("good", "Back to the right lane ✓", "That is how to overtake: left to pass, right to drive.")
	if bool(ov.passed) and not bool(ov.back) and float(ov.t) - float(ov.pass_t) > float(W2.get("backSecs", 30)):
		ov.state = "done"
	if (bool(ov.back)) or r.x < -150.0 or r.x > 400.0 or float(ov.t) > 400.0 or st.phase == "home":
		ov.state = "done"

func _brake(dt: float) -> void:
	var bk: Dictionary = X.bk
	var W2: Dictionary = W.get("brake", {})
	var v := absf(d.sim.v)
	match str(bk.state):
		"wait":
			X.bk_t = float(X.get("bk_t", 0.0)) + dt
			var o := _on_road()
			if float(X.bk_t) < float(W2.get("after", 40)) or o.is_empty() or st.phase != "go" or d.traffic == null:
				return
			if not str(o.e.type) in ["city", "avenue", "avenue3"] or float(o.left) < float(W2.get("minLeft", 220)) or v < 6.0:
				return
			var kr := maxi(_my_kr(), 0)
			if int(o.e.lanes) < 2:
				kr = 0
			if int(d.rules.NP.get("li", -1)) < 0 and int(o.e.lanes) >= 2:
				return
			var c = _put(o, float(W2.get("ahead", 110)), float(kr), float(W2.get("kmh", 40)))
			if c == null:
				return
			c.color = Color(0.72, 0.1, 0.1)
			X.bk = {"state": "lead", "car": c, "t": 0.0, "hit": false, "hard": false}
		"lead":
			var c = bk.car
			bk.t = float(bk.t) + dt
			if not c.active or float(bk.t) > 90.0:
				bk.state = "done"; return
			var r := _rel(c)
			if absf(r.y) < 2.0 and r.x > 0.0 and r.x < maxf(float(W2.get("trig", 24)), v * float(W2.get("trigS", 1.8))) + c.len * 0.5:
				c.v0 = 0.0   # brakes as hard as it can (Traffic clamps at −8 m/s²)
				bk.state = "braking"; bk.t = 0.0
				note.emit("mistake", "Sudden braking ahead!", "The car in front stops hard. Brake firmly — an emergency stop is not a fault.")
		"braking":
			var c = bk.car
			bk.t = float(bk.t) + dt
			var vv := absf(d.sim.v)
			if dt > 0.0 and (float(bk.get("pv", vv)) - vv) / dt > 5.0:
				bk.hard = true
			bk.pv = vv
			var r := _rel(c)
			if absf(r.y) < 2.2 and r.x > 0.0 and r.x - c.len * 0.5 - float(d.sim.C.get("len", 4.8)) * 0.5 < 0.4:
				bk.hit = true
			if float(bk.t) > float(W2.get("wait", 3.0)) + 2.0:
				c.v0 = 0.85; c.vmax = 0.0
				bk.state = "done"

func _pullout(dt: float) -> void:
	var po: Dictionary = X.po
	var W2: Dictionary = W.get("pullout", {})
	var v := absf(d.sim.v)
	match str(po.state):
		"wait":
			var o := _on_road()
			if o.is_empty() or st.phase not in ["go", "home"] or d.traffic == null or v < 5.0:
				return
			if str(o.e.type) != "city" or float(o.left) < float(W2.get("minLeft", 110)) or float(o.done) < 15.0:
				return
			var kerb := float(W2.get("kerb", -0.4))
			var c = _put(o, float(W2.get("ahead", 75)), kerb, 0.0)
			if c == null:
				return
			c.v = 0.0; c.v0 = 0.0
			c.color = Color(0.2, 0.32, 0.55)
			X.po = {"state": "parked", "car": c, "t": 0.0, "hit": false}
		"parked":
			var c = po.car
			po.t = float(po.t) + dt
			if not c.active or float(po.t) > 60.0:
				po.state = "done"; return
			var r := _rel(c)
			if r.x < 0.0:
				po.state = "done"; return   # you passed before it moved (stopped / slow) — nothing happens
			if r.x < maxf(float(W2.get("trig", 24)), v * float(W2.get("trigS", 2.2))) + c.len * 0.5:
				c.kr = 0; c.parked = false; c.v0 = float(W2.get("v0", 0.55)); c.vmax = 0.0
				po.state = "out"; po.t = 0.0
				note.emit("mistake", "A car pulls out!", "A parked car pulls out in front of you without looking. Brake and let it in.")
		"out":
			var c = po.car
			po.t = float(po.t) + dt
			var r := _rel(c)
			if absf(r.y) < 2.2 and r.x > 0.0 and r.x - c.len * 0.5 - float(d.sim.C.get("len", 4.8)) * 0.5 < 0.4:
				po.hit = true
			if float(po.t) > 12.0 or r.x < -10.0:
				po.state = "done"; c.v0 = 0.85

func _lights(dt: float) -> void:
	var lt: Dictionary = X.lt
	var W2: Dictionary = W.get("lights", {})
	var dusk: bool = st.time_now in ["sunset", "night"]
	var kmh := absf(d.sim.v) * 3.6
	var beam := int(d.rules.C.get("beam", 0))
	if not dusk:
		return
	lt.t = (float(lt.t) + dt) if (beam == 0 and kmh > float(W2.get("kmh", 10))) else 0.0
	if float(lt.t) > float(W2.get("secs", 4.0)) and not bool(lt.bad):
		lt.bad = true
		if st.time_now == "sunset":   # (at night the rules give "lightsoff" themselves)
			d.rules.mistake("lightsoff", {"once": "mlo", "en": "No headlights at dusk"})
	if st.time_now == "night" and kmh > 40.0 and str(d.rules.NP.get("e", {}).get("type", "")) in ["highway", "freeway", "rural", "carriage", "ramp"]:
		lt.dark = float(lt.dark) + dt
		if beam == 2:
			lt.hb = float(lt.hb) + dt
