extends RefCounted
class_name Story
## M3 — the first playable slice of the campaign (plan: guest room → reception → key → garage → courtyard lesson →
## mission 4 "Errand to Al-Habib Press" → back → record). Pure game logic (no drawing), so the headless tests drive it.
## Progress lives in the career save (G.career().story); the result of each lesson / mission also goes to the learner
## record online as a drive (mode "lesson1-pass", "m4-pass", "m4-retry": no new server fields needed).
##
## Steps (S.step): wake → reception (walk to the desk) → car (key in your pocket) → lesson → m4 → done
## Phases while driving: lesson_wait → lesson_run · m4_out → m4_shop → m4_back

signal note(kind: String, title: String, text: String)     # a card at the side (kind: hint / good / mistake)
signal brief(id: String, title: String, text: String, button: String)   # a briefing with a start button
signal result(id: String, title: String, lines: Array, ok: bool)       # the feedback card at the end
signal record(rec: Dictionary)                              # one learner-record entry (game uploads it)
signal home()                                               # parked in your bay with P: the key goes back

const REWARD_M4 := 150
const LX := 90.0              # courtyard lesson lane (palace local x)
const BOX_Y := -55.5          # start box centre (ly), facing south
const LINE_Y := -96.0         # stop line (ly)
const LANE_HW := 3.6          # cones: half width of the lane
const SMOOTH_ACC := 2.8       # m/s² — a gentle start stays under this
const HARD_DEC := 6.0         # m/s² — harder than this is a hard stop
const LINE_OK := 0.75         # m — front bumper this close to the line

var d: Drive
var P: Palace
var PR: Press
var S: Dictionary             # the saved story (career)
var phase := ""
var route_to := Callable()    # (target: Dictionary, label: String) -> void   — the game draws the GPS
var route_off := Callable()   # () -> void
var L := {}                   # the lesson run
var M := {}                   # the mission run
var _stop_t := 0.0
var _said := ""
var left_bay := true          # home (bay + P) counts only after the car has been out of its bay on this drive

func _init(drive: Drive, palace: Palace, press: Press) -> void:
	d = drive; P = palace; PR = press
	var c: Dictionary = G.career()
	if not c.has("story"):
		c.story = {"step": "wake", "lesson1": {"pass": false, "tries": 0}, "m4": {"pass": false, "tries": 0, "paid": false}, "savings": 0, "log": []}
	S = c.story

func save() -> void:
	G.save_career()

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

func objective() -> String:
	match S.step:
		"wake": return "Go to the reception (the building with the gold dome)."
		"reception": return "Go to the reception desk."
		"car": return "Your car is in bay 1 at the learner garage (south of the drive). Get in."
		"lesson":
			if phase == "lesson_run":
				return "Move off gently, then stop with your front bumper on the line."
			return "Drive into the courtyard arena and stop in the start box."
		"m4":
			match phase:
				"m4_out": return "Drive to Al-Habib Press and park at the kerb in a marked bay."
				"m4_shop": return "Your order is being printed…"
				"m4_back": return "Drive back to the palace (no GPS) and park in bay 1."
			return "Mission 4: Errand to Al-Habib Press — start it from the card or the reception desk."
		"done":
			return "Well done today. Your record is on the study desk in your room."
	return ""

# ---------------------------------------------------------------- walking events
## the reception desk: what the receptionist tells you now
func desk() -> Dictionary:
	match S.step:
		"wake", "reception":
			S.step = "car"; save()
			return {"title": "Reception · Welcome, guest",
				"text": "Welcome to Qasr Hisan al-Mamu. Here is the key to your learner car: it stands in bay 1 at the learner garage, south of the drive.\n\nToday: (1) a short courtyard lesson — smooth start and stop at a line; (2) an errand to Al-Habib Press in the city.",
				"key": true}
		"car", "lesson":
			return {"title": "Reception", "text": "Your car is in bay 1. Drive into the courtyard arena (the gate at the end of the garage apron) and stop in the start box."}
		"m4":
			return {"title": "Reception · Mission 4", "text": brief_text(), "start": "m4"}
		_:
			return {"title": "Reception", "text": "No errands left for today. Rest, or practise in the courtyard. More missions come soon."}

func brief_text() -> String:
	return "Errand to Al-Habib Press.\n\nDrive to Al-Habib Digital Printing Press on Mohammed Shalhoub Street and park at the kerb in one of the marked bays in front of the shop — within 0.5 m of the kerb, straight. Red-and-white kerbs mean no parking. Put the car in P to collect the order.\n\nOn the way back the GPS stays off: find your own way to the palace and park in bay 1.\n\nTo pass: no fine on the whole errand. Reward SAR %d (first pass)." % REWARD_M4

## you sat down in the car: what happens on this drive
func seated() -> void:
	_stop_t = 0.0; _said = ""
	left_bay = not bay_rect().grow(0.5).has_point(Vector2(d.sim.x, d.sim.y))
	match S.step:
		"car", "lesson":
			S.step = "lesson"; save()
			phase = "lesson_wait"
			note.emit("hint", "Courtyard lesson", "Belt on, start the engine, then drive into the arena: the gate is at the end of the garage apron.")
		"m4":
			if phase == "":
				brief.emit("m4", "Mission 4 · Errand to Al-Habib Press", brief_text(), "Start the errand")
		_:
			phase = ""

func start_m4() -> void:
	S.step = "m4"
	phase = "m4_out"
	M = {"f0": d.rules.RUN.fines.size(), "m0": d.rules.RUN.mistakes.size(), "gap": -1.0, "illegal": 0, "t": 0.0, "shop_t": 0.0}
	S.m4.tries = int(S.m4.tries) + 1; save()
	if route_to.is_valid():
		route_to.call(press_target(), "Al-Habib Press")
	note.emit("hint", "Errand to Al-Habib Press", "Follow the GPS. Park in a marked bay at the kerb, then select P.")

func press_target() -> Dictionary:
	return {"e": PR.e, "dir": PR.dir, "s": PR.at + 4.0 * PR.dir}

# ---------------------------------------------------------------- every frame while driving
func tick(dt: float) -> void:
	var sim := d.sim
	var stopped := absf(sim.v) < 0.15
	_stop_t = (_stop_t + dt) if stopped else 0.0
	if not stopped:
		_said = ""
	match phase:
		"lesson_wait", "lesson_run":
			_lesson(dt)
		"m4_out":
			M.t += dt
			if stopped and sim.sel == "P" and _said == "":
				_park_try()
		"m4_shop":
			M.shop_t += dt
			if M.shop_t > 4.0:
				phase = "m4_back"
				if route_off.is_valid():
					route_off.call()
				note.emit("good", "Order collected ✓", "Now drive back to the palace. No GPS this time — find your own way, then park in bay 1.")
		"m4_back":
			M.t += dt
	# home: parked in your bay with P (ends the drive; the mission ends there too)
	if not left_bay and not bay_rect().grow(3.0).has_point(Vector2(sim.x, sim.y)):
		left_bay = true
	if left_bay and stopped and sim.sel == "P" and in_bay() and _stop_t > 0.5 and _said != "home":
		_said = "home"
		if phase == "m4_back":
			_finish_m4()
		elif phase in ["m4_out", "m4_shop"]:
			phase = ""
			note.emit("mistake", "Errand not finished", "You came home before collecting the order. Start it again from the reception desk.")
		elif phase.begins_with("lesson"):
			phase = ""
		home.emit()

func _park_try() -> void:
	var pc := PR.parking_check(d.sim.x, d.sim.y, d.sim.a)
	if not pc.on or absf(float(pc.s) - PR.at) > 40.0:
		return   # stopped somewhere else (the game's own rules handle traffic)
	_said = "park"
	if bool(pc.red):
		M.illegal += 1
		note.emit("mistake", "No parking here", "Red-and-white kerb: parking is not allowed. Use the marked bays in front of the shop.")
	elif not bool(pc.legal):
		note.emit("hint", "Not in a bay", "Park inside one of the marked bays at the kerb, in front of the shop.")
	elif float(pc.gap) > 0.5:
		note.emit("hint", "Closer to the kerb", "You are %.1f m from the kerb. Get within 0.5 m (straight, parallel)." % float(pc.gap))
	elif float(pc.ang) > 0.2:
		note.emit("hint", "Straighten up", "Park parallel to the kerb.")
	else:
		M.gap = float(pc.gap)
		phase = "m4_shop"; M.shop_t = 0.0
		note.emit("good", "Parked ✓  %.1f m from the kerb" % maxf(float(pc.gap), 0.0), "Legal bay. Your order is being printed…")

func _finish_m4() -> void:
	var fines: Array = d.rules.RUN.fines.slice(int(M.f0))
	var mist: Array = d.rules.RUN.mistakes.slice(int(M.m0))
	var ok := fines.is_empty()
	phase = ""
	var lines: Array = []
	if ok:
		lines.append("✓ Parked legally, %.1f m from the kerb." % maxf(float(M.gap), 0.0))
		lines.append("✓ No fine on the whole errand.")
		if mist.is_empty():
			lines.append("✓ No mistakes either. Excellent.")
		else:
			lines.append("To improve: %s (%d mistake%s)." % [str(mist[0].get("en", "a mistake")), mist.size(), "" if mist.size() == 1 else "s"])
		if int(M.illegal) > 0:
			lines.append("To improve: you first stopped on a red-and-white kerb. Look for the marked bays.")
		if not bool(S.m4.paid):
			S.m4.paid = true; S.savings = int(S.savings) + REWARD_M4
			lines.append("Reward: SAR %d added to your savings." % REWARD_M4)
	else:
		lines.append("✗ Fine: %s." % str(fines[0].get("en", "a fine")))
		lines.append("Try again: start the errand from the reception desk. No penalty for a retry.")
	var first := not bool(S.m4["pass"])
	S.m4["pass"] = bool(S.m4["pass"]) or ok
	if ok and first:
		S.step = "done"
	if ok:
		S.m4.best_gap = minf(float(S.m4.get("best_gap", 9.0)), maxf(float(M.gap), 0.0))
	var rec := {"what": "m4", "ok": ok, "at": int(Time.get_unix_time_from_system()), "fines": fines.size(), "mistakes": mist.size(), "gap": snappedf(maxf(float(M.gap), 0.0), 0.01), "secs": int(M.t)}
	S.log.append(rec); save()
	record.emit(rec)
	result.emit("m4", "Mission 4 · " + ("Passed" if ok else "Not passed yet"), lines, ok)

# ---------------------------------------------------------------- the courtyard lesson: smooth start + stop at a line
func _lesson(dt: float) -> void:
	var sim := d.sim
	var q := local(sim.x, sim.y)
	var south := absf(G.wrapA(sim.a - PI)) < 0.35
	if phase == "lesson_wait":
		if absf(q.x - LX) < 2.2 and absf(q.y - BOX_Y) < 2.8 and absf(sim.v) < 0.15 and south and sim.engine:
			phase = "lesson_run"
			L = {"acc": 0.0, "max_acc": 0.0, "hard": false, "vmax": 0.0, "v0": sim.v, "dist": 0.0, "still": 0.0, "out": false}
			S.lesson1.tries = int(S.lesson1.tries) + 1; save()
			note.emit("hint", "Lesson 1 · Smooth start and stop", "Move off gently, reach about 15 km/h, then stop with your front bumper ON the line. No hard braking.")
		return
	# running
	var a := (sim.v - float(L.v0)) / maxf(dt, 1e-4)
	L.v0 = sim.v
	L.acc = lerpf(float(L.acc), a, 1.0 - exp(-dt / 0.15))
	if sim.v < 4.0 and float(L.dist) < 15.0:
		L.max_acc = maxf(float(L.max_acc), float(L.acc))
	if float(L.acc) < -HARD_DEC or sim.hard_brake_vib:
		L.hard = true
	L.vmax = maxf(float(L.vmax), sim.v)
	L.dist = float(L.dist) + absf(sim.v) * dt
	if absf(q.x - LX) > LANE_HW + 0.6 or q.y < LINE_Y - 9.0 or sim.v < -0.3:
		phase = "lesson_wait"
		note.emit("mistake", "Out of the lane", "Stay between the cones and keep going forwards. Drive back into the start box and try again.")
		return
	L.still = (float(L.still) + dt) if absf(sim.v) < 0.1 else 0.0
	if float(L.dist) > 8.0 and float(L.still) > 0.6:
		_lesson_end(q)

## where the front bumper is past (+) or short of (−) the stop line, in metres
func bumper_over(q: Vector2, a: float) -> float:
	var front := q + G.F(a) * 2.3
	return LINE_Y - front.y

func _lesson_end(q: Vector2) -> void:
	var over := bumper_over(q, d.sim.a)
	var smooth := float(L.max_acc) <= SMOOTH_ACC
	var fast_enough := float(L.vmax) * 3.6 >= 11.0
	var on_line := absf(over) <= LINE_OK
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
	phase = ""
	var first := not bool(S.lesson1["pass"])
	if ok:
		S.lesson1["pass"] = true
		S.lesson1.best = minf(float(S.lesson1.get("best", 9.0)), absf(over))
	else:
		lines.append("Drive back into the start box and try again.")
		phase = "lesson_wait"
	var rec := {"what": "lesson1", "ok": ok, "at": int(Time.get_unix_time_from_system()), "over": snappedf(over, 0.01)}
	S.log.append(rec); save()
	if ok:
		record.emit(rec)
	result.emit("lesson1", "Lesson 1 · " + ("Passed" if ok else "Try again"), lines, ok)
	if ok and first:
		S.step = "m4"; save()
		brief.emit("m4", "Mission 4 · Errand to Al-Habib Press", brief_text(), "Start the errand")

# ---------------------------------------------------------------- the learner record (study desk)
func record_text() -> String:
	var t := "LEARNER RECORD\n\n"
	t += "Lesson 1 · Smooth start and stop: %s\n" % (("passed (best %.1f m from the line)" % float(S.lesson1.get("best", 0.0))) if S.lesson1["pass"] else ("tries %d" % int(S.lesson1.tries) if int(S.lesson1.tries) > 0 else "not yet"))
	t += "Mission 4 · Errand to Al-Habib Press: %s\n" % (("passed (%.1f m from the kerb)" % float(S.m4.get("best_gap", 0.0))) if S.m4["pass"] else ("tries %d" % int(S.m4.tries) if int(S.m4.tries) > 0 else "not yet"))
	t += "\nSavings: SAR %d\n" % int(S.savings)
	var nf := 0
	for r in S.log:
		nf += int(r.get("fines", 0))
	t += "Fines on lessons and missions: %d\n" % nf
	t += "\nMore lessons and missions arrive with the next updates."
	return t
