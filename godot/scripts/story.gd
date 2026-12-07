extends RefCounted
class_name Story
## M3 + M4 — the campaign: you are a guest at the palace; the reception gives you the key and your missions; a mission
## = legs driven in order (data/missions.json, edited in js/missions.js): the courtyard lesson lane, a map place (kerb
## parking for the press), a road spot, and home to bay 1. Pure game logic (no drawing), so the headless tests drive it.
## Progress lives in the career save (G.career().story); each pass / retry also goes to the learner record online as a
## drive with mode "m1-pass", "m3-retry", … (no new server fields needed).
## Phases while driving: "" (free) · "brief" (shown, not started) · "lesson_wait" / "lesson_run" · "go" (driving to the
## leg's target) · "shop" (the press prints your order) · "home" (last leg: back to bay 1)

signal note(kind: String, title: String, text: String)     # a card at the side (kind: hint / good / mistake)
signal brief(id: String, title: String, text: String, button: String)   # a briefing with a start button
signal result(id: String, title: String, lines: Array, ok: bool)       # the feedback card at the end
signal record(rec: Dictionary)                              # one learner-record entry (game uploads it)
signal home()                                               # parked in your bay with P: the key goes back

var d: Drive
var P: Palace
var PR: Press
var S: Dictionary             # the saved story (career)
var DATA: Dictionary          # data/missions.json
var LS: Dictionary            # the lesson's numbers
var phase := ""
var route_to := Callable()    # (target: Dictionary, label: String) -> void   — the game draws the GPS
var route_off := Callable()   # () -> void
var L := {}                   # the lesson run
var M := {}                   # the mission run {id, leg, f0, m0, gap, illegal, t, shop_t, belt_bad, lesson}
var _stop_t := 0.0
var _said := ""
var left_bay := true          # home (bay + P) counts only after the car has been out of its bay on this drive
var arena: Arena              # M5: the courtyard arena (optional practice; its test opens missions that need it)
var watch: MissionWatch       # M6: what a mission watches (gap, signals, the slow driver, people crossing, parking)
var _conn: Drive = null       # the car whose bumps we count (mall parking: no touch)

func _init(drive: Drive, palace: Palace, press: Press) -> void:
	d = drive; P = palace; PR = press
	DATA = G.data.get("missions", {})
	LS = DATA.get("lesson", {})
	var c: Dictionary = G.career()
	if not c.has("story"):
		c.story = {}
	S = c.story
	_migrate()
	watch = MissionWatch.new(self)
	watch.note.connect(func(k, t, x): note.emit(k, t, x))

## M3 saves (step / lesson1 / m4) -> M4 saves (v 2: key / sel / m: {id: {pass, tries, paid, best}})
func _migrate() -> void:
	if int(S.get("v", 0)) >= 2:
		for m in missions():
			if not S.m.has(m.id):
				S.m[m.id] = {"pass": false, "tries": 0, "paid": false}
		return
	var old := S.duplicate(true)
	S.clear()
	S.v = 2
	S.key = str(old.get("step", "wake")) not in ["wake", "reception"]
	S.m = {}
	for m in missions():
		S.m[m.id] = {"pass": false, "tries": 0, "paid": false}
	if old.get("lesson1", {}).get("pass", false):   # the M3 slice's lesson = mission 1's drill
		S.m.m1 = {"pass": true, "tries": int(old.lesson1.get("tries", 1)), "paid": true}
	if old.get("m4", {}).get("pass", false):
		S.m.m4 = {"pass": true, "tries": int(old.m4.get("tries", 1)), "paid": bool(old.m4.get("paid", true)), "best": float(old.m4.get("best_gap", 0.0))}
	S.savings = int(old.get("savings", 0))
	S.log = old.get("log", [])
	S.sel = next_id()

func save() -> void:
	G.save_career()

func missions() -> Array:
	return DATA.get("list", [])

func mission(id: String) -> Dictionary:
	for m in missions():
		if m.id == id:
			return m
	return {}

func done(id: String) -> bool:
	return bool(S.m.get(id, {}).get("pass", false))

## missions open in order: every passed one (practice) and the first one not passed yet. A mission with
## needs: "arena_test" (missions 8 and 15) also needs the courtyard test passed.
func unlocked(id: String) -> bool:
	for m in missions():
		if m.id == id:
			return str(m.get("needs", "")) != "arena_test" or (arena != null and arena.test_passed()) or done(id)
		if not done(m.id):
			return false
	return false

func next_id() -> String:
	for m in missions():
		if not done(m.id):
			return m.id
	return ""

# ---------------------------------------------------------------- the palace places
## your learner bay: bay 1 in front of the first garage door; the car stands nose in (facing north)
func bay_rect() -> Rect2:
	return P.LR(Rect2(22.0, -34.0, 6.0, 5.6))

func bay_pose() -> Dictionary:
	var c := bay_rect().get_center()
	return {"x": c.x, "y": c.y - 0.2, "a": 0.0}

func in_bay() -> bool:
	var r := bay_rect().grow(0.5)
	var ok_a := absf(G.wrapA(d.sim.a)) < 0.4 or absf(G.wrapA(d.sim.a - PI)) < 0.4
	return r.has_point(Vector2(d.sim.x, d.sim.y)) and ok_a

func local(x: float, y: float) -> Vector2:
	return Vector2(x - P.O.x, y - P.O.y)

func leg() -> Dictionary:
	if M.is_empty():
		return {}
	var legs: Array = mission(M.id).get("legs", [])
	return legs[int(M.leg)] if int(M.leg) >= 0 and int(M.leg) < legs.size() else {}

func objective() -> String:
	if not bool(S.get("key", false)):
		return "Go to the reception (the building with the gold dome)."
	if arena and arena.busy() and phase in ["", "brief"]:
		return arena.objective()
	var lg := leg()
	match phase:
		"lesson_wait": return "Drive into the courtyard arena and stop in the yellow start box."
		"lesson_run": return "Move off gently, then stop with your front bumper on the line."
		"shop": return "Your order is being printed…"
		"lot_park":
			if lg.get("park", "") == "parallel":
				return "Park parallel in the gap at the planter kerb (yellow mark), then P. Moves: %d / %d" % [int(M.pk.moves), _max_moves()]
			return "Park nose-in in the bay with the yellow P, then P. Moves: %d / %d" % [int(M.pk.moves), _max_moves()]
		"go":
			if lg.get("park", "") == "kerb":
				return "Drive to Al-Habib Press and park at the kerb in a marked bay, then P."
			if str(lg.to) == "lot":
				return "Drive to Al Basateen Mall and turn into its car park."
			return "Follow the GPS." if lg.get("gps", true) else "Find your own way."
		"home": return "Back to the palace: park in bay 1 and select P." + ("" if lg.get("gps", true) else " No GPS.")
		"brief": return "Read the briefing, then start the mission."
	var nx := str(S.get("sel", "")) if str(S.get("sel", "")) != "" else next_id()
	if nx == "":
		return "All missions so far are complete. Practise any mission again from the reception desk."
	var mm := mission(nx)
	return "Next: Mission %d · %s — get in your car (bay 1)." % [int(mm.n), str(mm.title)]

# ---------------------------------------------------------------- walking events
## the reception desk: {title, text, key?, list: [[label, id]]}
func desk() -> Dictionary:
	if not bool(S.get("key", false)):
		S.key = true; S.sel = next_id(); save()
		return {"title": "Reception · Welcome, guest",
			"text": "Welcome to Qasr Hisan al-Mamu. Here is the key to your learner car: it stands in bay 1 at the learner garage, south of the drive.\n\nAct I · The Guest has four missions. Your first: The Invitation — a first drive inside the palace walls.",
			"key": true, "list": desk_list()}
	return {"title": "Reception · Act %s · %s" % [_roman(cur_act()), act_title(cur_act())], "text": desk_text(), "list": desk_list()}

func act_title(n: int) -> String:
	for a in DATA.get("acts", []):
		if int(a.n) == n:
			return str(a.title)
	return ""

## the act you are in: the act of the first mission not passed yet (the last act when all are passed)
func cur_act() -> int:
	var nx := next_id()
	if nx != "":
		return int(mission(nx).act)
	var ms := missions()
	return int(ms[ms.size() - 1].act) if not ms.is_empty() else 1

func _roman(n: int) -> String:
	return ["", "I", "II", "III", "IV", "V"][clampi(n, 0, 5)]

func desk_text() -> String:
	var t := ""
	var act := 0
	for m in missions():
		if int(m.act) != act:
			act = int(m.act)
			t += ("\n" if t != "" else "") + "Act %s · %s\n" % [_roman(act), act_title(act)]
		var st := "✓ passed" if done(m.id) else ("open" if unlocked(m.id) else "locked")
		t += "Mission %d · %s — %s\n   %s\n" % [int(m.n), str(m.title), st, str(m.get("skill", ""))]
	for m in missions():
		if str(m.get("needs", "")) == "arena_test" and not unlocked(m.id) and arena and not arena.test_passed():
			t += "\nMission %d needs the courtyard test first." % int(m.n)
			break
	t += "\nPick a mission: it starts when you sit in your car.\n\nCourtyard arena: practise any time — stop at the board just inside the arena gate (end of the garage apron)."
	return t

func desk_list() -> Array:
	var out: Array = []
	for m in missions():
		if unlocked(m.id):
			out.append([("%d ✓" if done(m.id) else "%d ·") % int(m.n) + " " + str(m.title), m.id])
	return out

func choose(id: String) -> void:
	if unlocked(id):
		S.sel = id; save()

## you sat down in the car: the chosen mission's briefing
func seated() -> void:
	_stop_t = 0.0; _said = ""
	left_bay = not bay_rect().grow(0.5).has_point(Vector2(d.sim.x, d.sim.y))
	if phase in ["", "brief"]:
		var id := str(S.get("sel", "")) if str(S.get("sel", "")) != "" else next_id()
		if id == "" or not unlocked(id):
			phase = ""; return
		var m := mission(id)
		phase = "brief"
		var tail := ("\n\nReward: SAR %d (first pass)." % int(m.reward)) if not bool(S.m[id].get("paid", false)) else "\n\nPractice run (passed before)."
		if bool(m.get("traffic", false)) and d.traffic == null:
			tail += "\n\n⚠ Traffic is OFF in Settings: switch it on (Normal or Busy) to drive this mission."
		brief.emit(id, "Mission %d · %s" % [int(m.n), str(m.title)], str(m.brief) + tail, "Start")

func start(id: String) -> void:
	var m := mission(id)
	if m.is_empty():
		return
	if bool(m.get("traffic", false)) and d.traffic == null:
		phase = ""
		note.emit("mistake", "Traffic is off", "This mission is about driving in traffic. Switch Traffic on in Settings, then start it again.")
		return
	S.sel = id
	if arena:
		arena.cancel(false)
	M = {"id": id, "leg": -1, "f0": d.rules.RUN.fines.size(), "m0": d.rules.RUN.mistakes.size(), "gap": -1.0, "illegal": 0, "t": 0.0, "shop_t": 0.0,
		"belt_bad": false, "lesson": {}, "pk": {"moves": 0, "dir": 0, "near": false, "touch": 0, "judged": false, "still": 0.0}, "touch": 0, "parks": []}
	S.m[id].tries = int(S.m[id].get("tries", 0)) + 1; save()
	if _conn != d:
		_conn = d
		d.accident.connect(_on_bump)
		d.crashed.connect(func(_k): _on_bump(""))
	watch.begin(m)
	_next_leg()

func _on_bump(_what: String) -> void:
	if M.is_empty() or phase not in ["lot_park", "go", "home"]:
		return
	if phase == "lot_park" or (d.world and d.world.mall and d.world.mall.in_lot(d.sim.x, d.sim.y)):
		M.touch = int(M.touch) + 1
		M.pk.touch = int(M.pk.touch) + 1

func _max_moves() -> int:
	return int(DATA.get("watch", {}).get("park", {}).get("maxMoves", 3))

func _next_leg() -> void:
	M.leg = int(M.leg) + 1
	var lg := leg()
	if lg.is_empty():
		_finish(); return
	_stop_t = 0.0; _said = ""
	var gps: bool = lg.get("gps", true)
	match str(lg.to):
		"lesson":
			phase = "lesson_wait"
			note.emit("hint", "Courtyard lesson", "Drive into the arena (gate at the end of the garage apron) and stop in the yellow start box, facing the cones.")
		"bay":
			phase = "home"
			if gps and route_to.is_valid():
				var pl := _place("palace")
				if not pl.is_empty():
					route_to.call(pl.t, "Qasr Hisan al-Mamu")
			elif route_off.is_valid():
				route_off.call()
			if int(M.leg) > 0:
				note.emit("hint", "Back to the palace", "Park in bay 1 at the learner garage and select P." + ("" if gps else " No GPS this time: find your own way."))
		"lot":
			var ml: Mall = d.world.mall if d.world else null
			M.pk = {"moves": 0, "dir": 0, "near": false, "touch": 0, "judged": false, "still": 0.0}
			if ml and ml.in_lot(d.sim.x, d.sim.y):
				phase = "lot_park"
				note.emit("hint", "Parallel parking", "Now the gap between the two cars at the planter kerb (yellow mark). Drive past it, then reverse in. At most %d moves." % _max_moves() if lg.get("park", "") == "parallel" else "Park nose-in in the bay with the yellow P.")
			else:
				phase = "go"
				if ml and gps and route_to.is_valid():
					route_to.call(ml.entry_target(), "Al Basateen Mall")
		_:
			phase = "go"
			var t := target_of(lg)
			if gps and route_to.is_valid() and not t.is_empty():
				route_to.call(t, str(_place(str(lg.get("place", ""))).get("name", "Destination")))

func _place(id: String) -> Dictionary:
	for p in Route.new(d.net).places():
		if p.id == id:
			return p
	return {}

## where a leg goes on the road network: {e, dir, s}
func target_of(lg: Dictionary) -> Dictionary:
	if str(lg.to) == "place":
		if lg.get("park", "") == "kerb" and PR:
			return press_target()
		return _place(str(lg.place)).get("t", {})
	if str(lg.to) == "road":
		return Route.new(d.net).spot({"from": lg.from, "to": lg.to_node, "at": lg.at})
	return {}

func press_target() -> Dictionary:
	return {"e": PR.e, "dir": PR.dir, "s": PR.at + 4.0 * PR.dir}

# ---------------------------------------------------------------- every frame while driving
func tick(dt: float) -> void:
	var sim := d.sim
	var stopped := absf(sim.v) < 0.15
	_stop_t = (_stop_t + dt) if stopped else 0.0
	if not stopped:
		_said = ""
	if not M.is_empty() and phase not in ["", "brief"]:
		M.t = float(M.t) + dt
		if absf(sim.v) > 0.6 and not bool(d.rules.C.get("belt", false)) and mission(M.id).get("beltFirst", false) and not bool(M.belt_bad):
			M.belt_bad = true
			note.emit("mistake", "Seat belt!", "The belt goes on BEFORE the car moves.")
	if not M.is_empty() and phase not in ["", "brief"]:
		watch.tick(dt)
	match phase:
		"lesson_wait", "lesson_run":
			_lesson(dt)
		"lot_park":
			_lot_park(dt)
		"go":
			var lg := leg()
			if str(lg.to) == "lot":
				var ml: Mall = d.world.mall if d.world else null
				if ml and ml.in_lot(sim.x, sim.y):
					if route_off.is_valid():
						route_off.call()
					phase = "lot_park"
					note.emit("hint", "In the car park", "Follow the arrows. Park nose-in in the bay with the yellow P (in front of the mall), then P. At most %d moves." % _max_moves())
			elif lg.get("park", "") == "kerb":
				if stopped and sim.sel == "P" and _said == "":
					_park_try()
			else:
				var t := target_of(lg)
				var pass_by: bool = lg.get("pass", false)
				if not t.is_empty() and ((stopped and _stop_t > 0.3) or pass_by):
					var tp := Net.at_dir(t.e, float(t.s), int(t.dir), float(t.e.off))
					if tp.distance_to(Vector2(sim.x, sim.y)) < 25.0:
						note.emit("good", "%s ✓" % ("Checkpoint" if pass_by else "Arrived"), "Well done. Now back to the palace.")
						_next_leg()
		"shop":
			M.shop_t = float(M.shop_t) + dt
			if float(M.shop_t) > 4.0:
				note.emit("good", "Order collected ✓", "Now drive back to the palace.")
				_next_leg()
	# home: parked in your bay with P (ends the drive; the last leg ends the mission)
	if not left_bay and not bay_rect().grow(3.0).has_point(Vector2(sim.x, sim.y)):
		left_bay = true
	if left_bay and stopped and sim.sel == "P" and in_bay() and _stop_t > 0.5 and _said != "home":
		_said = "home"
		if phase == "home":
			_next_leg()
		elif phase not in ["", "brief"]:
			phase = ""; M = {}
			watch.stop()
			note.emit("mistake", "Mission not finished", "You came home before the end. Start it again any time — no penalty.")
		else:
			phase = ""
		home.emit()

func _park_try() -> void:
	var pc := PR.parking_check(d.sim.x, d.sim.y, d.sim.a)
	if not pc.on or absf(float(pc.s) - PR.at) > 40.0:
		return   # stopped somewhere else (the game's own rules handle traffic)
	_said = "park"
	if bool(pc.red):
		M.illegal = int(M.illegal) + 1
		note.emit("mistake", "No parking here", "Red-and-white kerb: parking is not allowed. Use the marked bays in front of the shop.")
	elif not bool(pc.legal):
		note.emit("hint", "Not in a bay", "Park inside one of the marked bays at the kerb, in front of the shop.")
	elif float(pc.gap) > 0.5:
		note.emit("hint", "Closer to the kerb", "You are %.1f m from the kerb. Get within 0.5 m (straight, parallel)." % float(pc.gap))
	elif float(pc.ang) > 0.2:
		note.emit("hint", "Straighten up", "Park parallel to the kerb.")
	else:
		M.gap = float(pc.gap)
		phase = "shop"; M.shop_t = 0.0
		note.emit("good", "Parked ✓  %.1f m from the kerb" % maxf(float(pc.gap), 0.0), "Legal bay. Your order is being printed…")

func _finish() -> void:
	var id: String = M.id
	var m := mission(id)
	var fines: Array = d.rules.RUN.fines.slice(int(M.f0))
	var mist: Array = d.rules.RUN.mistakes.slice(int(M.m0))
	var fail_m: Array = m.get("failMistakes", [])
	var bad_m: Array = mist.filter(func(x): return str(x.get("key", "")) in fail_m)
	var wf := watch.finish()
	watch.stop()
	var ok: bool = fines.is_empty() and bad_m.is_empty() and not bool(M.belt_bad) and bool(wf.ok) and int(M.touch) == 0
	phase = ""
	var lines: Array = []
	if int(M.touch) > 0:
		lines.append("✗ You touched something while parking (%d)." % int(M.touch))
	if bool(M.belt_bad):
		lines.append("✗ The car moved before the belt was on.")
	if not fines.is_empty():
		lines.append("✗ Fine: %s." % str(fines[0].get("en", "a fine")))
	if not bad_m.is_empty():
		lines.append("✗ %s." % str(bad_m[0].get("en", "a mistake")))
	if ok:
		if float(M.gap) >= 0.0:
			lines.append("✓ Parked legally, %.1f m from the kerb." % maxf(float(M.gap), 0.0))
		if not (M.lesson as Dictionary).is_empty():
			lines.append("✓ Smooth start, bumper %.1f m from the line." % absf(float(M.lesson.get("over", 0.0))))
		for pk in M.parks:
			lines.append(str(pk))
		lines.append("✓ No fine on the whole mission.")
		if mist.is_empty():
			lines.append("✓ No mistakes either. Excellent.")
		else:
			lines.append("To improve: %s (%d mistake%s)." % [str(mist[0].get("en", "a mistake")), mist.size(), "" if mist.size() == 1 else "s"])
		if int(M.illegal) > 0:
			lines.append("To improve: you first stopped on a red-and-white kerb. Look for the marked bays.")
		if not bool(S.m[id].get("paid", false)):
			S.m[id].paid = true; S.savings = int(S.get("savings", 0)) + int(m.reward)
			lines.append("Reward: SAR %d added to your savings." % int(m.reward))
	for wl in wf.lines:
		if ok or str(wl).begins_with("✗"):
			lines.append(wl)
	if not ok:
		lines.append("Try again whenever you like: no penalty for a retry.")
	S.m[id]["pass"] = done(id) or ok
	if ok and float(M.gap) >= 0.0:
		S.m[id].best = minf(float(S.m[id].get("best", 9.0)), maxf(float(M.gap), 0.0))
	if ok and str(S.get("sel", "")) == id:
		S.sel = next_id()
	var rec := {"what": id, "ok": ok, "at": int(Time.get_unix_time_from_system()), "fines": fines.size(), "mistakes": mist.size(), "secs": int(M.t)}
	S.log.append(rec)
	if S.log.size() > 200:
		S.log = S.log.slice(-200)
	save()
	record.emit(rec)
	M = {}
	result.emit(id, "Mission %d · %s — %s" % [int(m.n), str(m.title), "Passed" if ok else "Not passed yet"], lines, ok)

# ---------------------------------------------------------------- M6: the mall car park (mission 8)
func _lot_park(dt: float) -> void:
	var ml: Mall = d.world.mall if d.world else null
	if ml == null:
		return
	var sim := d.sim
	var pk: Dictionary = M.pk
	var par: bool = leg().get("park", "") == "parallel"
	var PW: Dictionary = DATA.get("watch", {}).get("park", {})
	var c: Dictionary = ml.par_check(sim.x, sim.y, sim.a) if par else ml.bay_check(sim.x, sim.y, sim.a)
	if not bool(pk.near) and float(c.dist) < float(PW.get("near", 14)):
		pk.near = true; pk.moves = 1 if absf(sim.v) > 0.3 else 0; pk.dir = int(signf(sim.v))
	if absf(sim.v) > 0.3:
		var sg := int(signf(sim.v))
		if sg != int(pk.dir):
			pk.dir = sg
			if bool(pk.near):
				pk.moves = int(pk.moves) + 1
	pk.still = (float(pk.still) + dt) if absf(sim.v) < 0.15 else 0.0
	if sim.sel != "P":
		pk.judged = false
		return
	if bool(pk.judged) or float(pk.still) < 0.5:
		return
	pk.judged = true
	if float(c.dist) > 8.0:
		note.emit("hint", "Not there yet", "Park in the marked space (yellow), then select P.")
		return
	var mv := int(pk.moves)
	var mx := _max_moves()
	var why := ""
	if par:
		if not bool(c.inside):
			why = "Not fully in the gap between the two cars."
		elif bool(c.on_kerb):
			why = "A wheel is on the kerb."
		elif float(c.gap) > 0.5:
			why = "%.1f m from the kerb: get within 0.5 m." % float(c.gap)
		elif float(c.ang) > float(PW.get("maxAng", 6)):
			why = "Straighten up: %.0f° off the kerb." % float(c.ang)
	else:
		if float(c.ang) > 90.0:
			why = "Nose-in, please: drive in forwards."
		elif not bool(c.inside):
			why = "Not inside the bay lines."
		elif float(c.ang) > float(PW.get("maxAng", 6)):
			why = "Straighten up: %.0f° off the bay." % float(c.ang)
	if why == "" and mv > mx:
		why = "%d moves (at most %d). Drive out and try again with fewer corrections." % [mv, mx]
	if why != "":
		note.emit("hint", "Try again", why + " Drive out a little and park again.")
		pk.near = false; pk.moves = 0
		return
	var line := ("✓ Parallel: %.2f m from the kerb, %.0f°, %d move%s." % [maxf(float(c.gap), 0.0), float(c.ang), mv, "" if mv == 1 else "s"]) if par else ("✓ Nose-in: %.2f m off centre, %.0f°, %d move%s." % [float(c.off), float(c.ang), mv, "" if mv == 1 else "s"])
	M.parks.append(line)
	note.emit("good", "Parked ✓", line.trim_prefix("✓ "))
	_next_leg()

# ---------------------------------------------------------------- the courtyard lesson: smooth start + stop at a line
func _lesson(dt: float) -> void:
	var sim := d.sim
	var q := local(sim.x, sim.y)
	var LX := float(LS.lx)
	var south := absf(G.wrapA(sim.a - PI)) < 0.35
	if phase == "lesson_wait":
		if absf(q.x - LX) < 2.2 and absf(q.y - float(LS.boxY)) < 2.8 and absf(sim.v) < 0.15 and south and sim.engine:
			phase = "lesson_run"
			L = {"acc": 0.0, "max_acc": 0.0, "hard": false, "vmax": 0.0, "v0": sim.v, "dist": 0.0, "still": 0.0}
			note.emit("hint", "Smooth start and stop", "Move off gently, reach about 15 km/h, then stop with your front bumper ON the line. No hard braking.")
		return
	var a := (sim.v - float(L.v0)) / maxf(dt, 1e-4)
	L.v0 = sim.v
	L.acc = lerpf(float(L.acc), a, 1.0 - exp(-dt / 0.15))
	if sim.v < 4.0 and float(L.dist) < 15.0:
		L.max_acc = maxf(float(L.max_acc), float(L.acc))
	if float(L.acc) < -float(LS.hardDec) or sim.hard_brake_vib:
		L.hard = true
	L.vmax = maxf(float(L.vmax), sim.v)
	L.dist = float(L.dist) + absf(sim.v) * dt
	if absf(q.x - LX) > float(LS.laneHw) + 0.6 or q.y < float(LS.lineY) - 9.0 or sim.v < -0.3:
		phase = "lesson_wait"
		note.emit("mistake", "Out of the lane", "Stay between the cones and keep going forwards. Drive back into the start box and try again.")
		return
	L.still = (float(L.still) + dt) if absf(sim.v) < 0.1 else 0.0
	if float(L.dist) > 8.0 and float(L.still) > 0.6:
		_lesson_end(q)

## where the front bumper is past (+) or short of (−) the stop line, in metres
func bumper_over(q: Vector2, a: float) -> float:
	var front := q + G.F(a) * 2.3
	return float(LS.lineY) - front.y

func _lesson_end(q: Vector2) -> void:
	var over := bumper_over(q, d.sim.a)
	var smooth := float(L.max_acc) <= float(LS.smoothAcc)
	var fast_enough := float(L.vmax) * 3.6 >= float(LS.minKmh)
	var on_line := absf(over) <= float(LS.lineOk)
	var ok := smooth and not bool(L.hard) and fast_enough and on_line
	var lines: Array = []
	lines.append(("✓ Smooth start." if smooth else "✗ Too quick off the mark: press the gas gently at first."))
	lines.append(("✓ Gentle stop." if not bool(L.hard) else "✗ Hard braking: brake earlier and softer."))
	if not fast_enough:
		lines.append("✗ Too slow: reach about 15 km/h before you brake.")
	if on_line:
		lines.append("✓ Bumper on the line (%s%.1f m)." % ["+" if over >= 0 else "−", absf(over)])
	else:
		lines.append("✗ %.1f m %s the line." % [absf(over), "past" if over > 0 else "short of"])
	if ok:
		M.lesson = {"over": over}
		result.emit("lesson", "Courtyard lesson · Passed", lines, true)
		_next_leg()
	else:
		lines.append("Drive back into the start box and try again.")
		phase = "lesson_wait"
		result.emit("lesson", "Courtyard lesson · Try again", lines, false)

# ---------------------------------------------------------------- the learner record (study desk)
func record_text() -> String:
	var t := "LEARNER RECORD\n"
	var act := 0
	for m in missions():
		if int(m.act) != act:
			act = int(m.act)
			t += "\nAct %s · %s\n" % [_roman(act), act_title(act)]
		var s: Dictionary = S.m.get(m.id, {})
		var st := "passed" if bool(s.get("pass", false)) else ("tries %d" % int(s.get("tries", 0)) if int(s.get("tries", 0)) > 0 else "not yet")
		if bool(s.get("pass", false)) and s.has("best"):
			st += " (%.1f m from the kerb)" % float(s.best)
		t += "Mission %d · %s: %s\n" % [int(m.n), str(m.title), st]
	t += "\nSavings: SAR %d\n" % int(S.get("savings", 0))
	var nf := 0
	for r in S.log:
		nf += int(r.get("fines", 0))
	t += "Fines on missions: %d\n" % nf
	if arena:
		t += arena.summary()
	t += "\nMore acts arrive with the next updates."
	return t
