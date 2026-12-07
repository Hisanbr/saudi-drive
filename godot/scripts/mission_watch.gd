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
		"gap_ok": 0.0, "gap_bad": 0.0, "tail_t": 0.0, "slow": {"state": "wait"}, "peds": [], "ped_fined": 0, "ped_waited": 0}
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
