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
var arena: Arena:            # M5: the courtyard arena (optional practice; its test opens missions that need it)
	set(v):
		arena = v
		if v and not v.result.is_connected(_arena_done):
			v.result.connect(_arena_done)   # M7: relief lessons and the key-holding lesson are courtyard exercises
var in_car := false           # chat #06: you sit in your car (the objective says "tap Missions", not "walk to your car")
var live := false             # M7: the game is in the story (fines, km and habits go into the learner record)
var _rconn: Rules = null      # the rules whose fines we log (a new car = new rules)
var _dconn: Drive = null
var _hb_t := -99.0            # last hard brake counted
var _acc := 0.0
var _v0 := 0.0
var watch: MissionWatch       # M6: what a mission watches (gap, signals, the slow driver, people crossing, parking)
var _conn: Drive = null       # the car whose bumps we count (mall parking: no touch)
var set_time := Callable()   # M8: (t: String) -> void — the game shows another time of day ("" = back to the player's own)
var time_now := ""           # M8: the time a mission set ("" = none)
var brief_info := {}          # #17: the last briefing's parts (task, reward, traffic, gps, quote) for the card
var last_res := {}            # #17: the last result's numbers (fines, mistakes, secs, paid, quote) for the card

## M8: every card goes through here — a `quiet` mission (14 "On Your Own") shows no hints
func _say(kind: String, title: String, text: String) -> void:
	if kind == "hint" and not M.is_empty() and bool(mission(str(M.get("id", ""))).get("quiet", false)):
		return
	note.emit(kind, title, text)

## M8: a mission's time of day (Night Drive: dusk, then night); "" = back to the player's setting
## M11: a mentor line as card text ("" if the code has no line)
func mentor(code: String) -> String:
	var l := str(DATA.get("mentor", {}).get(code, ""))
	return "" if l == "" else "Mamu: “%s”" % l

## the line once in the whole story (then ""): S.said remembers
func mentor_once(code: String) -> String:
	if not S.has("said"):
		S.said = {}
	if S.said.has(code):
		return ""
	S.said[code] = true
	return mentor(code)

func time_to(t: String) -> void:
	if t == time_now:
		return
	time_now = t
	if set_time.is_valid():
		set_time.call(t)

func _init(drive: Drive, palace: Palace, press: Press) -> void:
	d = drive; P = palace; PR = press
	DATA = G.data.get("missions", {})
	LS = DATA.get("lesson", {})
	var c: Dictionary = G.career()
	if not c.has("story"):
		c.story = {}
	S = c.story
	_migrate()
	_m7_init()
	watch = MissionWatch.new(self)
	watch.note.connect(func(k, t, x): _say(k, t, x))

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
## M9: needs may be a list ("arena_test", "practice"); lock_why() says what is still missing
func unlocked(id: String) -> bool:
	for m in missions():
		if m.id == id:
			return done(id) or _needs_missing(m).is_empty()
		if not done(m.id):
			return false
	return false

func _needs(m: Dictionary) -> Array:
	var n = m.get("needs", [])
	return n if n is Array else ([n] if str(n) != "" else [])

func _needs_missing(m: Dictionary) -> Array:
	var out: Array = []
	for n in _needs(m):
		if str(n) == "arena_test" and not (arena != null and arena.test_passed()):
			out.append("the courtyard test")
		elif str(n) == "practice" and not practice_ok():
			out.append(practice_short())
	return out

## why a mission is locked ("" = it isn't, or the one before is not passed yet)
func lock_why(id: String) -> String:
	for m in missions():
		if m.id == id:
			if done(id):
				return ""
			return "needs " + " + ".join(_needs_missing(m)) if not _needs_missing(m).is_empty() else ""
		if not done(m.id):
			return ""
	return ""

func next_id() -> String:
	for m in missions():
		if not done(m.id):
			return m.id
	return ""

# ---------------------------------------------------------------- the palace places
## your learner bay: bay 1 in front of the first garage door; First Hour (owner): the car stands NOSE OUT (facing
## south, towards the apron), so you drive away in D — no reversing out on your first go
func bay_rect() -> Rect2:
	return P.LR(Rect2(22.0, -34.0, 6.0, 5.6))

func bay_pose() -> Dictionary:
	var c := bay_rect().get_center()
	return {"x": c.x, "y": c.y + 0.2, "a": PI}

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
		return "Go to the reception to get your car key — follow the gold arrow."
	if arena and arena.busy() and phase in ["", "brief"]:
		return arena.objective()
	if phase in ["", "brief"] and held():
		return "City key held: pass the courtyard lesson \"%s\" — tap here to start it, then follow the gold arrow." % _ex_title(hold_lesson())
	if phase in ["", "brief"] and not (S.get("relief", {}) as Dictionary).is_empty():
		return "Fine Relief lesson: \"%s\" in the courtyard — tap here to start it, then follow the gold arrow." % _ex_title(str(S.relief.ex))
	var lg := leg()
	match phase:
		"lesson_wait": return "Drive into the courtyard arena and stop in the green START zone (follow the gold arrow)."
		"lesson_run": return "Move off gently, then stop in the STOP zone by the STOP board."
		"shop": return "Your order is being printed…"
		"lot_park":
			if lg.get("park", "") == "parallel":
				return "Park parallel in the gap at the planter kerb (yellow mark), then P. Moves: %d / %d" % [int(M.pk.moves), _max_moves()]
			return "Park nose-in in the bay with the yellow P, then P. Moves: %d / %d" % [int(M.pk.moves), _max_moves()]
		"go":
			# #17 (owner: "I'm in the middle of the city and a big 'park it, put it in P' hangs on my screen — let me get there
			# first"): the parking part shows only once you are close; on the way, just where to go
			if lg.get("park", "") == "kerb":
				if PR and Vector2(d.sim.x, d.sim.y).distance_to(Net.at_dir(PR.e, float(PR.at), int(PR.dir), 0.0)) < 120.0:
					return "Park at the kerb in a marked bay, then select P."
				return "Drive to Al-Habib Press." + ("" if lg.get("gps", true) else " No GPS: read the map.")
			if str(lg.to) == "lot":
				return "Drive to Al Basateen Mall and turn into its car park."
			if lg.get("gps", true):
				return "Follow the GPS."
			if str(lg.to) == "place":
				return "Find your own way to %s (no GPS — look at the map)." % str(_place(str(lg.place)).get("name", "the place"))
			return "Find your own way."
		"home":
			if P and P.plot.grow(10.0).has_point(Vector2(d.sim.x, d.sim.y)):
				return "Park in bay 1 at the learner garage, then select P."
			return "Drive back to the palace." + ("" if lg.get("gps", true) else " No GPS: read the map.")
		"brief": return "Read the briefing, then start the mission."
	var nx := str(S.get("sel", "")) if str(S.get("sel", "")) != "" else next_id()
	if nx == "":
		return "All missions so far are complete. Practise any mission again from the reception desk."
	var mm := mission(nx)
	if in_car and unlocked(nx) and not (str(mm.get("kind", "")) == "licence" or (bool(mm.get("theory", false)) and not theory_passed())):
		return "Next: Mission %d · %s — tap Missions to start it (or pick another)." % [int(mm.n), str(mm.title)]
	if not unlocked(nx) and lock_why(nx) != "":
		return "Mission %d %s. %s" % [int(mm.n), lock_why(nx), practice_text() if not practice_ok() else ""]
	if str(mm.get("kind", "")) == "licence" or (bool(mm.get("theory", false)) and not theory_passed()):
		return "Next: Mission %d · %s — at the reception desk (gold arrow)." % [int(mm.n), str(mm.title)]
	return "Next: Mission %d · %s — walk to your car in bay 1 (gold arrow) and sit in." % [int(mm.n), str(mm.title)]

# ---------------------------------------------------------------- walking events
## the reception desk: {title, text, key?, list: [[label, id]]}
## First Hour: besides title / text / list (kept for the record) the desk gives what the new reception screen shows:
## intro = the receptionist's few words, items = the mission cards [{id, n, title, skill, state: done|open|locked, sel}],
## keys_new = names of car keys handed over now (each gets a "Key acquired" pop-up)
func desk() -> Dictionary:
	if not bool(S.get("key", false)):
		S.key = true; S.sel = next_id(); save()
		var m1 := mission(next_id())
		return {"title": "Reception · Welcome, guest",
			"text": "Welcome to Qasr Hisan al-Mamu. Here is the key to your learner car: it stands in bay 1 at the learner garage, south of the drive.\n\nAct I · The Guest has four missions. Your first: The Invitation — a first drive inside the palace walls.",
			"intro": "Welcome to Qasr Hisan al-Mamu, guest. This is the key to your learner car — it is parked in bay 1, in front of the garage, ready to drive out.\n\nYour first lesson: Mission %d · %s. Walk to your car (follow the gold arrow), sit in, and I will brief you there." % [int(m1.n), str(m1.title)],
			"key": true, "list": desk_list(), "items": desk_items(), "keys_new": []}
	var keys_new: Array = fresh_keys().map(func(c): return _car_name(c))
	var news := ""
	for kn in keys_new:
		news += "New key earned: %s. Pick it up at the key board of the learner garage.\n\n" % kn
	if held():
		return {"title": "Reception · Your city key is held",
			"text": news + "Too many fines in a short time (%s). The palace paid them, but your city key stays here for now.\n\nPass the courtyard lesson \"%s\" — stop at the board just inside the arena gate — and the key is yours again. Courtyard practice is open as usual." % [str(S.hold.get("why", "")), _ex_title(hold_lesson())],
			"list": []}
	return {"title": "Reception · Act %s · %s" % [_roman(cur_act()), act_title(cur_act())], "text": news + desk_text(), "list": desk_list(),
		"intro": desk_intro(), "items": desk_items(), "keys_new": keys_new}

## the receptionist's words: what to do next, in one or two sentences
func desk_intro() -> String:
	var news := (str(S.lic.news) + "\n\n") if S.lic.has("news") else ""
	var hi := ""
	if not S.get("said", {}).has("a01"):
		hi = mentor_once("a01") + "\n" + mentor_once("a02") + "\n" + mentor_once("a03") + "\n\nAlready driving in Saudi? Tap \"Theory\" at the top any time: practise every topic, or take the real theory test right away.\n\n"
	return hi + news + _desk_intro()

func _desk_intro() -> String:
	var id := str(S.get("sel", "")) if str(S.get("sel", "")) != "" and unlocked(str(S.get("sel", ""))) else next_id()
	if theory_due() and id == str(_exam_mission().get("id", "")):
		return "Mission %d · %s starts with the theory test, here at the desk: %d questions. Tap the mission to begin." % [int(_exam_mission().n), str(_exam_mission().title), int(TD().get("n", 20))]
	var lm := _lic_mission()
	if not lm.is_empty() and id == str(lm.id):
		if licence_state() == "approved":
			return "Mamu has approved your licence. Tap Mission %d to collect it." % int(lm.n)
		if licence_state() == "applied":
			return "Your application is with Mamu. Tap Mission %d to see where it stands." % int(lm.n)
		return "The last step: apply for your licence. Tap Mission %d." % int(lm.n)
	if id == "":
		return "Every mission so far is passed — well done. Tap any mission to practise it again; it starts when you sit in your car."
	var m := mission(id)
	var t := "Next: Mission %d · %s. Your car waits in bay 1 — sit in to start." % [int(m.n), str(m.title)]
	if done(id):
		t = "Practising Mission %d · %s again. Your car waits in bay 1." % [int(m.n), str(m.title)]
	return t + " Tap another mission to change."

func desk_items() -> Array:
	var out: Array = []
	var cur := str(S.get("sel", "")) if str(S.get("sel", "")) != "" and unlocked(str(S.get("sel", ""))) else next_id()
	for m in missions():
		var st := "done" if done(m.id) else ("open" if unlocked(m.id) else "locked")
		var why := lock_why(m.id) if st == "locked" else ""
		if str(m.get("kind", "")) == "licence" and st == "open" and not done(m.id):
			why = licence_state_text()
		out.append({"id": m.id, "n": int(m.n), "act": int(m.act), "title": str(m.title), "skill": str(m.get("skill", "")), "state": st,
			"sel": str(m.id) == cur, "why": why, "best": int(S.m.get(m.id, {}).get("best", -1)) if S.m.has(m.id) else -1})
	return out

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
		var lw := lock_why(m.id)
		if lw != "":
			t += "\nMission %d %s first." % [int(m.n), lw]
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
	if phase in ["", "brief"] and held():
		phase = ""
		_say("mistake", "City key held", "Reception keeps your city key until you pass the courtyard lesson \"%s\". The courtyard is open." % _ex_title(hold_lesson()))
		return
	if phase in ["", "brief"]:
		var id := str(S.get("sel", "")) if str(S.get("sel", "")) != "" else next_id()
		if id == "" or not unlocked(id):
			phase = ""; return
		var m := mission(id)
		if str(m.get("kind", "")) == "licence":
			phase = ""
			_say("hint", "Your licence", "The application is made at the reception desk. Walk there and pick Mission %d." % int(m.n))
			return
		if bool(m.get("theory", false)) and not theory_passed():
			phase = ""
			_say("hint", "Theory test first", "Take the theory test at the reception desk (pick Mission %d there). The driving part starts after it." % int(m.n))
			return
		phase = "brief"
		var tail := ("\n\nReward: SAR %d (first pass)." % int(m.reward)) if not bool(S.m[id].get("paid", false)) else "\n\nPractice run (passed before)."
		if bool(m.get("traffic", false)) and d.traffic == null:
			tail += "\n\n⚠ Traffic is OFF in Settings: switch it on (Normal or Busy) to drive this mission."
		var mm := mentor("m%02d" % int(m.n))
		if mm != "":
			tail += "\n\n" + mm
		var m6 := mentor_once("a06")
		if m6 != "":
			tail += "\n" + m6
		# #17: the parts of the briefing for the new briefing card (main shows it laid out, no scrolling)
		var legs: Array = m.get("legs", [])
		brief_info = {"task": str(m.brief), "reward": 0 if bool(S.m[id].get("paid", false)) else int(m.reward),
			"traffic": bool(m.get("traffic", false)), "gps": legs.all(func(lg): return bool(lg.get("gps", true))),
			"legs": legs.size(), "out": legs.any(func(lg): return str(lg.get("to", "")) in ["place", "road", "lot"]), "quote": (mm + ("\n" + m6 if m6 != "" else "")).strip_edges(), "n": int(m.n), "title": str(m.title)}
		brief.emit(id, "Mission %d · %s" % [int(m.n), str(m.title)], str(m.brief) + tail, "Start")

func start(id: String) -> void:
	var m := mission(id)
	if m.is_empty() or str(m.get("kind", "")) == "licence":
		return
	if bool(m.get("theory", false)) and not theory_passed():
		phase = ""
		return
	if held():
		phase = ""
		_say("mistake", "City key held", "Pass the courtyard lesson first: then the reception gives your city key back.")
		return
	if bool(m.get("traffic", false)) and d.traffic == null:
		phase = ""
		_say("mistake", "Traffic is off", "This mission is about driving in traffic. Switch Traffic on in Settings, then start it again.")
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
	if m.has("time"):
		time_to(str(m.time))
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
	if lg.has("time"):
		time_to(str(lg.time))
		if str(lg.time) == "night":
			_say("hint", "The sun has set", "It is dark now. Headlights on; high beam only on dark roads with nobody coming towards you or close in front.")
	match str(lg.to):
		"lesson":
			phase = "lesson_wait"
			_say("hint", "Courtyard lesson", "Drive into the arena (gate at the end of the garage apron) and stop anywhere in the green START zone, facing along the cones.")
		"bay":
			phase = "home"
			if gps and route_to.is_valid():
				var pl := _place("palace")
				if not pl.is_empty():
					route_to.call(pl.t, "Qasr Hisan al-Mamu")
			elif route_off.is_valid():
				route_off.call()
			if int(M.leg) > 0:
				# #17: the parking detail comes when you are there (the objective line switches at the palace walls)
				var there := P != null and P.plot.grow(10.0).has_point(Vector2(d.sim.x, d.sim.y))
				_say("hint", "Back to the palace", ("Park in bay 1 at the learner garage and select P." if there else "Drive back to the palace — the GPS shows the way." if gps else "Drive back to the palace. No GPS this time: find your own way."))
		"lot":
			var ml: Mall = d.world.mall if d.world else null
			M.pk = {"moves": 0, "dir": 0, "near": false, "touch": 0, "judged": false, "still": 0.0}
			if ml and ml.in_lot(d.sim.x, d.sim.y):
				phase = "lot_park"
				_say("hint", "Parallel parking", "Now the gap between the two cars at the planter kerb (yellow mark). Drive past it, then reverse in. At most %d moves." % _max_moves() if lg.get("park", "") == "parallel" else "Park nose-in in the bay with the yellow P.")
			else:
				phase = "go"
				if ml and gps and route_to.is_valid():
					route_to.call(ml.entry_target(), "Al Basateen Mall")
		_:
			phase = "go"
			var t := target_of(lg)
			if gps and route_to.is_valid() and not t.is_empty():
				route_to.call(t, str(lg.get("label", _place(str(lg.get("place", ""))).get("name", "Destination"))))
			elif not gps and route_off.is_valid():
				route_off.call()   # M8: no GPS on this leg — the last leg's route must not stay on screen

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
		var rt := Route.new(d.net)
		return uturn_safe(rt, rt.spot({"from": lg.from, "to": lg.to_node, "at": lg.at}))
	return {}

## #21 owner: "the finish goal is farther than the U-turn back to the palace — touching the green goal I miss the U-turn".
## A road goal sits just BEFORE the first U-turn opening it would have passed (the way home turns round there), so
## reaching the goal never makes you overshoot the turn-round.
func uturn_safe(rt: Route, t: Dictionary) -> Dictionary:
	if t.is_empty() or int(t.e.get("oneway", 0)) != 0:
		return t
	var dr := int(t.dir); var s0 := float(t.s)
	var best := INF; var best_k := INF
	for u in rt.uturns(t.e):
		var back := (s0 - float(u)) * dr   # > 0: the opening comes before the goal
		if back > -12.0 and back < 220.0 and float(u) * dr < best_k:   # the first one you reach
			best = float(u); best_k = float(u) * dr
	if best == INF:
		return t
	var q := t.duplicate()
	q.s = clampf(best - dr * 22.0, 2.0, float(t.e.len) - 2.0)
	return q

func press_target() -> Dictionary:
	return {"e": PR.e, "dir": PR.dir, "s": PR.at + 4.0 * PR.dir}

# ---------------------------------------------------------------- every frame while driving
func tick(dt: float) -> void:
	_track(dt)
	var sim := d.sim
	var stopped := absf(sim.v) < 0.15
	_stop_t = (_stop_t + dt) if stopped else 0.0
	if not stopped:
		_said = ""
	if not M.is_empty() and phase not in ["", "brief"]:
		M.t = float(M.t) + dt
		if absf(sim.v) > 0.6 and not bool(d.rules.C.get("belt", false)) and mission(M.id).get("beltFirst", false) and not bool(M.belt_bad):
			M.belt_bad = true
			_say("mistake", "Seat belt!", "The belt goes on BEFORE the car moves.")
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
					_say("hint", "In the car park", "Follow the arrows. Park nose-in in the bay with the yellow P (in front of the mall), then P. At most %d moves." % _max_moves())
			elif lg.get("park", "") == "kerb":
				if stopped and sim.sel == "P" and _said == "":
					_park_try()
			else:
				var t := target_of(lg)
				var pass_by: bool = lg.get("pass", false)
				if not t.is_empty() and ((stopped and _stop_t > 0.3) or pass_by):
					var tp := Net.at_dir(t.e, float(t.s), int(t.dir), float(t.e.off))
					if tp.distance_to(Vector2(sim.x, sim.y)) < 25.0:
						var legs_all: Array = mission(M.id).get("legs", [])
						var nxl: Dictionary = legs_all[int(M.leg) + 1] if int(M.leg) + 1 < legs_all.size() else {}
						var then := "Now back to the palace."
						if str(nxl.get("to", "")) == "place":
							then = "Next: %s." % str(_place(str(nxl.place)).get("name", "the next place"))
						elif str(nxl.get("to", "")) == "road":
							then = "On to the next point."
						_say("good", "%s ✓" % ("Checkpoint" if pass_by else "Arrived"), "Well done. " + then)
						_next_leg()
		"shop":
			M.shop_t = float(M.shop_t) + dt
			if float(M.shop_t) > 4.0:
				_say("good", "Order collected ✓", "Now drive back to the palace.")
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
			_say("mistake", "Mission not finished", "You came home before the end. Start it again any time — no penalty.")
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
		_say("mistake", "No parking here", "Red-and-white kerb: parking is not allowed. Use the marked bays in front of the shop.")
	elif not bool(pc.legal):
		_say("hint", "Not in a bay", "Park inside one of the marked bays at the kerb, in front of the shop.")
	elif float(pc.gap) > 0.5:
		_say("hint", "Closer to the kerb", "You are %.1f m from the kerb. Get within 0.5 m (straight, parallel)." % float(pc.gap))
	elif float(pc.ang) > 0.2:
		_say("hint", "Straighten up", "Park parallel to the kerb.")
	else:
		M.gap = float(pc.gap)
		phase = "shop"; M.shop_t = 0.0
		_say("good", "Parked ✓  %.1f m from the kerb" % maxf(float(pc.gap), 0.0), "Legal bay. Your order is being printed…")

func _finish() -> void:
	var id: String = M.id
	var m := mission(id)
	var fines: Array = d.rules.RUN.fines.slice(int(M.f0))
	var mist: Array = d.rules.RUN.mistakes.slice(int(M.m0))
	var fail_m: Array = m.get("failMistakes", [])
	var bad_m: Array = mist.filter(func(x): return str(x.get("key", "")) in fail_m)
	var wf := watch.finish()
	watch.stop()
	var max_m := int(m.get("maxMistakes", -1))
	var too_many: bool = max_m >= 0 and mist.size() > max_m
	var ok: bool = fines.is_empty() and bad_m.is_empty() and not bool(M.belt_bad) and bool(wf.ok) and int(M.touch) == 0 and not too_many
	phase = ""
	var lines: Array = []
	if too_many:
		lines.append("✗ %d mistakes (at most %d allowed): %s." % [mist.size(), max_m, ", ".join(mist.slice(0, 3).map(func(x): return str(x.get("en", "?"))))])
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
	var mres := mentor("f02" if ok and mist.is_empty() else ("f01" if ok else ("f04" if int(S.m[id].get("tries", 0)) >= 3 and not done(id) else "f03")))
	if mres != "":
		lines.append(mres)
	if ok and not done(id):
		S.m[id].at = int(Time.get_unix_time_from_system())
	last_res = {"ok": ok, "fines": fines.size(), "mistakes": mist.size(), "secs": int(M.t), "quote": mres,
		"paid": int(m.reward) if (ok and lines.any(func(x): return str(x).begins_with("Reward:"))) else 0, "n": int(m.n), "title": str(m.title)}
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
	if ok:
		for k in fresh_keys():
			_say("good", "New key: %s ✓" % _car_name(k), "You earned it. Pick it up at the key board of the learner garage.")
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
		_say("hint", "Not there yet", "Park in the marked space (yellow), then select P.")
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
		_say("hint", "Try again", why + " Drive out a little and park again.")
		pk.near = false; pk.moves = 0
		return
	var line := ("✓ Parallel: %.2f m from the kerb, %.0f°, %d move%s." % [maxf(float(c.gap), 0.0), float(c.ang), mv, "" if mv == 1 else "s"]) if par else ("✓ Nose-in: %.2f m off centre, %.0f°, %d move%s." % [float(c.off), float(c.ang), mv, "" if mv == 1 else "s"])
	M.parks.append(line)
	_say("good", "Parked ✓", line.trim_prefix("✓ "))
	_next_leg()

# ---------------------------------------------------------------- the courtyard lesson: smooth start + stop at a line
func _lesson(dt: float) -> void:
	var sim := d.sim
	var q := local(sim.x, sim.y)
	var LX := float(LS.lx)
	var south := absf(G.wrapA(sim.a - PI)) < 0.5
	if phase == "lesson_wait":
		var zn := float(LS.get("zoneN", float(LS.boxY) + 2.8)); var zs := float(LS.get("zoneS", float(LS.boxY) - 2.8))
		if absf(q.x - LX) < float(LS.laneHw) and q.y < zn and q.y > zs and absf(sim.v) < 0.15 and south and sim.engine:
			phase = "lesson_run"
			L = {"acc": 0.0, "max_acc": 0.0, "hard": false, "vmax": 0.0, "v0": sim.v, "dist": 0.0, "still": 0.0}
			_say("hint", "Smooth start and stop", "Move off gently, then stop with your front bumper inside the STOP zone — between the two white lines, next to the STOP board.")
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
		_say("mistake", "Out of the lane", "Stay between the cones and keep going forwards. Drive back into the start box and try again.")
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
	var ok := smooth and fast_enough and on_line   # First Hour: hard braking is a tip, never a fail
	var lines: Array = []
	lines.append(("✓ Gentle start." if smooth else "✗ Too quick off the mark: press the gas gently at first."))
	if not fast_enough:
		lines.append("✗ Too slow: get going a little (about 10–15 km/h) before you brake.")
	if on_line:
		lines.append("✓ Stopped in the STOP zone.")
	else:
		var miss := absf(over) - float(LS.lineOk)
		lines.append("✗ %.1f m %s the STOP zone — %s." % [miss, "past" if over > 0 else "short of", "brake a little earlier" if over > 0 else "roll a little further before you stop"])
	if bool(L.hard):
		lines.append("Tip: you braked hard — next time start braking a bit earlier and softer.")
	if ok:
		M.lesson = {"over": over}
		last_res = {"lesson": true}
		result.emit("lesson", "Courtyard lesson · Passed", lines, true)
		_next_leg()
	else:
		lines.append("Drive back into the start box and try again.")
		phase = "lesson_wait"
		last_res = {"lesson": true}
		result.emit("lesson", "Courtyard lesson · Try again", lines, false)

# ---------------------------------------------------------------- M7: the learner record, Fine Relief, key holding, keys
func _m7_init() -> void:
	for k in ["fines", "drives", "keys_seen"]:
		if not S.has(k):
			S[k] = []
	if not S.has("stat"):
		S.stat = {"m": {}, "secs": 0.0, "drives": 0, "crashes": 0, "hits": 0, "hard": 0, "chk": {}, "mist": {}}
	for k in ["hold", "relief", "lic"]:
		if not S.has(k):
			S[k] = {}
	if not S.has("prac"):
		S.prac = {"m": 0.0, "from": 0.0}   # M9: practice metres (outside missions) · "from" = counting starts here (more practice)
	if not S.has("theory"):
		S.theory = {"pass": false, "best": -1, "tries": 0, "log": []}
	if P:
		P.held = held()

func RD() -> Dictionary:
	return DATA.get("record", {})

func _now() -> int:
	return int(Time.get_unix_time_from_system())

## the rules of the car you drive now: their fines / habits go into the record (only while the game is in the story)
func _hook() -> void:
	if d == null:
		return
	if d.rules != _rconn:
		_rconn = d.rules
		_rconn.fined.connect(_on_fined)
		_rconn.mistaken.connect(_on_mist)
		_rconn.habit.connect(_on_habit)
	if d != _dconn:
		_dconn = d
		d.crashed.connect(_on_crash)
		d.accident.connect(_on_hit)

var _crash_said := -999.0
func _on_crash(_kmh: float) -> void:
	if live:
		S.stat.crashes = int(S.stat.crashes) + 1
		var now := Time.get_ticks_msec() / 1000.0
		if now - _crash_said > 300.0:   # Mamu's word after a crash, at most every 5 minutes
			_crash_said = now
			_say("mistake", "Mamu", mentor("f08").trim_prefix("Mamu: "))

func _on_hit(_what: String) -> void:
	if live:
		S.stat.hits = int(S.stat.hits) + 1

func _cat_of(key: String, side: String) -> String:
	for c in RD().get("checks", []):
		if key in (c.get(side, []) as Array):
			return str(c.id)
	return ""

func _chk(cat: String, i: int) -> void:
	if cat == "":
		return
	var c: Array = S.stat.chk.get(cat, [0, 0])
	c[i] = int(c[i]) + 1
	S.stat.chk[cat] = c

func _on_habit(key: String) -> void:
	if live:
		_chk(_cat_of(key, "good"), 0)

func _on_mist(rec: Dictionary) -> void:
	if not live:
		return
	var k := str(rec.get("key", ""))
	S.stat.mist[k] = int(S.stat.mist.get(k, 0)) + 1
	_chk(_cat_of(k, "bad"), 1)

## a fine in the story: the palace pays it at once (it comes off the graduation fund later); the record keeps it for good
func _on_fined(rec: Dictionary) -> void:
	if not live:
		return
	var k := str(rec.get("key", ""))
	S.fines.append({"n": S.fines.size() + 1, "key": k, "en": str(rec.get("en", k)), "sar": int(rec.get("min", 0)), "at": _now(),
		"where": str(rec.get("where", "")), "m": str(M.get("id", "")), "rel": 0, "pk": float(S.prac.m)})
	_chk(_cat_of(k, "bad"), 1)
	var mf := mentor_once("f05")
	if mf != "":
		_say("hint", "Mamu", mf.trim_prefix("Mamu: "))
	_hold_check()
	save()

# ---- key holding: too many fines in a short time -> reception keeps the city key until a courtyard lesson is passed
func held() -> bool:
	return not (S.get("hold", {}) as Dictionary).is_empty()

func hold_lesson() -> String:
	return str(DATA.get("hold", {}).get("lesson", "light"))

func _hold_check() -> void:
	if held():
		return
	var H: Dictionary = DATA.get("hold", {})
	var since := _now() - int(float(H.get("minutes", 20)) * 60.0)
	var n := 0
	for f in S.fines:
		if int(f.at) >= since and int(f.n) > int(S.get("hold_from", 0)):   # fines before the last lesson never count again
			n += 1
	if n >= int(H.get("fines", 3)):
		S.hold = {"at": _now(), "why": "%d fines in %d minutes" % [n, int(H.get("minutes", 20))]}
		if P:
			P.held = true
		_say("mistake", "Reception will keep your city key", "%d fines in a short time. Drive back calmly. The Grand Gate stays shut for city drives until you pass the courtyard lesson \"%s\".\n%s" % [n, _ex_title(hold_lesson()), mentor("f06")])

func _ex_title(id: String) -> String:
	if arena:
		var x := arena.ex(id)
		if not x.is_empty():
			return str(x.title)
	return id

## a courtyard exercise ended: it may be the key-holding lesson or a relief lesson (one pass can serve both)
func _arena_done(id: String, _title: String, _lines: Array, ok: bool) -> void:
	if not ok:
		return
	if held() and id == hold_lesson():
		S.hold = {}; S.hold_from = S.fines.size()
		if P:
			P.held = false
		_say("good", "City key back ✓", "Lesson passed. Reception gives you the city key again: the Grand Gate opens for you.\n" + mentor("f07"))
	var R: Dictionary = S.get("relief", {})
	if not R.is_empty() and str(R.ex) == id:
		var f := fine_no(int(R.n))
		S.relief = {}
		if not f.is_empty() and int(f.rel) == 0:
			f.rel = relief_back(f); f.rel_at = _now()
			_say("good", "Fine relieved ✓  SAR %s won back" % _sar(int(f.rel)), "\"%s\" stays in your record, together with the lesson you passed.\n%s" % [str(f.en), mentor("r02")])
			record.emit({"what": "relief-" + str(f.key), "ok": true, "at": _now(), "fines": 0, "mistakes": 0, "secs": 0})
	save()

# ---- the Fine Relief Office
func fine_no(n: int) -> Dictionary:
	for f in S.fines:
		if int(f.n) == n:
			return f
	return {}

func relief_back(f: Dictionary) -> int:
	return int(round(float(f.sar) * float(DATA.get("relief", {}).get("back", 0.5))))

func relief_lesson(key: String) -> String:
	var R: Dictionary = DATA.get("relief", {})
	return str(R.get("lesson", {}).get(key, R.get("default", "start")))

## fines you can still bring (not relieved yet), newest first
func relief_open() -> Array:
	var out: Array = []
	for f in S.fines:
		if int(f.get("rel", 0)) == 0 and int(f.sar) > 0:
			out.push_front(f)
	return out

func fines_paid() -> int:
	var t := 0
	for f in S.fines:
		t += int(f.sar)
	return t

func fines_back() -> int:
	var t := 0
	for f in S.fines:
		t += int(f.get("rel", 0))
	return t

func office_text() -> String:
	var op := relief_open()
	var t := ((mentor_once("r01") + "\n\n") if not S.get("said", {}).has("r01") else "") + "A quiet office and a desk. Pick one fine: the officer explains the rule, then you take a short courtyard lesson (about 2 minutes). Pass it and you win back half of that fine. Bring as many fines as you like; each fine can be relieved once. The record always keeps the offence and the lesson.\n\n"
	t += "Paid by the palace: SAR %s · won back: SAR %s\n" % [_sar(fines_paid()), _sar(fines_back())]
	var R: Dictionary = S.get("relief", {})
	if not R.is_empty():
		var f := fine_no(int(R.n))
		t += "\nWaiting: your lesson \"%s\" for fine #%d (%s).\n" % [_ex_title(str(R.ex)), int(R.n), str(f.get("en", ""))]
	if op.is_empty():
		t += "\nNo fine to bring. Well driven!"
	else:
		t += "\nOpen fines: %d. Pick one:" % op.size()
	return t

## the office's buttons: [[label, fine n]] (at most 8, newest first)
func office_list() -> Array:
	var out: Array = []
	for f in relief_open().slice(0, 8):
		out.append(["#%d · SAR %s\n%s" % [int(f.n), _sar(int(f.sar)), _short(str(f.en), 20)], int(f.n)])
	return out

func office_pick(n: int) -> Dictionary:
	var f := fine_no(n)
	if f.is_empty():
		return {}
	var why: String = DATA.get("relief", {}).get("why", {}).get(str(f.key), "Every rule is there to keep someone safe. The officer goes through it with you, then you show it in the courtyard.")
	var ex := relief_lesson(str(f.key))
	return {"title": "Fine #%d · %s" % [n, str(f.en)],
		"text": "%s · %s · SAR %s\n\nThe officer: \"%s\"\n\nYour lesson: %s, in the courtyard (stop at the board inside the arena gate). Pass it and SAR %s comes back." % [
			_date(int(f.at)), str(f.where) if str(f.where) != "" else "Jeddah", _sar(int(f.sar)), why, _ex_title(ex), _sar(relief_back(f))],
		"ex": ex}

func office_accept(n: int) -> void:
	var f := fine_no(n)
	if f.is_empty() or int(f.get("rel", 0)) > 0:
		return
	S.relief = {"n": n, "ex": relief_lesson(str(f.key)), "at": _now()}
	save()

## the exercise the board should offer first (key-holding lesson, then a relief lesson): [label, exercise id] or []
func board_lesson() -> Array:
	if held():
		return ["City key lesson · " + _ex_title(hold_lesson()), hold_lesson()]
	var R: Dictionary = S.get("relief", {})
	if not R.is_empty():
		return ["Relief lesson · " + _ex_title(str(R.ex)), str(R.ex)]
	return []

# ---- the learner garage: keys earned by driving well
func act_done(n: int) -> bool:
	var any := false
	for m in missions():
		if int(m.act) == n:
			any = true
			if not done(m.id):
				return false
	return any

func earned(car: String) -> bool:
	for k in DATA.get("keys", []):
		if str(k.car) == car:
			var a := str(k.get("after", ""))
			return a == "" or (a.begins_with("act") and act_done(int(a.substr(3))))
	return false

func key_cars() -> Array:
	return DATA.get("keys", []).map(func(k): return str(k.car))

## a car you may drive in the story (else your learner car)
func car_ok(car: String) -> String:
	if earned(car):
		return car
	for k in DATA.get("keys", []):
		if str(k.get("after", "")) == "":
			return str(k.car)
	return car

## g31 (owner #18): the car Free drive uses — the one picked in the palace garage (freeCar) if its key is earned, else
## the Story's car (storyCar, else car), itself checked like the Story does
func free_car(set: Dictionary) -> String:
	var fc := str(set.get("freeCar", ""))
	if fc != "" and earned(fc):
		return fc
	return car_ok(str(set.get("storyCar", set.get("car", "cls"))))

func key_why(car: String) -> String:
	for k in DATA.get("keys", []):
		if str(k.car) == car:
			var a := str(k.get("after", ""))
			if a == "":
				return "your learner car"
			if a.begins_with("act"):
				var n := int(a.substr(3))
				return "key after Act %s · %s" % [_roman(n), act_title(n)]
	return "not in this garage"

## keys earned but not announced yet (marks them announced)
func fresh_keys() -> Array:
	var out: Array = []
	for c in key_cars():
		if earned(c) and not (S.keys_seen as Array).has(c):
			S.keys_seen.append(c)
			var first := false
			for k in DATA.get("keys", []):
				if str(k.car) == c and str(k.get("after", "")) == "":
					first = true
			if not first:
				out.append(c)
	if not out.is_empty():
		save()
	return out

func _fresh_keys_text() -> String:
	var t := ""
	for c in fresh_keys():
		t += "New key earned: %s. Pick it up at the key board of the learner garage.\n\n" % _car_name(c)
	return t

func garage_text(cur: String) -> String:
	var t := "The key board. Your car stands in bay 1; the others wait in their bays. A car's key is earned by driving well.\n\n"
	for c in key_cars():
		t += "%s %s — %s\n" % ["•" if c == cur else ("✓" if earned(c) else "×"), _car_name(c), "you drive it now" if c == cur else ("key earned" if earned(c) else key_why(c))]
	return t

func _car_name(c: String) -> String:
	return str(G.car(c).get("name", c))

# ---- what the record measures while you drive (story only)
func _track(dt: float) -> void:
	_hook()
	if not live or d == null:
		return
	var sim := d.sim
	var st: Dictionary = S.stat
	var v := absf(sim.v)
	if v > 0.3:
		var grp := "Palace grounds"
		var e: Dictionary = d.NP.get("e", {})
		if not (d.world and d.world.in_open_ground(sim.x, sim.y)) and not (not e.is_empty() and (e.get("private", false) or str(e.get("name", "")) == "Palace Road")):
			grp = str(RD().get("roads", {}).get(str(d.NP.get("type", "city")), "City streets"))
		st.m[grp] = float(st.m.get(grp, 0.0)) + v * dt
		if grp != "Palace grounds" and M.is_empty():   # M9: independent practice (no mission running)
			S.prac.m = float(S.prac.m) + v * dt
	var a := (sim.v - _v0) / maxf(dt, 1e-4)
	_v0 = sim.v
	_acc = lerpf(_acc, a, 1.0 - exp(-dt / 0.15))
	if _acc < -float(LS.get("hardDec", 6.0)) and absf(sim.v) > 0.5 and Time.get_ticks_msec() / 1000.0 - _hb_t > 3.0:
		_hb_t = Time.get_ticks_msec() / 1000.0
		st.hard = int(st.hard) + 1

## a story drive ended (the game: getting out of the car, the menu): {secs, m, fines, mistakes, sar}
func drive_done(sm: Dictionary) -> void:
	var st: Dictionary = S.stat
	st.secs = float(st.secs) + float(sm.get("secs", 0.0))
	st.drives = int(st.drives) + 1
	S.drives.push_front({"at": _now(), "km": snappedf(float(sm.get("m", 0.0)) / 1000.0, 0.01), "secs": int(sm.get("secs", 0)),
		"fines": int(sm.get("fines", 0)), "mistakes": int(sm.get("mistakes", 0)), "sar": int(sm.get("sar", 0))})
	S.drives = S.drives.slice(0, int(RD().get("lastN", 10)))
	save()

func km_total() -> float:
	var t := 0.0
	for k in S.stat.m:
		t += float(S.stat.m[k])
	return t / 1000.0

# ---- the record screens (BBCode pages for the study desk)
const C_OK := "#6fe08a"
const C_BAD := "#ffb35a"
const C_DIM := "#9aa8b4"
const C_GOLD := "#e0c06b"

static func _sar(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out

static func _short(t: String, n: int) -> String:
	return t if t.length() <= n else t.left(n - 1) + "…"

static func _date(at: int) -> String:
	if at <= 0:
		return "—"
	var b := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var dd := Time.get_datetime_dict_from_unix_time(at + b)
	var mo: String = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][clampi(int(dd.month) - 1, 0, 11)]
	return "%d %s %02d:%02d" % [int(dd.day), mo, int(dd.hour), int(dd.minute)]

func _h(t: String) -> String:
	return "[color=%s][b]%s[/b][/color]\n" % [C_GOLD, t]

func _row(cells: Array) -> String:
	var t := ""
	for c in cells:
		t += "[cell]%s  [/cell]" % str(c)
	return t

func _per100(n: int, km: float) -> String:
	return "%.1f" % (float(n) * 100.0 / km) if km >= 1.0 else "—"

## [[tab name, bbcode]] — Overview · Fines · Habits · Missions · Courtyard
func record_book() -> Array:
	return [["Overview", _pg_overview()], ["Fines", _pg_fines()], ["Habits", _pg_habits()], ["Missions", _pg_missions()], ["Courtyard", _pg_courtyard()], ["Licence", _pg_licence()], ["Fund", _pg_fund()]]

func _pg_overview() -> String:
	var st: Dictionary = S.stat
	var km := km_total()
	var t := _h("Driving")
	t += "[table=2]"
	var groups: Array = ["City streets", "Avenues", "Highways", "Palace grounds"]
	for k in st.m:
		if not groups.has(k):
			groups.append(k)
	for g in groups:
		if float(st.m.get(g, 0.0)) > 0.0:
			t += _row([g, "%.1f km" % (float(st.m[g]) / 1000.0)])
	t += _row(["[b]All roads[/b]", "[b]%.1f km[/b]" % km])
	t += _row(["Time at the wheel", "%d h %02d min" % [int(float(st.secs) / 3600.0), int(fmod(float(st.secs), 3600.0) / 60.0)]])
	t += _row(["Drives", str(int(st.drives))])
	t += "[/table]\n\n" + _h("Per 100 km")
	t += "[table=2]" + _row(["Crashes", _per100(int(st.crashes), km)]) + _row(["Kerb and wall hits", _per100(int(st.hits), km)])
	t += _row(["Hard braking", _per100(int(st.hard), km)]) + "[/table]\n\n"
	t += _h("Money")
	t += "[table=2]" + _row(["Savings (rewards)", "SAR " + _sar(int(S.get("savings", 0)))])
	t += _row(["Fines paid by the palace", "SAR " + _sar(fines_paid())]) + _row(["Won back at the Fine Relief Office", "SAR " + _sar(fines_back())])
	t += _row(["Still counting against your fund", "[color=%s]SAR %s[/color]" % [C_BAD if fines_paid() - fines_back() > 0 else C_OK, _sar(fines_paid() - fines_back())]])
	var fn := fund_now()
	t += _row(["Graduation fund" + ("" if graduated() else " (if you graduated today)"), "[color=%s]SAR %s[/color]" % [C_GOLD, _sar(int(fn.fund))]]) + "[/table]\n"
	t += "[color=%s]Driver score %d / 100 — see the Fund tab.[/color]\n\n" % [C_DIM, int(fn.score)]
	t += _h("City key")
	t += ("[color=%s]Held by the reception (%s) — pass the courtyard lesson \"%s\".[/color]\n\n" % [C_BAD, str(S.hold.get("why", "")), _ex_title(hold_lesson())]) if held() else "[color=%s]With you.[/color]\n\n" % C_OK
	t += _h("Last %d drives" % int(RD().get("lastN", 10)))
	if (S.drives as Array).is_empty():
		t += "[color=%s]No drives yet.[/color]" % C_DIM
	else:
		t += "[table=5]" + _row(["[color=%s]When[/color]" % C_DIM, "[color=%s]km[/color]" % C_DIM, "[color=%s]min[/color]" % C_DIM, "[color=%s]Fines[/color]" % C_DIM, "[color=%s]Mistakes[/color]" % C_DIM])
		for r in S.drives:
			t += _row([_date(int(r.at)), "%.1f" % float(r.km), str(int(float(r.secs) / 60.0)),
				("[color=%s]%d[/color]" % [C_BAD, int(r.fines)]) if int(r.fines) > 0 else "0", str(int(r.mistakes))])
		t += "[/table]"
	return t

func _pg_fines() -> String:
	var t := _h("Fines (%d) · paid SAR %s · won back SAR %s" % [S.fines.size(), _sar(fines_paid()), _sar(fines_back())])
	if (S.fines as Array).is_empty():
		t += "[color=%s]No fines. Keep it that way.[/color]\n" % C_OK
	else:
		t += "[table=5]" + _row(["#", "[color=%s]When · where[/color]" % C_DIM, "Fine", "SAR", "Relief"])
		var fl: Array = S.fines.duplicate()
		fl.reverse()
		for f in fl:
			var rel := ("[color=%s]+%s back[/color]" % [C_OK, _sar(int(f.rel))]) if int(f.get("rel", 0)) > 0 else ("[color=%s]waiting[/color]" % C_GOLD if int(S.relief.get("n", -1)) == int(f.n) else "—")
			t += _row([str(int(f.n)), "%s\n[color=%s]%s[/color]" % [_date(int(f.at)), C_DIM, _short(str(f.where) if str(f.where) != "" else "Jeddah", 26)],
				_short(str(f.en), 34) + (" [color=%s](mission %s)[/color]" % [C_DIM, str(f.m).substr(1)] if str(f.m) != "" else ""), _sar(int(f.sar)), rel])
		t += "[/table]\n"
	t += "\n[color=%s]Relief never deletes an offence: the record keeps every fine and every lesson.[/color]\n\n" % C_DIM
	t += _h("Mistakes (no fine)")
	var mk: Dictionary = S.stat.mist
	if mk.is_empty():
		t += "[color=%s]None.[/color]" % C_OK
	else:
		var MI: Dictionary = G.data.get("rules", {}).get("mistakes", {})
		t += "[table=2]"
		var ks: Array = mk.keys()
		ks.sort_custom(func(a, b): return int(mk[a]) > int(mk[b]))
		for k in ks:
			t += _row([str(MI.get(k, {}).get("en", k)), "× %d" % int(mk[k])])
		t += "[/table]"
	return t

func _pg_habits() -> String:
	var km := km_total()
	var t := _h("Good habits and slips")
	t += "[color=%s]✓ = the game noticed a good habit · ✗ = a fine or mistake of that kind.[/color]\n\n" % C_DIM
	t += "[table=4]" + _row(["", "[color=%s]✓[/color]" % C_OK, "[color=%s]✗[/color]" % C_BAD, "[color=%s]Score[/color]" % C_DIM])
	for c in RD().get("checks", []):
		var v: Array = S.stat.chk.get(str(c.id), [0, 0])
		var g := int(v[0]); var b := int(v[1])
		var sc := ("%d %%" % int(round(100.0 * g / float(g + b)))) if g + b >= 5 and (c.good as Array).size() > 0 else (("✗ %s / 100 km" % _per100(b, km)) if b > 0 else ("—" if g == 0 else "good"))
		t += _row([str(c.title), str(g) if (c.good as Array).size() > 0 else "·", str(b), sc])
	t += "[/table]"
	return t

func _pg_missions() -> String:
	var t := ""
	var act := 0
	for m in missions():
		if int(m.act) != act:
			if act != 0:
				t += "[/table]\n"
			act = int(m.act)
			t += _h("Act %s · %s" % [_roman(act), act_title(act)]) + "[table=3]"
		var s: Dictionary = S.m.get(m.id, {})
		var st := ("[color=%s]✓ passed[/color]" % C_OK) if bool(s.get("pass", false)) else ("tries %d" % int(s.get("tries", 0)) if int(s.get("tries", 0)) > 0 else ("open" if unlocked(m.id) else "[color=%s]locked[/color]" % C_DIM))
		var ex := ""
		if bool(s.get("pass", false)) and s.has("best"):
			ex = "%.1f m from the kerb" % float(s.best)
		elif bool(s.get("pass", false)) and s.has("at"):
			ex = _date(int(s.at))
		t += _row(["%d · %s" % [int(m.n), str(m.title)], st, "[color=%s]%s[/color]" % [C_DIM, ex]])
	if act != 0:
		t += "[/table]\n"
	return t

func _pg_courtyard() -> String:
	if arena == null:
		return "—"
	var t := _h("Courtyard arena") + "[table=2]"
	for x in arena.exercises():
		var s := arena.status(x.id)
		var col := C_OK if s.contains("passed") or s in ["GOLD", "SILVER", "BRONZE"] else C_DIM
		t += _row(["%d · %s" % [int(x.n), str(x.title)], "[color=%s]%s[/color]" % [col, s]])
	return t + "[/table]"

## plain text (old study desk, kept for the tests)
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
	t += "Fines: %d (paid SAR %d, won back SAR %d)\n" % [S.fines.size(), fines_paid(), fines_back()]
	if arena:
		t += arena.summary()
	t += "Theory test: %s\n" % ("passed (%d / %d)" % [int(S.theory.best), int(TD().get("n", 20))] if theory_passed() else "not passed yet")
	t += "Licence: %s\n" % licence_state_text()
	return t

# ---------------------------------------------------------------- M9: practice, the theory test, the licence
## the licence data (missions.json: practice / licence) and the theory bank (theory.json)
func TD() -> Dictionary:
	return G.data.get("theory", {})

func _PR() -> Dictionary:
	return DATA.get("practice", {"km": 50, "window": 50, "maxFines": 2})

## independent practice: km driven in the story outside missions and the palace grounds, since "from"
func practice_km() -> float:
	return maxf(float(S.prac.m) - float(S.prac.get("from", 0.0)), 0.0) / 1000.0

## practice fines over the last `window` km (fines during a mission don't count here)
func practice_fines() -> int:
	var lo := maxf(float(S.prac.get("from", 0.0)), float(S.prac.m) - float(_PR().get("window", 50)) * 1000.0)
	var n := 0
	for f in S.fines:
		if str(f.get("m", "")) == "" and float(f.get("pk", -1.0)) >= lo:
			n += 1
	return n

func practice_ok() -> bool:
	return practice_km() >= float(_PR().get("km", 50)) and practice_fines() <= int(_PR().get("maxFines", 2))

func practice_short() -> String:
	var need := float(_PR().get("km", 50))
	if practice_km() < need:
		return "practice %.1f / %d km" % [minf(practice_km(), need), int(need)]
	return "fewer fines in practice (%d in the last %d km, at most %d)" % [practice_fines(), int(_PR().get("window", 50)), int(_PR().get("maxFines", 2))]

func practice_text() -> String:
	var need := int(_PR().get("km", 50))
	return "Drive on your own (no mission, outside the palace): %.1f / %d km · fines in the last %d km: %d (at most %d)." % [
		minf(practice_km(), float(need)), need, int(_PR().get("window", 50)), practice_fines(), int(_PR().get("maxFines", 2))]

# ---- the theory test
func theory_passed() -> bool:
	return bool(S.theory.get("pass", false))

## M9: the next thing happens at the reception desk (theory test, licence, news) — the gold arrow goes there
func desk_due() -> bool:
	if S.lic.has("news") or theory_due():
		return true
	var lm := _lic_mission()
	return not lm.is_empty() and next_id() == str(lm.id) and (can_apply() or licence_state() == "approved")

## the theory test is taken at the reception when mission 15 is open and its theory part not passed yet
func theory_due() -> bool:
	for m in missions():
		if bool(m.get("theory", false)):
			return unlocked(m.id) and not done(m.id) and not theory_passed()
	return false

## every sign that may be asked (families, minus the skipped ones)
func sign_pool() -> Array:
	var names: Dictionary = G.data.get("signs", {}).get("names", {})
	var fam: Array = TD().get("signFamilies", [])
	var skip: Array = TD().get("signSkip", [])
	var out: Array = []
	for k in names:
		if skip.has(k):
			continue
		for f in fam:
			if str(k).begins_with(str(f)):
				out.append(str(k)); break
	return out

static func _sign_en(names: Dictionary, k: String) -> String:
	var v = names.get(k, k)
	return str(v.get("en", k)) if v is Dictionary else str(v)

## a new test: [{id, cat, q, a: [4], ok: index, sign: key or "", why}]. pool = signs the game can draw ([] = all)
func theory_new(pool: Array = [], seed := -1) -> Array:
	var rng := RandomNumberGenerator.new()
	if seed >= 0:
		rng.seed = seed
	else:
		rng.randomize()
	var T := TD()
	var all_s := sign_pool()
	var ask: Array = (pool if not pool.is_empty() else all_s).filter(func(k): return all_s.has(k))
	_shuffle(ask, rng)
	var out: Array = []
	for k in ask.slice(0, int(T.get("signs", 8))):
		out.append(_sign_q(str(k), all_s, rng))
	# rules: one of every category first, then any
	var bank: Array = (T.get("bank", []) as Array).duplicate()
	_shuffle(bank, rng)
	var want := int(T.get("n", 20)) - out.size()
	var picked: Array = []
	var cats_seen := {}
	for q in bank:
		if picked.size() < want and not cats_seen.has(q.cat):
			cats_seen[q.cat] = true; picked.append(q)
	for q in bank:
		if picked.size() >= want:
			break
		if not picked.has(q):
			picked.append(q)
	_shuffle(picked, rng)
	for q in picked:
		out.append(_q_shuffled({"id": str(q.id), "cat": str(q.cat), "q": str(q.q), "a": (q.a as Array).duplicate(), "sign": "", "why": str(q.get("why", ""))}, rng))
	return out

## chat #06: the Theory centre — a practice set: cat = "signs", a rule category, "mistakes" (your misses) or "mixed"
func theory_set(cat: String, n: int, pool: Array = [], seed := -1) -> Array:
	var rng := RandomNumberGenerator.new()
	if seed >= 0:
		rng.seed = seed
	else:
		rng.randomize()
	var T := TD()
	var all_s := sign_pool()
	var ask_s: Array = (pool if not pool.is_empty() else all_s).filter(func(k): return all_s.has(k))
	var out: Array = []
	if cat == "mixed":
		return theory_new(pool, seed)
	if cat == "common":   # "Most asked": 8 signs + 12 rule questions from the most-asked list, like the real test
		_shuffle(ask_s, rng)
		for k in ask_s.slice(0, int(T.get("signs", 8))):
			out.append(_sign_q(str(k), all_s, rng))
		var cm: Array = T.get("common", [])
		var cb: Array = (T.get("bank", []) as Array).filter(func(q): return cm.has(str(q.id)))
		_shuffle(cb, rng)
		for q in cb.slice(0, int(T.get("rules", 12))):
			out.append(_rule_q(q, rng))
		_shuffle(out, rng)
		return out
	if cat == "signs":
		_shuffle(ask_s, rng)
		for k in ask_s.slice(0, n):
			out.append(_sign_q(str(k), all_s, rng))
		return out
	if cat == "mistakes":
		for id in (S.theory.get("miss", []) as Array).duplicate():
			if str(id).begins_with("sign:"):
				var k := str(id).substr(5)
				if all_s.has(k):
					out.append(_sign_q(k, all_s, rng))
			else:
				for q in T.get("bank", []):
					if str(q.id) == str(id):
						out.append(_rule_q(q, rng))
		_shuffle(out, rng)
		return out.slice(0, n)
	var bank: Array = (T.get("bank", []) as Array).filter(func(q): return str(q.cat) == cat)
	_shuffle(bank, rng)
	for q in bank.slice(0, n):
		out.append(_rule_q(q, rng))
	return out

func _sign_q(k: String, all_s: Array, rng: RandomNumberGenerator) -> Dictionary:
	var names: Dictionary = G.data.get("signs", {}).get("names", {})
	var fam: String = k.substr(0, 2)
	var others: Array = all_s.filter(func(o): return o != k and str(o).begins_with(fam) and _sign_en(names, o) != _sign_en(names, k))
	_shuffle(others, rng)
	var opts: Array = [_sign_en(names, k)]
	for o in others:
		if opts.size() >= 4:
			break
		if not opts.has(_sign_en(names, o)):
			opts.append(_sign_en(names, o))
	return _q_shuffled({"id": "sign:" + k, "cat": "signs", "q": "What does this sign mean?", "a": opts, "sign": k,
		"why": "This sign means: %s." % _sign_en(names, k)}, rng)

func _rule_q(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	return _q_shuffled({"id": str(q.id), "cat": str(q.cat), "q": str(q.q), "a": (q.a as Array).duplicate(), "sign": "", "pic": str(q.get("pic", "")), "why": str(q.get("why", ""))}, rng)

## chat #07: "Exam like the real one" (practice, never counts): exam.n questions = exam.signs signs + rules, at least
## exam.pics situation pictures, one of every rule category, shuffled
func exam_set(pool: Array = [], seed := -1) -> Array:
	var rng := RandomNumberGenerator.new()
	if seed >= 0:
		rng.seed = seed
	else:
		rng.randomize()
	var T := TD()
	var E: Dictionary = T.get("exam", {"n": 35, "signs": 14, "need": 22, "pics": 6})
	var all_s := sign_pool()
	var ask_s: Array = (pool if not pool.is_empty() else all_s).filter(func(k): return all_s.has(k))
	_shuffle(ask_s, rng)
	var out: Array = []
	for k0 in ask_s.slice(0, int(E.signs)):
		out.append(_sign_q(str(k0), all_s, rng))
	var bank: Array = (T.get("bank", []) as Array).duplicate()
	_shuffle(bank, rng)
	var picked: Array = []
	var pics_seen := {}
	for q in bank:   # situation pictures first (one question per picture)
		if str(q.get("pic", "")) != "" and not pics_seen.has(str(q.pic)) and pics_seen.size() < int(E.pics):
			pics_seen[str(q.pic)] = true; picked.append(q)
	var cats_seen := {}
	for q in picked:
		cats_seen[q.cat] = true
	var want := int(E.n) - out.size()
	for q in bank:
		if picked.size() < want and not cats_seen.has(q.cat) and not picked.has(q):
			cats_seen[q.cat] = true; picked.append(q)
	for q in bank:
		if picked.size() >= want:
			break
		if not picked.has(q) and not (str(q.get("pic", "")) != "" and pics_seen.has(str(q.pic))):
			picked.append(q)
	for q in picked:
		out.append(_rule_q(q, rng))
	_shuffle(out, rng)
	return out

## practice-exam result: marks every answer (topic scores, mistakes list) but never touches the licence
func exam_grade(qs: Array, answers: Array) -> Dictionary:
	var E: Dictionary = TD().get("exam", {"need": 22})
	var right := 0
	var wrong: Array = []
	for i in qs.size():
		var q: Dictionary = qs[i]
		var a := int(answers[i]) if i < answers.size() else -1
		theory_mark(q, a == int(q.ok))
		if a == int(q.ok):
			right += 1
		else:
			wrong.append({"q": q.q, "sign": q.sign, "pic": str(q.get("pic", "")), "yours": str(q.a[a]) if a >= 0 and a < q.a.size() else "—", "right": str(q.a[int(q.ok)]), "why": q.why})
	var need := int(E.get("need", 22))
	var ex: Array = S.theory.get("exam", [])
	ex.append({"at": _now(), "score": right, "n": qs.size()})
	S.theory.exam = ex.slice(-20)
	save()
	return {"score": right, "n": qs.size(), "need": need, "pass": right >= need, "wrong": wrong}

## one answer (practice or the real test): topic score + the mistakes list (a right answer takes it off)
func theory_mark(q: Dictionary, right: bool) -> void:
	var th: Dictionary = S.theory
	if not th.has("cat"):
		th.cat = {}
	if not th.has("miss"):
		th.miss = []
	var c: Array = th.cat.get(str(q.cat), [0, 0])
	c[0] = int(c[0]) + (1 if right else 0); c[1] = int(c[1]) + 1
	th.cat[str(q.cat)] = c
	var id := str(q.id)
	if right:
		th.miss.erase(id)
	elif not (th.miss as Array).has(id):
		th.miss.append(id)

func theory_cats() -> Array:   # [[key, title]] incl. signs
	var out: Array = [["common", "Most asked"], ["signs", "Road signs"]]
	var C: Dictionary = TD().get("cats", {})
	for k in C:
		out.append([k, str(C[k])])
	return out

func theory_centre_text() -> String:
	var th: Dictionary = S.theory
	var n := int(TD().get("n", 20))
	var t := "Learn every rule and sign of the Saudi road. Practise by topic with the answer explained after every question, go over your own mistakes, or take the real test (%d questions, pass with %d)." % [n, int(ceil(float(TD().get("pass", 0.85)) * n - 0.001))]
	t += "\n\nShort on time? \"★ Most asked\" (under Practise) drills what the real computer test asks most: sign shapes and colours, seat belts, roundabouts, lines, crossings, first aid, the safety kit, points."
	t += "\n\nAlready driving in Saudi? Take the real test right now: a pass counts for your licence (the driving test comes after the campaign)."
	t += "\n\nReal exam soon? \"Exam like the real one\" = 35 questions with sign pictures and road-situation pictures, a clock and Skip (practice, does not count).\n\n"
	t += ("Real test: PASSED ✓ (best %d / %d)" % [int(th.get("best", 0)), n]) if theory_passed() else (("Real test: best %d / %d, not passed yet" % [int(th.best), n]) if int(th.get("best", -1)) >= 0 else "Real test: not taken yet")
	t += "\nQuestions in the bank: %d rules (%d with road pictures) + %d signs\n" % [(TD().get("bank", []) as Array).size(), (TD().get("bank", []) as Array).filter(func(q): return str(q.get("pic", "")) != "").size(), sign_pool().size()]
	var cat: Dictionary = th.get("cat", {})
	if not cat.is_empty():
		t += "\nYour topics:\n"
		for c in theory_cats():
			var v: Array = cat.get(c[0], [0, 0])
			if int(v[1]) > 0:
				t += "  %s: %d %% of %d\n" % [c[1], int(round(100.0 * int(v[0]) / float(v[1]))), int(v[1])]
	var mn := (th.get("miss", []) as Array).size()
	if mn > 0:
		t += "\nMistakes to go over: %d" % mn
	return t

static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]; a[i] = a[j]; a[j] = t

## the right answer is a[0] in the data: shuffle and remember where it went
static func _q_shuffled(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var right: String = q.a[0]
	_shuffle(q.a, rng)
	q.ok = (q.a as Array).find(right)
	return q

## grade a test: answers = chosen index per question (-1 = none). Saves the result.
func theory_grade(qs: Array, answers: Array) -> Dictionary:
	var right := 0
	var wrong: Array = []
	for i in qs.size():
		var q: Dictionary = qs[i]
		var a := int(answers[i]) if i < answers.size() else -1
		theory_mark(q, a == int(q.ok))
		if a == int(q.ok):
			right += 1
		else:
			wrong.append({"q": q.q, "sign": q.sign, "yours": str(q.a[a]) if a >= 0 and a < q.a.size() else "—", "right": str(q.a[int(q.ok)]), "why": q.why})
	var need := int(ceil(float(TD().get("pass", 0.85)) * qs.size() - 0.001))
	var ok := qs.size() > 0 and right >= need
	S.theory.tries = int(S.theory.get("tries", 0)) + 1
	S.theory.best = maxi(int(S.theory.get("best", -1)), right)
	if ok:
		S.theory.pass = true
		S.theory.at = _now()
	var lg: Array = S.theory.get("log", [])
	lg.append({"at": _now(), "score": right, "n": qs.size()})
	S.theory.log = lg.slice(-20)
	save()
	record.emit({"what": "theory", "ok": ok, "at": _now(), "fines": 0, "mistakes": qs.size() - right, "secs": 0})
	return {"score": right, "n": qs.size(), "need": need, "pass": ok, "wrong": wrong}

# ---- the licence (mission 16)
func LD() -> Dictionary:
	return DATA.get("licence", {})

func licence_state() -> String:
	return str(S.lic.get("state", ""))

func licence_state_text() -> String:
	var s := licence_state()
	if s == "approved" and done("m16"):
		return "Licence %s" % str(S.lic.get("no", ""))
	if s == "approved":
		return "approved — collect it at the reception"
	return str(LD().get("states", {}).get(s, "")) if s != "" else "not applied yet"

func _lic_mission() -> Dictionary:
	for m in missions():
		if str(m.get("kind", "")) == "licence":
			return m
	return {}

func _exam_mission() -> Dictionary:
	for m in missions():
		if bool(m.get("theory", false)):
			return m
	return {}

## the steps of the planning doc, each [done, text]
func licence_steps() -> Array:
	var camp := true
	for m in missions():
		if int(m.act) < 4 and not done(m.id):
			camp = false
	var ex := _exam_mission()
	var st: Array = []
	st.append([camp, "Finish the campaign (missions 1–14)"])
	st.append([practice_ok(), "Independent practice — " + practice_text()])
	st.append([theory_passed(), "Theory test at the reception: %d questions, pass with %d" % [int(TD().get("n", 20)), int(ceil(float(TD().get("pass", 0.85)) * int(TD().get("n", 20)) - 0.001))] + (" (best %d)" % int(S.theory.best) if int(S.theory.get("best", -1)) >= 0 else "")])
	st.append([not ex.is_empty() and done(ex.id), "Driving test: Mission %d · %s" % [int(ex.get("n", 15)), str(ex.get("title", ""))]])
	st.append([licence_state() in ["applied", "approved"], "Apply at the reception (online)"])
	st.append([licence_state() == "approved", "Mamu reviews your record and decides"])
	return st

func can_apply() -> bool:
	var ex := _exam_mission()
	return not ex.is_empty() and done(ex.id) and theory_passed() and practice_ok() and licence_state() not in ["applied", "approved"]

## what the application sends with it (the owner sees it on the admin page)
func licence_summary() -> Dictionary:
	var st: Dictionary = S.stat
	var passed := 0
	for m in missions():
		if done(m.id):
			passed += 1
	var ex := _exam_mission()
	return {"km": snappedf(km_total(), 0.1), "practiceKm": snappedf(practice_km(), 0.1), "hours": snappedf(float(st.secs) / 3600.0, 0.1),
		"fines": S.fines.size(), "paid": fines_paid(), "back": fines_back(), "practiceFines": practice_fines(),
		"theory": int(S.theory.get("best", -1)), "theoryTries": int(S.theory.get("tries", 0)),
		"examTries": int(S.m.get(str(ex.get("id", "")), {}).get("tries", 0)), "missions": passed,
		"crashes": int(st.crashes), "hits": int(st.hits), "hard": int(st.hard), "score": fund_score(), "fund": int(fund_now().fund)}

## the application went to the server
func licence_applied(name: String) -> void:
	S.lic = {"state": "applied", "name": name, "at": _now(), "dec_at": int(S.lic.get("dec_at", 0))}
	save()
	record.emit({"what": "licence-applied", "ok": true, "at": _now(), "fines": 0, "mistakes": 0, "secs": 0})

## the owner's decision came from the server (players/{uid}.licence). Effects happen once per decision.
## Returns a news line for the player ("" = nothing new).
func licence_from_server(l: Dictionary) -> String:
	if l.is_empty() or str(l.get("state", "")) == "":
		return ""
	var stt := str(l.state)
	var dec := int(l.get("dec_at", 0))
	if stt == licence_state() and dec == int(S.lic.get("dec_at", 0)):
		return ""
	var news := ""
	if stt != "applied" and dec != int(S.lic.get("dec_at", 0)):
		var note := str(l.get("note", ""))
		match stt:
			"approved":
				news = "Mamu approved your licence! Collect it at the reception (Mission 16). " + mentor("l03")
			"practice":
				S.prac.from = float(S.prac.m)
				news = "Mamu asks for more practice: drive another %d km on your own, then apply again. %s" % [int(_PR().get("km", 50)), mentor("l04")]
			"retest":
				S.theory.pass = false
				var ex := _exam_mission()
				if not ex.is_empty():
					S.m[ex.id]["pass"] = false
				news = "Mamu asks for a retest: the theory test and the driving test again, then apply again."
			"declined":
				news = "Mamu declined the application."
		if note != "":
			news += " Mamu's note: \"%s\"" % note
	S.lic.erase("merit")
	for k in ["state", "name", "no", "note", "dec_at", "at", "merit"]:
		if l.has(k):
			S.lic[k] = l[k]
	if news != "":
		S.lic.news = news
	save()
	return news

## the graduation at the reception: mission 16 passed (once)
func graduate() -> bool:
	var m := _lic_mission()
	if m.is_empty() or licence_state() != "approved" or done(m.id):
		return false
	var f := fund_now()   # M10: the fund is fixed now (before m16 counts as passed, so it is the record Mamu approved)
	f.at = _now()
	S.m[m.id]["pass"] = true
	S.m[m.id].at = _now()
	S.m[m.id].tries = int(S.m[m.id].get("tries", 0)) + 1
	S.fund = f
	S.lic.erase("news")
	save()
	record.emit({"what": m.id, "ok": true, "at": _now(), "fines": 0, "mistakes": 0, "secs": 0})
	return true

# ---------------------------------------------------------------- M10: the graduation fund
func FD() -> Dictionary:
	return DATA.get("fund", {})

## the five parts of the driver score, each 0–100: {recent, exams, all, missions, resp}
func fund_parts() -> Dictionary:
	var F := FD()
	var p := {}
	# recent: the last drives
	var R: Dictionary = F.get("recent", {})
	var dl: Array = S.get("drives", [])
	if dl.is_empty():
		p.recent = float(R.get("none", 50))
	else:
		var t := 0.0
		for r in dl:
			t += clampf(100.0 - float(R.get("fine", 30)) * int(r.get("fines", 0)) - float(R.get("mistake", 6)) * int(r.get("mistakes", 0)), 0.0, 100.0)
		p.recent = t / dl.size()
	# exams: theory + the driving test
	var E: Dictionary = F.get("exams", {})
	var th := 0.0
	if int(S.theory.get("best", -1)) >= 0:
		th = maxf(float(E.get("theoryMin", 50)), 100.0 * int(S.theory.best) / maxf(1.0, float(TD().get("n", 20))) - float(E.get("theoryTry", 5)) * maxi(0, int(S.theory.get("tries", 1)) - 1))
	var dr := 0.0
	var ex := _exam_mission()
	if not ex.is_empty() and done(ex.id):
		var mk := 0
		for r in S.get("log", []):
			if str(r.get("what", "")) == str(ex.id) and bool(r.get("ok", false)):
				mk = int(r.get("mistakes", 0))   # the last passing run counts
		dr = maxf(float(E.get("examMin", 40)), 100.0 - float(E.get("examMistake", 15)) * mk - float(E.get("examTry", 10)) * maxi(0, int(S.m[ex.id].get("tries", 1)) - 1))
	p.exams = (th + dr) / 2.0
	# all-time, per 100 km
	var A: Dictionary = F.get("all", {})
	var st: Dictionary = S.stat
	var k100 := maxf(km_total(), float(A.get("minKm", 20))) / 100.0
	p.all = clampf(100.0 - (float(A.get("fine", 8)) * S.fines.size() + float(A.get("crash", 10)) * int(st.crashes)
		+ float(A.get("hit", 3)) * int(st.hits) + float(A.get("hard", 1)) * int(st.hard)) / k100, 0.0, 100.0)
	# missions + courtyard medals
	var Mi: Dictionary = F.get("missions", {})
	var n := 0; var ok := 0
	for m in missions():
		if str(m.get("kind", "")) != "licence":
			n += 1
			ok += 1 if done(m.id) else 0
	var pts := 0; var most := 0
	var AR: Dictionary = S.get("arena", {})
	for x in G.data.get("arena", {}).get("list", []):
		if str(x.get("kind", "")) == "challenge":
			most += 3
			pts += {"gold": 3, "silver": 2, "bronze": 1}.get(str(AR.get(x.id, {}).get("medal", "")), 0)
	p.missions = float(Mi.get("missions", 70)) * ok / maxf(1.0, n) + float(Mi.get("medals", 30)) * pts / maxf(1.0, most)
	# responsibility: relief lessons done, no repeat offences
	var Rs: Dictionary = F.get("resp", {})
	if S.fines.is_empty():
		p.resp = 100.0
	else:
		var rel := 0; var rep := 0
		var seen := {}
		for f in S.fines:
			rel += 1 if int(f.get("rel", 0)) > 0 else 0
			if seen.has(str(f.key)):
				rep += 1
			seen[str(f.key)] = true
		var nf := float(S.fines.size())
		p.resp = float(Rs.get("relief", 70)) * rel / nf + float(Rs.get("repeat", 30)) * (1.0 - rep / nf)
	return p

## the driver score 0–100 (whole number)
func fund_score() -> int:
	var w: Dictionary = FD().get("weights", {})
	var p := fund_parts()
	var t := 0.0
	for k in p:
		t += float(w.get(k, 0.0)) * float(p[k])
	return clampi(int(round(t)), 0, 100)

## the fund for a score: {pre (before fines), fines (net, after relief), merit, fund}
func fund_for(score: int, net_fines: int, merit := 0) -> Dictionary:
	var F := FD()
	var mx := float(F.get("max", 30000)); var b := float(F.get("base", 0.2)); var rd := float(F.get("round", 100))
	var pre := int(round(mx * (b + (1.0 - b) * pow(score / 100.0, 2.0)) / rd) * rd)
	var mer := clampi(merit, 0, int(F.get("meritMax", 5000)))
	var f := maxi(int(F.get("floor", 6000)), pre - maxi(0, net_fines))
	return {"score": score, "pre": pre, "fines": maxi(0, net_fines), "merit": mer, "fund": f + mer, "floored": pre - maxi(0, net_fines) < int(F.get("floor", 6000))}

## the fund as things stand now (or the frozen one after the graduation)
func fund_now() -> Dictionary:
	if graduated():
		return S.fund
	var r := fund_for(fund_score(), fines_paid() - fines_back(), int(S.lic.get("merit", 0)) if licence_state() == "approved" else 0)
	r.parts = fund_parts()
	return r

func graduated() -> bool:
	return not (S.get("fund", {}) as Dictionary).is_empty()

## the weakest part (the best place to win more): [title, score] or []
func fund_tip() -> Array:
	var p := fund_parts()
	var w: Dictionary = FD().get("weights", {})
	var best := ""; var gain := -1.0
	for k in p:
		var g := float(w.get(k, 0.0)) * (100.0 - float(p[k]))
		if g > gain:
			gain = g; best = k
	return [] if best == "" or gain < 1.0 else [str(FD().get("titles", {}).get(best, best)), best]

const FUND_HOW := {"recent": "Drive clean now: your last 10 drives weigh the most. No fines, few mistakes.",
	"exams": "The exams are done once you pass, but a clean driving test (no mistakes) and passing the theory on the first try score best.",
	"all": "Your whole record per 100 km: every clean kilometre makes old fines, crashes and hard braking count less.",
	"missions": "Pass every mission and win medals in the courtyard challenges (gold counts most).",
	"resp": "Take your fines to the Fine Relief Office: every relief lesson counts, and never repeat the same offence."}

func _pg_fund() -> String:
	var f := fund_now()
	var done_ := graduated()
	var t := _h("Your graduation fund · final" if done_ else "Your graduation fund · if you graduated today")
	t += "[font_size=30][color=%s]SAR %s[/color][/font_size]\n" % [C_GOLD, _sar(int(f.fund))]
	t += "[color=%s]%s[/color]\n\n" % [C_DIM, "Paid at your graduation on %s. It carries over to Minhajur Rihlah later." % _date(int(f.get("at", 0))) if done_ else "It is worked out from your learner record and fixed on the day you graduate (Mission 16). Careful driving pays."]
	t += _h("Driver score %d / 100" % int(f.score)) + "[table=3]"
	var w: Dictionary = FD().get("weights", {})
	var p: Dictionary = f.get("parts", {})
	for k in ["recent", "exams", "all", "missions", "resp"]:
		var v := float(p.get(k, 0.0))
		t += _row([str(FD().get("titles", {}).get(k, k)), "[color=%s]%d[/color]" % [C_DIM, int(round(float(w.get(k, 0.0)) * 100))] + "%", "[color=%s]%d[/color]" % [C_OK if v >= 80 else (C_GOLD if v >= 55 else C_BAD), int(round(v))]])
	t += "[/table]\n[color=%s]Score of each part (0–100) and its weight.[/color]\n\n" % C_DIM
	t += _h("The sum") + "[table=2]"
	t += _row(["Fund for a score of %d" % int(f.score), "SAR " + _sar(int(f.pre))])
	t += _row(["Fines paid by the palace, after relief", "[color=%s]− SAR %s[/color]" % [C_BAD if int(f.fines) > 0 else C_OK, _sar(int(f.fines))]])
	if bool(f.get("floored", false)):
		t += _row(["Never below", "SAR " + _sar(int(FD().get("floor", 6000)))])
	if int(f.get("merit", 0)) > 0:
		t += _row(["Mamu's merit bonus", "[color=%s]+ SAR %s[/color]" % [C_OK, _sar(int(f.merit))]])
	t += _row(["[b]Graduation fund[/b]", "[b][color=%s]SAR %s[/color][/b]" % [C_GOLD, _sar(int(f.fund))]]) + "[/table]\n\n"
	if not done_:
		var tip := fund_tip()
		if not tip.is_empty():
			t += _h("Where you can win the most") + "%s\n[color=%s]%s[/color]\n\n" % [str(tip[0]), C_DIM, str(FUND_HOW.get(tip[1], ""))]
	t += "[color=%s]The top fund is SAR %s (a perfect record). Your savings from rewards (SAR %s) stay yours on top of it.[/color]" % [C_DIM, _sar(int(FD().get("max", 30000))), _sar(int(S.get("savings", 0)))]
	return t

func _pg_licence() -> String:
	var t := _h("The way to your licence") + "[table=2]"
	for s in licence_steps():
		t += _row(["[color=%s]%s[/color]" % [C_OK if s[0] else C_DIM, "✓" if s[0] else "·"], str(s[1])])
	t += "[/table]\n\n" + _h("Licence")
	var stt := licence_state()
	if stt == "approved":
		t += "[color=%s]%s · %s[/color]\n[color=%s]%s[/color]\n" % [C_GOLD, str(S.lic.get("no", "")), str(S.lic.get("name", "")), C_DIM, str(LD().get("note", ""))]
	else:
		t += "%s\n" % licence_state_text()
	if str(S.lic.get("note", "")) != "":
		t += "[color=%s]Mamu's note: %s[/color]\n" % [C_DIM, str(S.lic.note)]
	t += "\n" + _h("Theory tests")
	var lg: Array = S.theory.get("log", [])
	if lg.is_empty():
		t += "[color=%s]None yet.[/color]" % C_DIM
	else:
		t += "[table=2]"
		for r in lg.slice(-8):
			var okr := int(r.score) >= int(ceil(float(TD().get("pass", 0.85)) * int(r.n) - 0.001))
			t += _row([_date(int(r.at)), "[color=%s]%d / %d[/color]" % [C_OK if okr else C_BAD, int(r.score), int(r.n)]])
		t += "[/table]"
	return t
