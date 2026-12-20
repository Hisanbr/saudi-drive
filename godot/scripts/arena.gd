extends RefCounted
class_name Arena
## M5 — the courtyard arena: optional practice inside the palace walls (data/arena.json, edited in js/arena.js).
## Lessons (pass once), challenges (bronze / silver / gold by accuracy, never speed), situations on a little street
## (traffic light, pedestrian, car pulling out) and the combined courtyard test (needed before missions 8 and 15).
## Pure game logic (no drawing: ArenaView draws it), so the headless tests drive it. Progress lives in the story save
## (G.career().story.arena = {id: {pass, medal, tries, paid: [..]}}); money goes to the story savings.
## Positions are palace-local (lx, ly) unless a name says world. You open the menu by stopping at the board just inside
## the arena gate.

signal note(kind: String, title: String, text: String)
signal result(id: String, title: String, lines: Array, ok: bool)
signal record(rec: Dictionary)
signal menu()
signal changed()          # layouts / cones changed: ArenaView redraws

const TIERS := ["gold", "silver", "bronze"]
const FWD := 2.3          # bumper from the car's centre
const HW := 0.95          # half width
const AX_F := 1.4         # front axle
const AX_R := -1.35       # rear axle
const TRACK := 0.8        # half track (wheel centres)

var st: Story
var D: Dictionary
var LS: Dictionary
var A: Dictionary         # the save: st.S.arena
var lay := {}             # id -> the current layout's numbers
var cones := {}           # id -> [{p: Vector2 local, hit: bool, fall: Vector2}]
var cur := ""             # the running exercise ("" = none)
var phase := ""           # "wait" (go to the start) · "run"
var R := {}               # this run
var T := {}               # the test {steps, i, t0}
var rng := RandomNumberGenerator.new()
# the little street's moving parts (local)
var light := "green"
var light_t := 0.0
var ped := Vector2.ZERO
var ped_on := false
var pull := {}            # {p: Vector2, a, v, s (metres moved), on, done}
var props: Array = []     # solids of the parked cars (world dicts, also in world.solids)
var _board_t := 0.0
var _board_said := false
var _conn: Drive = null
var _street_home := false  # the car that pulled out drives home once you are away from it

func _init(story: Story) -> void:
	st = story
	D = G.data.get("arena", {})
	LS = st.LS
	if not st.S.has("arena"):
		st.S.arena = {}
	A = st.S.arena
	for x in exercises():
		if not A.has(x.id):
			A[x.id] = {"pass": false, "medal": "", "tries": 0, "paid": []}
		roll(x.id)
	_reset_street()
	_props()

var d: Drive:
	get:
		return st.d

func P() -> Palace:
	return st.P

func exercises() -> Array:
	return D.get("list", [])

func ex(id: String) -> Dictionary:
	for x in exercises():
		if x.id == id:
			return x
	return {}

func busy() -> bool:
	return cur != ""

# ---------------------------------------------------------------- layouts (presets + a small random change)
func roll(id: String) -> void:
	var x := ex(id)
	var L := {}
	var ps: Array = x.get("presets", [])
	if not ps.is_empty():
		L = (ps[rng.randi_range(0, ps.size() - 1)] as Dictionary).duplicate()
	for k in x.get("jitter", {}):
		L[k] = float(L.get(k, 0.0)) + rng.randf_range(-1.0, 1.0) * float(x.jitter[k])
	if L.has("from"):
		L.target = rng.randi_range(int(L.from), int(L.to))
	lay[id] = L
	_build_cones(id)

func _build_cones(id: String) -> void:
	var x := ex(id)
	var L: Dictionary = lay[id]
	var out: Array = []
	match id:
		"reverse":
			var ln: Dictionary = x.lane
			var y := float(ln.yN) + 3.0
			while y >= float(ln.yS) - 3.01:
				for sd in [-1.0, 1.0]:
					out.append({"p": Vector2(float(ln.x) + sd * (float(L.hw) + 0.25), y), "hit": false})
				y -= 4.0
		"slalom":
			for i in int(x.line.cones):
				out.append({"p": Vector2(float(x.line.x), float(x.line.y0) - i * float(L.gap)), "hit": false})
		"narrow":
			var c: Dictionary = x.corr
			var y := float(c.y0)
			while y >= float(c.y1) - 0.01:
				for sd in [-1.0, 1.0]:
					out.append({"p": Vector2(corr_x(y) + sd * (float(L.w) / 2.0 + 0.2), y), "hit": false})
				y -= float(c.step)
	cones[id] = out

## the narrow passage's centre line (a jog of `jog` metres over 6 m in the middle)
func corr_x(y: float) -> float:
	var c: Dictionary = ex("narrow").corr
	var L: Dictionary = lay.get("narrow", {})
	var mid := (float(c.y0) + float(c.y1)) / 2.0
	var f := clampf((mid + 3.0 - y) / 6.0, 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	return float(c.x) + float(L.get("jog", 0.0)) * f

func last_slalom_y() -> float:
	var x := ex("slalom")
	return float(x.line.y0) - (int(x.line.cones) - 1) * float(lay.slalom.gap)

## three-point street: north edge yN, width w -> (south, north)
func street3() -> Vector2:
	var s: Dictionary = ex("threept").street
	return Vector2(float(s.yN) - float(lay.threept.w), float(s.yN))

## bays: centre (local), heading, half width, half depth
func bay_of(id: String, i: int) -> Dictionary:
	var r: Dictionary = ex(id).row
	if id == "bay":
		return {"c": Vector2(float(r.x0) + (i + 0.5) * float(r.w), float(r.yBack) + float(r.depth) / 2.0), "a": PI, "hw": float(r.w) / 2.0, "hd": float(r.depth) / 2.0}
	return {"c": Vector2(float(r.x0) + i * float(r.step), float(r.yC)), "a": deg_to_rad(float(r.heading)), "hw": float(r.w) / 2.0, "hd": float(r.depth) / 2.0}

func target_bay(id: String) -> Dictionary:
	return bay_of(id, int(lay[id].target))

## the parallel-parking gap: centre, length, the parked cars' centres (local)
func par() -> Dictionary:
	var k: Dictionary = ex("parallel").kerb
	var g := float(lay.parallel.gap)
	var px := float(k.x) + 0.25 + 0.92
	return {"kx": float(k.x), "yc": float(k.yC), "gap": g, "front": Vector2(px, float(k.yC) - g / 2.0 - 2.35), "rear": Vector2(px, float(k.yC) + g / 2.0 + 2.35)}

# ---------------------------------------------------------------- the parked cars (solids: touching one = a touch)
func _props() -> void:
	if P() == null or P().world == null:
		return
	for s in props:
		P().world.solids.erase(s)
	props.clear()
	var pp := par()
	for c in [[pp.front, PI], [pp.rear, PI], [pull.p, float(pull.a)]]:   # #17: turned like the drawn car (prop_poses)
		var w := P().L(c[0].x, c[0].y)
		var s := {"x": w.x, "y": w.y, "a": c[1], "w": 1.84, "d": 4.7, "pal": true, "draw": false, "what": "You touched a parked car", "arena": true, "h": 1.5}
		P().world.solids.append(s)
		props.append(s)

func prop_poses() -> Array:
	## world poses of the three parked cars [{x, y, a}] (ArenaView puts a car on each)
	var pp := par()
	var out: Array = []
	for c in [[pp.front, PI], [pp.rear, PI], [pull.p, float(pull.a)]]:
		var w := P().L(c[0].x, c[0].y)
		out.append({"x": w.x, "y": w.y, "a": c[1]})
	return out

func _reset_street() -> void:
	var s: Dictionary = D.street
	light = "green"; light_t = 0.0
	ped = Vector2(float(s.zebra.from), float(s.zebra.y)); ped_on = false
	pull = {"p": Vector2(float(s.pullout.x), float(s.pullout.y)), "a": PI, "v": 0.0, "s": 0.0, "on": false, "done": false}
	if props.size() == 3:
		var w := P().L(pull.p.x, pull.p.y)
		props[2].x = w.x; props[2].y = w.y

# ---------------------------------------------------------------- the car (local)
func q() -> Vector2:
	return st.local(d.sim.x, d.sim.y)

func wheels() -> Array:
	var c := q(); var f := G.F(d.sim.a); var r := G.RT(d.sim.a)
	return [c + f * AX_F + r * TRACK, c + f * AX_F - r * TRACK, c + f * AX_R + r * TRACK, c + f * AX_R - r * TRACK]

func corners() -> Array:
	var c := q(); var f := G.F(d.sim.a); var r := G.RT(d.sim.a)
	return [c + f * FWD + r * HW, c + f * FWD - r * HW, c - f * FWD + r * HW, c - f * FWD - r * HW]

func _knocks(id: String) -> int:
	## knocks over any cone of `id` the car's body is on now; returns how many fell this frame
	var n := 0
	var c := q(); var f := G.F(d.sim.a); var r := G.RT(d.sim.a)
	for k in cones.get(id, []):
		if k.hit:
			continue
		var rel: Vector2 = k.p - c
		if absf(rel.dot(f)) < FWD + 0.2 and absf(rel.dot(r)) < HW + 0.2:
			k.hit = true; k.fall = f
			n += 1
	if n > 0:
		changed.emit()
	return n

# ---------------------------------------------------------------- menu (stop at the board inside the arena gate)
func at_board() -> bool:
	var b: Dictionary = D.board
	var p := q()
	return p.x > float(b.x0) and p.x < float(b.x1) and p.y > float(b.y0) and p.y < float(b.y1)

func status(id: String) -> String:
	var s: Dictionary = A.get(id, {})
	var x := ex(id)
	if x.kind == "challenge":
		return str(s.medal).to_upper() if str(s.get("medal", "")) != "" else ("tried" if int(s.get("tries", 0)) > 0 else "new")
	return "✓ passed" if bool(s.get("pass", false)) else ("tried" if int(s.get("tries", 0)) > 0 else "new")

func group_text(key: String) -> String:
	var t := ""
	for g in D.groups:
		if g.key == key:
			t = str(g.text) + "\n\n"
	for x in exercises():
		if x.kind == key:
			t += "%d · %s — %s\n" % [int(x.n), str(x.title), status(x.id)]
	if key == "challenge":
		var p: Dictionary = D.pay
		t += "\nFirst bronze SAR %d · first silver SAR %d · first gold SAR %d." % [int(p.bronze), int(p.silver), int(p.gold)]
	return t

func group_list(key: String) -> Array:
	var out: Array = []
	for x in exercises():
		if x.kind == key:
			out.append(["%d · %s" % [int(x.n), str(x.title)], x.id])
	return out

func menu_text() -> String:
	var t := "Practise here as often as you like: no fines inside the palace, nothing to lose.\n\n"
	for g in D.groups:
		var n := 0; var done := 0
		for x in exercises():
			if x.kind == g.key:
				n += 1
				if bool(A[x.id].get("pass", false)):
					done += 1
		t += "%s — %d of %d done\n" % [str(g.title), done, n]
	if cur != "":
		t += "\nNow: %s." % str(ex(cur).title if T.is_empty() else ex("test").title)
	return t

# ---------------------------------------------------------------- start / stop an exercise
func begin(id: String) -> void:
	var x := ex(id)
	if x.is_empty():
		return
	cancel(false)
	if st.phase == "brief":
		st.phase = ""   # the mission briefing was left open: practice instead ("Later")
	A[id].tries = int(A[id].get("tries", 0)) + 1
	st.save()
	if x.kind == "test":
		T = {"steps": x.steps.duplicate(), "i": 0, "t0": 0.0}
		for sid in T.steps:
			roll(sid)
		_begin_step(str(T.steps[0]))
		note.emit("hint", "Courtyard test · part 1 of %d" % T.steps.size(), str(ex(str(T.steps[0])).how))
		return
	roll(id)
	_begin_step(id)
	note.emit("hint", str(x.title), str(x.how))

func _begin_step(id: String) -> void:
	cur = id
	phase = "wait"
	R = {"t": 0.0, "moves": 0, "dir": 0, "touch": 0, "knock": 0, "dist": 0.0, "still": 0.0, "near": false}
	if ex(id).kind in ["challenge"] and id in ["bay", "angled", "parallel"]:
		phase = "run"   # parking: no start box — the moves count once you are near the bay
	if ex(id).kind == "situation":
		_reset_street()
	changed.emit()

func cancel(say := true) -> void:
	if cur == "":
		return
	cur = ""; phase = ""; R = {}; T = {}
	_reset_street()
	changed.emit()
	if say:
		note.emit("hint", "Practice stopped", "Stop at the board inside the arena gate to choose again.")

func objective() -> String:
	var x := ex(cur)
	var pre := ("Test %d/%d · " % [int(T.i) + 1, T.steps.size()]) if not T.is_empty() else ""
	var far := ""
	var gw := guide_world()
	if gw != Vector2.INF and d:
		var dist := Vector2(d.sim.x, d.sim.y).distance_to(gw)
		if dist > 12.0:
			far = " (gold arrow · %d m)" % int(dist)
	match cur:
		"start": return pre + ("Drive to lane 1 and stop in the green START zone, nose south" + far + "." if phase == "wait" else "Move off gently, then stop with your bumper in the STOP zone.")
		"reverse": return pre + ("Drive into lane 2 heading south and stop in its south box" + far + "." if phase == "wait" else "Select R and reverse straight back into the north box.")
		"slalom":
			if phase == "wait":
				return pre + "Slalom: drive to the gold arrow at the north end of the cone row, then go south at walking pace" + far + "."
			var i := int(R.get("ni", 0))
			var n: int = (cones.get("slalom", []) as Array).size()
			if i >= n:
				return pre + "Slalom: last cone passed — keep going straight south to finish."
			var sd := slalom_side()
			if sd == 0:
				return pre + "Slalom: cone 1 of %d — pass it on either side, then switch sides at every cone." % n
			# heading south: the car's right is west. Car east of the cone (+1) = the cone on your RIGHT
			return pre + "Slalom: cone %d of %d — keep it on your %s (follow the arrow)." % [i + 1, n, "RIGHT" if sd > 0 else "LEFT"]
		"narrow": return pre + ("Narrow passage: drive to the corridor entry and go south, centred" + far + "." if phase == "wait" else "Narrow passage: keep the car centred between the cones.")
		"threept": return pre + ("Stop in the start box of the painted street, nose east" + far + "." if phase == "wait" else "Turn round to face west. Wheels off the kerb lines.")
		"bay": return pre + "Park nose-in in bay %d (gold arrow), then P%s." % [int(lay.bay.target) + 1, far]
		"angled": return pre + "Park nose-in in the angled bay with the gold arrow, then P%s." % far
		"parallel": return pre + "Drive south past the gap (gold arrow), stop, then reverse into it by the kerb, then P%s." % far
		"light", "zebra", "pullout": return pre + ("Stop in the start box at the top of the little street, nose south" + far + "." if phase == "wait" else str(x.title) + ": drive south, carefully.")
	return ""

# ---------------------------------------------------------------- #22: where to go now (the gold arrow, the highlights)
## owner: "everything is highlighted and not highlighted at the same time … does not say where to go, just roam around
## until you get it right". The running exercise names ONE spot: {p: palace-local Vector2, lbl: short label} ({} = none).
func guide() -> Dictionary:
	if cur == "":
		return {}
	match cur:
		"start":
			if phase == "wait":
				var zn := float(LS.get("zoneN", float(LS.boxY) + 2.8)); var zs := float(LS.get("zoneS", float(LS.boxY) - 2.8))
				return {"p": Vector2(float(LS.lx), (zn + zs) * 0.5), "lbl": "Lane 1 · green START zone"}
			return {"p": Vector2(float(LS.lx), float(LS.lineY)), "lbl": "STOP zone"}
		"reverse":
			var x: Dictionary = ex("reverse").lane
			if phase == "wait":
				return {"p": Vector2(float(x.x), float(x.yS)), "lbl": "Lane 2 · south box"}
			return {"p": Vector2(float(x.x), float(x.yN)), "lbl": "Reverse to the north box"}
		"slalom":
			var x2 := ex("slalom")
			if phase == "wait":
				return {"p": Vector2(float(x2.line.x), float(x2.line.y0) + 4.0), "lbl": "Slalom entry · head south"}
			var i := int(R.get("ni", 0))
			var ks: Array = cones.get("slalom", [])
			if i < ks.size():
				var sd := slalom_side()
				var off: float = 1.6 * (float(sd) if sd != 0 else 1.0)
				return {"p": (ks[i].p as Vector2) + Vector2(off, 0.0), "lbl": "Cone %d" % (i + 1)}
		"narrow":
			if phase == "wait":
				var c: Dictionary = ex("narrow").corr
				return {"p": Vector2(corr_x(float(c.y0) + 3.0), float(c.y0) + 3.0), "lbl": "Corridor entry · head south"}
		"threept":
			if phase == "wait":
				var ys := street3()
				return {"p": Vector2(float(ex("threept").street.x0) + 8.0, ys.x + float(lay.threept.w) * 0.25), "lbl": "Start box · face east"}
		"bay", "angled":
			return {"p": target_bay(cur).c, "lbl": "Your bay"}
		"parallel":
			var pp := par()
			return {"p": Vector2(float(pp.kx) + 1.2, float(pp.yc)), "lbl": "The gap"}
		"light", "zebra", "pullout":
			if phase == "wait":
				var s2: Dictionary = D.street
				return {"p": Vector2((float(s2.x0) + float(s2.x1)) / 2.0, float(s2.startY)), "lbl": "Little street · start box"}
	return {}

## slalom: which side of the next cone the CAR should pass (+1 = east of it, -1 = west, 0 = either: the first cone)
func slalom_side() -> int:
	var sides: Array = R.get("side", [])
	if sides.is_empty():
		return 0
	return -int(signf(float(sides[-1])))

## the guide point in world coordinates (or Vector2.INF)
func guide_world() -> Vector2:
	var g := guide()
	if g.is_empty() or P() == null:
		return Vector2.INF
	return P().L((g.p as Vector2).x, (g.p as Vector2).y)

# ---------------------------------------------------------------- every frame while driving (story, no mission running)
func tick(dt: float) -> void:
	if d == null:
		return
	if _conn != d:
		_conn = d
		d.accident.connect(func(_w):
			if cur != "" and phase == "run":
				R.touch = int(R.touch) + 1)
	var sim := d.sim
	var stopped := absf(sim.v) < 0.15
	# the board: the practice menu
	if at_board() and stopped and sim.engine:
		_board_t += dt
		if _board_t > 0.6 and not _board_said and st.phase in ["", "brief"]:
			_board_said = true
			menu.emit()
	else:
		_board_t = 0.0
		if not at_board():
			_board_said = false
	_street_tick(dt)
	if cur == "":
		return
	R.t = float(R.t) + dt
	if not T.is_empty():
		T.t0 = float(T.t0) + dt
	if absf(sim.v) > 0.3 and (phase == "run" or cur in ["bay", "angled", "parallel"]):
		var s := int(signf(sim.v))
		if s != int(R.dir):
			R.dir = s
			if bool(R.near):
				R.moves = int(R.moves) + 1
	R.still = (float(R.still) + dt) if stopped else 0.0
	match cur:
		"start": _start_step(dt)
		"reverse": _reverse_step(dt)
		"slalom": _slalom_step()
		"narrow": _narrow_step()
		"threept": _threept_step()
		"bay", "angled", "parallel": _park_step()
		"light", "zebra", "pullout": _situation_step(dt)

func _start_box_ok(c: Vector2, hx: float, hy: float, head: float) -> bool:
	var p := q()
	return absf(p.x - c.x) < hx and absf(p.y - c.y) < hy and absf(d.sim.v) < 0.15 and d.sim.engine and absf(G.wrapA(d.sim.a - head)) < 0.35

# ---- lesson 1: smooth start + stop on the line (the mission-1 lane, same numbers)
func _start_step(dt: float) -> void:
	var sim := d.sim
	var p := q()
	if phase == "wait":
		var zn := float(LS.get("zoneN", float(LS.boxY) + 2.8)); var zs := float(LS.get("zoneS", float(LS.boxY) - 2.8))
		if _start_box_ok(Vector2(float(LS.lx), (zn + zs) * 0.5), float(LS.laneHw), (zn - zs) * 0.5, PI):
			phase = "run"
			R.merge({"acc": 0.0, "max_acc": 0.0, "hard": false, "vmax": 0.0, "v0": sim.v, "dist": 0.0})
			note.emit("hint", "Go", "Move off gently, about 15 km/h, stop with the front bumper ON the line.")
		return
	var a := (sim.v - float(R.v0)) / maxf(dt, 1e-4)
	R.v0 = sim.v
	R.acc = lerpf(float(R.acc), a, 1.0 - exp(-dt / 0.15))
	if sim.v < 4.0 and float(R.dist) < 15.0:
		R.max_acc = maxf(float(R.max_acc), float(R.acc))
	if float(R.acc) < -float(LS.hardDec) or sim.hard_brake_vib:
		R.hard = true
	R.vmax = maxf(float(R.vmax), sim.v)
	R.dist = float(R.dist) + absf(sim.v) * dt
	if absf(p.x - float(LS.lx)) > float(LS.laneHw) + 0.6 or p.y < float(LS.lineY) - 9.0 or sim.v < -0.3:
		_end(false, ["✗ Out of the lane: stay between the cones, forwards only."], {})
		return
	if float(R.dist) > 8.0 and float(R.still) > 0.6:
		var over := float(LS.lineY) - (p + G.F(sim.a) * FWD).y
		var smooth := float(R.max_acc) <= float(LS.smoothAcc)
		var fast := float(R.vmax) * 3.6 >= float(LS.minKmh)
		var on := absf(over) <= float(LS.lineOk)
		# First Hour: the same rules as mission 1 — a 4 m STOP zone, hard braking only a tip
		var lines: Array = [("✓ Gentle start." if smooth else "✗ Too quick off the mark: press the gas gently at first.")]
		if not fast:
			lines.append("✗ Too slow: get going a little (about 10–15 km/h) before you brake.")
		lines.append("✓ Stopped in the STOP zone." if on else ("✗ %.1f m %s the STOP zone." % [absf(over) - float(LS.lineOk), "past" if over > 0 else "short of"]))
		if bool(R.hard):
			lines.append("Tip: you braked hard — start braking a bit earlier and softer.")
		_end(smooth and fast and on, lines, {})

# ---- lesson 2: reversing straight
func _reverse_step(dt: float) -> void:
	var x: Dictionary = ex("reverse").lane
	var p := q()
	if phase == "wait":
		if _start_box_ok(Vector2(float(x.x), float(x.yS)), 0.9, float(x.box), PI):
			phase = "run"
			R.maxoff = 0.0; R.fwd = 0.0
			note.emit("hint", "Reverse", "Select R and reverse straight back into the north box. Use the mirrors or the reverse camera.")
		return
	R.knock = int(R.knock) + _knocks("reverse")
	R.dist = float(R.dist) + absf(d.sim.v) * dt
	if d.sim.v > 0.3:
		R.fwd = float(R.fwd) + d.sim.v * dt
	R.maxoff = maxf(float(R.maxoff), absf(p.x - float(x.x)))
	if p.y > float(x.yN) + float(x.box) + 3.0 or absf(p.x - float(x.x)) > 3.5:
		_end(false, ["✗ You left the lane. Reverse slowly, small steering moves."], {})
		return
	if float(R.dist) > 10.0 and float(R.still) > 0.8:
		var in_box := absf(p.y - float(x.yN)) <= float(x.box)
		var lines: Array = []
		lines.append("✓ No cone touched." if int(R.knock) == 0 else "✗ %d cone%s knocked over." % [int(R.knock), "" if int(R.knock) == 1 else "s"])
		lines.append(("✓ Stopped in the box." if in_box else "✗ Stop inside the north box (%.1f m off)." % absf(p.y - float(x.yN))))
		lines.append("Straightness: %.2f m off the centre line at most." % float(R.maxoff))
		if float(R.fwd) > 3.0:
			lines.append("✗ Reverse only: no driving forwards on the way back.")
		_end(int(R.knock) == 0 and in_box and float(R.fwd) <= 3.0, lines, {})

# ---- lesson 3: slalom
func _slalom_step() -> void:
	var x := ex("slalom")
	var p := q()
	var cx := float(x.line.x)
	if phase == "wait":
		if p.y < float(x.line.y0) + 6.0 and p.y > float(x.line.y0) and absf(p.x - cx) < 6.0 and absf(G.wrapA(d.sim.a - PI)) < 0.7 and d.sim.v > 0.3:
			phase = "run"
			R.side = []; R.ni = 0; R.prev_y = p.y
		return
	R.knock = int(R.knock) + _knocks("slalom")
	var ks: Array = cones.slalom
	var i := int(R.ni)
	if i < ks.size() and p.y <= (ks[i].p as Vector2).y and float(R.prev_y) > (ks[i].p as Vector2).y:
		(R.side as Array).append(p.x - cx)
		R.ni = i + 1
		if i == 0:
			changed.emit()   # #22: the gold weave line follows the side you chose for the first cone
	R.prev_y = p.y
	if absf(p.x - cx) > 8.0 or d.sim.v < -0.3:
		_end(false, ["✗ You left the slalom. Enter again from the north."], {})
		return
	if p.y < last_slalom_y() - 6.0:
		var sides: Array = R.side
		var alt := sides.size() == ks.size()
		var close := 0; var wide := 0
		for j in sides.size():
			if j > 0 and signf(sides[j]) == signf(sides[j - 1]):
				alt = false
			if absf(sides[j]) < float(x.minSide):
				close += 1
			if absf(sides[j]) > float(x.maxSide):
				wide += 1
		var lines: Array = []
		lines.append("✓ No cone touched." if int(R.knock) == 0 else "✗ %d cone%s knocked over." % [int(R.knock), "" if int(R.knock) == 1 else "s"])
		lines.append("✓ Cones passed on alternate sides." if alt else "✗ Pass the cones on alternate sides: left, right, left…")
		if wide > 0:
			lines.append("✗ Too wide round a cone: keep the weave tight.")
		_end(int(R.knock) == 0 and alt and wide == 0, lines, {})

# ---- challenge: narrow passage
func _narrow_step() -> void:
	var c: Dictionary = ex("narrow").corr
	var p := q()
	if phase == "wait":
		if p.y < float(c.y0) + 4.0 and p.y > float(c.y0) - 1.0 and absf(p.x - corr_x(p.y)) < 2.0 and absf(G.wrapA(d.sim.a - PI)) < 0.6 and d.sim.v > 0.3:
			phase = "run"; R.maxoff = 0.0
		return
	R.knock = int(R.knock) + _knocks("narrow")
	if p.y < float(c.y0) and p.y > float(c.y1):
		R.maxoff = maxf(float(R.maxoff), absf(p.x - corr_x(p.y)))
	if d.sim.v < -0.3 or absf(p.x - corr_x(p.y)) > 4.0:
		_end(false, ["✗ You left the corridor. Enter again from the north."], {})
		return
	if p.y < float(c.y1) - 4.0:
		var lines: Array = ["✓ No cone touched." if int(R.knock) == 0 else "✗ %d cone%s knocked over." % [int(R.knock), "" if int(R.knock) == 1 else "s"],
			"Centred within %.2f m (gold ≤ 0.12, silver ≤ 0.25)." % float(R.maxoff)]
		_end(int(R.knock) == 0, lines, {"maxoff": float(R.maxoff)})

# ---- challenge: three-point turn
func _threept_step() -> void:
	var s: Dictionary = ex("threept").street
	var ys := street3()
	var p := q()
	if phase == "wait":
		if _start_box_ok(Vector2(float(s.x0) + 8.0, ys.x + float(lay.threept.w) * 0.25), 3.0, 1.2, PI / 2):
			phase = "run"; R.near = true; R.moves = 0; R.dir = 0
			note.emit("hint", "Turn round", "Face west in as few moves as you can. No wheel on the kerb lines.")
		return
	for w in wheels():
		if w.y < ys.x or w.y > ys.y:
			_end(false, ["✗ A wheel touched the kerb line. Stop earlier, then change direction."], {})
			return
	if p.x < float(s.x0) - 3.0 or p.x > float(s.x1) + 3.0:
		_end(false, ["✗ You left the street: turn round inside it."], {})
		return
	if float(R.still) > 0.8 and int(R.moves) >= 2 and absf(G.wrapA(d.sim.a + PI / 2)) < deg_to_rad(15.0):
		_end(int(R.touch) == 0, ["✓ Facing west, wheels off the kerbs." if int(R.touch) == 0 else "✗ You touched something.",
			"Moves: %d (gold ≤ 3, silver ≤ 5, bronze ≤ 7)." % int(R.moves)], {"moves": int(R.moves)})

# ---- challenges: bay, angled and parallel parking (judged when you select P)
func _park_step() -> void:
	var p := q()
	var tgt := target_bay(cur) if cur != "parallel" else {"c": Vector2(par().kx + 1.17, par().yc), "a": PI}
	if not bool(R.near) and p.distance_to(tgt.c) < 14.0:
		R.near = true; R.moves = 1 if absf(d.sim.v) > 0.3 else 0
		R.dir = int(signf(d.sim.v))
	if not (d.sim.sel == "P" and float(R.still) > 0.5) or bool(R.get("judged", false)):
		if d.sim.sel != "P":
			R.judged = false
		return
	if p.distance_to(tgt.c) > 8.0:
		return   # parked somewhere else
	R.judged = true
	var ang := rad_to_deg(absf(G.wrapA(d.sim.a - float(tgt.a))))
	var lines: Array = []
	if cur == "parallel":
		var pp := par()
		var r := G.RT(d.sim.a)
		var cs := corners()
		var gap := 99.0
		for k in cs:   # the kerb side = the car's right side (heading south: west)
			if (k - p).dot(r) > 0.0:
				gap = minf(gap, k.x - float(pp.kx))
		var front_y := p.y - absf(G.F(d.sim.a).y) * FWD
		var rear_y := p.y + absf(G.F(d.sim.a).y) * FWD
		var inside := front_y > (pp.front as Vector2).y + 2.35 - 0.05 and rear_y < (pp.rear as Vector2).y - 2.35 + 0.05
		var on_kerb := wheels().any(func(w): return w.x < float(pp.kx))
		lines.append(("✓ In the gap." if inside else "✗ Not fully in the gap between the cars."))
		lines.append(("✗ A wheel is on the kerb." if on_kerb else "✓ %.2f m from the kerb (gold ≤ 0.30)." % maxf(gap, 0.0)))
		lines.append("Angle %.1f° · moves %d · touches %d." % [ang, int(R.moves), int(R.touch)])
		_end(inside and not on_kerb and int(R.touch) == 0, lines, {"gap": maxf(gap, 0.0), "ang": ang, "moves": int(R.moves)})
		return
	var f := G.F(float(tgt.a)); var r2 := G.RT(float(tgt.a))
	var inside := true
	for w in wheels():
		var rel: Vector2 = w - tgt.c
		if absf(rel.dot(r2)) > float(tgt.hw) or absf(rel.dot(f)) > float(tgt.hd):
			inside = false
	var nose: Vector2 = p + G.F(d.sim.a) * FWD - tgt.c
	if nose.dot(f) > float(tgt.hd) + 0.1:
		inside = false   # past the back line
	var off := absf((p - tgt.c).dot(r2))
	lines.append(("✓ Inside the lines." if inside else "✗ Not inside the bay lines."))
	lines.append("Centred %.2f m · angle %.1f° · moves %d (gold: ≤ 0.20 m, ≤ 3°, ≤ 2 moves)." % [off, ang, int(R.moves)])
	if int(R.touch) > 0:
		lines.append("✗ You touched something.")
	_end(inside and int(R.touch) == 0, lines, {"off": off, "ang": ang, "moves": int(R.moves)})

# ---- situations on the little street
func _situation_step(dt: float) -> void:
	var s: Dictionary = D.street
	var p := q()
	if phase == "wait":
		if _start_box_ok(Vector2((float(s.x0) + float(s.x1)) / 2.0, float(s.startY)), 1.6, 3.0, PI):
			phase = "run"; R.mingap = 99.0; R.crossed = false; R.waited = false
			_reset_street()
			note.emit("hint", str(ex(cur).title), "Drive south at about 20–30 km/h.")
		return
	var front := p.y - FWD
	match cur:
		"light":
			var ly := float(s.light.y)
			if light == "green" and not bool(R.get("trig", false)) and d.sim.v > 1.5:
				var v := d.sim.v
				if front - ly < maxf(22.0, v * v / 6.0 + v + 6.0):
					R.trig = true; light = "amber"; light_t = 0.0
			if front < ly and not bool(R.crossed):
				R.crossed = true
				if light != "green":
					_end(false, ["✗ You crossed the line on %s. Amber means stop if you safely can." % light], {})
					return
			if light == "red" and absf(d.sim.v) < 0.2 and front > ly - 0.5:
				R.waited = true
		"zebra":
			var zy := float(s.zebra.y); var zh := float(s.zebra.hw)
			if not ped_on and front - (zy + zh) < float(s.zebra.wake) and ped.x < float(s.zebra.to):
				ped_on = true
			var walking := ped_on and ped.x < float(s.zebra.to) - 0.3
			var on_z := front < zy + zh and p.y + FWD > zy - zh
			if walking and on_z:
				_end(false, ["✗ You drove onto the crossing while someone was crossing. Stop before the zebra and wait."], {})
				return
			R.mingap = minf(float(R.mingap), p.distance_to(ped))
			if walking and absf(d.sim.v) < 0.2 and front > zy + zh:
				R.waited = true
		"pullout":
			var pp: Vector2 = pull.p
			if not bool(pull.on) and p.y > pp.y and p.y - pp.y < float(s.pullout.wake):
				pull.on = true
			if absf(p.x - pp.x) < 2.3 and p.y > pp.y:
				R.mingap = minf(float(R.mingap), (p.y - FWD) - (pp.y + 2.35))
	var ok_lane := wheels().all(func(w): return w.x > float(s.x0) - 0.6 and w.x < float(s.x1) + 0.6)
	if not ok_lane:
		_end(false, ["✗ You left the street. Stay on it, slow down instead."], {})
		return
	if d.sim.v < -0.3 and cur != "pullout":
		_end(false, ["✗ No reversing on the street."], {})
		return
	var end := p.y < float(s.endY)
	if cur == "pullout" and bool(pull.done) and (float(R.still) > 1.0 or p.y < pp_end_y()):
		end = true
	if end:
		var lines: Array = []
		var ok := int(R.touch) == 0
		match cur:
			"light":
				ok = ok and bool(R.crossed)
				lines.append("✓ Stopped for the light and went on green." if bool(R.waited) else "✓ Through on green.")
			"zebra":
				ok = ok and bool(R.waited) and float(R.mingap) >= 2.5
				lines.append("✓ You stopped and let them cross." if bool(R.waited) else "✗ Stop before the crossing when someone is waiting.")
			"pullout":
				var g := float(R.mingap)
				ok = ok and g >= float(s.pullout.gapOk)
				lines.append(("✓ You gave the car room (closest %.1f m)." % g) if g >= float(s.pullout.gapOk) else ("✗ Too close: %.1f m. Cover the brake near parked cars." % maxf(g, 0.0)))
		if int(R.touch) > 0:
			lines.append("✗ You touched something.")
		_end(ok, lines, {})

func pp_end_y() -> float:
	return float(D.street.pullout.y) - 6.0

## the light, the pedestrian and the car pulling out move on their own (also between runs: back to rest)
func _street_tick(dt: float) -> void:
	var s: Dictionary = D.street
	if _street_home and cur == "" and (q().distance_to(pull.p) > 12.0 or not bool(pull.on)):
		_street_home = false
		_reset_street()
		changed.emit()
	if light == "amber":
		light_t += dt
		if light_t > float(s.light.amber):
			light = "red"; light_t = 0.0
	elif light == "red":
		light_t += dt
		var waited := cur == "light" and bool(R.get("waited", false))
		if light_t > float(s.light.red) and (waited or light_t > float(s.light.red) * 2.5):
			light = "green"; light_t = 0.0
	if ped_on and ped.x < float(s.zebra.to):
		ped.x = minf(ped.x + float(s.zebra.walk) * dt, float(s.zebra.to))
	if bool(pull.on) and not bool(pull.done):
		pull.v = minf(float(pull.v) + 2.0 * dt, float(s.pullout.speed))
		pull.s = float(pull.s) + float(pull.v) * dt
		var x0 := float(s.pullout.x); var x1 := (float(s.x0) + float(s.x1)) / 2.0
		var k := smoothstep(0.0, 11.0, float(pull.s))
		var np := Vector2(lerpf(x0, x1, k), float(s.pullout.y) - float(pull.s))
		var dv := np - (pull.p as Vector2)
		if dv.length() > 1e-4:
			pull.a = atan2(dv.x, dv.y)
		pull.p = np
		if float(pull.s) > 15.0:
			pull.done = true; pull.v = 0.0; pull.a = PI
		if props.size() == 3:
			var w := P().L(np.x, np.y)
			props[2].x = w.x; props[2].y = w.y
			props[2].w = 1.84 + absf(sin(float(pull.a))) * 2.8   # roughly the turned car's box
			props[2].d = 4.7 - absf(sin(float(pull.a))) * 2.8

# ---------------------------------------------------------------- results, medals, money
func medal(id: String, m: Dictionary) -> String:
	var tiers: Dictionary = ex(id).get("tiers", {})
	for t in TIERS:
		var ok := true
		var tier: Dictionary = tiers.get(t, {})
		for k in tier:
			if float(m.get(k, 1e9)) > float(tier[k]):
				ok = false
		if ok and tiers.has(t):
			return t
	return ""

func _end(ok: bool, lines: Array, metrics: Dictionary) -> void:
	var id := cur
	var x := ex(id)
	var md := ""
	if ok and x.kind == "challenge":
		md = medal(id, metrics)
		ok = md != ""
		if not ok:
			lines.append("✗ Not accurate enough for a medal yet.")
	# the combined test: the next part, or the test's result
	if not T.is_empty():
		var n: int = T.steps.size()
		if ok and int(T.i) + 1 < n:
			T.i = int(T.i) + 1
			var nx := str(T.steps[T.i])
			_begin_step(nx)
			note.emit("good", "Part %d passed ✓ — part %d of %d" % [int(T.i), int(T.i) + 1, n], str(ex(nx).how))
			return
		var tlines: Array = ["Part %d · %s:" % [int(T.i) + 1, str(ex(id).title)]] + lines
		cur = "test"
		_finish("test", ok, tlines, "")
		return
	_finish(id, ok, lines, md)

func _finish(id: String, ok: bool, lines: Array, md: String) -> void:
	var x := ex(id)
	var s: Dictionary = A[id]
	var pay: Dictionary = D.pay
	var got := 0
	if ok:
		s["pass"] = true
		if x.kind == "challenge":
			lines.push_front("%s medal!" % md.to_upper())
			var old := str(s.get("medal", ""))
			if old == "" or TIERS.find(md) < TIERS.find(old):
				s.medal = md
			for t in ["bronze", "silver", "gold"]:
				if TIERS.find(t) >= TIERS.find(md) and not (s.paid as Array).has(t):
					(s.paid as Array).append(t); got += int(pay[t])
		elif not (s.paid as Array).has("pass"):
			(s.paid as Array).append("pass"); got += int(pay.get(x.kind, 0))
	if got > 0:
		st.S.savings = int(st.S.get("savings", 0)) + got
		lines.append("Reward: SAR %d added to your savings." % got)
	if not ok:
		lines.append("Try again whenever you like: no penalty.")
	var secs := int(R.get("t", 0.0)) if T.is_empty() else int(T.t0)
	var rec := {"what": "a-" + id, "ok": ok, "at": int(Time.get_unix_time_from_system()), "fines": 0, "mistakes": 0, "secs": secs, "medal": md}
	st.S.log.append(rec)
	if st.S.log.size() > 200:
		st.S.log = st.S.log.slice(-200)
	st.save()
	record.emit(rec)
	cur = ""; phase = ""; R = {}; T = {}
	_street_home = true
	changed.emit()
	var head := ("%s — %s" % [str(x.title), md.to_upper()]) if md != "" else ("%s — %s" % [str(x.title), "Passed" if ok else "Try again"])
	result.emit(id, head, lines, ok)

## for the learner record
func summary() -> String:
	var t := "\nCourtyard arena\n"
	for x in exercises():
		t += "%d · %s: %s\n" % [int(x.n), str(x.title), status(x.id)]
	return t

func test_passed() -> bool:
	return bool(A.get("test", {}).get("pass", false))
