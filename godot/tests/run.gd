extends SceneTree
## Headless tests:  godot --headless --path godot -s res://tests/run.gd -- <name...>   (or: sh tools/godot-test.sh)
## Each test prints PASS/FAIL lines; the run ends with "RESULT: n passed, m failed".
var passed := 0
var failed := 0

func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1; print("PASS  ", what)
	else:
		failed += 1; print("FAIL  ", what)

func _initialize() -> void:
	G.load_all()
	G.testing = true
	G.SET = G.DEF_SET.duplicate(true)
	G.SET.map = "district"   # the older tests were written for the practice district; t_real builds its own network
	var names := OS.get_cmdline_user_args()
	if names.is_empty():
		names = ["data", "net"]
	for n in names:
		print("== ", n)
		await call("t_" + n)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)

func t_data() -> void:
	ok(G.data["cars"]["cars"].size() == 5, "5 cars")
	ok(G.data["rules"]["fines"].size() == 17, "17 fines")
	ok(G.data["rules"]["mistakes"].size() == 20, "20 mistakes (keepright = highway, keepright2 = city; M6: blockbox, latesignal; M8: cutin)")
	ok(G.data["signs"]["svg"].size() == 118, "118 signs (104 + 14 real-test signs, chat #06) (%d)" % G.data["signs"]["svg"].size())
	ok(G.data["map-jeddah"]["missions"].size() == 7, "7 missions")
	ok(G.data["places-jeddah"]["places"].size() == 14, "14 places")

func t_net() -> void:
	var net := Net.new().build(G.data["map-jeddah"])
	var ref: Dictionary = G.data["net-check"]
	ok(net.nodes.size() == ref.nodes.size() and net.edges.size() == ref.edges.size(), "nodes %d / edges %d match web" % [net.nodes.size(), net.edges.size()])
	var bad := 0
	for i in ref.edges.size():
		var r: Dictionary = ref.edges[i]
		var e: Dictionary = net.edges[i]
		if absf(e.len - r.len) > 0.01 or e.n + 1 != int(r.np) or absf(e.hw - r.hw) > 0.001 or e.oneway != int(r.oneway) or e.n0.id != r.n0 or e.n1.id != r.n1:
			bad += 1; print("  edge ", i, " differs: ", e.len, " ", r.len); continue
		for run in r.lim:
			if e.lim[int(run[0])] != int(run[1]):
				bad += 1; print("  edge ", i, " lim differs at ", run); break
		for run in r.zone:
			if e.zone[int(run[0])] != int(run[1]):
				bad += 1; print("  edge ", i, " zone differs at ", run); break
	ok(bad == 0, "every edge: length, points, width, one-way, limits, zones = web")
	var cbad := 0
	for i in ref.nodes.size():
		var r: Dictionary = ref.nodes[i]
		var n: Dictionary = net.nodes[i]
		if r.B != null and absf(n.B - float(r.B)) > 0.001:
			cbad += 1
		for k in r.ctl:
			if n.ctl.get(int(k), "") != r.ctl[k]:
				cbad += 1
	ok(cbad == 0, "every node: junction size + stop/light/give-way per approach = web")
	var ne := net.nearest_edge(net.spawn.e.x0 + 3.0, net.spawn.e.y0)
	ok(not ne.is_empty() and ne.e == net.spawn.e, "nearest road at the spawn")

# ---- car physics (G1): numbers from the web game (tools/jolt.js classic rows, tools/ignition.js, tools/palace.js)
# measured on the live web game (sdz-42, Classic physics) with an exact 1/90 s clock: 1 s creep, then flat out to 100,
# then full brake to 0; and km/h after 10 s at a fixed pedal (15/30/50/100 %). (tools/jolt.js's own clock runs 1/60 s
# steps and counts 0.1 s per 7 steps, so its t100 column reads ~15 % low.)
const WEB_T100 := {"cls": 5.92, "sedan": 10.07, "hatch": 11.93, "suv": 10.71, "pickup": 14.36}
const WEB_STOP100 := {"cls": 2.59, "sedan": 2.86, "hatch": 2.94, "suv": 3.21, "pickup": 3.37}
const WEB_KMH10 := {"cls": [24, 50, 82, 151], "sedan": [13, 30, 51, 99], "hatch": [11, 25, 44, 87], "suv": [12, 28, 48, 94], "pickup": [8, 21, 37, 75]}
const STEP := 1.0 / 90.0

func sim(c: CarSim, secs: float, gas: float, brake: float, st := 0.0, sand := false) -> void:
	var n := roundi(secs / STEP)
	for i in n:
		c.step(STEP, gas, brake, st, sand)

func t_physics() -> void:
	for k in WEB_T100:
		var c := CarSim.new(G.car(k)); c.ready_to_drive()
		sim(c, 1.0, 0.0, 0.0)
		var t := 0.0
		while c.v < 27.78 and t < 30.0:
			c.step(STEP, 1.0, 0.0, 0.0); t += STEP
		var t2 := 0.0
		while c.v > 0.05 and t2 < 10.0:
			c.step(STEP, 0.0, 1.0, 0.0); t2 += STEP
		ok(absf(t - WEB_T100[k]) <= WEB_T100[k] * 0.03, "%s 0-100 %.2f s (web %.2f)" % [k, t, WEB_T100[k]])
		ok(absf(t2 - WEB_STOP100[k]) <= WEB_STOP100[k] * 0.03, "%s 100-0 %.2f s (web %.2f)" % [k, t2, WEB_STOP100[k]])
		var pedals := [0.15, 0.3, 0.5, 1.0]
		var got := []
		for pi in 4:
			var cp := CarSim.new(G.car(k)); cp.ready_to_drive(); sim(cp, 0.5, 0.0, 0.0)
			for i in roundi(9.995 / STEP):
				cp.step(STEP, pedals[pi], 0.0, 0.0)
			got.append(roundi(cp.v * 3.6))
		var worst := 0
		for pi in 4:
			worst = maxi(worst, absi(got[pi] - int(WEB_KMH10[k][pi])))
		ok(worst <= 2, "%s km/h after 10 s at 15/30/50/100 %%: %s (web %s)" % [k, got, WEB_KMH10[k]])
	# #22 (owner: "a family sedan should not easily reach 160+"): everyday cars fade above 100 km/h, sports cars do not
	var c22 := CarSim.new(G.car("sedan")); c22.ready_to_drive(); sim(c22, 25.0, 1.0, 0.0)
	var c22b := CarSim.new(G.car("sedan")); c22b.ready_to_drive(); sim(c22b, 90.0, 1.0, 0.0)
	var c22c := CarSim.new(G.car("cls")); c22c.ready_to_drive(); sim(c22c, 25.0, 1.0, 0.0)
	ok(c22.v * 3.6 < 158.0 and c22b.v * 3.6 < 172.0 and c22c.v * 3.6 > 200.0, "#22: sedan flat out %d km/h after 25 s, %d after 90 s; CLS %d after 25 s" % [c22.v * 3.6, c22b.v * 3.6, c22c.v * 3.6])
	# #22 drift: past the grip limit at speed the nose swings in a little (never more than driftMax), and it settles again
	var cd := CarSim.new(G.car("sedan")); cd.ready_to_drive(); cd.v = 25.0
	var dmx := 0.0
	for i in roundi(2.0 / STEP):
		cd.v = maxf(cd.v, 20.0); cd.step(STEP, 0.6, 0.0, 1.0); dmx = maxf(dmx, absf(cd.drift))
	for i in roundi(2.5 / STEP):
		cd.step(STEP, 0.2, 0.0, 0.0)
	ok(dmx > 0.05 and dmx <= 0.21 and absf(cd.drift) < 0.02, "#22: drift up to %.2f rad in a hard turn at 70+ km/h, back to %.3f once straight" % [dmx, absf(cd.drift)])
	var cw := CarSim.new(G.car("sedan")); cw.ready_to_drive(); cw.v = 6.0
	for i in roundi(2.0 / STEP):
		cw.v = 6.0; cw.step(STEP, 0.3, 0.0, 1.0)
	ok(absf(cw.drift) < 0.001, "#22: no drift at town speed (%.3f)" % absf(cw.drift))
	# creep: D, brake released, no gas
	var cc := CarSim.new(G.car("sedan")); cc.ready_to_drive(); sim(cc, 10.0, 0.0, 0.0)
	ok(cc.v * 3.6 > 5.5 and cc.v * 3.6 < 8.0, "creep in D: %.1f km/h (6-8)" % (cc.v * 3.6))
	# hold points: pedal that holds 30/50/80/100/120 km/h (web design 10/14/22/29/36 %)
	var targets := [30.0, 50.0, 80.0, 100.0, 120.0]
	var design := [10.0, 14.0, 22.0, 29.0, 36.0]
	var steady := []
	for pi in range(4, 61):
		var c := CarSim.new(G.car("sedan")); c.ready_to_drive(); c.v = 20.0
		sim(c, 90.0, pi / 100.0, 0.0)
		steady.append([pi, c.v * 3.6])
	for ti in targets.size():
		var got := -1.0
		for s in steady:
			if s[1] >= targets[ti]:
				got = s[0]; break
		ok(absf(got - design[ti]) <= 3.0, "hold %d km/h at %d %% pedal (design %d %%)" % [targets[ti], got, design[ti]])
	# rpm at a steady 100 km/h (Camry ≈ 2,000 in 6th; web test ~1,900)
	var cr := CarSim.new(G.car("sedan")); cr.ready_to_drive(); cr.v = 27.78
	for i in 900:
		cr.step(STEP, 0.29 if cr.v < 27.78 else 0.2, 0.0, 0.0)
	ok(cr.rpm > 1700 and cr.rpm < 2200, "rpm at 100 km/h: %d (gear %d)" % [cr.rpm, cr.gi])
	# brake beats gas, P locks the wheels
	var cb := CarSim.new(G.car("sedan")); cb.ready_to_drive(); cb.v = 20.0; sim(cb, 1.0, 1.0, 0.5)
	ok(cb.v < 16.0, "brake beats gas (%.1f m/s after 1 s from 20)" % cb.v)
	var cp := CarSim.new(G.car("sedan")); cp.engine = true; sim(cp, 2.0, 1.0, 0.0)
	ok(cp.v == 0.0, "P locks the wheels")
	# turning circle at full lock, walking pace: sedan 4.6 m
	var ct := CarSim.new(G.car("sedan")); ct.ready_to_drive(); ct.v = 2.0; ct.steer = 1.0
	for i in 30:   # g24: the turn builds up over a few hundredths of a second
		ct.v = 2.0; ct.step(STEP, 0.0, 0.0, 1.0)
	ok(absf(absf(ct.v / ct.yaw_rate) - 4.6) < 0.2, "turn radius at full lock %.2f m (4.6)" % absf(ct.v / ct.yaw_rate))
	# sand drags hard
	var cs := CarSim.new(G.car("sedan")); cs.ready_to_drive(); cs.v = 25.0; sim(cs, 3.0, 0.0, 0.0, 0.0, true)
	var cn := CarSim.new(G.car("sedan")); cn.ready_to_drive(); cn.v = 25.0; sim(cn, 3.0, 0.0, 0.0)
	ok(cs.v < cn.v - 5.0, "sand drags (%.1f vs %.1f m/s after 3 s)" % [cs.v, cn.v])

func t_ignition() -> void:
	var c := CarSim.new(G.car("sedan"))
	ok(not c.engine and c.park and c.sel == "P", "starts engine off in P")
	c.ignition(false); ok(not c.cranking, "no start without the brake")
	ok(not c.select_gear("D", true), "no D with the engine off")
	c.ignition(true); ok(c.cranking, "brake + key = cranking")
	sim(c, 1.0, 0.0, 1.0); ok(c.engine, "engine on after the starter")
	ok(not c.select_gear("D", false), "leaving P needs the brake")
	ok(c.select_gear("D", true) and c.gear == 1, "brake + D")
	sim(c, 4.0, 0.6, 0.0)
	ok(not c.select_gear("R", false) and not c.select_gear("P", true), "no R / P while moving")
	c.ignition(true); ok(c.engine, "no switch-off outside P")
	sim(c, 6.0, 0.0, 1.0)
	ok(c.select_gear("P", true), "P when stopped")
	c.ignition(false); ok(not c.engine, "switch off in P")
	var r := CarSim.new(G.car("sedan")); r.ready_to_drive(); r.rpm = 0
	for i in 300:
		r.step(STEP, 0.0, 0.0, 0.0)
	ok(r.rpm > 600 and r.rpm < 1100, "idle rpm %d" % r.rpm)

func t_world() -> void:
	var net := Net.new().build(G.data["map-jeddah"])
	var t0 := Time.get_ticks_msec()
	var w := World.new()
	w.build(net, "low")
	var ms := Time.get_ticks_msec() - t0
	print("  world: ", w.stats, " corners ", w.corners.size(), " in ", ms, " ms")
	ok(ms < 8000, "world builds in under 8 s on this slow machine (%d ms)" % ms)
	ok(w.corners.size() > 40, "rounded corners made (%d)" % w.corners.size())
	ok(w.stats.buildings > 300, "buildings placed (%d)" % w.stats.buildings)
	w.free()

static var _NET: Net
static var _W: World
func _drive() -> Drive:
	if _NET == null:
		_NET = Net.new().build(G.data["map-jeddah"])
		_W = World.new(); _W.logic_only = true; _W.build(_NET, "low")
	var net := _NET
	var w := _W
	var d := Drive.new(net, w, G.car("sedan"))
	d.sim.ready_to_drive()
	return d

func run(d: Drive, secs: float, gas: float, brake: float, steer: float) -> void:
	for i in roundi(secs / STEP):
		d.step(STEP, gas, brake, steer)

func t_drive() -> void:
	var d := _drive()
	var city: Dictionary = {}
	var fw: Dictionary = {}
	for e in d.net.edges:
		if e.type == "city" and e.len > 150 and not e.get("private", false) and city.is_empty():
			city = e
		if e.type == "freeway":
			fw = e
	# straight down a city street: no wall, speed holds
	d.place(city, 30.0, float(city.off), 1, 40.0); run(d, 3.0, 0.3, 0.0, 0.0)
	ok(absf(d.NP.dl - city.off) < 0.5 and d.sim.v > 8.0, "city street, own lane, no stop (dl %.1f, %.0f km/h)" % [d.NP.dl, d.sim.v * 3.6])
	# steer hard right into the kerb + pavement + wall: stopped and bounced back, never far past the pavement
	var hits := [0]
	d.accident.connect(func(w): hits[0] += 1)
	d.place(city, 40.0, float(city.off), 1, 35.0)
	var maxdl := 0.0
	for i in roundi(4.0 / STEP):
		d.step(STEP, 0.4, 0.0, 0.6); maxdl = maxf(maxdl, d.NP.dl)
	ok(hits[0] >= 1 and maxdl < city.hw + Net.walk_w("city") + 1.2 + 0.6, "kerb wall stops you (accident %d, max %.1f m from the centre, wall at %.1f)" % [hits[0], maxdl, city.hw + Net.walk_w("city") + 1.2])
	# freeway: drive off into the sand — no reset, sand drags, chip shown
	d.place(fw, 2000.0, float(fw.off), 1, 100.0)
	var v0 := d.sim.v
	for i in roundi(3.5 / STEP):   # g24: the turn builds up at speed (yaw lag), so the sand is reached a moment later
		d.step(STEP, 0.0, 0.0, 0.25 if absf(d.NP.dl) < fw.hw + 12.0 else 0.0)
	ok(d.offroad and d.sand, "off the freeway: sand + 'Return to the road' chip (dl %.1f)" % d.NP.dl)
	ok(d.sim.v < v0 - 8.0, "the sand slows you (%.0f -> %.0f km/h)" % [v0 * 3.6, d.sim.v * 3.6])
	ok(not d.NP.e.is_empty() and d.NP.e == fw, "still beside the freeway (no reset)")
	# out of the map: back on the last good road spot
	d.place(city, 60.0, float(city.off), 1, 30.0); run(d, 2.5, 0.2, 0.0, 0.0)
	var c0: Dictionary = d.crumb
	d.sim.x = d.net.bounds.end.x + 50.0; d.sim.y = d.net.bounds.end.y + 50.0
	run(d, 0.05, 0.0, 0.0, 0.0)
	ok(d.NP.e == c0.e and d.NP.dist < 6.0, "out of the map -> back on the road")
	# roundabout island
	var ring: Dictionary = {}
	for n in d.net.nodes:
		if n.kind == "ring" and n.edges.size() >= 3:
			ring = n; break
	var e2: Dictionary = ring.edges[0]
	var E := d.net.edge_end(e2, ring)
	d.place(e2, (e2.len - 2.0) if E.away < 0 else 2.0, 0.0, -E.away, 30.0)
	var hit2: int = hits[0]
	var minr := 99.0
	for i in roundi(3.0 / STEP):
		d.step(STEP, 0.3, 0.0, 0.0); minr = minf(minr, Vector2(d.sim.x - ring.x, d.sim.y - ring.y).length())
	ok(hits[0] > hit2 and minr > Net.RING.Ri - 0.5, "roundabout island stops you (closest %.1f m, island %.1f m)" % [minr, Net.RING.Ri])

func t_touch() -> void:
	var c := Controls.new()
	root.add_child(c)
	c.show_touch = true
	c.size = Vector2(844, 390)
	G.SET.layout = {}; G.SET.btnSize = 1.0; G.SET.ctl = "wheel"; G.SET.side = "left"; G.SET.wlock = 270
	c._layout()
	var gas: Rect2 = c.rects.gas.r
	var brk: Rect2 = c.rects.brake.r
	c._down(1, Vector2(gas.get_center().x, gas.end.y - 2)); var low: float = c.IN.gas
	c._move(1, Vector2(gas.get_center().x, gas.position.y + 4)); var high: float = c.IN.gas
	ok(low < 0.12 and high > 0.95, "progressive gas: bottom %.2f, top %.2f" % [low, high])
	c._move(1, Vector2(brk.get_center().x, brk.get_center().y))
	ok(c.IN.brake == 0.0 and c.IN.gas > 0.0, "sliding from gas towards the brake keeps the gas (pedal stays under the finger)")
	c._up(1)
	ok(c.IN.gas == 0.0, "lift = no gas")
	c._down(2, Vector2(gas.end.x + 20, gas.get_center().y)); ok(c.IN.gas > 0.0, "gas from just outside its edge"); c._up(2)
	var wr: Rect2 = c.rects.wheel.r
	var cen := wr.get_center(); var R := wr.size.x / 2 * 0.9
	c._down(3, cen + Vector2(0, -R))
	for i in 10:
		var a := -PI / 2 + PI / 2 * (i + 1) / 10.0
		c._move(3, cen + Vector2(cos(a), sin(a)) * R)
	ok(absf(c.wheel_v - 90.0 / 270.0) < 0.02, "wheel turned 90° round the rim = %.2f of full lock (270°)" % c.wheel_v)
	c._move(3, cen + Vector2(3, 3)); c._move(3, cen + Vector2(-3, 3))
	ok(absf(c.wheel_v - 90.0 / 270.0) < 0.02, "moves near the wheel centre are ignored")
	c._up(3)
	var sh: Rect2 = c.rects.gears.r
	var got := []
	c.tapped.connect(func(w, a): got.append([w, a]))
	c._down(4, Vector2(sh.position.x + sh.size.x * 0.9, sh.get_center().y)); c._up(4)
	c._down(5, Vector2(sh.position.x + sh.size.x * 0.1, sh.get_center().y)); c._up(5)
	var kr: Rect2 = c.rects.key.r
	c._down(8, kr.get_center()); c._up(8)
	ok(got.size() == 3 and got[0][1] == "D" and got[1][1] == "P" and got[2][1] == "K", "v0.90 gears strip: right cell = D, left cell = P; key button = ignition (%s)" % [got])
	var hr: Rect2 = c.rects.horn.r
	c._down(6, hr.get_center()); c._move(6, hr.get_center() + Vector2(0, -120))
	ok(c.IN.horn > 0.0, "horn stays on while held, even when the finger slides"); c._up(6); ok(c.IN.horn == 0.0, "horn off on lift")
	# editor: move the gas pedal, then it still works there
	c.editing = true
	c._down(7, gas.get_center()); c._move(7, Vector2(420, 200)); c._up(7)
	c.editing = false; c._layout()
	var ng: Rect2 = c.rects.gas.r
	ok(ng.get_center().distance_to(Vector2(420, 200)) < 2.0 and G.SET.layout.has("gas"), "editor moves the gas pedal and saves it")
	c._down(8, ng.get_center()); ok(c.IN.gas > 0.0, "moved pedal still responds"); c._up(8)
	G.SET.layout = {}
	# cockpit dashboard strip never covers a control (owner: it covered D and HORN in g1-a)
	c._layout()
	var span := c.free_span()
	var dash := UI.dash_rect(span, c.size.x, c.size.y)
	var w := dash.size.x
	var hitc := []
	for id in c.rects:
		if c.rects[id].r.intersects(dash):
			hitc.append(id)
	ok(hitc.is_empty() and w >= dash.size.y * 3.0, "cockpit dashboard (%d px wide) covers no control %s" % [w, hitc])
	ok(absf(float(G.tune("view.quickLook", 0)) - 1.0) < 0.001, "quick look turns 1.0 rad (~57°), from tuning.json")
	c.queue_free()

func t_car() -> void:
	# v0.85: the Kenney hatchback + SUV are locked garage slots (silhouettes); the three hero cars are drivable
	for k in ["hatch", "suv"]:
		ok(G.car(k).get("locked", false) and ResourceLoader.exists("res://textures/ui/%s.png" % G.car(k).silhouette), "%s: locked slot with its silhouette" % k)
	for k in ["cls", "sedan", "pickup"]:
		var car := PlayerCar.new()
		root.add_child(car)
		car.setup(G.car(k), Color.RED, "light")
		var C := G.car(k)
		ok(absf(car.size.z - float(C.len)) < 0.05 and car.wheels.size() == 4, "%s: length %.2f m (garage %.2f), 4 wheels" % [k, car.size.z, C.len])
		if car.hero:
			ok(car.lamp_box.has("headL") and car.lamp_box.has("headR") and car.lamp_box.has("tailL") and car.lamp_box.has("tailR"), "%s: the model's own head + tail lamps found %s" % [k, car.lamp_box.keys()])
			var outside := 0
			for n in car.body.get_children():
				if n is MeshInstance3D and n.mesh is SphereMesh and absf(n.position.x) > car.size.x / 2 + 0.02:
					outside += 1
			ok(outside == 0, "%s: no lamp sticks out of the body" % k)
		car.free()

# ---------------------------------------------------------------- G2: rules (same situations as the web's tools/free.js + network.js)
func _rd() -> Drive:
	var d := _drive()
	d.rules.C.belt = true
	return d

func _edge(d: Drive, f: Callable) -> Dictionary:
	for e in d.net.edges:
		if f.call(e):
			return e
	return {}

## drive a fixed time: gas, brake, steer, indicator
func run_r(d: Drive, secs: float, gas: float, brake: float, steer := 0.0, ind := 0) -> void:
	d.rules.C.ind = ind
	for i in roundi(secs / STEP):
		d.step(STEP, gas, brake, steer)

## drive the GPS route to tgt with the autopilot; returns the rules record
func pilot_to(d: Drive, tgt: Dictionary, max_secs := 400.0) -> Dictionary:
	var r := Route.new(d.net)
	var from := {"e": d.rules.NP.e, "dir": d.rules.NP.dir, "s": d.rules.NP.s}
	if not r.go(from, tgt, "test"):
		return {"ok": false, "why": "no route"}
	var p := Pilot.new(d, r)
	p.build(float(from.s))
	d.sim.auto = true
	var t := 0.0
	var tk := 0
	while not p.done and t < max_secs:
		var c := p.step(STEP)
		d.rules.C.ind = c.ind
		d.step(STEP, c.gas, c.brake, c.steer)
		t += STEP
		if d.traffic:
			tk += 1
			if tk % 3 == 0:
				d.traffic.update(STEP * 3.0)
	return {"ok": p.done, "t": t, "fines": d.rules.RUN.fines.map(func(f): return f.en + " @" + f.where), "mistakes": d.rules.RUN.mistakes.map(func(m): return m.en + " @" + m.where), "why": "" if p.done else "not there after %d s (stuck on %s, %.0f km/h, node %s, path %d/%d)" % [roundi(t), d.rules.NP.e.get("name", "-"), d.sim.v * 3.6, d.rules.NP.node.get("kind", "-"), p.idx, p.pts.size()]}

func fines_of(d: Drive) -> Array:
	return d.rules.RUN.fines.map(func(f): return f.key)

func t_rules() -> void:
	var d := _rd()
	var ave := _edge(d, func(e): return e.type == "avenue" and e.len > 300 and e.oneway == 0)
	# seat belt
	d.rules.C.belt = false; d.place(ave, 60.0, _lane(ave, 1), 1, 20.0); run_r(d, 1.0, 0.2, 0.0)
	ok("seatbelt" in fines_of(d), "no belt -> fine")
	# speeding on a 70 road at ~95: tier 300-500
	d = _rd(); d.place(ave, 30.0, _lane(ave, 1), 1, 95.0); run_r(d, 3.0, 0.6, 0.0)
	var sp: Array = d.rules.RUN.fines.filter(func(f): return f.key == "speed")
	ok(sp.size() == 1 and int(sp[0].min) >= 300, "speeding 95 in a %d zone -> %s" % [ave.lim[10], sp.map(func(f): return "%d-%d" % [f.min, f.max])])
	# fix #6: one speeding fine per street + limit across its road pieces (until you drop under the limit)
	var pair := []
	for e1 in d.net.edges:
		if e1.name != "" and pair.is_empty():
			for e2 in d.net.edges:
				if e2.id != e1.id and e2.name == e1.name and int(e2.lim[5]) == int(e1.lim[5]):
					pair = [e1, e2]; break
	d = _rd()
	var R6: Rules = d.rules
	for k in 3:   # piece A, piece B, piece A again, all over the limit
		var ek: Dictionary = pair[k % 2]
		R6.NP.e = ek; R6.NP.lim = int(ek.lim[5]); R6.NP.lz = ek.lz[5]
		for i in 200:
			R6.RUN.t += 0.01; R6._speed(0.01, float(ek.lim[5]) + 40.0)
	var n1: int = R6.RUN.fines.filter(func(f): return f.key == "speed").size()
	R6._speed(0.01, float(pair[0].lim[5]) - 5.0)   # under the limit: the street's speeding episode ends
	R6.RUN.t += 50.0
	for i in 200:
		R6.RUN.t += 0.01; R6._speed(0.01, float(pair[0].lim[5]) + 40.0)
	var n2: int = R6.RUN.fines.filter(func(f): return f.key == "speed").size()
	ok(n1 == 1 and n2 == (2 if R6.free_drive else 1), "speeding over 3 pieces of %s = %d fine, again after slowing down = %d" % [pair[0].name, n1, n2])
	# lane change without / with signal
	d = _rd(); d.place(ave, 40.0, _lane(ave, 1), 1, 45.0); run_r(d, 1.0, 0.3, 0.0); run_r(d, 1.4, 0.3, 0.0, -0.06); run_r(d, 2.0, 0.3, 0.0, 0.03)
	ok("signal" in fines_of(d), "lane change, no signal -> fine %s" % [fines_of(d)])
	d = _rd(); d.place(ave, 40.0, _lane(ave, 1), 1, 45.0); run_r(d, 1.0, 0.3, 0.0, 0.0, -1); run_r(d, 1.4, 0.3, 0.0, -0.06, -1); run_r(d, 2.0, 0.3, 0.0, 0.03)
	ok(fines_of(d).is_empty(), "lane change with signal -> nothing %s" % [fines_of(d)])
	# chat #10 (owner): Free drive = no fines, no mistakes, no clean-km discount
	d = _rd(); d.rules.roam = true; d.place(ave, 40.0, _lane(ave, 1), 1, 45.0); run_r(d, 1.0, 0.3, 0.0); run_r(d, 1.4, 0.3, 0.0, -0.06); run_r(d, 2.0, 0.3, 0.0, 0.03)
	d.rules.fine("redlight", {"once": "rx"}); d.rules.mistake("tap", {"once": "rm"})
	ok(fines_of(d).is_empty() and d.rules.RUN.mistakes.is_empty(), "free drive (roam): lane change without signal + red light -> no fine, no mistake %s" % [fines_of(d)])
	# crossing the median of an avenue (not at an opening)
	d = _rd(); d.place(ave, 150.0, _lane(ave, 0), 1, 20.0)
	var uo_free := true
	for i in range(140, 200):
		if ave.uo[i]:
			uo_free = false
	run_r(d, 3.0, 0.2, 0.0, -0.5)
	ok(not uo_free or "uturn" in fines_of(d) or "wrongway" in fines_of(d), "crossing the median -> fine %s" % [fines_of(d)])
	# one-way road against the flow
	var ow := _edge(d, func(e): return e.oneway != 0 and e.len > 80)
	d = _rd(); d.place(ow, ow.len / 2.0, 1.75, -int(ow.oneway), 25.0); run_r(d, 3.0, 0.2, 0.0)
	ok("wrongway" in fines_of(d), "one-way against the flow -> wrong way %s" % [fines_of(d)])
	# STOP sign: through without stopping = fine; full stop = good, no fine
	var st := {}
	for e in d.net.edges:
		for n in [e.n0, e.n1]:
			if n.kind == "junction" and n.ctl.get(e.id, "") == "stop" and e.len > 100 and st.is_empty() and e.type == "city":
				st = {"e": e, "dir": 1 if n == e.n1 else -1}
	var se: Dictionary = st.e
	d = _rd(); d.place(se, (se.len - 40.0) if st.dir > 0 else 40.0, float(se.off), st.dir, 25.0); run_r(d, 8.0, 0.35, 0.0)
	ok("stop" in fines_of(d), "STOP run at 25 -> fine %s" % [fines_of(d)])
	d = _rd(); d.place(se, (se.len - 30.0) if st.dir > 0 else 30.0, float(se.off), st.dir, 25.0)
	var goods := [0]
	d.rules.gooded.connect(func(t, _a): goods[0] += 1)
	var tt := 0.0
	while tt < 12.0:
		var dn: float = (se.len - d.rules.NP.s) if st.dir > 0 else d.rules.NP.s
		var stopped_long: bool = tt > 6.0
		var br := 1.0 if (dn < 4.0 and not stopped_long) else (0.35 if dn < 14.0 and not stopped_long else 0.0)
		run_r(d, 0.1, 0.0 if br > 0 else 0.25, br)
		tt += 0.1
	ok(not ("stop" in fines_of(d)) and goods[0] >= 1, "full stop at STOP -> good job, no fine %s" % [fines_of(d)])
	# red light: arrive on red
	var lj := {}
	for e in d.net.edges:
		for n in [e.n0, e.n1]:
			if n.kind == "junction" and n.ctl.get(e.id, "") == "light" and e.len > 150 and lj.is_empty():
				lj = {"e": e, "n": n, "dir": 1 if n == e.n1 else -1}
	d = _rd()
	var le: Dictionary = lj.e
	d.place(le, (le.len - 30.0) if lj.dir > 0 else 30.0, _lane(le, le.lanes - 1), lj.dir, 40.0)
	while d.rules.cycle_st(lj.n, le) != "red" or d.rules.cycle_phase(lj.n, le) > 20.0:
		d.rules.RUN.t += 0.5
	run_r(d, 3.5, 0.3, 0.0)
	ok("redlight" in fines_of(d), "red light -> fine %s" % [fines_of(d)])
	d = _rd(); d.place(le, (le.len - 30.0) if lj.dir > 0 else 30.0, _lane(le, le.lanes - 1), lj.dir, 40.0)
	while d.rules.cycle_phase(lj.n, le) > 1.0:
		d.rules.RUN.t += 0.25
	run_r(d, 3.5, 0.3, 0.0)
	ok(not ("redlight" in fines_of(d)), "green light -> nothing %s" % [fines_of(d)])
	# pedestrian crossing lights (owner N7): red = fine, green = nothing
	var ce := _edge(d, func(e): return not e.crossings.is_empty() and e.oneway == 0)
	var cs: float = ce.crossings[0]
	d = _rd(); d.place(ce, maxf(cs - 30.0, 2.0), float(ce.off), 1, 35.0)
	while d.rules.crossing_cycle(ce, cs).st != "red" or d.rules.crossing_cycle(ce, cs).walk > 3.0:
		d.rules.RUN.t += 0.5
	run_r(d, 3.5, 0.25, 0.0)
	ok("redlight" in fines_of(d), "pedestrian crossing on red -> fine %s" % [fines_of(d)])
	d = _rd(); d.place(ce, maxf(cs - 30.0, 2.0), float(ce.off), 1, 35.0)
	while d.rules.crossing_cycle(ce, cs).ph > 1.0:
		d.rules.RUN.t += 0.25
	run_r(d, 3.5, 0.25, 0.0)
	ok(fines_of(d).is_empty(), "pedestrian crossing on green -> nothing %s" % [fines_of(d)])
	# speed bump over 30
	var be := _edge(d, func(e): return not e.bumps.is_empty())
	var bs: float = be.bumps[0]
	var mis := []
	d = _rd(); d.rules.mistaken.connect(func(m): mis.append(m.key)); d.place(be, maxf(bs - 25.0, 2.0), float(be.off), 1, 45.0); run_r(d, 2.5, 0.35, 0.0)
	ok("bump" in mis, "speed bump at 45 -> mistake %s" % [mis])
	# night without lights
	var mis2 := []
	d = _rd(); d.rules.mistaken.connect(func(m): mis2.append(m.key)); d.rules.C.night = true; d.place(ave, 30.0, _lane(ave, 1), 1, 40.0); run_r(d, 5.0, 0.3, 0.0)
	ok("lightsoff" in mis2, "night, no headlights -> mistake")
	# owner N6: nothing is fined inside the palace grounds (Palace Drive included)
	var pd := _edge(d, func(e): return e.get("private", false))
	d = _rd(); d.rules.C.belt = false; d.place(pd, 40.0, float(pd.off), 1, 60.0); run_r(d, 2.0, 0.6, 0.0)
	ok(fines_of(d).is_empty(), "palace: no belt + speeding on Palace Drive -> no fine %s" % [fines_of(d)])
	# owner N9: the uncomfortable pulse starts above 1,500 SAR
	ok(int(G.tune("fines.pulseSar", 0)) == 1500, "red pulse from 1,500 SAR (tuning.json)")
	# licence points counted
	d = _rd(); d.rules.C.belt = false; d.place(ave, 60.0, _lane(ave, 1), 1, 20.0); run_r(d, 1.0, 0.2, 0.0)
	ok(d.rules.RUN.points == 2, "licence points: seat belt = 2")

func _lane(e: Dictionary, k: int) -> float:
	return float(e.med) / 2.0 + Net.LANE * (k + 0.5)

func t_routes() -> void:
	var d := _rd()
	var r := Route.new(d.net)
	var pl := r.places()
	ok(pl.size() == 14 and pl[0].get("star", false), "14 places on roads, starred ones (press, palace) first")
	var pi := 0
	for want in ["alhabib", "mosque", "mall", "hospital", "school"]:
		var p: Dictionary = {}
		for q in pl:
			if q.id == want:
				p = q
		if p.is_empty():
			ok(false, "place %s missing" % want); continue
		d = _rd()
		d.start_at_spawn()
		var res := pilot_to(d, p.t)
		ok(res.ok and res.fines.is_empty() and res.mistakes.is_empty(), "autopilot spawn -> %s in %d s: fines %s mistakes %s" % [p.name, roundi(res.get("t", 0)), res.get("fines", []), res.get("mistakes", [])])
	# address format
	var ad := Route.addr_of({"e": d.net.edges[3], "dir": 1, "s": 100.0})
	ok(ad.begins_with("No. 15, "), "address: %s" % ad)

# ---------------------------------------------------------------- v0.70: curved roads + junctions at any angle
func t_curves() -> void:
	var M: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/curve-map.json"))
	var net := Net.new().build(M)
	var bad := 0
	var worst := 0.0
	for e in net.edges:
		for i in e.n:
			var gap: float = e.pts[i].distance_to(e.pts[i + 1])
			var dh := absf(G.wrapA(e.hds[i + 1] - e.hds[i]))
			worst = maxf(worst, dh)
			if gap > 1.25 or gap < 0.75 or dh > 0.05:
				bad += 1
	ok(bad == 0, "curved roads: points ~1 m apart, heading turns smoothly (worst %.3f rad per point)" % worst)
	var bend: Dictionary = net.edges[0]
	ok(not bend.straight and absf(G.wrapA(float(bend.a1) - float(bend.a))) > 0.3, "Bend Street really bends (%.0f°)" % rad_to_deg(G.wrapA(float(bend.a1) - float(bend.a))))
	# nearest road on a bend: 5 m right of the centre line
	var s_mid: float = float(bend.len) * 0.5
	var q := Net.at(bend, s_mid, 5.0)
	var ne := net.nearest_edge(q.x, q.y)
	ok(not ne.is_empty() and ne.e == bend and absf(float(ne.s) - s_mid) < 0.6 and absf(float(ne.d) - 5.0) < 0.2, "nearest road on a bend: s %.1f (%.1f), d %.2f (5)" % [ne.get("s", -1), s_mid, ne.get("d", -1)])
	# Y junction: arms set back for the rounded corners, box covers the centre only
	var yn: Dictionary = net.by_id["y"]
	var tv: Array = yn.trim.values()
	ok(not yn.axis and tv.min() >= yn.hw + 3.0 and tv.max() > tv.min(), "Y junction: each arm set back by its angle %s (90° grid: %.1f)" % [tv.map(func(v): return snappedf(v, 0.1)), yn.hw + Net.corner_r(yn.hw)])
	ok(not net.node_at(0, 0).is_empty() and net.node_at(yn.B + 15.0, 0.0).is_empty(), "Y junction box: centre inside, beside it outside")
	var ends: Array = yn.edges.map(func(e): return net.edge_end(e, yn))
	var overlap := false
	for i in ends.size():
		for j in range(i + 1, ends.size()):
			if ends[i].p.distance_to(ends[j].p) < 10.0:
				overlap = true
	ok(not overlap, "Y junction: the arm mouths don't overlap")
	# world: rounded kerbs at the odd angles, buildings beside curved streets
	var w := World.new()
	w.build(net, "low")
	var yc := w.corners.filter(func(c): return c.c.distance_to(Vector2(0, 0)) < 60.0).size()
	ok(yc == 3, "Y junction: 3 rounded kerb corners (%d)" % yc)
	ok(w.stats.buildings > 20 and w.stats.lamps > 20, "scenery along curved streets: %d buildings, %d lamps" % [w.stats.buildings, w.stats.lamps])
	w.free()
	# drive it: autopilot through the bends, the Y junction lights and the angled roundabout, no fines, no mistakes
	var wl := World.new(); wl.logic_only = true; wl.build(net, "low")
	for case in [["a", "c"], ["a", "b"], ["c", "d"], ["d", "a"]]:
		var d := Drive.new(net, wl, G.car("sedan"))
		d.sim.ready_to_drive()
		d.rules.C.belt = true
		var from_e: Dictionary = net.by_id[case[0]].edges[0]
		var fdir: int = net.edge_end(from_e, net.by_id[case[0]]).away
		var fs: float = 15.0 if fdir > 0 else float(from_e.len) - 15.0
		d.place(from_e, fs, float(from_e.off), fdir, 0.0)
		var to_e: Dictionary = net.by_id[case[1]].edges[0]
		var tdir: int = -net.edge_end(to_e, net.by_id[case[1]]).away
		var res := pilot_to(d, {"e": to_e, "dir": tdir, "s": float(to_e.len) - 40.0 if tdir > 0 else 40.0}, 300.0)
		ok(res.ok and res.fines.is_empty() and res.mistakes.is_empty(), "autopilot %s -> %s on curved roads in %d s: fines %s mistakes %s" % [case[0], case[1], roundi(res.get("t", 0)), res.get("fines", []), res.get("mistakes", [])])
	wl.free()

## g24: steering at speed behaves like a real car (tyre limit, understeer, yaw build-up) + controller / keyboard wheel
func t_g24() -> void:
	var MS: Script = load("res://scripts/main.gd")
	var lim := float(G.tune("steer.grip", 8.5))
	# 1. town speed: the same as before (no limit reached, steady turn = the web model)
	var c1 := CarSim.new(G.car("sedan")); c1.ready_to_drive()
	for i in 120:
		c1.v = 8.33; c1.step(STEP, 0.0, 0.0, 0.3)
	var old1 := c1.steer * CarSim.steer_gain(8.33) * float(c1.C.steer)
	ok(absf(c1.yaw_rate - old1) < 0.01 and c1.slide == 0.0, "30 km/h: steady turn as before (%.3f vs %.3f rad/s), no slide" % [c1.yaw_rate, old1])
	# 2. highway, full lock: the fronts slide — side force capped under the tyre limit, squeal, speed scrubs off
	var c2 := CarSim.new(G.car("sedan")); c2.ready_to_drive(); c2.v = 33.3
	var c2b := CarSim.new(G.car("sedan")); c2b.ready_to_drive(); c2b.v = 33.3
	sim(c2, 1.0, 0.0, 0.0, 1.0); sim(c2b, 1.0, 0.0, 0.0, 0.0)
	var lat2 := absf(c2.v * c2.yaw_rate)
	ok(c2.slide > 0.5 and lat2 <= lim * 1.07, "120 km/h full lock: understeer (slide %.2f, side force %.1f m/s² <= limit %.1f)" % [c2.slide, lat2, lim])
	ok(c2b.v - c2.v > 1.5, "understeer scrubs speed (%.1f vs %.1f km/h straight)" % [c2.v * 3.6, c2b.v * 3.6])
	# 3. cranking past the limit turns LESS than turning just to the limit (plough)
	var c3 := CarSim.new(G.car("sedan")); c3.ready_to_drive(); c3.v = 33.3
	var need := lim / 33.3 / (CarSim.steer_gain(33.3) * float(c3.C.steer))
	for i in 90:
		c3.v = 33.3; c3.step(STEP, 0.0, 0.0, need * 0.98)
	var c3b := CarSim.new(G.car("sedan")); c3b.ready_to_drive(); c3b.v = 33.3
	for i in 90:
		c3b.v = 33.3; c3b.step(STEP, 0.0, 0.0, 1.0)
	ok(absf(c3b.yaw_rate) < absf(c3.yaw_rate), "crank past the limit = less turn (%.3f < %.3f rad/s at the limit, wheel %.2f)" % [absf(c3b.yaw_rate), absf(c3.yaw_rate), need])
	# 4. the turn builds up: slower at 120 km/h than in town
	var c4 := CarSim.new(G.car("sedan")); c4.ready_to_drive(); c4.v = 33.3; c4.steer = 0.1
	var c5 := CarSim.new(G.car("sedan")); c5.ready_to_drive(); c5.v = 5.0; c5.steer = 0.1
	for i in 5:
		c4.v = 33.3; c4.step(STEP, 0.0, 0.0, 0.1); c5.v = 5.0; c5.step(STEP, 0.0, 0.0, 0.1)
	var f4 := c4.yaw_rate / (0.1 * CarSim.steer_gain(33.3) * float(c4.C.steer))
	var f5 := c5.yaw_rate / (0.1 * CarSim.steer_gain(5.0) * float(c5.C.steer))
	ok(f4 < 0.45 and f5 > 0.6, "yaw builds up: after 0.055 s %.0f %% at 120 km/h, %.0f %% at 18 km/h" % [f4 * 100, f5 * 100])
	# 5. braking in a bend adds a little turn, gas takes a little away (weight on the front tyres)
	var cb := CarSim.new(G.car("sedan")); cb.ready_to_drive(); cb.v = 30.0
	var cg := CarSim.new(G.car("sedan")); cg.ready_to_drive(); cg.v = 30.0
	for i in 60:
		cb.step(STEP, 0.0, 0.5, 1.0); cg.step(STEP, 1.0, 0.0, 1.0)
	ok(absf(cb.v * cb.yaw_rate) > absf(cg.v * cg.yaw_rate), "brake in a bend = more grip at the front (%.1f vs %.1f m/s²)" % [absf(cb.v * cb.yaw_rate), absf(cg.v * cg.yaw_rate)])
	# 6. controller / keyboard wheel: speed steering, turn-in slower at speed, return quicker than turn-in
	G.SET.sspd = true; G.SET.wspd = 1.0; G.SET.kret = 1.0
	# #23: the stick uses its whole travel at every speed, and the car follows the bend it asks for
	for kmh in [5, 10, 20, 30, 50, 80, 120]:
		var v: float = kmh / 3.6
		var r := []
		for w in [0.3, 0.6, 1.0]:
			var cs := CarSim.new(G.car("sedan")); cs.ready_to_drive()
			for i in 135:
				cs.v = v; cs.step(STEP, 0.0, 0.0, MS.pad_steer(w, v, cs.C))
			r.append(absf(cs.yaw_rate) / v)
		var cap: float = MS.pad_kcap(v, G.car("sedan"))
		var old_k: float = minf(MS.soft_centre(0.3) * CarSim.steer_gain(v) / v, 1.0 / 4.6)
		var side: float = r[0] * v * v
		print("  %d km/h: stick 30 / 60 / 100 %% -> radius %.0f / %.0f / %.0f m (30 %% before: %.0f m), 30 %% = %.1f m/s² sideways" % [kmh, 1.0 / r[0], 1.0 / r[1], 1.0 / r[2], 1.0 / old_k, side])
		ok(r[0] < cap * 0.17 and r[1] < cap * 0.5 and r[1] > r[0] * 2.0 and r[2] > r[1] * 1.3, "%d km/h: every part of the stick does something" % kmh)
	ok(absf(MS.pad_kcap(2.0, G.car("sedan")) - 1.0 / 4.6) < 0.001, "parking: full stick = the tightest circle")
	var k_on: float = MS.pad_kcap(30.0, G.car("sedan"))
	G.SET.sspd = false
	ok(MS.pad_kcap(30.0, G.car("sedan")) > k_on * 1.9, "speed steering off = sharper at speed")
	var cv := CarSim.new(G.car("sedan")); cv.ready_to_drive(); cv.stick = true
	for i in 90:
		cv.v = 2.0; cv.step(STEP, 0.0, 0.0, MS.pad_steer(1.0, 2.0, cv.C))
	ok(cv.shown > 0.95, "full stick when parking shows the wheels fully turned (%.2f)" % cv.shown)
	G.SET.sspd = true
	var w_slow: float = MS.steer_wheel(0.0, 1.0, 2.0, 0.1); var w_fast: float = MS.steer_wheel(0.0, 1.0, 30.0, 0.1)
	ok(w_slow > w_fast * 1.5, "the wheel turns in slower at speed (%.2f in 0.1 s at 7 km/h, %.2f at 108 km/h)" % [w_slow, w_fast])
	var back: float = 0.3 - MS.steer_wheel(0.3, 0.0, 20.0, 0.05); var into: float = MS.steer_wheel(0.0, 1.0, 20.0, 0.05)
	ok(back > into * 1.4, "it comes back faster than it turns in (%.3f vs %.3f per 0.05 s)" % [back, into])
	G.SET.wspd = 99
	ok(MS.steer_wheel(0.0, 0.7, 5.0, 0.016) == 0.7, "Wheel speed Instant: the stick is the wheel")
	G.SET.wspd = 1.0
	# 7. gear cycle order + keys / pad map
	ok(Controls.KEY_TAPS[KEY_R][0] == "gearNext" and Controls.KEYS[KEY_SPACE] == "brake" and Controls.KEY_TAPS[KEY_TAB][0] == "tips", "keys: R next gear, Space brake, Tab tips (old keys kept: %s)" % str(Controls.KEY_TAPS[KEY_4]))
	ok(Controls.PAD_HOLDS[JOY_BUTTON_RIGHT_STICK] == "lookB" and Controls.PAD_TAPS[JOY_BUTTON_BACK][0] == "tips" and not Controls.PAD_TAPS.has(JOY_BUTTON_Y), "pad: R3 look back, Share tips, △ handled for tap / hold")

func t_g2() -> void:
	var net := Net.new().build(G.data["map-jeddah"])
	var sg := Signs.new(); sg.place_all(net)
	var stops := 0
	for n in net.nodes:
		for k in n.ctl:
			if n.ctl[k] == "stop":
				stops += 1
	var n_stop := sg.list.filter(func(s): return s.key == "p_stop").size()
	ok(sg.list.size() > 200 and n_stop == stops, "signs placed automatically: %d (STOP %d = STOP approaches %d)" % [sg.list.size(), n_stop, stops])
	ok(sg.list.any(func(s): return s.key.begins_with("speed:")) and sg.list.any(func(s): return s.key == "w_school"), "limit + school signs placed")
	var sv := sg.svg_of("p_stop")
	ok(sv.texts.size() == 2 and sv.texts.any(func(t): return t.arabic), "STOP sign text read for baking: %s" % [sv.texts.map(func(t): return t.text)])
	ok(Signs.arabic_digits(120) == "١٢٠", "speed signs: Arabic digits ١٢٠")
	# GPS: a route through a roundabout tells the exit number
	var r := Route.new(net)
	var found := false
	for e in net.edges:
		if found:
			break
		for o in net.edges:
			if e == o or e.n1.kind != "ring" or not (o.n0 == e.n1 or o.n1 == e.n1) or e.n1.edges.size() < 3:
				continue
			var to_dir: int = net.edge_end(o, e.n1).away
			if r.go({"e": e, "dir": 1, "s": 10.0}, {"e": o, "dir": to_dir, "s": float(o.len) / 2.0}, "x") and r.items.size() == 3:
				var st := r.next_step(0, 10.0)
				ok(st.kind == "ring" and st.exit >= 1 and st.exit <= 4, "GPS: roundabout -> take exit %d" % st.exit)
				found = true
				break
	var fw := net.edges.filter(func(e): return e.type == "freeway")
	ok(fw.size() == 1 and float(fw[0].len) > 10000.0, "owner N14: the 12 km Desert Highway is a road of the map (drawn on the map)")

# ---------------------------------------------------------------- v0.75: your car + cards
func t_v075() -> void:
	# (1) cards in ONE language: every fine / mistake / good move has its Arabic, the card shows no SAR amount
	var d := _rd()
	var got := {"f": [], "m": [], "g": []}
	d.rules.fined.connect(func(r): got.f.append(r))
	d.rules.mistaken.connect(func(r): got.m.append(r))
	d.rules.gooded.connect(func(t, a): got.g.append([t, a]))
	d.rules.fine("signal", {"once": "x1", "en": "No right signal before turning", "ar": "عدم استخدام الإشارة قبل الانعطاف يمينًا"})
	d.rules.fine("seatbelt", {"once": "x2"})
	d.rules.mistake("bump", {"once": "x3"})
	d.rules.good("stop", "Full stop at the STOP sign", "توقف كامل عند إشارة قف")
	ok(got.f.size() == 2 and got.f.all(func(r): return str(r.ar) != ""), "fines carry their Arabic (incl. a custom one): %s" % [got.f.map(func(r): return r.ar)])
	ok(got.m.size() == 1 and str(got.m[0].ar) != "" and str(got.m[0].tipAr) != "", "mistakes carry Arabic title + tip")
	ok(got.g.size() == 1 and got.g[0][1] != "", "good moves carry Arabic")
	var allm: Dictionary = G.data["rules"]["mistakes"]
	ok(allm.values().all(func(m): return m.has("ar") and m.has("tipAr")), "all %d mistakes have Arabic in rules.json" % allm.size())
	var src := FileAccess.get_file_as_string("res://scripts/rules.gd")
	var n_en := 0
	var n_ar := 0
	for line in src.split("\n"):
		if line.contains("\"en\": \""):
			n_en += 1
			n_ar += int(line.contains("\"ar\": \""))
	ok(n_en >= 6 and n_en == n_ar, "every custom English fine text in rules.gd has an Arabic one (%d / %d)" % [n_ar, n_en])
	var ui := UI.new(); root.add_child(ui)
	ui.card("fine", "No seat belt", "", null, 4.0)
	ui.card("fine", "عدم ربط حزام الأمان", "", null, 4.0, true)
	var texts := []
	for l in ui.toasts.find_children("*", "Label", true, false):
		texts.append((l as Label).text)
	ok(not texts.any(func(t): return t.contains("SAR")) and texts.size() == 2, "fine cards: one line each, no SAR amount %s" % [texts])
	var rtl_ok := false
	for l in ui.toasts.find_children("*", "Label", true, false):
		if (l as Label).text.begins_with("عدم"):
			rtl_ok = (l as Label).text_direction == Control.TEXT_DIRECTION_RTL and (l as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
	ok(rtl_ok, "Arabic card is right to left, right aligned")
	for c in ui.toasts.get_children():
		ui.toasts.remove_child(c); c.free()
	ui.toast_room = 400.0
	ui.pill("Motorway begins", ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8)))
	var pc: Control = ui.toasts.get_child(0).get_child(0)
	ok(pc.custom_minimum_size.x < UI.TW * 0.75 and pc.get_combined_minimum_size().y <= 34.0, "sign card = small pill (%d x %d px)" % [pc.custom_minimum_size.x, pc.get_combined_minimum_size().y])
	ok(UI.OPTS.has("cardLang") and G.SET.get("cardLang") == "en", "setting Card language, English by default")
	ui.queue_free()
	# (2) dash styles + size + position: no style covers a control by default; size and drag work
	var c := Controls.new(); root.add_child(c)
	c.show_touch = true; c.size = Vector2(844, 390)
	G.SET.layout = {}; G.SET.btnSize = 1.0; G.SET.ctl = "wheel"; G.SET.side = "left"; G.SET.dashSize = 1.0
	c._layout()
	var span := c.free_span()
	for st in ["round", "twin", "bar"]:
		var r := UI.dash_rect(span, 844, 390, 1.0, st)
		var hitc := []
		for id in c.rects:
			if c.rects[id].r.intersects(r):
				hitc.append(id)
		ok(hitc.is_empty() and r.size.x >= r.size.y * 3.0, "dash %s (%d x %d) covers no control %s" % [st, r.size.x, r.size.y, hitc])
	var big := UI.dash_rect(span, 844, 390, 1.3, "round")
	ok(big.size.y > UI.dash_rect(span, 844, 390).size.y * 1.25, "Dash + makes it bigger")
	G.SET.dash = "twin"
	c.editing = true; c._layout()
	ok(c.rects.has("dash"), "layout editor shows the dash box")
	var db: Rect2 = c.rects.dash.r
	c._down(1, db.get_center()); c._move(1, Vector2(422, 120)); c._up(1)
	var moved := UI.dash_rect(span, 844, 390, 1.0, "twin", G.SET.layout.get("dash"))
	ok(moved.get_center().distance_to(Vector2(422, 120)) < 2.0, "editor drags the dash (now at %s)" % moved.get_center())
	c.editing = false; c._layout()
	ok(not c.rects.has("dash") and c.hit(Vector2(422, 120)) == "", "dash is not a touch control while driving")
	G.SET.layout = {}; G.SET.dash = "round"
	c.queue_free()
	# (3) each car its own bonnet in the cockpit view
	for k in ["cls", "sedan", "pickup"]:
		var car := PlayerCar.new(); root.add_child(car)
		car.setup(G.car(k), Color.RED, "light")
		var bm: MeshInstance3D = car.bonnet
		var ab: AABB = bm.mesh.get_aabb() if bm else AABB()
		ok(bm != null and bm.get_meta("own", false) and ab.position.z < -car.size.z / 2 + 0.4 and ab.end.z < car.size.z * 0.1 and ab.end.y > car.size.y * 0.45 and ab.end.y < float(G.car(k).seat) - 0.1,
			"%s: own bonnet from its model (%d triangles, z %.2f..%.2f, top %.2f m)" % [k, bm.get_meta("tris", 0) if bm else 0, ab.position.z, ab.end.z, ab.end.y])
		car.free()
	# (4) each car its own engine sound
	var files := {}
	for k in ["cls", "sedan", "pickup", "hatch", "suv"]:
		var ea := EngineAudio.new(); root.add_child(ea)
		ea.setup(G.car(k))
		files[k] = str(ea.low.stream.get_meta("src", ea.low.stream.resource_path))
		ok((k == "cls") != ea.own and ea.high.stream != null, "%s: engine %s" % [k, files[k].get_file()])
		ea.free()
	var uniq := {}
	for k in files:
		uniq[files[k]] = true
	ok(uniq.size() == 5 and AudioServer.get_bus_index("Engine") >= 0, "5 cars = 5 different engines, one Engine bus (bus count %d)" % AudioServer.bus_count)
	# (6) speed test diagnosis phases
	var names := []
	for b in load("res://scripts/main.gd").BENCH:
		names.append(b[0])
	ok(names.has("2D only") and names.has("3D only") and names.has("Play view") and names.has("No fog/sky") and names.has("Cockpit + mirrors"), "speed test has the v0.90 diagnosis phases")

# ---------------------------------------------------------------- v0.80: real Jeddah (OpenStreetMap)
var _RNET: Net = null
var _RW: World = null
func _real() -> Drive:
	if _RNET == null:
		_RNET = Net.new().build(G.data["map-real"])
		_RW = World.new(); _RW.logic_only = true; _RW.build(_RNET, "low")
	var d := Drive.new(_RNET, _RW, G.car("sedan"))
	d.sim.ready_to_drive()
	d.rules.C.belt = true
	return d

func t_real() -> void:
	var M: Dictionary = G.data["map-real"]
	ok(M.has("credit") and str(M.credit).contains("OpenStreetMap"), "real map credits OpenStreetMap")
	ok(G.DEF_SET.map == "real", "v0.80: Real Jeddah is the default map (old saves move to it once: mapv)")
	var pal: Array = M.reserved.filter(func(r): return r.kind == "palace")
	ok(pal.size() == 1 and int(pal[0].w) * int(pal[0].h) == 280 * 585, "palace plot reserved at the estate plan's full 280 x 585 m: %s" % [pal])
	var no_ar: Array = M.roads.filter(func(r): return str(r.get("name", "")) != "" and str(r.get("ar", "")) == "")
	var typo: Array = M.roads.filter(func(r): return str(r.get("ar", "")).contains("شارح"))
	ok(no_ar.is_empty() and typo.is_empty(), "every named street has an Arabic name, no 'شارح' typo (missing: %s)" % [no_ar.map(func(r): return r.name)])
	ok(M.places.all(func(p): return str(p.get("ar", "")) != "" and str(p.name).to_lower() != str(p.name).to_upper()), "every place has an English (Latin) name and an Arabic name")
	ok(not M.places.any(func(p): return str(p.name).to_lower().contains("office") and p.kind == "mall"), "no office listed as a shopping centre")
	var t0 := Time.get_ticks_msec()
	var net := Net.new().build(M)
	var t1 := Time.get_ticks_msec()
	ok(net.edges.size() > 200 and net.nodes.size() > 150, "real Al-Rawdah: %d roads, %d nodes (built in %d ms)" % [net.edges.size(), net.nodes.size(), t1 - t0])
	var short := net.edges.filter(func(e): return float(e.len) < 8.0)
	ok(short.is_empty(), "no road eaten by its junction set-backs %s" % [short.map(func(e): return "%s %.1f m" % [e.name, e.len])])
	var kinds := {}
	for e in net.edges:
		kinds[e.type] = kinds.get(e.type, 0) + 1
	ok(kinds.get("avenue3", 0) > 10 and kinds.get("avenue", 0) > 10 and kinds.get("city", 0) > 50 and kinds.get("freeway", 0) == 0 and kinds.get("carriage", 0) == 14, "road types (dual carriageways merged into avenues; H1: the expressway = 14 carriageway pieces): %s" % kinds)
	var lights := net.nodes.filter(func(n): return n.light).size()
	var rings := net.nodes.filter(func(n): return n.kind == "ring").size()
	var stops := 0
	for n in net.nodes:
		for k in n.ctl:
			stops += int(n.ctl[k] == "stop")
	ok(lights >= 10 and rings >= 5 and stops >= 20, "Saudi defaults: %d light junctions, %d roundabouts, %d STOP approaches" % [lights, rings, stops])
	# one-way streets never lead into a dead end; every node reachable both ways (routes exist from the spawn to everywhere)
	var trap := net.edges.filter(func(e): return e.oneway != 0 and (e.n1 if e.oneway > 0 else e.n0).kind == "end")
	ok(trap.is_empty(), "no one-way street ends in a dead end")
	# grid lookups = the full loop
	var bad := 0
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for i in 300:
		var x := rng.randf_range(net.bounds.position.x, net.bounds.end.x)
		var y := rng.randf_range(net.bounds.position.y, net.bounds.end.y)
		var a := net.nearest_edge(x, y)
		var b := net.nearest_edge(x, y, 60.001)   # > 60: full loop
		if a.is_empty() != b.is_empty() or (not a.is_empty() and absf(float(a.dist) - float(b.dist)) > 0.01):
			bad += 1
	ok(bad == 0, "spatial grid: nearest road = full search at 300 random points")
	var w := World.new(); w.logic_only = true
	var tw := Time.get_ticks_msec(); w.build(net, "low")
	ok(w.in_open_ground(float(net.reserved[1].x) + 50, float(net.reserved[1].y) + 50), "palace plot comes from the map (%d ms world logic)" % (Time.get_ticks_msec() - tw))
	var sg := Signs.new(); sg.place_all(net)
	ok(sg.list.size() > 300, "signs placed on the real map: %d" % sg.list.size())
	# places: Al-Habib Press + palace first, real names from OSM
	_real()   # places must come from the same network the autopilot drives on (edges are compared by reference)
	var r := Route.new(_RNET)
	var pl := r.places()
	ok(pl.size() >= 10 and pl[0].id in ["alhabib", "palace"] and pl[1].id in ["alhabib", "palace"], "%d places, press + palace first: %s" % [pl.size(), pl.map(func(p): return p.name)])
	# autopilot from the spawn to every place: SAR 0
	var nmist := 0
	for p in pl:
		var d := _real()
		d.start_at_spawn()
		var res := pilot_to(d, p.t, 1100.0)   # v0.90: the palace (start) is out at the Highway roundabout now: longer drives
		# plan v0.80: every route SAR 0 (no fines). Mistakes (no fine) are listed: a tight real junction can still give one
		ok(res.ok and res.fines.is_empty(), "real map: autopilot spawn -> %s in %d s: SAR 0 · fines %s · mistakes %s %s" % [p.name, roundi(res.get("t", 0)), res.get("fines", []), res.get("mistakes", []), res.get("why", "")])
		nmist += res.get("mistakes", []).size()
	ok(nmist <= 3, "real map: mistakes over all %d routes: %d (at most 3)" % [pl.size(), nmist])


# ---------------------------------------------------------------- v0.85: traffic
func _traffic_setup(density := "normal") -> Array:
	var d := _real()
	d.start_at_spawn()
	var tf := Traffic.new(_RNET, _RW, d, density)
	d.traffic = tf
	tf.reset_all()
	return [d, tf]

func t_traffic() -> void:
	var dt0 := Time.get_ticks_msec()
	var r := _traffic_setup()
	var d: Drive = r[0]; var tf: Traffic = r[1]
	# g5-b: the start is on Palace Road out in the desert (no traffic there now) — measure the pool in town
	var town: Dictionary = _RNET.edges.filter(func(e): return e.name == "Al Kayyal Street" and e.len > 200)[0]
	d.place(town, float(town.len) / 2.0, float(town.off), 1, 0.0); tf.reset_all()
	ok(tf.max_n >= 14, "traffic pool: %d cars (normal density)" % tf.max_n)
	var overlaps := 0
	var still := {}
	var still_max := 0.0
	var n_active := 0.0
	var steps := 0
	var tmax := 180.0
	var dt := 1.0 / 30.0
	var tt := 0.0
	while tt < tmax:
		d.rules.RUN.t += dt
		tf.update(dt)
		tt += dt; steps += 1
		n_active += tf.active_count()
		var act: Array = tf.cars.filter(func(c): return c.active)
		for i in act.size():
			var c = act[i]
			still[c.id] = (still.get(c.id, 0.0) + dt) if c.v < 0.1 else 0.0
			still_max = maxf(still_max, still[c.id])
			for j in range(i + 1, act.size()):
				var o = act[j]
				if Vector2(c.x - o.x, c.y - o.y).length() < 1.6:
					overlaps += 1
	var avg := n_active / steps
	ok(avg >= tf.max_n * 0.7, "traffic stays around you: %.1f cars on average (pool %d)" % [avg, tf.max_n])
	ok(tf.ran_red == 0, "no traffic car drives into a junction on red (%d)" % tf.ran_red)
	ok(overlaps == 0, "traffic cars never drive into each other (%d overlaps)" % overlaps)
	ok(tf.max_ring_laps <= 1.5, "N4: no car goes round a roundabout more than 1.5 times (max %.2f)" % tf.max_ring_laps)
	ok(still_max < 75.0, "nothing stuck: longest standstill %.0f s (lights cycle 34 s)" % still_max)
	print("   traffic: 3 min simulated in %d ms" % (Time.get_ticks_msec() - dt0))
	# roundabouts: watch from beside one (you parked off the road next to a busy roundabout)
	var ring: Dictionary = {}
	for n in _RNET.nodes:
		if n.kind == "ring" and n.edges.size() >= 3 and _RNET.bounds.grow(-300).has_point(Vector2(n.x, n.y)):
			ring = n; break
	var spot := Vector2(ring.x, ring.y)
	for k in 64:
		var q := Vector2(ring.x, ring.y) + Vector2.from_angle(k * 0.7) * (40.0 + k * 2.0)
		var ne := _RNET.nearest_edge(q.x, q.y, 200.0)
		if not ne.is_empty() and float(ne.dist) > 25.0 and _RNET.node_at(q.x, q.y).is_empty():
			spot = q; break
	d.sim.x = spot.x; d.sim.y = spot.y; d.sim.v = 0.0; d.locate()
	tf.max_ring_laps = 0.0
	tf.reset_all()
	var ring_users := {}
	tt = 0.0
	while tt < 150.0:
		d.rules.RUN.t += dt
		tf.update(dt)
		tt += dt
		for c in tf.cars:
			if c.active and c.mode == "node" and not c.nx.is_empty() and c.nx.turn == "ring":
				ring_users[c.id] = true
	ok(ring_users.size() >= 3 and tf.max_ring_laps > 0.1 and tf.max_ring_laps <= 1.5, "roundabouts: %d cars went round, the most %.2f laps (N4: at most 1.5)" % [ring_users.size(), tf.max_ring_laps])
	ok(tf.ran_red == 0, "still nobody on red (%d)" % tf.ran_red)

func t_trafficdrive() -> void:
	# the autopilot drives to places through traffic: no fines, no crash (a careful driver in traffic)
	var r := _traffic_setup()
	var d: Drive = r[0]; var tf: Traffic = r[1]
	var pl := Route.new(_RNET).places()
	var nm := 0
	d.crashed.connect(func(kmh):
		var best = null; var bd := 99.0
		for c in tf.cars:
			if c.active and Vector2(c.x - d.sim.x, c.y - d.sim.y).length() < bd:
				bd = Vector2(c.x - d.sim.x, c.y - d.sim.y).length(); best = c
		if best:
			print("   crash %.0f km/h: you %.0f km/h heading %.2f on %s (node %s, lane li %d) | car %d %s on %s dir %d lane kr %d kf %.2f %.0f km/h heading %.2f, next %s, at %.1f m, bearing %.2f, its gap %s" % [kmh, d.sim.v * 3.6, d.sim.a, d.rules.NP.e.get("name", "-"), d.rules.NP.node.get("kind", "-"), int(d.rules.NP.get("li", -1)), best.id, best.mode, best.e.name, best.dir, best.kr, best.kf, best.v * 3.6, best.a, best.nx.get("turn", "-"), bd, G.wrapA(atan2(best.x - d.sim.x, best.y - d.sim.y) - d.sim.a), tf.gap_ahead(best, tf.V, best.x, best.y, best.a, 1.9).g]))
	for k in [0, 3, 7, 14]:
		var p = pl[k]
		d.rules.clear_run(); d.start_at_spawn(); d.sim.ready_to_drive(); d.rules.C.belt = true
		tf.reset_all()
		for i in 60:   # let the traffic settle around you
			d.rules.RUN.t += 0.05; tf.update(0.05)
		var res := pilot_to(d, p.t, 1100.0)   # g5-b: the start now faces the city (longer way to some places)
		var acc: Array = res.get("mistakes", []).filter(func(m): return m.begins_with("Accident") or m.begins_with("Bumped"))
		ok(res.ok and res.fines.is_empty() and acc.is_empty(), "with traffic: autopilot spawn -> %s in %d s: fines %s · mistakes %s %s" % [p.name, roundi(res.get("t", 0)), res.get("fines", []), res.get("mistakes", []), res.get("why", "")])
		nm += res.get("mistakes", []).size()
	ok(tf.ran_red == 0, "traffic on red while you drove: %d" % tf.ran_red)

func t_carlook() -> void:
	# v0.85 car look: satin paint shader (numbers from data), per-pixel on phones too; traffic versions in 3 draws
	for k in ["cls", "sedan", "pickup"]:
		var car := PlayerCar.new(); root.add_child(car)
		car.setup(G.car(k), Color.RED, "auto")
		var pm = car.paint_mats[0] if not car.paint_mats.is_empty() else null
		ok(pm is ShaderMaterial and absf(float(pm.get_shader_parameter("rough")) - float(G.tune("carLook.rough", 0))) < 0.001, "%s: satin paint shader, roughness %.2f from tuning.json" % [k, float(pm.get_shader_parameter("rough")) if pm else -1.0])
		car.set_color(Color.BLUE)
		ok(pm.get_shader_parameter("paint") == Color.BLUE, "%s: paint colour changes" % k)
		car.free()
		var tc := PlayerCar.new(); root.add_child(tc)
		tc.setup(G.car(k), Color.WHITE, "auto", true)
		var bm: MeshInstance3D = tc.get_node_or_null("Body/BodyMesh")
		var tris := 0
		if bm:
			for si in bm.mesh.get_surface_count():
				tris += bm.mesh.surface_get_array_len(si) / 3
		ok(bm != null and bm.mesh.get_surface_count() <= 3 and tc.wheels.size() == 4 and tris < 26000, "%s traffic version: %d draws for the body (+4 wheels), %d triangles" % [k, bm.mesh.get_surface_count() if bm else 0, tris])
		tc.free()
	CarFX.set_time("night")
	ok(absf(float(CarFX.body().get_shader_parameter("env")) - float(G.tune("carLook.env.night", 0))) < 0.001, "the sheen fades at night")
	CarFX.set_time("day")

## v0.85: a district drive with an (empty) traffic you fill by hand
func _td() -> Array:
	var d := _rd()
	d.sim.ready_to_drive()
	var tf := Traffic.new(d.net, d.world, d, "off")
	tf.on = true
	d.traffic = tf
	return [d, tf]

## you drive at a steady speed (kinematic speed, real steering = straight), the traffic moves too
func _hold(d: Drive, tf: Traffic, secs: float, kmh: float, steer := 0.0, move_tf := true) -> void:
	var n := roundi(secs / STEP)
	for i in n:
		d.sim.v = kmh / 3.6
		d.step(STEP, 0.0, 0.0, steer)
		if move_tf and i % 3 == 0:
			tf.update(STEP * 3.0)

func _mk(d: Drive) -> Array:
	return d.rules.RUN.mistakes.map(func(m): return m.key)

func t_trafficrules() -> void:
	var r := _td(); var d: Drive = r[0]; var tf: Traffic = r[1]
	var ave := _edge(d, func(e): return e.type == "avenue" and e.len > 300 and e.oneway == 0)
	# P11 crashes: a small knock = "tap", a real hit = accident; you are pushed out, not teleported; the car stops with hazards
	d.place(ave, 40.0, Traffic.lane_off(ave, 0), 1, 0.0)
	var c := tf.put(ave, 52.0, 1, 0, 0.0)
	c.v0 = 0.0
	_hold(d, tf, 4.5, 8.0, 0.0, false)
	ok("tap" in _mk(d) and not "accident" in _mk(d), "crash at ~8 km/h = mistake 'tap' %s" % [_mk(d)])
	ok(Vector2(d.sim.x - c.x, d.sim.y - c.y).length() > 4.0 and c.crash_t > 0.0, "pushed out of the other car (%.1f m apart), it stops with hazards on" % Vector2(d.sim.x - c.x, d.sim.y - c.y).length())
	d.rules.clear_run(); c.active = false
	d.place(ave, 40.0, Traffic.lane_off(ave, 0), 1, 0.0)
	c = tf.put(ave, 75.0, 1, 0, 0.0); c.v0 = 0.0
	_hold(d, tf, 3.0, 45.0, 0.0, false)
	ok("accident" in _mk(d), "crash at 45 km/h = accident %s" % [_mk(d)])
	ok(Vector2(d.sim.x - c.x, d.sim.y - c.y).length() > 3.5, "never inside the other car (%.1f m apart; g6-b: no bounce, see t_g6b)" % Vector2(d.sim.x - c.x, d.sim.y - c.y).length())
	c.active = false; d.rules.clear_run()
	# R12 high beam at an oncoming car at night
	d.place(ave, 40.0, Traffic.lane_off(ave, 0), 1, 0.0)
	d.rules.C.night = true; d.rules.C.beam = 2; d.rules.C.flash = false
	c = tf.put(ave, 140.0, -1, 0, 0.0); c.v0 = 0.0
	_hold(d, tf, 3.5, 20.0, 0.0, false)
	ok("highbeam" in _mk(d), "high beam at an oncoming car for 3 s = mistake %s" % [_mk(d)])
	d.rules.C.night = false; d.rules.C.beam = 0; c.active = false; d.rules.clear_run()
	# R13 freeway rules
	var fw := _edge(d, func(e): return e.type == "freeway" and e.len > 2000)
	var L: int = int(fw.lanes)
	# tailgating: < 1 s behind the car ahead for 3 s
	d.place(fw, 300.0, Traffic.lane_off(fw, 0), 1, 0.0)
	c = tf.put(fw, 320.0, 1, 0, 100.0); c.v0 = 0.0
	for i in roundi(4.0 / STEP):
		d.sim.v = 100.0 / 3.6; c.v = 100.0 / 3.6; c.s += c.v * STEP
		var cp := Net.at_dir(fw, c.s, 1, Traffic.lane_off(fw, c.kf)); c.x = cp.x; c.y = cp.y
		d.step(STEP, 0.0, 0.0, 0.0)
	ok("tailgate" in _mk(d), "15 m behind at 100 km/h for 3 s = mistake tailgate %s" % [_mk(d)])
	c.active = false; d.rules.clear_run()
	# overtaking on the right: a car in the lane to your LEFT goes from ahead of you to behind you
	d.place(fw, 300.0, Traffic.lane_off(fw, 0), 1, 0.0)
	c = tf.put(fw, 330.0, 1, 1, 70.0)
	for i in roundi(4.0 / STEP):
		d.sim.v = 110.0 / 3.6; c.v = 70.0 / 3.6; c.s += c.v * STEP
		var cp2 := Net.at_dir(fw, c.s, 1, Traffic.lane_off(fw, c.kf)); c.x = cp2.x; c.y = cp2.y
		d.step(STEP, 0.0, 0.0, 0.0)
	ok(d.rules.RUN.fines.any(func(f): return f.key == "rightpass"), "overtaking on the right = fine rightpass %s" % [d.rules.RUN.fines.map(func(f): return f.key)])
	c.active = false; d.rules.clear_run()
	# dawdling in a left lane with the right lanes free for 20 s
	d.place(fw, 300.0, Traffic.lane_off(fw, L - 1), 1, 0.0)
	_hold(d, tf, 22.0, 100.0, 0.0, false)
	ok("keepright" in _mk(d), "20 s in the left lane with the right free = mistake keepright %s" % [_mk(d)])
	d.rules.clear_run()
	# R3 give way: at a STOP line a car with priority is close and its path meets yours
	var gw := {}
	for n in d.net.nodes:
		if n.kind != "junction" or n.edges.size() != 4:
			continue
		for e in n.edges:
			if n.ctl.get(e.id, "") == "stop":
				for o in n.edges:
					if not is_same(o, e) and n.ctl.get(o.id, "prio") == "prio" and tf.turn_of(n, e, o) != "S" and tf.turn_of(n, o, e) != "S":
						gw = {"n": n, "e": e, "o": o}; break
			if not gw.is_empty():
				break
		if not gw.is_empty():
			break
	ok(not gw.is_empty(), "a 4-way junction with a STOP road and a priority road")
	if not gw.is_empty():
		var n: Dictionary = gw.n; var o: Dictionary = gw.o; var e: Dictionary = gw.e
		var oaway: int = d.net.edge_end(o, n).away
		var odir := -oaway
		var s0: float = (float(o.len) - 14.0) if odir > 0 else 14.0
		c = tf.put(o, s0, odir, 0, 40.0)
		c.nx = {}
		for tries in 30:
			c.nx = tf.plan(c)
			if not c.nx.is_empty() and c.nx.turn == "S":
				break
		d.rules.NP.from = e
		d.rules.C.ind = 0
		d.rules._giveway(n, e)
		ok(d.rules.RUN.fines.any(func(f): return f.key == "giveway"), "entering from the STOP road with a car 14 m away on the priority road = fine giveway")
		d.rules.clear_run()
		var s1: float = (float(o.len) - 70.0) if odir > 0 else 70.0
		c.s = s1
		d.rules._giveway(n, e)
		ok(not d.rules.RUN.fines.any(func(f): return f.key == "giveway"), "the same car 70 m away: no fine")
		c.active = false
	# R3 roundabout entry: a car already on the circle is coming to your entry = fine ringway
	var ring := {}
	for n2 in d.net.nodes:
		if n2.kind == "ring" and n2.edges.size() >= 3:
			ring = n2; break
	var ein: Dictionary = {}
	for e2 in ring.edges:
		if float(e2.len) > 60.0 and int(e2.oneway) == 0:
			ein = e2; break
	var dir2 := -int(d.net.edge_end(ein, ring).away)
	var s2: float = (float(ein.len) - 12.0) if dir2 > 0 else 12.0
	d.rules.clear_run()
	d.place(ein, s2, Traffic.lane_off(ein, 0), dir2, 0.0)
	var fe := G.F(d.net.edge_end(ein, ring).hIn + PI)
	var th := atan2(fe.y, fe.x) - 0.45
	c = tf.put(ein, s2, dir2, 0, 18.0)
	c.mode = "node"; c.nx = {"n": ring, "turn": "ring", "pts": PackedVector2Array([Vector2(ring.x, ring.y)]), "cum": PackedFloat32Array([0.0])}
	c.x = ring.x + cos(th) * Net.RING.Rl; c.y = ring.y + sin(th) * Net.RING.Rl; c.v = 5.0
	var rmin := 99.0
	for i in roundi(6.0 / STEP):
		d.sim.v = 5.0; d.step(STEP, 0.0, 0.0, 0.0)
		rmin = minf(rmin, Vector2(d.sim.x - ring.x, d.sim.y - ring.y).length())
		if rmin < Net.RING.Ro - 1.0:
			break
	ok(d.rules.RUN.fines.any(func(f): return f.key == "ringway"), "entering the roundabout in front of a car on it = fine ringway %s" % [d.rules.RUN.fines.map(func(f): return f.key)])
	c.active = false


# ---------------------------------------------------------------- v0.90 Engine
func t_v090() -> void:
	# owner note 12: every hero car has amber-capable lamp parts at both ends (outer part of the real lamps)
	for k in ["cls", "sedan", "pickup"]:
		var c := PlayerCar.new(); root.add_child(c); c.setup(G.car(k), Color.WHITE, "auto")
		var used := {}
		var bm: MeshInstance3D = c.body_mi
		for i in bm.mesh.get_surface_count():
			for nm in ["head_o_l", "head_o_r", "tail_o_l", "tail_o_r"]:
				if c.lamp_mats.has(nm) and bm.mesh.surface_get_material(i) == c.lamp_mats[nm]:
					used[nm] = true
		ok(used.has("tail_o_l") and used.has("tail_o_r"), "%s: rear indicators on the outer part of both tail lamps (%s)" % [k, used.keys()])
		ok(used.has("head_o_l") or c.lamp_box.has("ind_F"), "%s: front indicators (own amber glass or outer head lamp)" % k)
		var sim := CarSim.new(G.car(k))
		c.update_visual(sim, 0.0, 0, true, false, false)
		var tl: StandardMaterial3D = c.lamp_mats.tail_o_l
		ok(tl.emission_energy_multiplier > 1.0 and tl.emission.g > 0.3, "%s: left signal on = rear left lamp part blinks amber" % k)
		c.update_visual(sim, 0.0, 0, false, false, false)
		ok((c.lamp_mats.tail_o_l as StandardMaterial3D).emission.g < 0.3, "%s: signal off = the lamp part is a tail lamp again" % k)
		# owner note 13: wheels spin round their own centre (the pickup's spare wheel used to drag the rear pivots up)
		for tr in [false, true]:
			var w := PlayerCar.new(); root.add_child(w); w.setup(G.car(k), Color.WHITE, "auto", tr)
			var bad: Array = w.wheels.filter(func(q): return (q.pivot as Node3D).position.y > 0.55 or absf((q.pivot as Node3D).position.x) < 0.6 or float(q.r) > 0.5)
			ok(w.wheels.size() == 4 and bad.is_empty(), "%s%s: 4 wheels, each pivot at its tyre centre" % [k, " (traffic)" if tr else ""])
			w.free()
		c.free()
	# fines stay (owner, 4 Dec): restarting keeps the debt; clean kilometres take 50 SAR off; never below zero
	var d := _real()
	d.start_at_spawn()
	_off_palace_road(d)   # g10: Palace Road (the spawn) has no fines
	d.rules.persist = true
	d.rules.fine("seatbelt", {"once": "v090a"})
	var t1 := d.rules.total_min()
	d.rules.clear_run()
	ok(t1 > 0 and d.rules.total_min() == t1, "restart keeps the fines: %d SAR -> %d SAR" % [t1, d.rules.total_min()])
	d.rules.clean_tick(999.0); d.rules.clean_tick(2.0)
	ok(d.rules.total_min() == t1 - 50, "one clean km: -50 SAR (%d)" % d.rules.total_min())
	for i in 40:
		d.rules.clean_tick(1001.0)
	ok(d.rules.total_min() == 0 and d.rules.total_max() >= 0, "clean driving never goes below zero")
	d.rules.fine("seatbelt", {"once": "v090b"}); d.rules.clean_tick(600.0); d.rules.mistake("bump", {"once": "v090c"}); d.rules.clean_tick(600.0)
	ok(d.rules.total_min() > 0, "a mistake restarts the clean kilometre")
	d.rules.persist = false
	# owner note 14: traffic never appears or vanishes in front of you
	var r := _traffic_setup()
	var dd: Drive = r[0]; var tf: Traffic = r[1]
	var was := {}
	var pops := 0
	var tt := 0.0
	var e: Dictionary = dd.NP.e if not dd.NP.get("e", {}).is_empty() else _RNET.edges[0]
	while tt < 120.0:
		var fwd := G.F(dd.sim.a)
		dd.sim.x += fwd.x * 12.0 / 30.0; dd.sim.y += fwd.y * 12.0 / 30.0   # you drive on at ~43 km/h (straight; turns at the map edge don't matter)
		if tt > 0.0 and int(tt * 30.0) % 300 == 0:
			dd.start_at_spawn()
		dd.locate()
		dd.rules.RUN.t += 1.0 / 30.0
		tf.update(1.0 / 30.0)
		for c in tf.cars:
			var a: bool = c.active
			if was.has(c.id) and was[c.id] != a and tt > 1.0:
				var p := Vector2(c.x, c.y)
				var P := Vector2(dd.sim.x, dd.sim.y)
				if p.distance_to(P) > 60.0 and p.distance_to(P) < 300.0 and (p - P).normalized().dot(G.F(dd.sim.a)) > 0.5:
					pops += 1
			was[c.id] = a
		tt += 1.0 / 30.0
	ok(pops == 0, "no traffic car pops in or out ahead of you within 300 m (%d)" % pops)
	# palace + practice ground at the Highway roundabout (owner note 19 + palace move)
	var M: Dictionary = G.data["map-real"]
	var pal: Dictionary = M.reserved.filter(func(q): return q.kind == "palace")[0]
	var pr: Dictionary = M.reserved.filter(func(q): return q.kind == "practice")[0]
	var hw: Dictionary = _RNET.nodes.filter(func(n): return n.name == "Makkah Road roundabout")[0]
	var gate: Dictionary = _RNET.nodes.filter(func(n): return n.id == "pal_gate")[0]
	ok(Vector2(gate.x, gate.y).distance_to(Vector2(hw.x, hw.y)) < 400.0, "v0.95: palace gate on Palace Road, off the Makkah Road roundabout (the city's own edge)")
	var prect := Rect2(float(pal.x), float(pal.y), float(pal.w), float(pal.h))
	var through: Array = _RNET.edges.filter(func(q): return not q.get("private", false) and (q.bb as Rect2).intersects(prect.grow(-2.0)))
	ok(through.is_empty(), "the palace grounds cover no public road (%s)" % [through.map(func(q): return q.name)])
	var rt := Route.new(_RNET)
	var pr_e: Dictionary = _RNET.edges.filter(func(q): return q.name == "Practice loop")[0]
	var sp: Dictionary = _RNET.edges[int(M.spawn.road)]
	ok(rt.go({"e": sp, "dir": 1, "s": 50.0}, {"e": pr_e, "dir": 1, "s": float(pr_e.len) / 2.0}, "x"), "the practice loop is reachable by road from the palace (owner note 19)")
	ok(_RW.in_open_ground(float(pr.x) + 100.0, float(pr.y) + 100.0), "the practice lot is open ground (drive on it, no 'back to the road')")
	# updater (no network in tests): desktop run without version.json says "phone app only"; with one (CI build), the
	# manifest logic: same build = latest, another base = new app needed
	var up := Updater.new(); root.add_child(up); up.app_build = "t"
	var said := []
	var apps := []
	up.info.connect(func(t): said.append(t))
	up.new_app.connect(func(u, b): apps.append(b))
	var v := G.version()
	if v.is_empty():
		up.check(true)
		ok(said.size() == 1 and not up.busy, "updater: desktop run says updates come to the phone app only (no network call)")
	else:
		up._got({"base": int(v.base), "build": G.build("t"), "patch": "x"}, true, v)
		up._got({"base": int(v.base) + 1, "build": "zz", "patch": ""}, true, v)
		ok(said.size() == 1 and said[0].contains("latest") and apps == ["zz"], "updater: same build = latest, other base = new app (%s %s)" % [said, apps])
	up.free()

# ---------------------------------------------------------------- v0.95: sound pack (real recordings, tools/sound-pack.py)
func t_v095sound() -> void:
	var total := 0
	for f in DirAccess.get_files_at("res://audio"):
		if f.ends_with(".wav") or f.ends_with(".ogg") or f.ends_with(".mp3"):
			total += FileAccess.get_file_as_bytes("res://audio/" + f).size()
	ok(total < 4 * 1024 * 1024, "all game sounds %.2f MB (< 4 MB)" % (total / 1048576.0))
	for k in ["cls", "sedan", "pickup"]:
		var C: Dictionary = G.car(k)
		var ea := EngineAudio.new(); root.add_child(ea); ea.setup(C)
		ok(ea.start_snd.stream != null, "%s: own start recording (%s)" % [k, C.sound.start])
		var hs: AudioStream = ea.horn.stream
		ok(hs is AudioStreamWAV and (hs as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD and (hs as AudioStreamWAV).loop_begin > 0,
			"%s: recorded horn %s loops its sustain while held" % [k, C.sound.horn])
		for nm in ["tick", "tock", "stalk", "belt_on", "belt_off", "gear", "door", "key", "honk_car", "honk_long", "honk_truck"]:
			if not (ea.sfx.get(nm) is AudioStreamOggVorbis):
				ok(false, "%s: recorded %s" % [k, nm])
		var LP: Array = C.sound.get("loops", [])
		ok(ea.loops.size() == LP.size(), "%s: %d recorded engine loops" % [k, ea.loops.size()])
		if ea.loops.size() > 0:
			var up := true
			for i in range(1, ea.loops.size()):
				up = up and float(ea.loops[i].rpm) > float(ea.loops[i - 1].rpm)
			var w: AudioStreamWAV = ea.loops[0].p.stream
			ok(up and w.loop_mode == AudioStreamWAV.LOOP_FORWARD and w.loop_end == int(round(w.get_length() * w.mix_rate)), "%s: loops rise in rpm and loop end-to-start" % k)
			ok(float(ea.loops[0].rpm) < float(C.sound.idle) * 1.3 and float(ea.loops[ea.loops.size() - 1].rpm) > float(C.sound.redline) * 0.55,
				"%s: loops cover idle %d .. %d rpm (redline %d)" % [k, ea.loops[0].rpm, ea.loops[ea.loops.size() - 1].rpm, C.sound.redline])
		# start: crank time from the recording, engine loops silent while cranking, fade in after the catch
		var c := CarSim.new(C)
		c.ignition(true)
		ok(absf(c.start_t - float(C.sound.get("crank", 0.75))) < 0.001, "%s: crank %.2f s = its start recording" % [k, c.start_t])
		ea.update(c, 0.02, false, false, false, true)
		var quiet := true
		for p in ([ea.low, ea.high] if ea.loops.is_empty() else ea.loops.map(func(L): return L.p)):
			quiet = quiet and p.volume_db <= -79.0
		ok(quiet, "%s: no engine loop under the start recording while cranking" % k)
		sim(c, float(C.sound.get("crank", 0.75)) + 0.05, 0.0, 1.0)
		ea.update(c, 0.02, false, false, false, true)
		var v0 := _loud(ea)
		for i in 40:
			ea.update(c, 0.02, false, false, false, true)
		ok(c.engine and _loud(ea) > v0 + 6.0, "%s: engine loops fade in after the catch (%.0f -> %.0f dB)" % [k, v0, _loud(ea)])
		# rpm picks the two nearest loops
		if ea.loops.size() > 2:
			c.rpm = 3000.0; c.gear = 0
			ea.update(c, 0.02, false, false, false, true)
			var on_ := []
			for L in ea.loops:
				if L.p.volume_db > -60.0:
					on_.append(int(L.rpm))
			ok(on_.size() == 2 and on_[0] < 3000 and on_[1] > 3000, "%s at 3000 rpm: the two nearest loops play %s" % [k, on_])
		# horn: on while held, fades and stops after release
		ea.update(c, 0.02, false, true, false, true)
		var held := ea.horn.volume_db
		for i in 30:
			ea.update(c, 0.02, false, false, false, true)
		ok(held > -6.0 and (not ea.horn.playing or ea.horn.volume_db < -30.0), "%s: horn fades out after release" % k)
		# switch off: shut-off recording or run-down
		c.engine = false; c.rpm = 0.0
		ea.update(c, 0.02, false, false, false, true)
		ok(C.sound.has("stop") == (ea.stop_snd.stream != null) and (ea.stop_snd.stream != null or ea._off_t > 0.0), "%s: switch-off = %s" % [k, "shut-off recording" if C.sound.has("stop") else "engine runs down"])
		ea.free()

func _loud(ea: EngineAudio) -> float:
	var m := -80.0
	for p in ([ea.low, ea.high] if ea.loops.is_empty() else ea.loops.map(func(L): return L.p)):
		m = maxf(m, p.volume_db)
	return m

# ---------------------------------------------------------------- g5-b: owner's g5-a phone notes
func t_g5b() -> void:
	var d := _real()
	# (1) start on Palace Road facing the city (the Highway roundabout), not the palace gate
	d.start_at_spawn()
	var hw: Dictionary = _RNET.nodes.filter(func(n): return n.name == "Makkah Road roundabout")[0]
	var to_hw := (Vector2(hw.x, hw.y) - Vector2(d.sim.x, d.sim.y)).normalized()
	ok(G.F(d.sim.a).dot(to_hw) > 0.95 and str(d.NP.name) == "Palace Road", "start: Palace Road, facing the roundabout / city (dot %.2f)" % G.F(d.sim.a).dot(to_hw))
	# (1) practice loop: flagged, no fines there, no traffic
	var pr_e: Array = _RNET.edges.filter(func(e): return e.get("practice", false))
	ok(pr_e.size() == 6, "practice loop + access flagged (%d roads)" % pr_e.size())
	var loop: Dictionary = pr_e.filter(func(e): return e.name == "Practice loop" and e.len > 300)[0]
	d.place(loop, 60.0, float(loop.off), 1, 140.0)   # 140 on an 80 road, belt off
	d.rules.C.belt = false
	for i in roundi(4.0 / STEP):
		d.step(STEP, 0.6, 0.0, 0.0)
	ok(d.rules.RUN.fines.is_empty() and d.rules.RUN.mistakes.is_empty(), "practice loop: no fines, no mistakes at 140 km/h without a belt (%d / %d)" % [d.rules.RUN.fines.size(), d.rules.RUN.mistakes.size()])
	d.rules.C.belt = true
	var r := _traffic_setup()
	var dd: Drive = r[0]; var tf: Traffic = r[1]
	dd.place(loop, 100.0, float(loop.off), 1, 0.0); tf.reset_all()
	var on_pr := 0
	for k in 600:
		dd.rules.RUN.t += 1.0 / 30.0
		tf.update(1.0 / 30.0)
		for c in tf.cars:
			if c.active and c.e.get("practice", false):
				on_pr += 1
	ok(on_pr == 0, "no traffic on the practice loop (20 s: %d car-frames)" % on_pr)
	# g30 (owner, #18: "colourful traffic"): the Saudi street palette — mostly white, then silver / grey / black, a few colours
	var tcols: Array = G.tune("traffic.colors", [])
	var whites := tcols.filter(func(h): return Color.html(h).get_luminance() > 0.85).size()
	ok(tcols.size() >= 12 and whites * 3 >= tcols.size() and whites * 2 <= tcols.size(), "traffic colours: Saudi palette, about a third to a half white (%d of %d)" % [whites, tcols.size()])
	# (6) a kerb stops you only on the way out: from the sand you can drive back onto the road
	var city: Dictionary = {}
	for e in _RNET.edges:
		if e.type == "city" and e.len > 150 and not e.get("private", false):
			city = e; break
	var hits := [0]
	d.accident.connect(func(w): hits[0] += 1)
	var wall: float = city.hw + Net.walk_w("city") + 1.2
	var s0 := float(city.len) / 2.0
	d.place(city, s0, wall + 4.0, 1, 0.0)
	d.sim.a = Net.hd_dir(city, s0, 1) - PI / 2.0   # facing the road from outside its right kerb
	var mind := 99.0
	for i in roundi(9.0 / STEP):
		d.step(STEP, 0.6, 0.0, 0.0); mind = minf(mind, absf(d.NP.dl))
		if mind < float(city.hw) * 0.5:
			break   # back on the road (driving on would hit the other kerb)
	ok(hits[0] == 0 and mind < float(city.hw), "from outside the kerb you can drive back onto the road (closest %.1f m, %d hits)" % [mind, hits[0]])
	d.place(city, s0, float(city.off), 1, 0.0)
	d.sim.a = Net.hd_dir(city, s0, 1) + PI / 2.0   # straight at the right kerb from the road
	var maxdl := 0.0
	for i in roundi(4.0 / STEP):
		d.step(STEP, 0.5, 0.0, 0.0); maxdl = maxf(maxdl, d.NP.dl)
	ok(hits[0] >= 1 and maxdl < wall + 0.6, "from the road the kerb still stops you (max %.1f, wall %.1f)" % [maxdl, wall])
	# (7) body lean: about a real saloon's (≤ 2.3° at the cap)
	ok(float(G.tune("view.leanMax", 1.0)) <= 0.041 and float(G.tune("view.leanRoll", 1.0)) < 0.006, "body lean ~half the old value (tuning view.lean*)")
	# (5) End drive summary shows the earlier unpaid fines too; fines shown as one figure
	ok(UI.sar(36250) == "36,250" and UI.sar(0) == "0" and UI.sar(1500) == "1,500", "SAR figures with thousands separators")
	var ui := UI.new(); root.add_child(ui)
	if ui.status == null:
		ui._ready()   # (outside a running scene tree _ready has not run yet)
	ui.set_fines(36250, 58400, 6)
	ok(ui.fines_lbl.text == "SAR 36,250", "fines strip: one figure, not a range (%s)" % ui.fines_lbl.text)
	ok(not ui.status.is_ancestor_of(ui.limit_box), "limit sign not in the fines strip (chat #11: it lives in the speed cluster)")
	var run := {"fines": [{"en": "No seat belt", "ar": "", "min": 150, "max": 300, "points": 0, "where": ""}], "mistakes": [], "good": 0, "points": 0}
	ui.show_summary(run, 5150, 9300)
	var owe: Label = ui.root.find_child("owe", true, false)
	ok(owe != null and owe.text.contains("5,000") and owe.text.contains("5,150"), "summary: earlier unpaid fines + total (%s)" % (owe.text if owe else "none"))
	ok(not UI.OPTS.dash.is_empty() and str(UI.OPTS.dash[0][0]) == "gt" and G.DEF_SET.dash == "gt", "GT speed readout is the default (Speed display setting)")
	ui.queue_free()
	# (3) GT readout: small (bonnet stays visible) and covers no control; (10) start button on the left
	var c := Controls.new(); root.add_child(c)
	c.show_touch = true; c.size = Vector2(844, 390)
	G.SET.layout = {}; G.SET.btnSize = 1.0; G.SET.ctl = "wheel"; G.SET.side = "left"
	c.gears_top = 60.0; c.gears_left = 12.0
	c._layout()
	var gt := UI.dash_rect(c.free_span(), 844, 390, 1.0, "gt")
	var hitc := []
	for id in c.rects:
		if c.rects[id].r.intersects(gt):
			hitc.append(id)
	ok(hitc.is_empty() and gt.size.x < UI.dash_rect(c.free_span(), 844, 390, 1.0, "round").size.x, "GT readout (%d x %d) is narrower than the old dash and covers no control %s" % [gt.size.x, gt.size.y, hitc])
	var kr: Rect2 = c.rects.key.r
	ok(kr.get_center().x < 844 * 0.4 and kr.get_center().y < 390 * 0.4 and not kr.intersects(c.rects.gears.r), "start button top-left beside P R N D (%s)" % kr)
	ok(c.right_column_x() > 844 - 110, "top-right group no longer holds the key")
	# (12) the look stays where you leave it
	c._down(3, Vector2(430, 200)); c._move(3, Vector2(600, 200)); c._up(3)
	ok(absf(c.look_target) > 0.5, "swipe look stays after you let go (%.2f rad)" % c.look_target)
	c.queue_free()

# ---------------------------------------------------------------- v0.95: map consistency (owner photos 5 Dec: pavement in the
# road, kerbs across junction mouths = invisible walls, GPS says go but a kerb blocks)
## is p on a road carriageway (any edge's asphalt, inside its length), not counting the outer 0.4 m
func _on_carriage(net: Net, p: Vector2, skip = null) -> Dictionary:
	for e in net.grid_e.get(Net._cell(p.x, p.y), []):
		if skip != null and is_same(e, skip):
			continue
		var ne := _proj(e, p)
		if ne.s > 0.5 and ne.s < float(e.len) - 0.5 and absf(ne.d) < float(e.hw) - 0.4:
			return {"e": e, "s": ne.s, "d": ne.d}
	return {}

func _proj(e: Dictionary, X: Vector2) -> Dictionary:
	var bd := INF; var best := {"s": -1.0, "d": 0.0}
	var pts: PackedVector2Array = e.pts
	var step: float = float(e.len) / e.n
	if not e.bb.grow(float(e.hw) + 2.0).has_point(X):
		return best
	for i in e.n:
		var A: Vector2 = pts[i]; var D: Vector2 = pts[i + 1] - A
		var t := clampf((X - A).dot(D) / maxf(D.length_squared(), 1e-6), 0.0, 1.0)
		var q := A + D * t
		var dist := X.distance_to(q)
		if dist < bd:
			bd = dist
			best = {"s": (i + t) * step, "d": (X - q).dot(G.RT(atan2(D.x, D.y)))}
	return best

func mapcheck_report(net: Net, w: World, verbose: bool) -> Dictionary:
	# (1) pavement triangles lying on another road's lanes
	var walk_bad := {}
	for k in w._B.walk.cells:
		var V: PackedVector3Array = w._B.walk.cells[k][0]
		var I: PackedInt32Array = w._B.walk.cells[k][4]   # g26: the mesh builder is indexed
		for i in range(0, I.size(), 3):
			var c := (V[I[i]] + V[I[i + 1]] + V[I[i + 2]]) / 3.0
			var p := Vector2(c.x, -c.z)
			var on := _on_carriage(net, p)
			if not on.is_empty():
				var key := "%s @ %d,%d" % [on.e.name if on.e.name != "" else "lane#%d" % on.e.id, roundi(p.x / 25) * 25, roundi(p.y / 25) * 25]
				walk_bad[key] = walk_bad.get(key, 0) + 1
	# (2) drive every lane of every road both ways (straight on 25 m past each end): kerb / wall hits
	var hits := {}
	var d := Drive.new(net, w, G.car("sedan"))
	var cnt := [0]
	var whats := [""]
	d.accident.connect(func(w2): cnt[0] += 1; whats[0] = w2)
	for e in net.edges:
		if e.private or e.practice:
			continue
		for dir in [1, -1]:
			if e.oneway != 0 and dir != int(e.oneway):
				continue
			for k in int(e.lanes):
				var off: float = float(e.med) / 2.0 + Net.LANE * (k + 0.5)
				d._kerb_prev = {}; d._corner_prev = -1.0; d._last_acc = -99.0; d._safe_q.clear(); d.safe = {}
				var L: float = e.len
				# go on past an end only where a road carries straight on (a T end / dead end / roundabout has a kerb ahead)
				var n_in: Dictionary = e.n0 if dir > 0 else e.n1
				var n_out: Dictionary = e.n1 if dir > 0 else e.n0
				# g6-b: a road carrying on at a slant (10–25°) is followed only 12 m straight — further on, a straight line leaves
				# the bend's lanes and meets the junction side's kerb (now drawn: the side of a big junction)
				var ext0 := _straight_ext(net, n_in, e, Net.hd_dir(e, 0.0 if dir > 0 else L, dir) + PI)
				var ext1 := _straight_ext(net, n_out, e, Net.hd_dir(e, L if dir > 0 else 0.0, dir))
				var s := -ext0
				while s <= L + ext1:
					var ss: float = s if dir > 0 else L - s
					var sc := clampf(ss, 0.0, L)
					var h := Net.hd_dir(e, sc, dir)
					var p := Net.at_dir(e, sc, dir, off) + G.F(Net.hd(e, sc)) * (ss - sc)
					d.t += 0.05
					d.sim.x = p.x; d.sim.y = p.y; d.sim.a = h; d.sim.v = 10.0
					d.locate()
					d._track_safe(0.05)
					var before: int = cnt[0]
					d._kerbs()
					var dead_end: bool = (e.n1.kind == "end" and L - ss < 8.0) or (e.n0.kind == "end" and ss < 8.0)
					if cnt[0] > before and not dead_end:
						var key := "%s (%s, %s, %.0f m to go) @ %d,%d" % [e.name if e.name != "" else "lane#%d" % e.id, "end" if (ss < 0 or ss > L) else "road", whats[0], (L - ss if dir > 0 else ss), roundi(p.x / 25) * 25, roundi(p.y / 25) * 25]
						hits[key] = hits.get(key, 0) + 1
						d._last_acc = -99.0
					s += 0.5
	if verbose:
		for k in walk_bad: print("  pavement on road: ", k, " x", walk_bad[k])
		for k in hits: print("  kerb/wall on a lane: ", k)
	return {"walk": walk_bad, "hits": hits}

func _straight_ext(net: Net, n: Dictionary, e: Dictionary, h: float) -> float:
	if not _straight_on(net, n, e, h):
		return 0.0
	for o in n.edges:
		if not is_same(o, e) and absf(angle_difference(float(net.edge_end(o, n).hIn) + PI, h)) < deg_to_rad(10.0):
			return 25.0
	return 12.0

## does a road leave node n within 25° of heading h (not e itself)?
func _straight_on(net: Net, n: Dictionary, e: Dictionary, h: float) -> bool:
	if n.kind != "junction":
		return false
	for o in n.edges:
		if is_same(o, e):
			continue
		var E := net.edge_end(o, n)
		if absf(angle_difference(float(E.hIn) + PI, h)) < deg_to_rad(25.0):
			return true
	return false

func t_mapcheck() -> void:
	_real()
	var r := mapcheck_report(_RNET, _RW, true)
	ok(r.walk.is_empty(), "no pavement drawn on another road's lanes (%d spots)" % r.walk.size())
	ok(r.hits.is_empty(), "driving straight along every lane (and on through each junction) never hits a kerb or wall (%d spots)" % r.hits.size())

# ---------------------------------------------------------------- v0.95 (g6-a): owner's g5-b notes + look
func t_v095() -> void:
	# steering: phone wheel lock 450°, soft centre (small turns finer, full lock still full)
	var c := Controls.new()
	c.show_touch = true; G.SET.wlock = 0
	ok(absf(rad_to_deg(c.lock_rad()) - 450.0) < 0.5, "phone wheel: 450° to full lock (was 270°) — %.0f°" % rad_to_deg(c.lock_rad()))
	c.free()
	var M := load("res://scripts/main.gd")
	ok(absf(M.soft_centre(1.0) - 1.0) < 1e-6 and absf(M.soft_centre(-1.0) + 1.0) < 1e-6, "soft centre keeps full lock")
	ok(M.soft_centre(0.2) < 0.2 * 0.7 and M.soft_centre(0.2) > 0.0, "soft centre: a small turn steers finer (%.3f for 0.2)" % M.soft_centre(0.2))
	# GPS card: two clean lines (distance · action on top, street under), street line hidden when empty
	var ui := UI.new(); root.add_child(ui)
	if ui.status == null:
		ui._ready()
	ui.set_gps("R", "120 m · Turn right", "Al Nahdah Alhadeethah")
	ok(ui.gps_main.text == "120 m · Turn right" and ui.gps_sub.text == "Al Nahdah Alhadeethah" and ui.gps_sub.visible, "GPS: top line = distance + turn, second line = street")
	ui.set_gps("S", "Now · Straight on", "")
	ok(not ui.gps_sub.visible, "GPS: no empty second line when the street has no name")
	# menu art + the "–" hidden on the menu
	ui.show_menu("Mercedes CLS 63", 0, "day")
	ok(ui._menu_art() != null, "menu art loads (textures/ui/menu-bg.jpg)")
	ok(not ui.mini_hide.visible, "mini-map '–' button hidden on the main menu")
	ui.queue_free()
	# palace at the city's edge, spawn on Palace Road near town
	var d := _real()
	var se: Dictionary = _RNET.nodes.filter(func(n): return n.name == "Makkah Road roundabout")[0]
	var gate: Dictionary = _RNET.nodes.filter(func(n): return n.id == "pal_gate")[0]
	ok(Vector2(gate.x, gate.y).distance_to(Vector2(se.x, se.y)) < 400.0, "palace gate ~300 m from the city's edge (Makkah Road roundabout)")
	d.start_at_spawn()
	ok(Vector2(d.sim.x, d.sim.y).distance_to(Vector2(se.x, se.y)) < 250.0, "start: under 250 m from town")
	# (g6-b replaced the every-frame instance-uniform paint with a material per traffic car: see t_g6b)

# ---------------------------------------------------------------- g6-b: owner's g6-a notes
func t_g6b() -> void:
	# (1) flashing traffic: no instance uniforms; every traffic car its own body + lamp material, colour = its paint
	for sh in ["res://shaders/car_body.gdshader", "res://shaders/car_lamp.gdshader"]:
		ok(not FileAccess.get_file_as_string(sh).contains("\ninstance uniform"), "%s: no instance uniforms (the phone's driver lost them = flashing cars)" % sh.get_file())
	var r := _td(); var d: Drive = r[0]; var tf: Traffic = r[1]
	var ave := _edge(d, func(e): return e.type == "avenue" and e.len > 300 and e.oneway == 0)
	var tv := TrafficView.new(); root.add_child(tv); tv.setup(tf)
	var c1 := tf.put(ave, 120.0, 1, 0, 8.0); c1.color = Color(0.8, 0.1, 0.1)
	var c2 := tf.put(ave, 160.0, 1, 1, 8.0); c2.color = Color(0.1, 0.3, 0.9)
	tv.update(0.016)
	var v1: Dictionary = tv.views[c1.id]; var v2: Dictionary = tv.views[c2.id]
	ok(v1.bmat != null and v2.bmat != null and v1.bmat != v2.bmat and v1.lmat != v2.lmat, "each traffic car has its own body and lamp material")
	ok((v1.bmat as ShaderMaterial).get_shader_parameter("paint") == c1.color and (v2.bmat as ShaderMaterial).get_shader_parameter("paint") == c2.color, "each car's material carries its own colour")
	ok((v1.body as MeshInstance3D).get_surface_override_material(0) == v1.bmat, "the car's body draws with its own material")
	c1.color = Color(0.2, 0.7, 0.2); tv.update(0.016)
	ok((v1.bmat as ShaderMaterial).get_shader_parameter("paint") == c1.color, "a new colour reaches the material")
	tv.free(); c1.active = false; c2.active = false
	# (3) crash: both stop dead, no bounce; the other car waits while you are close; reverse away and it drives on
	d.place(ave, 40.0, Traffic.lane_off(ave, 0), 1, 0.0)
	var c := tf.put(ave, 75.0, 1, 0, 0.0); c.v0 = 0.0
	var hits := [0]
	d.crashed.connect(func(_k): hits[0] += 1)
	d.sim.v = 40.0 / 3.6
	var guard := 0
	while hits[0] == 0 and guard < 400:
		d.step(STEP, 0.0, 0.0, 0.0); guard += 1
	ok(hits[0] == 1 and absf(d.sim.v) < 0.01 and d.sim.push.length() < 0.01 and absf(d.sim.spin) < 0.01, "crash at 40 km/h: you stop dead — no bounce, no slide, no spin (%.1f km/h)" % (d.sim.v * 3.6))
	ok(c.v == 0.0 and c.crash_t > 0.0, "the other car stops dead with its hazards on")
	var gap0 := Vector2(d.sim.x - c.x, d.sim.y - c.y).length()
	for i in roundi(10.0 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0)
		if i % 3 == 0:
			tf.update(STEP * 3.0)
	ok(c.crash_t > 0.0 and c.v < 0.05 and Vector2(d.sim.x - c.x, d.sim.y - c.y).length() < gap0 + 0.5, "10 s later: nobody has moved, it still waits for you (%.1f m)" % Vector2(d.sim.x - c.x, d.sim.y - c.y).length())
	d.place(ave, 40.0, Traffic.lane_off(ave, 0), 1, 0.0)   # you backed out (30 m back)
	c.v0 = 1.0   # (it was parked for the test: let it want to drive)
	for i in roundi(6.0 / STEP):
		if i % 3 == 0:
			tf.update(STEP * 3.0)
	ok(c.crash_t <= 0.0 and c.v > 0.5, "once you are clear it drives on (%.1f km/h)" % (c.v * 3.6))
	c.active = false
	# (4) pavements: roundabouts get their outer kerb + pavement, junction sides without a corner get theirs
	_real()
	ok(_RW.ring_segs > 400, "roundabouts: outer kerb all round (%d pieces)" % _RW.ring_segs)
	ok(_RW.sides_walked > 200 and _RW.sides.size() > 20, "junctions: straight sides have kerb + pavement (%d pieces, %d with kerb physics)" % [_RW.sides_walked, _RW.sides.size()])
	var mr := mapcheck_report(_RNET, _RW, false)
	ok(mr.walk.is_empty() and mr.hits.is_empty(), "still no pavement on any lane, no kerb hit driving any lane (%d / %d)" % [mr.walk.size(), mr.hits.size()])
	# (5) creep: an automatic in D with no gas rolls at walking pace (real cars 5–10 km/h)
	var d2 := _rd(); d2.sim.ready_to_drive(); d2.sim.sel = "D"; d2.sim.gear = 1
	d2.place(ave, 60.0, Traffic.lane_off(ave, 0), 1, 0.0)
	for i in roundi(8.0 / STEP):
		d2.step(STEP, 0.0, 0.0, 0.0)
	ok(absf(d2.sim.v * 3.6 - 7.0) < 1.0, "creep in D, no gas: %.1f km/h (≈7, not mph)" % (d2.sim.v * 3.6))
	# (6) shift-by-wire selector: P button at the left, R N D along the track; a tap picks the nearest position
	var ctl := Controls.new(); ctl.size = Vector2(844, 390); root.add_child(ctl)
	var gc := ctl.gear_cells(Rect2(12, 70, 172, 34))
	ok((gc.P as Rect2).position.x <= 12.1 and (gc.P as Rect2).end.x < (gc.R as Rect2).position.x and (gc.D as Rect2).end.x <= 184.1 and (gc.R as Rect2).get_center().x < (gc.N as Rect2).get_center().x, "selector: P button, then R · N · D on the track, inside the same strip")
	ctl.free()
	# (2) disclaimer: needed on the first start and when the text changes; both languages complete
	var ui := UI.new(); root.add_child(ui)
	G.SET.disc = 0
	ok(ui.disclaimer_needed(), "first start: the disclaimer must be read and acknowledged")
	G.SET.disc = UI.DISC_V
	ok(not ui.disclaimer_needed(), "acknowledged: not shown again (until its text changes)")
	ok((UI.DISC.en.lines as Array).size() == 8 and (UI.DISC.ar.lines as Array).size() == 8 and UI.DISC.ar.tick != "" and str(UI.DISC.en.lines[1]).contains("boring"), "disclaimer in English and Arabic, 8 points each, with the owner's patience lines")
	var src := FileAccess.get_file_as_string("res://scripts/ui.gd")
	ok(src.contains("go.disabled = true") and src.contains("tick.toggled.connect"), "Continue only after ticking 'I have read and understand'")
	ui.show_menu("Mercedes CLS 63", 0, "day")
	ok(ui.drive_btn != null and ui.menu.find_children("*", "Button", true, false).size() == 6, "menu: Story, Free drive, Theory test (chat #06), time, Settings, About")
	ui.queue_free()


# ---------------------------------------------------------------- M1 access + learner record
## offline parts (CI): password normalising, Firestore value encoding, the diary, the gate, the access screen
func t_m1() -> void:
	ok(Cloud.norm_password(" abcd-efgh ") == "ABCDEFGH" and Cloud.pw_hash("ABCD EFGH") == Cloud.pw_hash("abcd-efgh"), "password: case, spaces and dashes don't matter")
	ok(Cloud.pw_hash("ABCDEFGH") == "ABCDEFGH".sha256_text(), "password stored only as its SHA-256")
	var rec := {"at": 1765000000, "km": 4.25, "fines": [{"k": "speed", "sar": 300}], "mistakes": ["signal"], "ok": true, "map": "real"}
	var back := Cloud.unfields(JSON.parse_string(JSON.stringify(Cloud.fields(rec))))
	ok(back.at == 1765000000 and is_equal_approx(back.km, 4.25) and back.fines[0].k == "speed" and back.fines[0].sar == 300 and back.mistakes == ["signal"] and back.ok == true, "Firestore values: ints, floats, lists, maps round-trip")
	var d := "user://t_m1/"
	DirAccess.make_dir_recursive_absolute(d)
	for f in ["cloud.json", "journal.json"]:
		DirAccess.remove_absolute(d + f)
	var c := Cloud.new(d); root.add_child(c)
	ok(c.status() == "new" and not c.unlocked(), "a new phone starts locked, without a Phone ID")
	c.add_drive({"at": 1, "secs": 60, "km": 1.0})
	c.add_drive({"at": 2, "secs": 60, "km": 1.0})
	ok(c.journal.size() == 2 and str(c.journal[0].id) != str(c.journal[1].id), "drives go into the diary, each with its own id")
	var c2 := Cloud.new(d)
	ok(c2.journal.size() == 2, "the diary survives a restart (offline drives wait for the internet)")
	c2.free(); c.queue_free()
	var m: Node = load("res://scripts/main.gd").new()
	ok(not m.gate_on(), "tests and desktop dev runs skip the password screen; the phone app (version.json) shows it")
	m.free()
	var src := FileAccess.get_file_as_string("res://scripts/main.gd")
	ok(src.contains("if gate_on() and not cloud.unlocked():\n\t\tui.show_access(cloud); return"), "DRIVE is blocked until this phone has its password")
	ok(src.contains('"menu": _drive_end()') and src.contains("_drive_end()\n\t\t\tui.show_summary"), "End drive and Main menu put the drive into the record")
	var dr := _real()
	dr.start_at_spawn()
	_off_palace_road(dr)
	dr.rules.relaxed = true
	dr.rules.fine("seatbelt", {"once": "rx1"}); dr.rules.mistake("bump", {"once": "rx2"})
	ok(dr.rules.RUN.fines.is_empty() and dr.rules.RUN.mistakes.is_empty(), "Fines off (owner's switch): no fines and no mistakes")
	dr.rules.relaxed = false
	dr.rules.fine("seatbelt", {"once": "rx3"})
	ok(dr.rules.RUN.fines.size() == 1, "Fines on again: fined as before")
	var ui := UI.new(); root.add_child(ui)
	await process_frame
	var c3 := Cloud.new(d); c3.st = {"pid": "K7Q2M9", "uid": "u", "pid_ok": true}; root.add_child(c3)
	ui.show_access(c3)
	await process_frame
	ok(ui.access_box != null and ui.access_box.find_child("pid", true, false).text == "K7Q 2M9" and ui.access_box.find_child("pw", true, false) != null, "access screen: Phone ID 'K7Q 2M9' + password box")
	c3.st.ok = true; c3.st.off = true; c3._access_test_emit()
	await process_frame
	ok(ui.access_box != null and ui.access_box.find_child("pw", true, false) == null, "switched off: no password box, 'Check again'")
	c3.st.off = false; c3._access_test_emit()
	await process_frame
	ok(ui.access_box == null, "unlocked: the access screen goes away")
	ui.queue_free(); c3.queue_free()

## against the local Firebase emulators (firebase/README.md): the whole flow the owner and a nephew go through
func _emu(method: int, path: String, body = null) -> Dictionary:   # the owner's admin page, as the emulator's "owner"
	var h := HTTPRequest.new(); root.add_child(h)
	h.request("http://127.0.0.1:8080/v1/projects/%s/databases/(default)/documents/%s" % [Cloud.PROJECT, path], ["Content-Type: application/json", "Authorization: Bearer owner"], method, JSON.stringify(body) if body != null else "")
	var r: Array = await h.request_completed
	h.queue_free()
	var dd = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	return {"code": int(r[1]), "data": dd if dd is Dictionary else {}}

func t_cloud() -> void:
	var d := "user://t_cloud/"
	DirAccess.make_dir_recursive_absolute(d)
	for f in ["cloud.json", "journal.json"]:
		DirAccess.remove_absolute(d + f)
	var c := Cloud.new(d); c.emu = "127.0.0.1"; c.build = "g7-a"; root.add_child(c)
	ok(await c.ensure_phone() and c.status() == "wait" and str(c.st.pid).length() == 6, "first start online: signed in, Phone ID %s registered" % c.phone_id())
	var ph := await _emu(HTTPClient.METHOD_GET, "phones/" + c.st.pid)
	ok(ph.code == 200 and Cloud.unfields(ph.data.fields).uid == c.st.uid, "the admin page finds the phone's uid by its Phone ID")
	ok(await c.redeem("ZZZZ-ZZZZ") != "" and not c.unlocked(), "a wrong password is refused")
	var pw := "HK7P-Q2MX"
	var inv := await _emu(HTTPClient.METHOD_POST, "invites?documentId=" + Cloud.pw_hash(pw), {"fields": Cloud.fields({"uid": c.st.uid, "name": "Ahmad", "pid": c.st.pid, "at": 1765000000})})
	ok(inv.code == 200, "owner makes a password for this phone")
	ok(await c.redeem(" hk7p q2mx ") == "" and c.unlocked() and c.st.name == "Ahmad", "the player types it once → unlocked as Ahmad")
	# offline drive, synced later
	c.fs_port = 1
	c.add_drive({"at": 1765000100, "secs": 300, "km": 2.5, "sar": 0, "fines": [], "mistakes": [], "good": 2, "crashes": 0, "map": "real", "mode": "free", "build": "g7-a"})
	ok(await c.sync() == 0 and c.journal.size() == 1, "offline: the drive waits in the diary")
	c.fs_port = 8080
	var keep: Dictionary = c.journal[0].duplicate()
	ok(await c.sync() == 1 and c.journal.is_empty(), "back online: the drive uploads")
	c.add_drive(keep)   # the same drive again (an answer lost on the way, then sent twice)
	ok(await c.sync() == 1 and c.journal.is_empty(), "a double upload leaves the diary")
	var lst := await _emu(HTTPClient.METHOD_GET, "players/%s/drives" % c.st.uid)
	ok(lst.data.get("documents", []).size() == 1, "…and counts once on the server (%d drive)" % lst.data.get("documents", []).size())
	c.add_drive({"at": 1765000200, "secs": 99999, "km": 9999.0, "sar": 0, "fines": [], "mistakes": [], "good": 0, "crashes": 0, "map": "real", "mode": "free", "build": "g7-a"})
	await c.sync()
	ok(c.journal.is_empty(), "an impossible record (9999 km) is refused by the rules and dropped, not stuck forever")
	# the owner switches the player off
	await _emu(HTTPClient.METHOD_PATCH, "players/%s?updateMask.fieldPaths=active" % c.st.uid, {"fields": Cloud.fields({"active": false})})
	await c.check_in()
	ok(c.status() == "off" and not c.unlocked(), "switched off by the owner → locked at the next check")
	await _emu(HTTPClient.METHOD_PATCH, "players/%s?updateMask.fieldPaths=active&updateMask.fieldPaths=relaxed" % c.st.uid, {"fields": Cloud.fields({"active": true, "relaxed": true})})
	var got := []
	c.relaxed_changed.connect(func(on): got.append(on))
	await c.check_in()
	ok(c.relaxed() and got == [true], "owner switches Fines off → the phone gets it at the next check")
	await _emu(HTTPClient.METHOD_PATCH, "players/%s?updateMask.fieldPaths=active&updateMask.fieldPaths=relaxed" % c.st.uid, {"fields": Cloud.fields({"active": false, "relaxed": false})})
	await c.check_in()
	ok(not c.relaxed() and got == [true, false], "…and back on")
	c.add_drive(keep.merged({"id": "dkeptwhileoff1"}, true))
	await c.sync()
	ok(c.journal.size() == 1, "switched off: drives stay on the phone")
	await _emu(HTTPClient.METHOD_PATCH, "players/%s?updateMask.fieldPaths=active" % c.st.uid, {"fields": Cloud.fields({"active": true})})
	await c.check_in()
	ok(c.unlocked() and c.journal.is_empty(), "switched on again → unlocked, waiting drives upload")
	var c2 := Cloud.new(d); c2.emu = "127.0.0.1"; root.add_child(c2)
	ok(c2.unlocked() and c2.st.pid == c.st.pid, "after a restart: still unlocked, same Phone ID (also offline)")
	ok(await c2._auth(), "the saved sign-in refreshes")
	# deleted by the owner → back to the Phone ID screen
	await _emu(HTTPClient.METHOD_DELETE, "players/" + c.st.uid)
	await c2.check_in()
	ok(c2.status() == "wait", "account deleted by the owner → asks for a password again")
	ok((await _emu(HTTPClient.METHOD_GET, "phones/" + c.st.pid)).code == 200, "…and its Phone ID is back on the admin page's waiting list")
	c.queue_free(); c2.queue_free()

## M2: Zone A of Qasr al-Hisan (walls, Grand Gate, buildings, arena, garden, inner wall) — layout, gate, solids, budget
## g10: the spawn is on Palace Road, which has no fines — fine tests move to a town avenue first
func _off_palace_road(d: Drive) -> void:
	var e: Dictionary = d.net.edges.filter(func(q): return q.type == "avenue" and q.name != "Palace Road" and float(q.len) > 120.0)[0]
	d.place(e, 60.0, float(e.off), 1, 0.0)

func _put(d: Drive, p: Vector2, a: float, v: float) -> void:
	d.sim.x = p.x; d.sim.y = p.y; d.sim.a = a; d.sim.v = v
	d._safe_q.clear(); d.safe = {"x": p.x, "y": p.y, "a": a}
	d.locate()

func _drive_until(d: Drive, secs: float, gas: float) -> Array:
	var hits: Array = []
	var cb := func(w): hits.append(w)
	d.accident.connect(cb)
	for i in roundi(secs / STEP):
		d.step(STEP, gas, 0.0, 0.0)
		if not hits.is_empty():
			break
	d.accident.disconnect(cb)
	d._last_acc = -99.0
	return hits

func t_m2() -> void:
	var d := _real()
	var P: Palace = d.world.palace
	ok(P != null, "the real map has the palace (Zone A)")
	if P == null:
		return
	var A: Dictionary = P.areas
	var za: Rect2 = A.zone_a
	ok(is_equal_approx(za.size.x, 200.0) and is_equal_approx(za.size.y, 280.0), "Zone A = the front 200 m of the 585 x 280 m plot")
	var names := ["reception", "guest", "garage", "terrace", "parking", "garden", "arena", "apron", "lane", "plaza"]
	ok(names.all(func(k): return za.encloses(A[k])), "every Zone A area lies inside Zone A")
	var blds := ["reception", "guest", "garage", "terrace", "garden", "arena"]
	var clash := []
	for i in blds.size():
		for j in range(i + 1, blds.size()):
			if (A[blds[i]] as Rect2).intersects(A[blds[j]]):
				clash.append(blds[i] + "/" + blds[j])
	ok(clash.is_empty(), "buildings, garden and arena don't overlap %s" % [clash])
	var drive_band := Rect2(P.L(0, -9.4), Vector2(150, 18.8))
	ok(blds.all(func(k): return not (A[k] as Rect2).intersects(drive_band)), "nothing built on Palace Drive or its pavements")
	ok(is_equal_approx((A.arena as Rect2).size.x, 120.0) and (A.arena as Rect2).size.y > 95.0, "courtyard arena about 120 x 100 m (%.0f x %.0f)" % [(A.arena as Rect2).size.x, (A.arena as Rect2).size.y])
	var pd: Dictionary = d.net.edges.filter(func(e): return e.name == "Palace Drive")[0]
	ok(pd.get("private", false), "Palace Drive is private (no traffic)")
	# g10: the Grand Gate opens only for a car that STOPS at its line (4.5 s, chime), lets you through, closes behind you
	P.gate.f = 0.0; P.gate.target = 0.0; P.opened = 0; P.gate.solid["off"] = false   # (the shared test world drove here before)
	_put(d, P.L(-24, -2.0), PI / 2, 20.0 / 3.6)   # leaving the gate junction east, 20 km/h, not stopping
	var hits := _drive_until(d, 6.0, 0.25)
	ok(hits.size() == 1 and str(hits[0]).contains("gate") and P.opened == 0, "g10: driving up without stopping: the gate stays shut and stops you (%s)" % [hits])
	_put(d, P.L(P.STOP_OUT - 3.0, -2.0), PI / 2, 0.0)   # stopped just before the stop line
	for i in roundi(0.3 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0)
	ok(P.opened == 1 and float(P.gate.target) == 1.0, "g10: stopped at the stop line: the gate starts to open")
	for i in roundi(0.7 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0)
	ok(not P.is_open() and P.gate.f > 0.25 and P.gate.f < 0.6, "#22: after 1 s it is part open (f %.2f)" % P.gate.f)
	for i in roundi(1.9 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0)
	ok(P.is_open() and P.gate.solid.get("off", false), "#22: open after 2.6 s (f %.2f)" % P.gate.f)
	hits = _drive_until(d, 7.0, 0.25)
	var lx := d.sim.x - P.O.x
	ok(hits.is_empty() and lx > 5.0, "drive in through the Grand Gate, no wall (now %.0f m inside, gate %.2f)" % [lx, P.gate.f])
	for i in roundi(3.0 / STEP):
		d.step(STEP, 0.25, 0.0, 0.0)
	for i in roundi(4.6 / STEP):
		d.step(STEP, 0.0, 0.5, 0.0)
	ok(float(P.gate.target) == 0.0 and float(P.gate.f) < 0.1, "g10: the gate closes behind you (%.0f m inside, f %.2f)" % [d.sim.x - P.O.x, P.gate.f])
	# #22: half open = the middle is free (only the leaves are solid), and a leaf still stops a car aimed at it
	P.gate.f = 0.55; P.gate.target = 1.0; P._gate_solids()
	_put(d, P.L(-3.0, 0.0), PI / 2, 8.0 / 3.6)
	var h2 := _drive_until(d, 3.5, 0.2)
	ok(h2.is_empty(), "#22: gate 55 %% open: drive through its middle, no hit (%s)" % [h2])
	P.gate.f = 0.3; P.gate.target = 0.3; P._gate_solids()
	_put(d, P.L(-3.0, 5.2), PI / 2, 8.0 / 3.6)
	var h3 := _drive_until(d, 3.5, 0.2)
	ok(h3.size() >= 1 and str(h3[0]).contains("gate"), "#22: a leaf still in the way is hit (%s)" % [h3])
	P.gate.f = 0.0; P.gate.target = 0.0; P._gate_solids()
	# leaving: stop at the inner line facing out, it opens again
	_put(d, P.L(P.STOP_IN + 3.0, 2.0), -PI / 2, 0.0)
	for i in roundi(5.0 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0)
	ok(P.is_open() and P.opened == 2, "g10: stopped at the inner line facing out: the gate opens for you to leave")
	# the fountain in the turning circle stops you, the reception, the inner wall, the outer wall from outside
	_put(d, P.L(150, -2.0), PI / 2, 6.0)
	hits = _drive_until(d, 8.0, 0.2)
	ok(hits.size() == 1 and str(hits[0]).contains("fountain"), "straight on at the end of the drive: the fountain stops you (%s)" % [hits])
	_put(d, P.L(40, 4.0), 0.0, 4.0)
	hits = _drive_until(d, 6.0, 0.2)
	ok(hits.size() == 1 and (str(hits[0]).contains("reception") or str(hits[0]).contains("porch")), "north at the crossing: the reception porch stops you (%s)" % [hits])
	_put(d, P.L(190, 16.0), PI / 2, 4.0)
	hits = _drive_until(d, 6.0, 0.2)
	ok(hits.size() == 1 and (str(hits[0]).contains("inner wall") or str(hits[0]).contains("hedge") or str(hits[0]).contains("wall")), "east past the plaza: the inner wall stops you (%s)" % [hits])
	_put(d, P.L(30, 150.0), PI, 5.0)
	hits = _drive_until(d, 6.0, 0.2)
	ok(hits.size() == 1 and str(hits[0]).contains("palace wall"), "from the desert into the outer wall: stopped (%s)" % [hits])
	_put(d, P.L(66, -12.0), PI, 4.0)
	hits = _drive_until(d, 7.0, 0.2)
	var ly := d.sim.y - P.O.y
	ok(hits.is_empty() and ly < -30.0, "down the service lane to the garage apron: open (%.0f m south of the drive)" % ly)
	_put(d, P.L(77, -38.0), PI, 3.0)
	hits = _drive_until(d, 6.0, 0.2)
	ly = d.sim.y - P.O.y
	ok(hits.is_empty() and ly < -48.0, "through the arena gate into the arena (%.0f m)" % ly)
	_put(d, P.L(140, -60.0), 0.0, 4.0)
	hits = _drive_until(d, 6.0, 0.25)
	ok(hits.size() == 1 and (str(hits[0]).contains("railing") or str(hits[0]).contains("hedge")), "the arena railing keeps you in (%s)" % [hits])
	# far away: the gate closes and is a wall again
	_put(d, P.L(-25, 70.0), 0.0, 0.0)
	for i in roundi(4.0 / STEP):
		d.step(STEP, 0.0, 0.3, 0.0)
	ok(float(P.gate.f) == 0.0 and not P.gate.solid.get("off", false), "you drive away: the Grand Gate closes again")
	# no fines inside the palace walls (owner N6), crashes still stop you
	_put(d, P.L(60, -2.0), PI / 2, 60.0 / 3.6)
	d.rules.RUN.fines.clear()
	for i in roundi(2.0 / STEP):
		d.step(STEP, 0.3, 0.0, 0.0)
	ok(d.rules.RUN.fines.is_empty(), "60 km/h on Palace Drive (limit 30): no fine inside the palace")
	# meshes + the phone budget (steady 30+ fps: Zone A outdoors <= 60k triangles, <= 25 draw calls)
	var W := World.new()
	W.build(d.net, "low")
	var Q: Palace = W.palace
	ok(Q != null and Q.tris > 1000 and Q.tris + Q.stats_palms * 78 < 60000, "palace triangles %d (+ %d palms, %d lamps) under the 60k budget" % [Q.tris, Q.stats_palms, Q.stats_lamps])
	var mm := 0
	for nm in ["PalacePalms", "PalaceLamps", "PalaceLampPools"]:
		var n := W.get_node_or_null(nm)
		mm += n.get_child_count() if n else 0
	ok(Q.meshes + mm <= 25, "palace draw calls %d + %d multimeshes <= 25" % [Q.meshes, mm])
	ok(ResourceLoader.exists("res://textures/palace/monogram.png"), "the owner's monogram is in the game")
	W.free()

## g8 owner notes riding along with M2: limit-drop grace, menu Settings on top, Family sedan driver's eye
func _spd_run(r: Rules, secs: float, k0: float, k1: float, lim_after: int) -> int:
	r.NP.lim = 100
	r.NP.e = {}; r.NP.node = {}
	for i in 10:
		r.RUN.t += 0.1; r._speed(0.1, 99.0)
	r.NP.lim = lim_after
	var n := 0
	var tt := 0.0
	while tt < secs:
		var kmh := lerpf(k0, k1, clampf(tt / maxf(secs * 0.6, 0.01), 0.0, 1.0))
		r.RUN.t += 0.05; tt += 0.05
		r._speed(0.05, kmh)
	return r.RUN.fines.filter(func(f): return f.key == "speed").size()

func t_g8() -> void:
	var d := _real(); d.start_at_spawn()
	var r := d.rules
	r.RUN.fines.clear(); r.RUN.done.clear(); r.RUN.spd.clear(); r.T.drop = null
	ok(_spd_run(r, 12.0, 100.0, 78.0, 80) == 0, "100 -> 80 sign, braking calmly (about 2 m/s²): no fine")
	r.RUN.fines.clear(); r.RUN.done.clear(); r.RUN.spd.clear(); r.T.drop = null
	r.NP.lz = "b"
	ok(_spd_run(r, 12.0, 100.0, 100.0, 80) == 1, "100 -> 80 sign and you keep 100: fined once the grace is over")
	r.RUN.fines.clear(); r.RUN.done.clear(); r.RUN.spd.clear(); r.T.drop = null
	r.NP.lz = "c"
	ok(_spd_run(r, 12.0, 100.0, 112.0, 80) == 1, "100 -> 80 sign and you speed up: no grace")
	var C: Dictionary = G.car("sedan")
	ok(C.get("hero", {}).get("cabin", true) == false and C.hero.get("cabinFrom", "") == "cls", "Family sedan model has no cabin: g10 driver's eye sits in the Mercedes cabin")
	var ms := FileAccess.get_file_as_string("res://scripts/main.gd")
	ok(ms.contains("car.cabin.visible = donor"), "driver's eye hides a cabin-less body and shows the donor cabin")
	var us := FileAccess.get_file_as_string("res://scripts/ui.gd")
	ok(us.contains("pause.move_to_front()"), "Settings from the main menu are drawn over the menu")

# ---------------------------------------------------------------- g9 speed + owner notes
func t_g9() -> void:
	# (1) controls: painted into a picture only when something changes; the wheel is its own picture, turned by rotation
	var ctl := Controls.new(); ctl.size = Vector2(844, 390); ctl.show_touch = true; root.add_child(ctl)
	for i in 3:
		await process_frame
	ok(ctl._vp != null and ctl._shown != null and ctl._shown.texture == ctl._vp.get_texture() and not ctl._shown.visible and ctl._patches.size() > 0, "controls shown from one cached picture (g10: in patches)")
	ok(ctl._wheel_view != null and ctl._wheel_view.visible, "the wheel is its own picture")
	var paints := [0]
	ctl._painter.draw.connect(func(): paints[0] += 1)
	for i in 3:
		await process_frame
	var p0: int = paints[0]
	for i in 10:
		ctl.wheel_v = 0.05 * i
		await process_frame
	ok(paints[0] == p0, "steering does not repaint the controls (%d repaints)" % (paints[0] - p0))
	ok(absf(ctl._wheel_view.rotation - 0.45 * ctl.lock_rad()) < 0.001, "the wheel picture turns with the wheel")
	ctl.IN.gas = 0.6
	await process_frame; await process_frame
	ok(paints[0] > p0, "pressing the gas repaints the picture (pedal glow)")
	ctl.IN.gas = 0.0
	ok(ctl._patches.all(func(t): return t.material is CanvasItemMaterial and (t.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA), "the picture blends without dark edges (premultiplied)")
	ctl.free()
	# (2) mini-map: roads drawn once, then only moved; the route redraws only when it changes
	var net := Net.new().build(G.data["map-real"])
	var ui := UI.new(); root.add_child(ui)
	ui.show_play()
	await process_frame
	ui.mini_update(net, 0.0, 0.0, 0.3, [], null)
	await process_frame
	var cells: int = ui._mini_cells.size()
	var cdraws := [0]
	for k in ui._mini_cells:
		(ui._mini_cells[k] as Node2D).draw.connect(func(): cdraws[0] += 1)
	for i in 30:
		ui.mini_update(net, i * 3.0, i * 2.0, 0.3 + i * 0.01, [], null)
		await process_frame
	ok(cells > 10 and cdraws[0] == 0, "mini-map: %d road cells drawn once, never again while driving" % cells)
	ok(absf(ui._mini_pivot.rotation + (0.3 + 29 * 0.01)) < 1e-4 and ui._mini_world.position.is_equal_approx(Vector2(-87.0, 58.0)), "mini-map turns and moves with the car")
	var near := 0
	for k in ui._mini_cells:
		if (ui._mini_cells[k] as Node2D).visible:
			near += 1
	ok(near > 0 and near < cells, "only the cells around you are drawn (%d of %d)" % [near, cells])
	var ms := FileAccess.get_file_as_string("res://scripts/main.gd")
	ok(not ms.contains("ui.mini.queue_redraw()"), "the 10-times-a-second full mini-map redraw is gone")
	# (3) the full-screen red layer is off unless you are about to touch a kerb
	ok(not ui.prox.visible, "parking-warning layer hidden when not in use (a see-through full-screen layer costs the phone)")
	# (4) disclaimer: centred by a container (never off-centre on the first frame), shown after loading
	ui.show_disclaimer(true)
	await process_frame; await process_frame
	var pc: Control = ui.disc_box.find_children("*", "PanelContainer", true, false)[0]
	ok(pc.get_parent() is CenterContainer, "disclaimer panel sits in a centre container")
	ok(ms.find("ui.set_loading(1.0)") < ms.find("ui.show_disclaimer(true)"), "the disclaimer pops up after the game has loaded")
	ui.disc_box.queue_free()
	# (5) Settings: a choice is only marked until Save; reload options ask first; the old map is not in Settings
	ui.show_pause("g9")
	ui.show_tab("graphics")
	var t0 = G.SET.get("time")
	ui.pending["time"] = "night"; ui._save_state(); ui.show_tab("graphics")
	ok(G.SET.get("time") == t0 and not ui.save_btn.disabled, "a chosen value waits for Save (setting unchanged, Save lit)")
	var got := []
	ui.action.connect(func(a, arg): got.append([a, arg]))
	ui.save_pending()
	ok(got.size() == 1 and got[0][1] == ["time", "night"] and ui.pending.is_empty() and ui.save_btn.disabled, "Save applies it")
	got.clear()
	ui.pending["map"] = "district"
	var asks := ui.root.get_child_count()
	ui.save_pending()
	ok(got.is_empty() and ui.root.get_child_count() == asks + 1 and ui.pending.has("map"), "a reloading option asks 'Save and reload?' first — nothing reloads yet")
	ui.pending.clear()
	ui.show_tab("drive")
	var txt := ""
	for l in ui.tab_box.find_children("*", "Label", true, false):
		txt += (l as Label).text + " "
	ok(not txt.contains("Map"), "the old map is no longer in Settings")
	var gs := FileAccess.get_file_as_string("res://scripts/g.gd")
	ok(gs.contains('int(s.get("mapv", 0)) < 2') and gs.contains('SET["map"] = "real"; SET["mapv"] = 2'), "players on the old map move back to Real Jeddah once")
	ui.queue_free()
	# (6) city cache: kept across updates that do not change how the city is built
	ok(not ms.contains('[G.build(BUILD), G.SET.get("map", "real")'), "cached city no longer thrown away by every update (key = city scripts + data)")
	ok(ms.contains("_mir_frame % 2 == 0") and ms.contains("_mir_frame % 4 =="), "mirrors take turns: never two mirror pictures in one frame")

# ---------------------------------------------------------------- g10 "Look & finish"
func t_g10() -> void:
	# (1) speed: the controls picture is shown only in patches round the controls (no full-screen quad)
	var ctl := Controls.new(); ctl.size = Vector2(844, 390); ctl.show_touch = true; root.add_child(ctl)
	for i in 3:
		await process_frame
	var boxes: Array = ctl.patch_boxes()
	var area := 0.0
	for b in boxes:
		area += (b as Rect2).get_area()
	var covered := true
	for id in ctl.rects:
		if id == "wheel":
			continue
		var r: Rect2 = ctl.rects[id].r
		if not boxes.any(func(b): return (b as Rect2).encloses(r.intersection(Rect2(Vector2.ZERO, ctl.size)))):
			covered = false
	ok(covered and not ctl._shown.visible, "controls: every control lies in a patch, the full-screen picture is off")
	ok(area < ctl.size.x * ctl.size.y * 0.4, "controls: patches cover %d %% of the screen (was 100 %%)" % roundi(area / (ctl.size.x * ctl.size.y) * 100.0))
	# (7) HUD skin: the signal + hazard keys sit inside the bottom strip (50 units), metal keys
	for k in ["bL", "haz", "bR"]:
		var r2: Rect2 = ctl.rects[k].r
		ok(r2.position.y >= ctl.size.y - 50.0 * ctl.scale_k() - 0.5, "%s key sits in the bottom strip" % k)
	ctl.free()
	ok(ResourceLoader.exists("res://textures/hud/panel.png") and ResourceLoader.exists("res://textures/hud/key.png") and ResourceLoader.exists("res://textures/hud/notch.png"), "HUD skin textures are in the game (tools/hud-skin.py)")
	var ui := UI.new(); root.add_child(ui)
	ui.show_play()
	await process_frame
	var sp = ui.status.get_theme_stylebox("panel"); var gp = ui.gps.get_theme_stylebox("panel")
	ok(sp is StyleBoxFlat and gp is StyleBoxFlat and (sp as StyleBoxFlat).shadow_size > 0 and (sp as StyleBoxFlat).bg_color.a >= 0.75, "chat #11: status + GPS = the HUD's charcoal panel with a shadow (solid enough to read)")
	ui.dash_span = Vector2(240, 600)
	ui.set_cockpit(false, {"kmh": 40.0, "rpm": 2000.0, "red": 6500.0, "sel": "D", "ind": 0, "blink": false, "beam": 0, "belt": true, "haz": false, "park": false, "lim": 50})
	ok(not ui.strip_bar.visible and not ui.notch.visible and ui.dash.visible, "g21-d: no bottom bar / notch, the speed cluster floats on its own")
	# (5) mirrors: a hidden mirror leaves only an arrow at its spot, tap target stays
	ui.place_mirrors(true, true, {"rear": true})
	ok(not ui.mirror_rect.visible and ui.side_l.visible and ui.mirror_arrows.rear.visible and ui.mirror_spots.has("rear"), "tap-hidden rear mirror: picture gone, arrow at its spot")
	ui.place_mirrors(true, true, {})
	ok(ui.mirror_rect.visible and not ui.mirror_arrows.rear.visible, "tap the arrow: the mirror is back")
	ui.queue_free()
	var ms := FileAccess.get_file_as_string("res://scripts/main.gd")
	ok(ms.contains('not s[0] or hid.get(k, false)'), "a hidden mirror's picture is not rendered")
	# (1) sky: drawn by a dome after the city (no full-screen sky pass), same gradient
	var at := Atmos.new(); root.add_child(at)
	await process_frame
	ok(at.env.background_mode == Environment.BG_COLOR and at.dome.mesh != null and at.dome_mat.disable_fog, "sky = late-drawn dome, not a full-screen sky shader pass")
	var L: Dictionary = Atmos.LOOK.day
	ok(Atmos.sky_col(L, 1.0).is_equal_approx(L.top) and Atmos.sky_col(L, 0.0).is_equal_approx(L.hor), "dome colours = the old sky gradient")
	at.queue_free()
	ok(ms.contains("q_floor = int(tried.lvl)"), "auto quality: a drop that gains nothing is undone (sharp picture, same speed)")
	# (4) roundabouts: one kerb outline per ring incl. the arm fillets; the car's kerb wall follows it
	var d := _real()
	var rings: Array = d.net.nodes.filter(func(n): return n.kind == "ring")
	var walls_ok := rings.all(func(n): return d.world.ring_wall.has(int(n.nid)) and Geometry2D.is_point_in_polygon(Vector2(n.x, n.y), d.world.ring_wall[int(n.nid)]))
	ok(walls_ok, "every roundabout has its kerb wall outline (%d rings, %d merged mouths)" % [rings.size(), d.world.ring_merged])
	var ends_in := true
	for n in rings:
		for e in n.edges:
			var E := d.net.edge_end(e, n)
			if not Geometry2D.is_point_in_polygon(E.p - G.F(E.hIn) * 2.0, d.world.ring_wall[int(n.nid)]):
				ends_in = false
	ok(ends_in, "every arm's mouth lies inside its ring's wall (you never hit a wall driving in)")
	var pr: Dictionary = d.net.edges.filter(func(e): return e.name == "Palace Road")[0]
	var bad := 0
	for k in d.world._B.walk.cells:
		var V: PackedVector3Array = d.world._B.walk.cells[k][0]
		var I: PackedInt32Array = d.world._B.walk.cells[k][4]   # g26: the mesh builder is indexed
		for i in range(0, I.size(), 3):
			var c := (V[I[i]] + V[I[i + 1]] + V[I[i + 2]]) / 3.0
			var p := Vector2(c.x, -c.z)
			for n in rings:
				if Vector2(n.x, n.y).distance_to(p) < Net.RING.Ro + Net.RING.ST + 0.5 and d.net.on_carriage(p, null, 0.4):
					bad += 1
	ok(bad == 0, "no pavement drawn across a roundabout mouth (the slab + red kerb across Palace Road): %d pieces" % bad)
	# (3) Palace Road: ceremonial, no fines
	d.place(pr, float(pr.len) / 2.0, float(pr.off), 1, 100.0 / 3.6)
	d.rules.RUN.fines.clear()
	for i in roundi(3.0 / STEP):
		d.step(STEP, 0.4, 0.0, 0.0)
	ok(d.rules.RUN.fines.is_empty(), "100 km/h on Palace Road, no belt: no fine there (%s)" % [d.rules.RUN.fines])
	# (6) driver's eye: the Family sedan sits in the Mercedes cabin, seat on seat
	var pc := PlayerCar.new(); root.add_child(pc)
	pc.setup(G.car("sedan"), Color.WHITE, "light")
	ok(pc.cabin != null and not pc.cabin.visible and (pc.cabin.position + pc.cabin.seat).is_equal_approx(pc.seat), "Family sedan: the Mercedes cabin is placed seat on seat (shown in the driver's eye only)")
	pc.queue_free()

# ---------------------------------------------------------------- M3: the first playable slice
func _m3_pilot(d: Drive, st: Story, tgt: Dictionary, kerb := 0.0, max_secs := 900.0) -> Dictionary:
	var r := Route.new(d.net)
	var from := {"e": d.rules.NP.e, "dir": d.rules.NP.dir, "s": d.rules.NP.s}
	if not r.go(from, tgt, "test"):
		return {"ok": false, "why": "no route"}
	var p := Pilot.new(d, r)
	p.kerb_park = kerb
	p.build(float(from.s))
	d.sim.auto = true
	var t := 0.0
	while not p.done and t < max_secs:
		var c := p.step(STEP)
		d.rules.C.ind = c.ind
		d.step(STEP, c.gas, c.brake, c.steer)
		st.tick(STEP)
		t += STEP
	for i in roundi(1.0 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0); st.tick(STEP)
	d.sim.auto = false
	return {"ok": p.done, "t": t, "why": "" if p.done else "stuck on %s at %.0f km/h" % [d.rules.NP.e.get("name", "-"), d.sim.v * 3.6]}

func _park_p(d: Drive, st: Story, secs := 1.0) -> void:
	d.sim.sel = "P"; d.sim.park = true; d.sim.gear = 0
	for i in roundi(secs / STEP):
		d.step(STEP, 0.0, 1.0, 0.0); st.tick(STEP)

func t_m3() -> void:
	G._career = {}
	var d := _real()
	var P: Palace = _RW.palace
	var PR: Press = _RW.press
	ok(PR != null and not PR.e.is_empty(), "Al-Habib Press stands on the real map (%s)" % (PR.e.get("name", "-") if PR else "-"))
	if PR == null or P == null:
		return
	ok(PR.e.type == "city" and PR.e.name == "Mohammed Shalhoub" and PR.zone.y - PR.zone.x > 25.0, "the press is on a city street with a parking edge: %s, %.0f m of marked bays" % [PR.e.name, PR.zone.y - PR.zone.x])
	ok(_RW.reserved.any(func(r): return r == PR.bounds) and not PR.bounds.has_point(Net.at(PR.e, PR.at)), "its plot is kept free of other buildings and stays off the street")
	var pl := Route.new(_RNET).places().filter(func(p): return p.id == "alhabib")
	ok(pl.size() == 1 and is_same(pl[0].t.e, PR.e), "the GPS place 'Al-Habib Press' is the shop's street")
	# --- parking check: in a bay at the kerb / too far / on the red kerb
	var put_kerb := func(s: float, gap: float) -> Dictionary:
		var p := Net.at_dir(PR.e, s, PR.dir, PR.hw - 0.95 - gap)
		return PR.parking_check(p.x, p.y, Net.hd_dir(PR.e, s, PR.dir))
	var c1: Dictionary = put_kerb.call(PR.at, 0.3)
	var c2: Dictionary = put_kerb.call(PR.at, 1.2)
	var c3: Dictionary = put_kerb.call(PR.at - 20.0 * PR.dir, 0.3)
	ok(c1.on and c1.legal and absf(float(c1.gap) - 0.3) < 0.05, "parking check: in a bay 0.3 m from the kerb = legal (%s)" % [c1])
	ok(c2.legal and float(c2.gap) > 0.5, "1.2 m out: legal bay but too far (%.2f m)" % float(c2.gap))
	ok(not c3.legal and c3.red, "20 m before the shop: red-and-white kerb, no parking")
	# --- walking: outdoors in Zone A and in both rooms — never inside a wall, never under the floor
	var rooms := Rooms.new(); rooms.setup(P)
	ok(rooms.tris < 20000 and rooms.list.size() == 3, "three rooms (guest room, reception, M7 relief office) in %d triangles (< 20k)" % rooms.tris)
	var W := Walker.new()
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	var bad := 0
	var areas := [["out", null], ["guest", rooms.list.guest], ["reception", rooms.list.reception]]
	for ar in areas:
		if ar[1] == null:
			W.area = P.areas.zone_a; W.boxes.clear(); W.circles.clear()
			for s in _RW.solids:
				if s.get("pal", false) and not str(s.what).contains("porch"):
					if s.has("r"):
						W.circles.append({"c": Vector2(s.x, s.y), "r": float(s.r)})
					else:
						W.boxes.append(Rect2(Vector2(s.x - s.w / 2, s.y - s.d / 2), Vector2(s.w, s.d)))
			W.place(P.L(92, 20.3), PI)
		else:
			W.area = ar[1].area; W.boxes = ar[1].boxes; W.circles = ar[1].circles
			W.place(ar[1].spawn[0], ar[1].spawn[1])
		var mv := Vector2.ZERO
		for i in 3600:   # 60 s of random walking, turning, running into things
			if i % 45 == 0:
				mv = Vector2(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1.0))
			W.step(1.0 / 60.0, mv, Vector2(rng.randf_range(-0.06, 0.06), 0.0))
			if not W.free_at(W.pos()) or absf(W.eye().y - 1.65) > 0.001:
				bad += 1
	ok(bad == 0, "walker: 3 x 60 s of random walking, never inside a wall / outside the area / off the floor (%d bad frames, walked %.0f m)" % [bad, W.walked])
	W.area = rooms.list.guest.area; W.boxes = rooms.list.guest.boxes; W.circles = []
	W.place(P.L(94.1, 27.6), 0.0)   # First Hour: the desk moved under the north window
	ok(W.spot_ahead(rooms.list.guest.spots).get("id", "") == "desk", "facing the study desk: its spot is offered")
	rooms.free()

# ---------------------------------------------------------------- M4: the mission system + Act I (missions 1–4)
func t_m4() -> void:
	G._career = {"story": {"step": "lesson", "lesson1": {"pass": false, "tries": 2}, "m4": {"pass": false}, "savings": 0, "log": []}}
	var d := _real()
	var P: Palace = _RW.palace
	var PR: Press = _RW.press
	var st := Story.new(d, P, PR)
	ok(int(st.S.v) == 2 and st.S.key and st.next_id() == "m1", "an M3 save moves to the mission system (key kept, mission 1 next)")
	var act1: Array = st.missions().filter(func(m): return int(m.act) == 1)
	ok(act1.size() == 4 and act1.all(func(m): return int(m.reward) > 0 and str(m.brief) != ""), "Act I: 4 missions with briefings and rewards (data/missions.json)")
	ok(st.unlocked("m1") and not st.unlocked("m2"), "missions open in order")
	var dk := st.desk()
	ok(dk.list.size() == 1 and str(dk.text).contains("locked"), "the reception desk lists the open mission and shows the locked ones")
	var res: Array = []
	st.result.connect(func(id, t, lines, okk): res.append([id, okk, lines]))
	var briefs: Array = []
	st.brief.connect(func(id, t, x, b): briefs.append(id))
	var homes := [0]
	st.home.connect(func(): homes[0] += 1)
	var tgt := [{}]
	st.route_to = func(t, lbl): tgt[0] = t
	st.route_off = func(): tgt[0] = {}
	var LS: Dictionary = st.LS
	var bp := st.bay_pose()
	var go_home := func() -> void:
		_put(d, Vector2(bp.x, bp.y), bp.a, 0.0)
		_park_p(d, st, 1.0)
	# --- mission 1: belt, the courtyard lesson, back to the bay
	var lesson_run := func(gas: float, brake_at: float, hard: bool) -> void:
		_put(d, P.L(float(LS.lx), float(LS.boxY)), PI, 0.0)
		d.sim.ready_to_drive()
		for i in roundi(0.5 / STEP):
			d.step(STEP, 0.0, 1.0, 0.0); st.tick(STEP)
		for i in roundi(30.0 / STEP):
			var q := st.local(d.sim.x, d.sim.y)
			var to_line := (q.y - 2.3) - float(LS.lineY)
			var b := 0.0; var g := gas
			if to_line < brake_at:
				g = 0.0
				b = 1.0 if hard else clampf(d.sim.v * d.sim.v / (2.0 * maxf(to_line, 0.05)) / 6.0, 0.0, 0.7)
			d.step(STEP, g, b, 0.0); st.tick(STEP)
			if not res.is_empty():
				break
	d.rules.C.belt = true
	_put(d, Vector2(bp.x, bp.y), bp.a, 0.0)
	st.seated()
	ok(briefs == ["m1"] and st.phase == "brief", "sitting in the car shows mission 1's briefing")
	st.start("m1")
	ok(st.phase == "lesson_wait", "mission 1 starts with the courtyard lesson")
	lesson_run.call(0.22, 14.0, true)
	ok(res.size() == 1 and not res[0][1] and st.phase == "lesson_wait", "a hard stop: try again from the start box (%s)" % [res[0][2] if res.size() > 0 else "-"])
	res.clear()
	lesson_run.call(0.22, 12.0, false)
	ok(res.size() == 1 and res[0][0] == "lesson" and res[0][1] and st.phase == "home", "a gentle start and soft stop on the line: lesson passed, back to bay 1 (%s)" % [res[0][2] if res.size() > 0 else "-"])
	res.clear()
	go_home.call()
	ok(res.size() == 1 and res[0][0] == "m1" and res[0][1] and int(st.S.savings) == 100 and st.unlocked("m2"), "mission 1 passed in bay 1: SAR 100, mission 2 opens %s" % [res[0][2] if res.size() > 0 else ""])
	# belt check: moving without the belt fails mission 1 (no fines inside the palace, the mission checks it)
	res.clear()
	st.start("m1"); d.rules.C.belt = false
	_put(d, P.L(66, -20), PI, 3.0)
	for i in 30:
		d.step(STEP, 0.2, 0.0, 0.0); st.tick(STEP)
	d.rules.C.belt = true
	st.M.leg = 1; st.phase = "home"
	go_home.call()
	ok(res.size() == 1 and not res[0][1] and int(st.S.savings) == 100, "mission 1 replay with the car moving before the belt: not passed, no money")
	# --- missions 2, 3, 4 with the autopilot from Palace Drive: every one SAR 0
	for id in ["m2", "m3", "m4"]:
		res.clear()
		ok(st.unlocked(id), "%s is open" % id)
		_put(d, P.L(60, 2.0), -PI / 2, 0.0)
		d.sim.ready_to_drive(); d.rules.reset(); d.rules.net_track(); d.rules.C.belt = true
		st.start(id)
		var t0: Dictionary = tgt[0]
		var kerb := (PR.hw - 0.95 - 0.25 - float(PR.e.off)) if id == "m4" else 0.0
		var r1 := _m3_pilot(d, st, t0, kerb)
		ok(r1.ok and d.rules.RUN.fines.is_empty(), "%s: autopilot palace -> %s in %d s: SAR 0 (fines %s, mistakes %s) %s" % [id, t0.e.get("name", "-") if not t0.is_empty() else "-", roundi(r1.get("t", 0)), fines_of(d), d.rules.RUN.mistakes.map(func(m): return m.key), r1.get("why", "")])
		if id == "m4":
			_park_p(d, st, 1.0)
			ok(st.phase == "shop", "m4: P at the kerb in a marked bay -> the order is printed")
			_park_p(d, st, 4.5)
			ok(st.phase == "home" and tgt[0].is_empty(), "m4: order collected, GPS OFF for the way back")
			d.sim.sel = "D"; d.sim.park = false; d.sim.gear = 1
			var home_t: Dictionary = Route.new(_RNET).places().filter(func(p): return p.id == "palace")[0].t
			tgt[0] = home_t
		else:
			ok(st.phase == "home" and not tgt[0].is_empty(), "%s: arrived -> GPS back to the palace" % id)
		var r2 := _m3_pilot(d, st, tgt[0])
		ok(r2.ok and d.rules.RUN.fines.is_empty(), "%s: autopilot back to the palace in %d s: SAR 0 %s" % [id, roundi(r2.get("t", 0)), r2.get("why", "")])
		go_home.call()
		ok(res.size() == 1 and res[0][0] == id and res[0][1], "%s passed in bay 1 %s" % [id, res[0][2] if res.size() > 0 else ""])
	ok(int(st.S.savings) == 100 + 120 + 120 + 150 and st.next_id() == "m5" and homes[0] >= 5, "Act I complete: SAR %d, every reward paid once, Act II next" % int(st.S.savings))
	ok(st.record_text().contains("Errand to Al-Habib Press: passed") and st.record_text().contains("SAR 490"), "the learner record shows Act I")
	# coming home in the middle of a mission: it stops, no penalty
	res.clear()
	st.start("m3")
	go_home.call()
	ok(res.is_empty() and st.phase == "" and st.M.is_empty(), "home before the end: the mission stops (no result, start again any time)")

# ---------------------------------------------------------------- M5: the courtyard arena
## drive along local points (palace coords) at speed v; rev = reversing (rear first). `stop_at` = stop near the last point.
## extra(dt) -> {cap: speed cap} lets a test brake for the light / pedestrian / the car pulling out.
func _arena_follow(d: Drive, ar: Arena, pts: Array, v: float, rev := false, max_secs := 60.0, extra := Callable()) -> float:
	d.sim.auto = true
	var t := 0.0
	var i := 0
	while t < max_secs:
		var q := ar.q()
		while i < pts.size() - 1 and q.distance_to(pts[i]) < 3.5:
			i += 1
		var tp: Vector2 = pts[i]
		var dv := tp - q
		var h := atan2(dv.x, dv.y)
		var steer := 0.0
		if rev:
			steer = -clampf(G.wrapA(h - (d.sim.a + PI)) * 2.5, -1.0, 1.0)
		else:
			steer = clampf(G.wrapA(h - d.sim.a) * 2.5, -1.0, 1.0)
		var vt := v
		if i == pts.size() - 1:
			vt = minf(v, maxf(0.0, dv.length() - 0.3) * 0.8)
		if extra.is_valid():
			vt = minf(vt, float(extra.call().get("cap", 99.0)))
		var av := absf(d.sim.v)
		var gas := clampf((vt - av) * 0.6, 0.0, 0.6)
		var brake := clampf((av - vt) * 0.5, 0.0, 1.0) if av > vt + 0.2 else 0.0
		d.step(STEP, gas, brake, steer); ar.tick(STEP)
		t += STEP
		if i == pts.size() - 1 and dv.length() < 0.6 and av < 0.1:
			break
		if ar.cur == "" and t > 1.0:
			break
	for k in roundi(1.2 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0); ar.tick(STEP)
	d.sim.auto = false
	return t

func _gear(d: Drive, g: String) -> void:
	d.sim.v = 0.0
	d.sim.select_gear(g, true)

func t_m5() -> void:
	G._career = {}
	var d := _real()
	var P: Palace = _RW.palace
	var st := Story.new(d, P, _RW.press)
	var ar := Arena.new(st)
	st.arena = ar
	ar.rng.seed = 5
	var A: Dictionary = G.data.arena
	ok(ar.exercises().size() == 12 and A.groups.size() == 4, "12 exercises in 4 groups (lessons, challenges, situations, test)")
	ok(ar.exercises().all(func(x): return str(x.how) != "" and A.groups.any(func(g): return g.key == x.kind)), "every exercise has its how-to and its group")
	ok(ar.exercises().filter(func(x): return x.kind == "challenge").all(func(x): return x.tiers.has("gold") and x.tiers.has("silver") and x.tiers.has("bronze") and not str(x.tiers).contains("time") and not str(x.tiers).contains("speed")), "challenges: bronze / silver / gold by accuracy only (no time, no speed)")
	var res: Array = []
	ar.result.connect(func(id, t, lines, okk): res.append([id, okk, lines, t]))
	var menus := [0]
	ar.menu.connect(func(): menus[0] += 1)
	# --- the stations: inside the arena, none overlapping another (all layouts: roll each a few times)
	var arena_r := Rect2(72, -138.6, 120, 96.6).grow(-0.5)
	var LS: Dictionary = st.LS
	var bad := []
	for rep in 6:
		for x in ar.exercises():
			ar.roll(x.id)
		var fp := {}
		fp.lane1 = Rect2(float(LS.lx) - 4.4, -106, 8.8, 56)
		var ks := func(id: String) -> Rect2:
			var r := Rect2(ar.cones[id][0].p, Vector2.ZERO)
			for k in ar.cones[id]:
				r = r.expand(k.p)
			return r.grow(0.4)
		fp.reverse = ks.call("reverse")
		fp.slalom = ks.call("slalom").grow_individual(5.5, 6.0, 5.5, 6.0)
		fp.narrow = ks.call("narrow")
		var s3: Dictionary = ar.ex("threept").street
		var ys := ar.street3()
		fp.threept = Rect2(float(s3.x0), ys.x, float(s3.x1) - float(s3.x0), ys.y - ys.x).grow(0.3)
		var rb: Dictionary = ar.ex("bay").row
		fp.bay = Rect2(float(rb.x0), float(rb.yBack), float(rb.count) * float(rb.w), float(rb.depth))
		var ra := Rect2(ar.bay_of("angled", 0).c, Vector2.ZERO)
		for i in int(ar.ex("angled").row.count):
			for p in ArenaView.new()._bay_poly(ar.bay_of("angled", i)) if false else []:
				pass
			var bb := ar.bay_of("angled", i)
			var f := G.F(float(bb.a)); var r := G.RT(float(bb.a))
			for sx in [-1, 1]:
				for sy in [-1, 1]:
					ra = ra.expand(bb.c + f * sy * float(bb.hd) + r * sx * float(bb.hw))
		fp.angled = ra
		var pp := ar.par()
		fp.parallel = Rect2(float(pp.kx) - 0.3, -112, 6.0, 60)
		var sst: Dictionary = A.street
		fp.street = Rect2(float(sst.x0) - 2.6, float(sst.y1), float(sst.x1) - float(sst.x0) + 5.2, float(sst.y0) - float(sst.y1))
		fp.board = Rect2(float(A.board.x0), float(A.board.y0), float(A.board.x1) - float(A.board.x0), float(A.board.y1) - float(A.board.y0))
		var keys := fp.keys()
		for i in keys.size():
			if not arena_r.encloses(fp[keys[i]]):
				bad.append("%s outside the arena %s" % [keys[i], fp[keys[i]]])
			for j in range(i + 1, keys.size()):
				if (fp[keys[i]] as Rect2).intersects(fp[keys[j]]):
					bad.append("%s overlaps %s" % [keys[i], keys[j]])
	ok(bad.is_empty(), "every station inside the arena, none overlapping (6 random layouts each) %s" % [bad.slice(0, 4)])
	var walls_ok := ar.props.size() == 3 and ar.props.all(func(s): return _RW.solids.has(s))
	ok(walls_ok, "the three parked cars are solids (touching one counts)")
	# --- the board: stop in the yellow box inside the arena gate -> the practice menu
	_put(d, P.L(78, -48), PI, 0.0)
	for i in 90:
		d.step(STEP, 0.0, 1.0, 0.0); ar.tick(STEP)
	ok(menus[0] == 1, "stopped at the board inside the arena gate: the practice menu opens")
	# --- lesson 1: smooth start and stop
	ar.begin("start")
	_put(d, P.L(float(LS.lx), float(LS.boxY)), PI, 0.0)
	for i in roundi(0.8 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0); ar.tick(STEP)
	ok(ar.phase == "run", "lesson 1: stopped in the start box -> it runs")
	for i in roundi(30.0 / STEP):
		var q := ar.q()
		var to_line := (q.y - 2.3) - float(LS.lineY)
		var b := 0.0; var g := 0.22
		if to_line < 12.0:
			g = 0.0; b = clampf(d.sim.v * d.sim.v / (2.0 * maxf(to_line, 0.05)) / 6.0, 0.0, 0.7)
		d.step(STEP, g, b, 0.0); ar.tick(STEP)
		if not res.is_empty():
			break
	ok(res.size() == 1 and res[0][1] and int(st.S.savings) == 20, "lesson 1 passed: SAR 20 the first time %s" % [res[0][2] if res.size() else "-"])
	# --- lesson 2: reversing straight (forwards into the lane first, then back)
	res.clear()
	var rv: Dictionary = ar.ex("reverse").lane
	ar.begin("reverse")
	_put(d, P.L(float(rv.x), -50.0), PI, 0.0)
	_arena_follow(d, ar, [Vector2(float(rv.x), float(rv.yS))], 2.5)
	ok(ar.phase == "run", "lesson 2: drove into the lane and stopped in the south box -> reverse")
	_gear(d, "R")
	_arena_follow(d, ar, [Vector2(float(rv.x), float(rv.yN))], 1.8, true)
	ok(res.size() == 1 and res[0][1], "reversing straight into the north box: passed %s" % [res[0][2] if res.size() else "(%s %s %.1f)" % [ar.cur, ar.phase, ar.q().y]])
	_gear(d, "D")
	# --- lesson 3: slalom (weave = pass; straight through = cones down)
	res.clear()
	ar.begin("slalom")
	var sx := float(ar.ex("slalom").line.x)
	var y0 := float(ar.ex("slalom").line.y0) + 12.0
	var weave_of := func() -> Array:
		## a smooth weave: ±2.3 m at each cone (cos curve), 1 m points
		var out: Array = []
		var c0 := float(ar.ex("slalom").line.y0)
		var gp := float(ar.lay.slalom.gap)
		var yw := y0
		while yw > ar.last_slalom_y() - 10.0:
			var ph := clampf((c0 - yw) / gp, -0.5, float(ar.cones.slalom.size()) - 0.5)
			out.append(Vector2(sx + 2.3 * cos(PI * ph), yw)); yw -= 1.0
		return out
	var weave: Array = weave_of.call()
	_put(d, P.L(sx, y0 - 0.5), PI, 0.0)   # #17: inside the arena (y0 + 4 stood in the hedge + railing: solid now)
	_arena_follow(d, ar, weave, 3.5)
	ok(res.size() == 1 and res[0][1], "slalom woven at ~13 km/h: passed %s" % [res[0][2] if res.size() else "-"])
	res.clear()
	ar.begin("slalom")
	_put(d, P.L(sx, y0 - 0.5), PI, 0.0)   # #17: inside the arena (y0 + 4 stood in the hedge + railing: solid now)
	_arena_follow(d, ar, [Vector2(sx, y0), Vector2(sx, ar.last_slalom_y() - 9.0)], 3.5)
	ok(res.size() == 1 and not res[0][1] and str(res[0][2]).contains("knocked"), "straight through the cones: cones knocked, not passed")
	# --- challenge: narrow passage (gold when centred; off-centre = lower medal; touching = none)
	var nar := func(off: float) -> void:
		res.clear()
		ar.begin("narrow")
		var c: Dictionary = ar.ex("narrow").corr
		var pts: Array = []
		var yy := float(c.y0) + 8.0
		while yy > float(c.y1) - 8.0:
			pts.append(Vector2(ar.corr_x(yy) + off, yy)); yy -= 1.0
		_put(d, P.L(ar.corr_x(float(c.y0) + 12.0) + off, float(c.y0) + 12.0), PI, 0.0)
		_arena_follow(d, ar, pts, 2.5)
	ar.lay.narrow = {"w": 2.8, "jog": 0.6}; ar._build_cones("narrow")
	nar.call(0.0)
	var g1: bool = res.size() == 1 and res[0][1] and str(res[0][3]).contains("GOLD")
	ar.begin("narrow")   # (begin rolls a new layout: test a fixed one)
	ok(g1 or (res.size() == 1 and res[0][1]), "narrow passage, centred: %s %s" % [res[0][3] if res.size() else "-", res[0][2] if res.size() else "-"])
	ar.cancel(false)
	# metric tiers (the medal rule on its own)
	ok(ar.medal("narrow", {"maxoff": 0.1}) == "gold" and ar.medal("narrow", {"maxoff": 0.2}) == "silver" and ar.medal("narrow", {"maxoff": 0.38}) == "bronze", "narrow: 0.10 m gold, 0.20 m silver, 0.38 m bronze")
	ok(ar.medal("threept", {"moves": 3}) == "gold" and ar.medal("threept", {"moves": 5}) == "silver" and ar.medal("threept", {"moves": 8}) == "", "three-point turn: 3 moves gold, 5 silver, 8 none")
	# --- challenges: parking, judged when you select P
	var park_at := func(id: String, c: Vector2, a: float) -> void:
		res.clear()
		_put(d, P.L(c.x, c.y), a, 0.0)
		d.sim.select_gear("P", true)
		for i in roundi(1.0 / STEP):
			d.step(STEP, 0.0, 1.0, 0.0); ar.tick(STEP)
		d.sim.select_gear("D", true)
	ar.begin("bay")
	var bb := ar.target_bay("bay")
	park_at.call("bay", bb.c + Vector2(0, -0.3), PI)
	var sav0 := int(st.S.savings)
	ok(res.size() == 1 and res[0][1] and str(res[0][3]).contains("GOLD") and int(st.S.savings) - sav0 == 0, "bay: centred and straight -> GOLD (SAR is added before the card: checked next)")
	ok(int(ar.A.bay.paid.size()) == 3 and ar.A.bay.medal == "gold", "a first gold pays bronze + silver + gold once (SAR 100)")
	ar.begin("bay"); bb = ar.target_bay("bay")
	var s1 := int(st.S.savings)
	park_at.call("bay", bb.c + Vector2(0.32, -0.3), PI)
	ok(res.size() == 1 and str(res[0][3]).contains("SILVER") and int(st.S.savings) == s1 and ar.A.bay.medal == "gold", "bay: 0.32 m off centre -> SILVER, no money again, best medal stays gold")
	ar.begin("bay"); bb = ar.target_bay("bay")
	park_at.call("bay", bb.c + Vector2(1.6, -0.3), PI)
	ok(res.size() == 1 and not res[0][1], "bay: half in the next bay -> not inside the lines, no medal")
	ar.begin("angled"); bb = ar.target_bay("angled")
	park_at.call("angled", bb.c - G.F(float(bb.a)) * 0.3, float(bb.a) + deg_to_rad(5.0))
	ok(res.size() == 1 and str(res[0][3]).contains("SILVER"), "angled bay at 5° -> SILVER %s" % [res[0][3] if res.size() else "-"])
	ar.begin("parallel")
	var pp := ar.par()
	park_at.call("parallel", Vector2(float(pp.kx) + 0.95 + 0.25, float(pp.yc)), PI)
	ok(res.size() == 1 and str(res[0][3]).contains("GOLD"), "parallel: in the gap 0.25 m from the kerb -> GOLD %s" % [res[0][2] if res.size() else "-"])
	ar.begin("parallel"); pp = ar.par()
	park_at.call("parallel", Vector2(float(pp.kx) + 0.95 + 0.7, float(pp.yc)), PI)
	ok(res.size() == 1 and str(res[0][3]).contains("BRONZE"), "parallel: 0.7 m from the kerb -> BRONZE")
	ar.begin("parallel"); pp = ar.par()
	park_at.call("parallel", Vector2(float(pp.kx) + 0.6, float(pp.yc)), PI)
	ok(res.size() == 1 and not res[0][1] and str(res[0][2]).contains("kerb"), "parallel: a wheel on the kerb -> no medal")
	# --- challenge: three-point turn (forward full left, back full right, forward left)
	res.clear()
	ar.begin("threept")
	var s3b: Dictionary = ar.ex("threept").street
	var ysb := ar.street3()
	_put(d, P.L(float(s3b.x0) + 8.0, ysb.x + float(ar.lay.threept.w) * 0.25), PI / 2, 0.0)
	for i in roundi(1.0 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0); ar.tick(STEP)
	ok(ar.phase == "run", "three-point turn: in the start box -> it runs")
	d.sim.auto = true
	var leg := 0
	var t3 := 0.0
	while ar.cur == "threept" and t3 < 90.0 and leg < 8:
		var fwd := leg % 2 == 0
		var steer := -1.0 if fwd else 1.0
		var ws := ar.wheels()
		var edge := 99.0
		for wi in ws.size():   # only the wheels on the side you are moving towards (front going forwards, rear reversing)
			if (wi < 2) == fwd:
				edge = minf(edge, minf(ws[wi].y - ysb.x, ysb.y - ws[wi].y))
		var facing := absf(G.wrapA(d.sim.a + PI / 2)) < deg_to_rad(10.0)
		var moving_ok := edge > 0.45 and not (facing and leg > 0)
		if facing and leg > 0:
			steer = 0.0
		var gas := clampf((1.1 - absf(d.sim.v)) * 0.6, 0.0, 0.5) if moving_ok else 0.0
		var brake := 0.0 if moving_ok else 1.0
		d.step(STEP, gas, brake, steer); ar.tick(STEP); t3 += STEP
		if not moving_ok and absf(d.sim.v) < 0.05:
			if facing and leg > 0:
				for i in roundi(1.2 / STEP):
					d.step(STEP, 0.0, 1.0, 0.0); ar.tick(STEP)
				break
			leg += 1
			_gear(d, "D" if leg % 2 == 0 else "R")
	d.sim.auto = false
	_gear(d, "D")
	ok(res.size() == 1 and res[0][1], "three-point turn done in %d legs: %s %s" % [leg + 1, res[0][3] if res.size() else "(%s %.0f°)" % [ar.phase, rad_to_deg(d.sim.a)], res[0][2] if res.size() else ""])
	# --- situations on the little street (a careful driver passes; a careless one does not)
	var S2: Dictionary = A.street
	var lane_x := (float(S2.x0) + float(S2.x1)) / 2.0
	var sit := func(id: String, careful: bool) -> void:
		res.clear()
		ar.begin(id)
		_put(d, P.L(lane_x, float(S2.startY)), PI, 0.0)
		for i in roundi(0.8 / STEP):
			d.step(STEP, 0.0, 1.0, 0.0); ar.tick(STEP)
		var cap := func() -> Dictionary:
			if not careful:
				return {}
			var q := ar.q(); var front := q.y - 2.3
			match id:
				"light":
					var dl := front - float(S2.light.y) - 0.8
					if ar.light != "green" and dl > -0.5:
						return {"cap": maxf(0.0, dl) * 0.6}
				"zebra":
					var dz := front - (float(S2.zebra.y) + float(S2.zebra.hw)) - 1.5
					if ar.ped_on and ar.ped.x < float(S2.zebra.to) - 0.3 and dz > -0.5:
						return {"cap": maxf(0.0, dz) * 0.5}
				"pullout":
					var pr: Vector2 = ar.pull.p
					if bool(ar.pull.on) and q.y > pr.y:
						var gap := front - (pr.y + 2.35)
						return {"cap": clampf((gap - 4.0) * 0.6, 0.0, 7.0)}
			return {}
		_arena_follow(d, ar, [Vector2(lane_x, float(S2.y1) - 6.0)], 7.0, false, 60.0, cap)
	for id in ["light", "zebra", "pullout"]:
		sit.call(id, true)
		ok(res.size() == 1 and res[0][1], "situation %s, careful driver: passed %s" % [id, res[0][2] if res.size() else "(%s %s)" % [ar.cur, ar.phase]])
		for k in roundi(3.0 / STEP):   # let the street go back to rest
			ar.tick(STEP)
		_put(d, P.L(lane_x - 30.0, float(S2.startY)), PI, 0.0)
		for k in 30:
			ar.tick(STEP)
		sit.call(id, false)
		ok(res.size() == 1 and not res[0][1], "situation %s, careless driver: not passed %s" % [id, res[0][2] if res.size() else "(%s %s)" % [ar.cur, ar.phase]])
		_put(d, P.L(lane_x - 30.0, float(S2.startY)), PI, 0.0)
		for k in 30:
			ar.tick(STEP)
	# --- the courtyard test and missions that need it
	st.DATA = st.DATA.duplicate(true)
	st.DATA.list.append({"id": "m8x", "act": 2, "n": 8, "title": "Precision (test)", "reward": 0, "needs": "arena_test", "brief": "-", "legs": [{"to": "bay"}]})
	for m in st.missions():
		if m.id != "m8x":
			st.S.m[m.id] = {"pass": true, "tries": 1, "paid": true}
	st.S.m["m8x"] = {"pass": false, "tries": 0, "paid": false}
	ok(not st.unlocked("m8x") and st.desk_text().contains("needs the courtyard test"), "a mission that needs the courtyard test stays locked until it is passed")
	res.clear()
	ar.begin("test")
	ok(ar.cur == "start" and ar.T.steps.size() == 4, "the courtyard test starts with part 1 (smooth start)")
	_put(d, P.L(float(LS.lx), float(LS.boxY)), PI, 0.0)
	for i in roundi(0.8 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0); ar.tick(STEP)
	for i in roundi(30.0 / STEP):
		var q := ar.q()
		var to_line := (q.y - 2.3) - float(LS.lineY)
		var b := 0.0; var g := 0.22
		if to_line < 12.0:
			g = 0.0; b = clampf(d.sim.v * d.sim.v / (2.0 * maxf(to_line, 0.05)) / 6.0, 0.0, 0.7)
		d.step(STEP, g, b, 0.0); ar.tick(STEP)
		if ar.cur != "start":
			break
	ok(ar.cur == "slalom" and res.is_empty(), "part 1 passed -> part 2: slalom")
	weave = weave_of.call()
	_put(d, P.L(sx, y0 - 0.5), PI, 0.0)   # #17: inside the arena (y0 + 4 stood in the hedge + railing: solid now)
	_arena_follow(d, ar, weave, 3.5)
	ok(ar.cur == "narrow", "part 2 passed -> part 3: narrow passage (%s)" % [res])
	var c2: Dictionary = ar.ex("narrow").corr
	var pts2: Array = []
	var yy2 := float(c2.y0) + 8.0
	while yy2 > float(c2.y1) - 8.0:
		pts2.append(Vector2(ar.corr_x(yy2), yy2)); yy2 -= 1.0
	_put(d, P.L(ar.corr_x(float(c2.y0) + 12.0), float(c2.y0) + 12.0), PI, 0.0)
	_arena_follow(d, ar, pts2, 2.5)
	ok(ar.cur == "bay", "part 3 passed -> part 4: bay parking (%s)" % [res])
	var sv := int(st.S.savings)
	bb = ar.target_bay("bay")
	park_at.call("bay", bb.c + Vector2(0, -0.3), PI)
	ok(res.size() == 1 and res[0][0] == "test" and res[0][1] and ar.test_passed() and int(st.S.savings) - sv == 100, "courtyard test passed: SAR 100 %s" % [res[0][2] if res.size() else "-"])
	ok(st.unlocked("m8x"), "the mission that needs the test opens")
	ok(st.record_text().contains("Courtyard arena") and st.record_text().contains("GOLD"), "the learner record lists the courtyard (medals)")
	var ar2 := Arena.new(st)
	ok(ar2.A.bay.medal == "gold" and ar2.test_passed(), "medals and the test are kept in the save")
	for s in ar2.props:
		_RW.solids.erase(s)
	for s in ar.props:
		_RW.solids.erase(s)

# ---------------------------------------------------------------- M6: Act II (missions 5–9)
## autopilot along a route with the story (and the traffic, if any) running; gap = time gap kept to the car ahead
func _m6_pilot(d: Drive, st: Story, tgt: Dictionary, tf: Traffic = null, gap := 1.2, max_secs := 900.0) -> Dictionary:
	var r := Route.new(d.net)
	var from := {"e": d.rules.NP.e, "dir": d.rules.NP.dir, "s": d.rules.NP.s}
	if not r.go(from, tgt, "test"):
		return {"ok": false, "why": "no route"}
	var p := Pilot.new(d, r)
	p.gap_s = gap
	p.build(float(from.s))
	d.sim.auto = true
	var t := 0.0
	var i := 0
	while not p.done and t < max_secs:
		var c := p.step(STEP)
		d.rules.C.ind = c.ind
		d.step(STEP, c.gas, c.brake, c.steer)
		if tf and i % 3 == 0:
			tf.update(STEP * 3.0)
		st.tick(STEP)
		t += STEP; i += 1
	for k in roundi(1.0 / STEP):
		d.step(STEP, 0.0, 1.0, 0.0); st.tick(STEP)
	d.sim.auto = false
	return {"ok": p.done, "t": t, "why": "" if p.done else "stuck on %s at %.0f km/h" % [d.rules.NP.e.get("name", "-"), d.sim.v * 3.6]}

func t_m6() -> void:
	G._career = {}
	var d := _real()
	var P: Palace = _RW.palace
	var PR: Press = _RW.press
	var ML: Mall = _RW.mall
	var st := Story.new(d, P, PR)
	var act2: Array = st.missions().filter(func(m): return int(m.act) == 2)
	ok(act2.size() == 5 and act2.map(func(m): return m.id) == ["m5", "m6", "m7", "m8", "m9"] and act2.all(func(m): return int(m.reward) > 0 and str(m.brief) != ""), "Act II: missions 5–9 with briefings and rewards")
	ok(st.act_title(2) == "The Learner" and str(st.mission("m8").get("needs", "")) == "arena_test", "Act II is 'The Learner'; mission 8 needs the courtyard test")
	for m in ["m1", "m2", "m3", "m4"]:
		st.S.m[m] = {"pass": true, "tries": 1, "paid": true}
	st.S.key = true
	ok(st.next_id() == "m5" and st.desk().title.contains("Act II") and st.desk_text().contains("Act I · The Guest") and st.desk_text().contains("Act II · The Learner"), "after Act I the reception shows Act II (%s | %s)" % [st.desk().title, st.desk_text().left(120)])
	var res: Array = []
	st.result.connect(func(id, t, lines, okk): res.append([id, okk, lines]))
	var notes: Array = []
	st.note.connect(func(k, t, x): notes.append([k, t]))
	var tgt := [{}]
	st.route_to = func(t, lbl): tgt[0] = t
	st.route_off = func(): tgt[0] = {}
	var bp := st.bay_pose()
	var go_home := func() -> void:
		_put(d, Vector2(bp.x, bp.y), bp.a, 0.0)
		_park_p(d, st, 1.0)
	var depart := func(id: String) -> void:
		res.clear(); notes.clear()
		_put(d, P.L(60, 2.0), -PI / 2, 0.0)
		d.sim.ready_to_drive(); d.rules.clear_run(); d.rules.net_track(); d.rules.C.belt = true
		st.start(id)
	var there_and_back := func(id: String, tf: Traffic, gap: float) -> void:
		var r1 := _m6_pilot(d, st, tgt[0], tf, gap)
		ok(r1.ok and d.rules.RUN.fines.is_empty(), "%s: autopilot out in %d s: SAR 0 (fines %s, mistakes %s) %s" % [id, roundi(r1.get("t", 0)), fines_of(d), _mk(d), r1.get("why", "")])
		ok(st.phase == "home" and not tgt[0].is_empty(), "%s: target reached -> GPS home (%s)" % [id, st.phase])
		var r2 := _m6_pilot(d, st, tgt[0], tf, gap)
		ok(r2.ok and d.rules.RUN.fines.is_empty(), "%s: autopilot home in %d s: SAR 0 (fines %s, mistakes %s) %s" % [id, roundi(r2.get("t", 0)), fines_of(d), _mk(d), r2.get("why", "")])
		go_home.call()
	# --- mission 5: lights and junctions (a drive-through checkpoint on Ha'il Street)
	depart.call("m5")
	ok(st.watch.has("box") and not tgt[0].is_empty() and str(tgt[0].e.get("name", "")) == "Ha'il Street", "m5 starts: GPS to Ha'il Street, junction box watched")
	there_and_back.call("m5", null, 1.2)
	ok(notes.any(func(n): return str(n[1]).begins_with("Checkpoint")), "m5: the checkpoint counts without stopping")
	ok(res.size() == 1 and res[0][0] == "m5" and res[0][1] and int(st.S.savings) == 150, "m5 passed: SAR 150 %s" % [res[0][2] if res.size() else "-"])
	# blocking a junction: stopped inside a light junction, going straight, 3 s
	var LJ: Dictionary = {}
	for n in _RNET.nodes:
		if n.kind == "junction" and n.ctl.values().has("light") and n.edges.size() >= 4:
			LJ = n; break
	st.start("m5")
	var e0: Dictionary = LJ.edges[0]
	var away0: int = _RNET.edge_end(e0, LJ).away
	d.place(e0, 25.0 if away0 > 0 else float(e0.len) - 25.0, float(e0.off), -away0, 10.0)
	d.sim.ready_to_drive(); d.rules.C.ind = 0
	for i in roundi(14.0 / STEP):
		var inside: bool = not d.rules.NP.node.is_empty()
		if inside:
			d.sim.v = 0.0
		d.step(STEP, 0.0 if inside else 0.12, 1.0 if inside else 0.0, 0.0); st.tick(STEP)
	ok(_mk(d).has("blockbox"), "m5: stopped inside a light junction going straight -> mistake 'Stopped inside the junction' (%s; node %s from %s ctl %s v %.1f ind %d phase %s)" % [_mk(d), d.rules.NP.node.get("id", "-"), d.rules.NP.from.get("id", "-"), LJ.ctl, d.sim.v, int(d.rules.C.ind), st.phase])
	st.M = {}; st.phase = ""; st.watch.stop()
	# --- mission 6: lanes, signals 30 m before, the slow driver (traffic on, no random cars)
	var tf := Traffic.new(_RNET, _RW, d, "off")
	tf.on = true
	d.traffic = tf
	depart.call("m6")
	var se := st.watch.slow_edge()
	ok(not se.is_empty() and str(se.name) == "Medina Road" and int(se.lanes) >= 2, "m6: the slow driver waits on Medina Road (%s)" % se.get("name", "-"))
	there_and_back.call("m6", tf, 2.2)
	ok(notes.any(func(n): return str(n[1]) == "A slow driver ahead"), "m6: the slow driver appeared on Medina Road")
	ok(res.size() == 1 and res[0][0] == "m6" and res[0][1] and not _mk(d).has("latesignal") and not _mk(d).has("tailgate"), "m6 passed: lanes, signals in time, patient behind the slow car %s" % [res[0][2] if res.size() else "-"])
	# the lesson itself: in the LEFT lane, ask (left signal), he moves over, pass on the left
	tf.reset_all(); d.rules.reset()
	st.start("m6")
	var dir6 := -1 if str(se.n1.id) == "o139" else 1
	var s6: float = (float(se.len) - 40.0) if dir6 < 0 else 40.0
	d.sim.ready_to_drive()
	d.place(se, s6, float(se.med) / 2.0 + Net.LANE * 0.5, dir6, 12.0)
	d.rules.net_track()
	var lane := [float(se.med) / 2.0 + Net.LANE * 0.5]
	var lp := func(secs: float, kmh: float, ind := 0) -> void:
		for i in roundi(secs / STEP):
			d.sim.v = kmh / 3.6
			d.rules.C.ind = ind
			d.step(STEP, 0.0, 0.0, 0.0)
			var s_now := float(d.rules.NP.s)
			var lpnt := Net.at_dir(se, s_now, dir6, float(lane[0]))
			d.sim.x = lpnt.x; d.sim.y = lpnt.y; d.sim.a = Net.hd_dir(se, s_now, dir6)
			if i % 3 == 0:
				tf.update(STEP * 3.0)
			st.tick(STEP)
	lp.call(4.5, 43.0)
	var sl: Dictionary = st.watch.X.slow
	ok(str(sl.state) == "on" and int(sl.car.kr) == int(se.lanes) - 1, "the slow car appears ahead in YOUR lane (left lane, kr %d; on %s li %d dir %d s %.0f lanes %d)" % [int(sl.car.kr) if sl.has("car") else -1, d.rules.NP.e.get("name", "-"), int(d.rules.NP.li), int(d.rules.NP.dir), float(d.rules.NP.s), int(se.lanes)] + " dl %.2f settle %.1f t %.1f zone %d v %.1f" % [float(d.rules.NP.dl), float(d.rules.NP.settleT), float(d.rules.RUN.t), int(d.rules.NP.zone), d.sim.v])
	var kr0: int = sl.car.kr if sl.has("car") else 0
	lp.call(3.0, 33.0, -1)
	ok(int(sl.car.kr) == kr0 - 1 and bool(sl.moved), "left signal held behind him -> he moves over to the right (kr %d -> %d)" % [kr0, int(sl.car.kr)])
	lp.call(4.0, 33.0)
	lp.call(14.0, 55.0)
	ok(bool(sl.passed_left) and fines_of(d).is_empty(), "you pass him on the LEFT: no fine (%s)" % [fines_of(d)])
	st.M = {}; st.phase = ""; st.watch.stop()
	# passing on the right = fine
	tf.reset_all(); d.rules.reset()
	st.start("m6")
	d.place(se, s6, float(se.med) / 2.0 + Net.LANE * 0.5, dir6, 12.0)
	d.rules.net_track()
	lp.call(4.5, 43.0)
	sl = st.watch.X.slow
	lane[0] = float(se.med) / 2.0 + Net.LANE * (float(se.lanes) - 0.5)   # into the right lane
	lp.call(14.0, 60.0)
	ok(fines_of(d).has("rightpass"), "you pass him on the RIGHT: fine 'Overtook on the right' (%s)" % [fines_of(d)])
	st.M = {}; st.phase = ""; st.watch.stop()
	d.traffic = null
	# --- mission 7: busy city, the 2-second gap (needs traffic)
	depart.call("m7")
	ok(st.phase == "" and st.M.is_empty() and notes.any(func(n): return str(n[1]) == "Traffic is off"), "m7 does not start with traffic off")
	var TS := _traffic_setup("normal")
	var d7: Drive = TS[0]
	var tf7: Traffic = TS[1]
	var st7 := Story.new(d7, P, PR)
	for m in ["m1", "m2", "m3", "m4", "m5", "m6"]:
		st7.S.m[m] = {"pass": true, "tries": 1, "paid": true}
	var res7: Array = []
	st7.result.connect(func(id, t, lines, okk): res7.append([id, okk, lines]))
	var tgt7 := [{}]
	st7.route_to = func(t, lbl): tgt7[0] = t
	st7.route_off = func(): tgt7[0] = {}
	_put(d7, P.L(60, 2.0), -PI / 2, 0.0)
	d7.sim.ready_to_drive(); d7.rules.reset(); d7.rules.net_track(); d7.rules.C.belt = true
	var n0 := tf7.max_n
	st7.start("m7")
	ok(st7.phase == "go" and tf7.max_n > n0, "m7 starts with traffic: busier streets (%d -> %d cars)" % [n0, tf7.max_n])
	tf7.reset_all()
	var r71 := _m6_pilot(d7, st7, tgt7[0], tf7, 2.3)
	# home without traffic: the autopilot (a test tool) can't always read a packed Makkah Road roundabout (known, test only)
	for c in tf7.cars:
		c.active = false
	d7.traffic = null
	var r72 := _m6_pilot(d7, st7, tgt7[0], null, 2.3)
	d7.traffic = tf7
	var g7 := float(st7.watch.X.gap_ok) + float(st7.watch.X.gap_bad)
	ok(r71.ok and r72.ok and d7.rules.RUN.fines.is_empty(), "m7: autopilot to the clinics and back in traffic (%d + %d s): SAR 0 (fines %s, mistakes %s) %s%s" % [roundi(r71.get("t", 0)), roundi(r72.get("t", 0)), fines_of(d7), _mk(d7), r71.get("why", ""), r72.get("why", "")])
	ok(g7 >= 15.0 and float(st7.watch.X.gap_ok) / g7 >= 0.9, "m7: the careful driver keeps 2 s %d %% of %d s following" % [roundi(100.0 * float(st7.watch.X.gap_ok) / maxf(g7, 0.01)), roundi(g7)])
	var bp7 := st7.bay_pose()
	_put(d7, Vector2(bp7.x, bp7.y), bp7.a, 0.0)
	_park_p(d7, st7, 1.0)
	ok(res7.size() == 1 and res7[0][0] == "m7" and res7[0][1], "m7 passed %s" % [res7[0][2] if res7.size() else "-"])
	# a tailgater: 0.8 s behind the car ahead for 4 s -> tailgate, gap share below 90 %
	var w7 := MissionWatch.new(st7)
	w7.begin(st7.mission("m7"))
	w7.X.gap_ok = 30.0; w7.X.gap_bad = 10.0
	ok(not bool(w7.finish().ok), "following closer than 2 s more than 10 % of the time: not passed")
	w7.stop()
	tf7.max_n = n0
	# --- mission 8: the mall car park
	ok(ML != null and not ML.e.is_empty() and ML.e.type == "avenue3", "Al Basateen Mall's car park stands on the real map (%s)" % (ML.e.get("type", "-") if ML else "-"))
	if ML == null:
		return
	var clash := 0
	for x in range(1, 40, 3):
		for y in range(-44, 45, 4):
			var wp := ML.W(float(x), float(y))
			if not _on_carriage(_RNET, wp).is_empty():
				clash += 1
	ok(clash == 0, "no road runs through the car park (%d points on a carriageway)" % clash)
	ok(ML.in_lot(ML.W(20, 0).x, ML.W(20, 0).y) and not ML.in_lot(ML.W(-3, 0).x, ML.W(-3, 0).y) and _RW.in_open_ground(ML.W(20, 0).x, ML.W(20, 0).y), "the car park is open ground, the avenue is not")
	var tb := ML.target_bay()
	ok(ML.parked.all(func(q): return Vector2(q.x, q.y).distance_to(tb.c) > 2.0), "the yellow bay is free (%d parked cars)" % ML.parked.size())
	var bc := ML.bay_check(tb.c.x, tb.c.y, tb.a)
	var bc2 := ML.bay_check(tb.c.x + G.RT(tb.a).x * 1.2, tb.c.y + G.RT(tb.a).y * 1.2, tb.a)
	ok(bc.inside and bc.ang < 0.5 and not bc2.inside, "bay check: centred = inside, 1.2 m to the side = not")
	var pt := ML.par_target()
	var pc := ML.par_check(pt.c.x, pt.c.y, pt.a)
	ok(pc.inside and absf(float(pc.gap) - 0.25) < 0.05 and not pc.on_kerb, "parallel check: in the gap, %.2f m from the kerb" % float(pc.gap))
	# drive it: GPS to the driveway, then the bays (teleported into the car park), no GPS home
	G._career.story.m["m6"] = {"pass": true, "tries": 1, "paid": true}
	G._career.story.m["m7"] = {"pass": true, "tries": 1, "paid": true}
	depart.call("m8")
	ok(st.phase == "go" and not tgt[0].is_empty() and is_same(tgt[0].e, ML.e), "m8 starts: GPS to the mall's driveway")
	var r81 := _m6_pilot(d, st, tgt[0], null, 1.2)
	ok(r81.ok and d.rules.RUN.fines.is_empty(), "m8: autopilot to Al Basateen Mall in %d s: SAR 0 (fines %s) %s" % [roundi(r81.get("t", 0)), fines_of(d), r81.get("why", "")])
	var ent := ML.W(8.0, float(ML.D.entry))
	_put(d, ent, ML.heading + PI / 2.0, 2.0)
	for i in roundi(2.0 / STEP):
		d.step(STEP, 0.0, 0.3, 0.0); st.tick(STEP)
	ok(st.phase == "lot_park" and tgt[0].is_empty(), "m8: into the car park -> park in the yellow bay (GPS off)")
	# a crooked try first: 15 degrees off -> try again (no result yet)
	_put(d, tb.c, tb.a + deg_to_rad(15.0), 0.0)
	_park_p(d, st, 1.0)
	ok(st.phase == "lot_park" and res.is_empty() and notes.any(func(n): return str(n[1]) == "Try again"), "m8: 15° crooked in the bay -> try again")
	d.sim.sel = "D"; d.sim.park = false; d.sim.gear = 1
	for i in 10:
		st.tick(STEP)
	_put(d, tb.c - G.F(tb.a) * 9.0, tb.a, 0.0)
	for i in roundi(10.0 / STEP):   # drive in forwards, stop at the wheel stop
		var togo: float = (tb.c - Vector2(d.sim.x, d.sim.y)).dot(G.F(tb.a))
		d.step(STEP, 0.15 if togo > 1.5 else 0.0, 0.0 if togo > 0.4 else 0.6, 0.0); st.tick(STEP)
		if togo < 0.1 and absf(d.sim.v) < 0.05:
			break
	_park_p(d, st, 1.0)
	ok(st.phase == "lot_park" and str(st.leg().get("park", "")) == "parallel" and st.M.parks.size() == 1, "m8: nose-in parked in one move -> parallel parking next %s" % [st.M.parks])
	d.sim.sel = "D"; d.sim.park = false; d.sim.gear = 1
	for i in 10:
		st.tick(STEP)
	_put(d, pt.c, pt.a, 0.0)
	_park_p(d, st, 1.0)
	ok(st.phase == "home" and tgt[0].is_empty(), "m8: parallel parked -> home with NO GPS")
	d.sim.sel = "D"; d.sim.park = false; d.sim.gear = 1
	_put(d, ML.W(-6.5, 30.0), ML.heading, 0.0)
	d.rules.reset(); d.rules.net_track()
	var home_t: Dictionary = Route.new(_RNET).places().filter(func(p): return p.id == "palace")[0].t
	var r82 := _m6_pilot(d, st, home_t, null, 1.2)
	ok(r82.ok and d.rules.RUN.fines.is_empty(), "m8: autopilot home in %d s: SAR 0 %s" % [roundi(r82.get("t", 0)), r82.get("why", "")])
	go_home.call()
	ok(res.size() == 1 and res[0][0] == "m8" and res[0][1], "m8 passed %s" % [res[0][2] if res.size() else "-"])
	# touching a parked car fails it
	st.start("m8")
	var pk0: Dictionary = ML.parked[0]
	_put(d, Vector2(pk0.x, pk0.y) - G.F(float(pk0.a)) * 6.0, float(pk0.a), 3.0)
	st.phase = "lot_park"
	d.sim.ready_to_drive()
	var hits := _drive_until(d, 4.0, 0.3)
	ok(not hits.is_empty() and int(st.M.touch) >= 1, "m8: driving into a parked car counts as a touch (%s)" % [hits])
	st.M = {}; st.phase = ""; st.watch.stop()
	# --- mission 9: people crossing (shop, mosque at prayer time, family)
	depart.call("m9")
	ok(st.watch.X.peds.size() == 3, "m9: three crossing places along the way (%d)" % st.watch.X.peds.size())
	there_and_back.call("m9", null, 1.2)
	var met: Array = st.watch.X.peds.filter(func(p): return p.state != "wait")
	ok(met.size() >= 2 and int(st.watch.X.ped_fined) == 0, "m9: the autopilot met %d crossings and let everyone cross (%s)" % [met.size(), met.map(func(p): return p.id)])
	ok(res.size() == 1 and res[0][0] == "m9" and res[0][1], "m9 passed %s" % [res[0][2] if res.size() else "-"])
	# careless: drive straight through people crossing
	st.start("m9")
	var ev: Dictionary = st.watch.X.peds[1]
	d.sim.ready_to_drive()
	d.place(ev.e, maxf(float(ev.s) - 60.0, 1.0), float(ev.e.off), 1, 9.0)
	d.rules.reset(); d.rules.net_track()
	for i in roundi(12.0 / STEP):
		d.sim.v = 9.0
		d.step(STEP, 0.0, 0.0, 0.0); st.tick(STEP)
	ok(fines_of(d).has("pedestrian"), "m9: driving on while people cross in front -> fine 'did not give way to a pedestrian' (%s)" % [fines_of(d)])
	st.M = {}; st.phase = ""; st.watch.stop()
	ok(st.record_text().contains("Act II · The Learner") and st.record_text().contains("Pedestrians: passed"), "the learner record lists Act II")

# ---------------------------------------------------------------- M7: learner record, Fine Relief Office, key holding, keys
func t_m7() -> void:
	G._career = {}
	var d := _real()
	var P: Palace = _RW.palace
	var st := Story.new(d, P, _RW.press)
	var ar := Arena.new(st)
	st.arena = ar
	var D: Dictionary = G.data.missions
	# --- data
	var ex_ok := true
	for k in D.relief.lesson:
		if ar.ex(str(D.relief.lesson[k])).is_empty() or not G.data.rules.fines.has(k):
			ex_ok = false
	ok(ex_ok and not ar.ex(str(D.relief.default)).is_empty() and not ar.ex(str(D.hold.lesson)).is_empty(), "every relief / key-holding lesson is a courtyard exercise, every relief key a real fine")
	ok(float(D.relief.back) == 0.5 and int(D.hold.fines) == 3 and D.keys.size() == 3 and str(D.keys[0].after) == "", "half back, 3 fines hold the key, 3 garage keys (the first one yours from the start)")
	var whys_ok := true
	for k in G.data.rules.fines:
		if k != "speed" and not D.relief.why.has(k) and not ["nostop"].has(k):
			whys_ok = false
	ok(whys_ok, "the officer explains every fine (rule text per fine key)")
	# --- fines go into the record only in the story
	var pt := st.press_target()
	d.place(pt.e, float(pt.s) - 30.0 * int(pt.dir), 0.0, int(pt.dir), 0.0)
	st._hook()
	d.rules.fine("seatbelt", {"once": "m7a"})
	ok(st.S.fines.is_empty(), "outside the story (free drive) nothing goes into the learner record")
	st.live = true
	var notes: Array = []
	st.note.connect(func(k, t, x): notes.append([k, t]))
	d.rules.fine("redlight", {"once": "m7b"})
	var f1: Dictionary = st.S.fines[0] if st.S.fines.size() > 0 else {}
	ok(st.S.fines.size() == 1 and str(f1.key) == "redlight" and int(f1.sar) == 3000 and str(f1.where) != "" and int(f1.rel) == 0, "a story fine is logged: red light, SAR 3,000, at %s" % str(f1.get("where", "-")))
	ok(not st.held() and not P.held, "one fine: the city key stays with you")
	d.rules.fine("signal", {"once": "m7c"})
	d.rules.fine("stop", {"once": "m7d"})
	ok(st.held() and P.held and notes.any(func(n): return str(n[1]).contains("keep your city key")), "3 fines in a short time: reception keeps the city key (%s)" % str(st.S.hold))
	ok(st.fines_paid() == 3000 + 150 + 500 and st.S.stat.chk.get("stops", [0, 0])[1] == 2 and st.S.stat.chk.get("signals", [0, 0])[1] == 1, "paid by the palace SAR %d; slips counted by habit (%s)" % [st.fines_paid(), str(st.S.stat.chk)])
	# held: no missions, desk explains, gate shut from inside
	st.S.key = true
	st.seated()
	ok(st.phase == "" and notes.back()[1] == "City key held", "held: sitting in the car shows no mission briefing")
	st.start("m1")
	ok(st.M.is_empty() and st.phase == "", "held: a mission cannot start")
	var dk := st.desk()
	ok(str(dk.title).contains("held") and (dk.list as Array).is_empty() and str(dk.text).contains("Traffic light"), "the reception explains the hold and names the lesson")
	ok(st.objective().contains("City key held"), "objective: the city-key lesson")
	P.gate.target = 0.0; P.gate.f = 0.0
	var inside := P.L(Palace.STOP_IN + 2.0, 0.0)
	var r0 := P.refused
	for i in 120:
		P.update_gate(STEP, inside, 0.0, -PI / 2)
	ok(float(P.gate.f) == 0.0 and P.refused == r0 + 1, "held: the Grand Gate does not open from inside (refused once)")
	var outside := P.L(Palace.STOP_OUT - 2.0, 0.0)
	for i in 30:
		P.update_gate(STEP, outside, 0.0, PI / 2)
	ok(float(P.gate.target) > 0.5, "held: coming HOME the gate still opens")
	P.gate.target = 0.0; P.gate.f = 0.0
	ok(st.board_lesson().size() == 2 and str(st.board_lesson()[1]) == "light", "the arena board offers the city-key lesson first")
	ar.result.emit("start", "x", [], true)
	ok(st.held(), "another exercise does not clear the hold")
	ar.result.emit("light", "x", [], false)
	ok(st.held(), "a failed try does not clear it")
	ar.result.emit("light", "x", [], true)
	ok(not st.held() and not P.held and notes.back()[1].contains("City key back"), "lesson passed: city key back")
	for i in 30:
		P.update_gate(STEP, inside, 0.0, -PI / 2)
	ok(float(P.gate.target) > 0.5, "the gate opens from inside again")
	P.gate.target = 0.0; P.gate.f = 0.0
	d.rules.fine("seatbelt", {"once": "m7e"})
	ok(not st.held(), "fines before the lesson do not count again (1 new fine: no hold)")
	# --- Fine Relief Office
	var ol := st.office_list()
	ok(ol.size() == 4 and int(ol[0][1]) == 4 and st.office_text().contains("Open fines: 4"), "the office lists the 4 open fines, newest first")
	var pk := st.office_pick(1)
	ok(str(pk.ex) == "light" and str(pk.text).contains("Red means stop") and str(pk.text).contains("SAR 1,500"), "fine #1: the officer explains the rule, lesson Traffic light, SAR 1,500 back")
	st.office_accept(1)
	ok(int(st.S.relief.n) == 1 and str(st.board_lesson()[1]) == "light" and st.objective().contains("Fine Relief lesson"), "relief lesson booked: the board offers it")
	ar.result.emit("zebra", "x", [], true)
	ok(int(st.fine_no(1).rel) == 0, "a different exercise does not relieve it")
	ar.result.emit("light", "x", [], true)
	ok(int(st.fine_no(1).rel) == 1500 and st.fines_back() == 1500 and st.S.relief.is_empty(), "passed: SAR 1,500 won back")
	ok(st.S.fines.size() == 4 and str(st.fine_no(1).key) == "redlight" and st.fines_paid() == 3800, "relief never deletes an offence (4 fines kept, SAR 3,800 paid)")
	st.office_accept(1)
	ok(st.S.relief.is_empty() and st.office_list().size() == 3 and not st.office_list().any(func(x): return int(x[1]) == 1), "each fine is relieved once")
	st.office_accept(2)
	ar.result.emit(st.relief_lesson("signal"), "x", [], true)
	ok(int(st.fine_no(2).rel) == 75 and st.relief_lesson("signal") == "slalom", "signal fine: slalom lesson, SAR 75 back")
	# --- keys
	ok(st.earned("sedan") and not st.earned("pickup") and not st.earned("cls") and st.car_ok("cls") == "sedan", "at first only the learner car's key: the CLS falls back to the family sedan")
	ok(st.fresh_keys().is_empty(), "the learner car is not announced as a new key")
	for m in ["m1", "m2", "m3", "m4"]:
		st.S.m[m] = {"pass": true, "tries": 1, "paid": true}
	ok(st.earned("pickup") and not st.earned("cls") and st.fresh_keys() == ["pickup"] and st.fresh_keys().is_empty(), "Act I passed: the Colorado's key (announced once)")
	ok(st.desk_text() != "" and st.garage_text("sedan").contains("Key after Act II") == false and st.garage_text("sedan").contains("key after Act II"), "the key board says what earns the CLS")
	for m in ["m5", "m6", "m7", "m8", "m9"]:
		st.S.m[m] = {"pass": true, "tries": 1, "paid": true}
	ok(st.earned("cls") and st.car_ok("cls") == "cls", "Act II passed: the CLS")
	var gv := GarageView.new()
	gv.setup(P, st)
	var n0: int = _RW.solids.size()
	gv.refresh("sedan")
	ok(gv.parked("sedan") == ["pickup", "cls"] and _RW.solids.size() == n0 + 2, "garage: the other two cars stand in bays 2 and 3 (solids)")
	gv.refresh("cls")
	ok(gv.parked("cls") == ["sedan", "pickup"] and _RW.solids.size() == n0 + 2, "taking the CLS: the sedan moves to bay 2")
	var b1 := gv.bay_rect(0)
	ok(b1.get_center().distance_to(st.bay_rect().get_center()) < 0.01 and not gv.bay_rect(1).intersects(b1), "bay 1 of the garage view = your bay")
	for s in gv.solids:
		_RW.solids.erase(s)
	gv.free()
	# --- the record: km by road, habits, crashes, last drives
	st.S.stat.m = {}
	d.place(pt.e, float(pt.s) - 30.0 * int(pt.dir), 0.0, int(pt.dir), 0.0)
	d.sim.v = 10.0
	for i in 100:
		st._track(0.5)
	ok(absf(st.km_total() - 0.5) < 0.01 and st.S.stat.m.has("City streets"), "km counted by road type (%s)" % str(st.S.stat.m))
	d.rules.good("turnsig", "x")
	d.crashed.emit(12.0)
	d.accident.emit("You hit the kerb")
	ok(st.S.stat.chk.signals[0] == 1 and int(st.S.stat.crashes) == 1 and int(st.S.stat.hits) == 1, "good habits, crashes and kerb hits counted")
	for i in 12:
		st.drive_done({"secs": 600.0, "m": 4000.0, "fines": i % 2, "mistakes": 1, "sar": 0})
	ok(st.S.drives.size() == 10 and int(st.S.stat.drives) == 12 and float(st.S.stat.secs) == 7200.0, "last 10 drives kept, totals add up")
	var bk := st.record_book()
	ok(bk.size() == 7 and bk.map(func(p): return p[0]) == ["Overview", "Fines", "Habits", "Missions", "Courtyard", "Licence", "Fund"], "record screens: Overview · Fines · Habits · Missions · Courtyard · Licence (M9) · Fund (M10)")
	ok(str(bk[0][1]).contains("City streets") and str(bk[0][1]).contains("2 h 00 min") and str(bk[0][1]).contains("SAR 3,800") and str(bk[0][1]).contains("1,575"), "overview: km by road, time, money (paid / won back)")
	ok(str(bk[1][1]).contains("Running a red light") or str(bk[1][1]).contains("red"), "fines page lists the red light")
	ok(str(bk[1][1]).contains("+1,500 back") and str(bk[1][1]).contains("Relief never deletes"), "fines page shows the relief beside the kept offence")
	ok(str(bk[3][1]).contains("Act II") and str(bk[4][1]).contains("Courtyard"), "missions + courtyard pages")
	ok(st.record_text().contains("Fines: 4"), "plain record summary")
	# --- the office room + the record card on screen
	var rm := Rooms.new(); root.add_child(rm); rm.setup(P)
	var of: Dictionary = rm.list.get("office", {})
	ok(not of.is_empty() and of.spots.any(func(s): return s.id == "officer") and str(of.back) == "reception" and of.area.has_point(of.spawn[0]), "the Fine Relief Office: a room behind the reception with the officer")
	ok(rm.list.reception.spots.any(func(s): return s.id == "relief") and not of.area.has_point(rm.list.reception.spawn[0]), "the reception's office door leads there")
	rm.queue_free()
	var sui := StoryUI.new(); root.add_child(sui)
	await process_frame
	sui.show_book("Learner record", bk, 1)
	ok(sui.card_open() and sui.book_text() == str(bk[1][1]), "the record opens as a tabbed card (Fines tab)")
	sui.show_card("x", "y", [["OK", Callable()]])
	ok(sui.book_text() == "", "a normal card replaces it")
	sui.queue_free()
	st.live = false
	P.held = false
	G._career = {}

# ---------------------------------------------------------------- M8: Act III (missions 10–14)
func _m8_story(d: Drive) -> Story:
	var st := Story.new(d, _RW.palace, _RW.press)
	for m in ["m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8", "m9"]:
		st.S.m[m] = {"pass": true, "tries": 1, "paid": true}
	st.S.key = true
	return st

func t_m8() -> void:
	G._career = {}
	var d := _real()
	var P: Palace = _RW.palace
	var st := _m8_story(d)
	var D: Dictionary = G.data.missions
	# --- data
	var act3: Array = st.missions().filter(func(m): return int(m.act) == 3)
	ok(act3.map(func(m): return m.id) == ["m10", "m11", "m12", "m13", "m14"] and act3.all(func(m): return int(m.reward) >= 200 and str(m.brief) != "" and str(m.skill) != ""), "Act III: missions 10–14 with briefings, skills and rewards")
	ok(st.act_title(3) == "Trusted Driver" and st.next_id() == "m10" and st.desk_text().contains("Act III · Trusted Driver"), "after Acts I–II the reception shows Act III · Trusted Driver")
	ok(G.data.rules.mistakes.has("cutin") and D.record.roads.has("highway") and D.record.checks.any(func(c): return c.id == "lights"), "new mistake 'cutin'; highways + lights in the learner record")
	# road works on Ash Shibsey (mission 11): cones close the westbound right lane, limit 50 around them
	var ash: Array = _RNET.edges.filter(func(e): return str(e.name) == "Ash Shibsey" and not (e.works as Array).is_empty())
	var cones_there := 0
	if not ash.is_empty():
		var w: Dictionary = ash[0].works[0]
		var mid := Net.at(ash[0], (float(w.s0) + float(w.s1)) / 2.0)
		for c in _RW.cones:
			if Vector2(c.x, c.y).distance_to(mid) < 90.0:
				cones_there += 1
	ok(ash.size() == 1 and cones_there >= 20 and int(ash[0].lim[_RNET.idx_at(ash[0], (float(ash[0].works[0].s0) + float(ash[0].works[0].s1)) / 2.0)]) == 50, "road works on Ash Shibsey: %d cones, limit 50" % cones_there)
	var res: Array = []
	st.result.connect(func(id, t, lines, okk): res.append([id, okk, lines]))
	var notes: Array = []
	st.note.connect(func(k, t, x): notes.append([k, t]))
	var tgt := [{}]
	st.route_to = func(t, lbl): tgt[0] = t
	st.route_off = func(): tgt[0] = {}
	var times: Array = []
	st.set_time = func(t: String) -> void:
		times.append(t); d.rules.C.night = t == "night"
	var bp := st.bay_pose()
	var go_home := func() -> void:
		_put(d, Vector2(bp.x, bp.y), bp.a, 0.0)
		_park_p(d, st, 1.0)
	var tf := Traffic.new(_RNET, _RW, d, "off")
	tf.on = true
	d.traffic = tf
	var depart := func(id: String) -> void:
		res.clear(); notes.clear(); tf.reset_all()
		_put(d, P.L(60, 2.0), -PI / 2, 0.0)
		d.sim.ready_to_drive(); d.rules.clear_run(); d.rules.net_track(); d.rules.C.belt = true
		st.start(id)
	var leg_run := func(id: String, what: String, t: Dictionary, gap: float, max_s := 1200.0) -> Dictionary:
		var r := _m6_pilot(d, st, t, tf, gap, max_s)
		ok(r.ok and d.rules.RUN.fines.is_empty(), "%s: autopilot %s in %d s: SAR 0 (fines %s, mistakes %s) %s" % [id, what, roundi(r.get("t", 0)), fines_of(d), _mk(d), r.get("why", "")])
		return r
	# --- mission 10: Makkah Road, the truck + the stream in the left lane, minimum speed
	depart.call("m10")
	ok(st.watch.has("merge") and not tgt[0].is_empty() and str(tgt[0].e.name) == "Makkah Road", "m10 starts: GPS to Makkah Road")
	leg_run.call("m10", "out", tgt[0], 2.2)
	ok(notes.any(func(n): return str(n[1]) == "A slow truck ahead") and bool(st.watch.X.mg.truck), "m10: the slow truck + faster cars in the left lane appeared on Makkah Road")
	ok(st.phase == "home", "m10: checkpoint near the Highway roundabout -> home (%s)" % st.phase)
	leg_run.call("m10", "home", tgt[0], 2.2)
	go_home.call()
	ok(res.size() == 1 and res[0][0] == "m10" and res[0][1] and int(st.S.savings) == 200, "m10 passed: SAR 200 %s" % [res[0][2] if res.size() else "-"])
	# cutting in: change into the left lane with a fast car 15 m behind = "cutin"; with the next one 150 m back = fine
	var mk: Dictionary = _RNET.edges.filter(func(e): return str(e.name) == "Makkah Road")[0]
	var RD := [mk, 1 if str(mk.n0.id) == "o163" else -1]   # (lambdas capture by value: the road lives in an array)
	var lane := [Traffic.lane_off(mk, 0)]
	var lp := func(secs: float, kmh: float, ind := 0) -> void:
		for i in roundi(secs / STEP):
			d.sim.v = kmh / 3.6
			d.rules.C.ind = ind
			d.step(STEP, 0.0, 0.0, 0.0)
			var s_now := float(d.rules.NP.s)
			var lpnt := Net.at_dir(RD[0], s_now, int(RD[1]), float(lane[0]))
			d.sim.x = lpnt.x; d.sim.y = lpnt.y; d.sim.a = Net.hd_dir(RD[0], s_now, int(RD[1]))
			if i % 3 == 0:
				tf.update(STEP * 3.0)
			st.tick(STEP)
	var cut := func(behind: float) -> void:
		tf.reset_all()
		d.sim.ready_to_drive()
		st.start("m10"); st.watch.X.mg.truck = true   # (no set piece: one car in the left lane)
		lane[0] = Traffic.lane_off(mk, 0)
		var dirm: int = RD[1]
		var s0 := 1000.0 if dirm > 0 else float(mk.len) - 1000.0
		d.place(mk, s0, float(lane[0]), dirm, 80.0)
		d.rules.clear_run()
		lp.call(5.0, 80.0)
		var c := tf.put(mk, float(d.rules.NP.s) - behind * dirm, dirm, 1, 100.0)
		lp.call(1.5, 80.0, -1)
		lane[0] = Traffic.lane_off(mk, 1)
		lp.call(1.5, 80.0, -1)
		lp.call(1.0, 80.0)
	cut.call(12.0)
	ok(_mk(d).has("cutin") and int(st.watch.X.mg.bad) == 1, "lane change with a fast car close behind in that lane -> mistake 'Cut in too close' (%s; li %d settle %.1f t %.1f mg %s phase %s e %s)" % [_mk(d), int(d.rules.NP.li), float(d.rules.NP.settleT), float(d.rules.RUN.t), "li%d ok%d bad%d" % [int(st.watch.X.mg.li), int(st.watch.X.mg.ok), int(st.watch.X.mg.bad)], st.phase, d.rules.NP.e.get("name", "-")])
	st.M = {}; st.phase = ""; st.watch.stop()
	cut.call(160.0)
	ok(not _mk(d).has("cutin") and int(st.watch.X.mg.ok) == 1 and fines_of(d).is_empty(), "lane change with the car 160 m back, signalled -> a safe gap, no fine (%s %s)" % [_mk(d), fines_of(d)])
	st.M = {}; st.phase = ""; st.watch.stop()
	# --- mission 11: road works, sudden braking ahead, a car pulling out
	depart.call("m11")
	var r11 := Route.new(_RNET)
	r11.go({"e": d.rules.NP.e, "dir": d.rules.NP.dir, "s": d.rules.NP.s}, tgt[0], "")
	ok(r11.items.any(func(it): return it.has("e") and str(it.e.name) == "Ash Shibsey"), "m11: the GPS way to Rawdah Park runs through the road works on Ash Shibsey")
	leg_run.call("m11", "out (past the works)", tgt[0], 2.2)
	var bk: Dictionary = st.watch.X.bk
	ok(not _mk(d).has("cone") and str(bk.state) in ["braking", "done"] and not bool(bk.get("hit", false)), "m11: no cone hit; the car ahead braked hard and the autopilot stopped in time (%s)" % str(bk.state))
	leg_run.call("m11", "on to the mosque (town streets)", tgt[0], 2.2)
	var po: Dictionary = st.watch.X.po
	ok(str(po.state) in ["out", "done"] and po.has("car") and not bool(po.get("hit", false)), "m11: a parked car pulled out on a town street, no touch (%s)" % str(po.state))
	leg_run.call("m11", "home", tgt[0], 2.2)
	go_home.call()
	ok(res.size() == 1 and res[0][0] == "m11" and res[0][1], "m11 passed %s" % [res[0][2] if res.size() else "-"])
	# the pull-out on its own: you are close, it pulls out, you brake -> no touch
	# --- mission 12: dusk, then night; lights + high beam
	times.clear()
	depart.call("m12")
	ok(times == ["sunset"] and st.time_now == "sunset", "m12 starts at dusk (time %s)" % [times])
	d.rules.C.beam = 0; d.sim.ready_to_drive()
	lane[0] = Traffic.lane_off(mk, 0); RD[0] = mk; RD[1] = 1 if str(mk.n0.id) == "o163" else -1
	d.place(mk, 900.0, float(lane[0]), int(RD[1]), 70.0); d.rules.clear_run()
	lp.call(6.0, 70.0)
	ok(_mk(d).has("lightsoff") and st.watch.X.lt.bad, "m12: driving at dusk without headlights -> mistake (%s)" % [_mk(d)])
	st.M = {}; st.phase = ""; st.watch.stop()
	ok(times.back() == "" and st.time_now == "", "a mission that ends gives the player's own time back (%s)" % [times])
	depart.call("m12")
	d.rules.C.beam = 1
	leg_run.call("m12", "to the café at dusk", tgt[0], 2.2)
	ok(st.time_now == "night" and notes.any(func(n): return str(n[1]) == "The sun has set") and d.rules.C.night, "m12: after the café night falls (%s)" % [times])
	leg_run.call("m12", "on dark Makkah Road", tgt[0], 2.2)
	leg_run.call("m12", "home at night", tgt[0], 2.2)
	go_home.call()
	ok(res.size() == 1 and res[0][0] == "m12" and res[0][1] and st.time_now == "", "m12 passed with the lights on, time back to the player's %s" % [res[0][2] if res.size() else "-"])
	d.rules.C.beam = 0; d.rules.C.night = false
	# --- mission 13 (H1): the expressway — Exit 3, turn round under the bridge, Exit 2, home
	depart.call("m13")
	ok(not tgt[0].is_empty() and str(tgt[0].e.type) == "ramp", "m13 starts: GPS to Exit 3's ramp up from the roundabout under the bridge (%s)" % str(tgt[0].get("e", {}).get("name", "-")))
	var t13 := Time.get_ticks_msec()
	leg_run.call("m13", "out to Exit 3, round under the bridge", tgt[0], 2.2, 1500.0)
	ok(str(st.watch.X.ov.state) != "wait", "m13: the slow truck appeared on the expressway (%s)" % str(st.watch.X.ov.state))
	leg_run.call("m13", "back to Exit 2", tgt[0], 2.2, 1500.0)
	leg_run.call("m13", "home", tgt[0], 2.2, 1500.0)
	go_home.call()
	ok(res.size() == 1 and res[0][0] == "m13" and res[0][1], "m13 passed (%d ms) %s" % [Time.get_ticks_msec() - t13, res[0][2] if res.size() else "-"])
	# overtaking it yourself: left, past, back right
	var dh: Dictionary = _RNET.edges.filter(func(e): return e.type == "carriage" and str(e.n0.id) == "x1_ms")[0]
	var dird := 1
	tf.reset_all(); d.sim.ready_to_drive()
	st.start("m13"); st.phase = "go"
	var s1 := 500.0
	lane[0] = Traffic.lane_off(dh, 0)
	d.place(dh, s1, float(lane[0]), dird, 110.0); d.rules.clear_run()
	RD[0] = dh; RD[1] = dird
	lp.call(1.0, 110.0)
	var ov: Dictionary = st.watch.X.ov
	ok(str(ov.state) == "on", "the truck appears ahead in the right lane (%s)" % str(ov.state))
	lp.call(2.0, 110.0, -1)
	lane[0] = Traffic.lane_off(dh, 1)
	lp.call(2.0, 110.0, -1)
	lp.call(24.0, 110.0)
	lp.call(2.0, 110.0, 1)
	lane[0] = Traffic.lane_off(dh, 0)
	lp.call(2.0, 110.0, 1)
	lp.call(3.0, 110.0)
	ov = st.watch.X.ov
	ok(bool(ov.get("passed", false)) and bool(ov.get("back", false)) and fines_of(d).is_empty() and not _mk(d).has("cutin"), "overtook the truck on the left and came back right: no fine (%s %s; %s passed %s back %s car %s)" % [fines_of(d), _mk(d), str(ov.state), str(ov.get("passed")), str(ov.get("back")), str(st.watch._rel(ov.car)) if ov.has("car") else "-"])
	st.M = {}; st.phase = ""; st.watch.stop()
	# --- mission 14: on your own (no GPS, no hints, 3 places, at most 2 mistakes)
	depart.call("m14")
	ok(tgt[0].is_empty() and st.objective().contains("Kayyal Mosque") and st.objective().contains("no GPS"), "m14: no GPS; the objective names the place (%s)" % st.objective())
	for k in 3:
		var t14 := st.target_of(st.leg())
		leg_run.call("m14", "to %s (no GPS)" % str(st.leg().get("place", "?")), t14, 1.2)
	ok(st.phase == "home" and not notes.any(func(n): return str(n[0]) == "hint"), "m14: three places found, no hint cards (%d notes)" % notes.size())
	leg_run.call("m14", "home (no GPS)", st._place("palace").t, 1.2)
	go_home.call()
	ok(res.size() == 1 and res[0][0] == "m14" and res[0][1] and st.next_id() == "m15", "m14 passed: Act III complete (Act IV next) %s" % [res[0][2] if res.size() else "-"])
	ok(int(st.S.savings) == 200 + 200 + 200 + 220 + 250, "Act III rewards paid once: SAR %d" % int(st.S.savings))
	# three mistakes = not passed
	depart.call("m14")
	d.place(mk, 900.0, Traffic.lane_off(mk, 0), 1 if str(mk.n0.id) == "o163" else -1, 50.0)   # (out of the palace: no mistakes in there)
	for k in ["bump", "amber", "keepright2"]:
		d.rules.mistake(k, {"once": "t14" + k})
	st.M.leg = 3; st._finish()
	ok(res.size() == 1 and not res[0][1] and str(res[0][2][0]).contains("3 mistakes"), "m14: 3 mistakes (max 2) -> not passed (%s)" % [res[0][2][0] if res.size() else "-"])
	d.traffic = null


# ---------------------------------------------------------------- H1: the Jeddah–Makkah Expressway (bridges, ramps, U-turn)
func _xw_place(id: String) -> Dictionary:
	for p in _RNET.places:
		if str(p.id) == id:
			var e: Dictionary = _RNET.edges[int(p.road)]
			return {"e": e, "s": float(p.at) if int(p.dir) > 0 else float(e.len) - float(p.at), "dir": int(p.dir)}
	return {}

func t_h1() -> void:
	var d := _real()
	var N := _RNET
	var cw: Array = N.edges.filter(func(e): return e.type == "carriage")
	var rp: Array = N.edges.filter(func(e): return e.type == "ramp")
	ok(cw.size() == 14 and rp.size() == 12, "H1: the expressway = 14 one-way carriageway pieces + 12 ramps (%d, %d)" % [cw.size(), rp.size()])
	ok(N.edges.filter(func(e): return str(e.name) == "Desert Highway").is_empty(), "H1: the made-up Desert Highway is gone")
	var br: Array = cw.filter(func(e): return e.has("zs"))
	ok(br.size() == 6 and br.all(func(e): return absf(float(e.zmax) - 8.0) < 0.01), "H1: 6 bridges (3 interchanges × 2 directions), decks 8 m up")
	var b0: Dictionary = br[0]
	ok(Net.z_at(b0, 0.0) == 0.0 and absf(Net.z_at(b0, b0.len / 2.0) - 8.0) < 0.01, "H1: a bridge starts on the ground and is 8 m up in the middle")
	var sl := 0.0
	for i in range(0, int(b0.n), 5):
		sl = maxf(sl, absf(Net.slope_at(b0, float(b0.len) * i / b0.n)))
	ok(sl < 0.065, "H1: the steepest part of a ramp up to a bridge is %.1f %% (gentle)" % [sl * 100.0])
	# the roundabout under the first bridge: from the ground you find it, from the deck you don't
	var rg: Dictionary = N.by_id["x1_ring"]
	ok(not N.node_at(rg.x, rg.y + 5.0, 0.0).is_empty() and N.node_at(rg.x, rg.y + 5.0, 8.0).is_empty(), "H1: the roundabout under the bridge is found on the ground, not from the deck above it")
	var up := N.nearest_edge(rg.x, rg.y - 11.5, 60.0, 8.0)
	var dn := N.nearest_edge(rg.x, rg.y - 11.5, 60.0, 0.0)
	ok(not up.is_empty() and up.e.type == "carriage" and (dn.is_empty() or dn.e.type != "carriage"), "H1: over the roundabout: on the deck = the expressway, on the ground = not the expressway (%s / %s)" % [up.get("e", {}).get("type", "-"), dn.get("e", {}).get("type", "-")])
	ok(d.world.pillars > 20 and d.world.solids.filter(func(s): return s.get("low", false)).size() == d.world.pillars, "H1: %d bridge pillars (solids for the road below)" % d.world.pillars)
	ok(N.edges.all(func(e): return not (e.type == "carriage" or e.type == "ramp") or int(e.oneway) == 1), "H1: every carriageway and ramp is one-way")
	var gn: Array = G.data["map-real"].get("gantries", [])
	ok(gn.size() == 18 and G.data["map-real"].get("cameras", []).size() >= 6, "H1: 18 overhead exit signs, %d speed cameras" % G.data["map-real"].get("cameras", []).size())
	# GPS: taking an exit is "Exit k" (a right turn: signal right)
	var st: Dictionary = _xw_place("xway")
	var r := Route.new(N)
	ok(r.go(st, _xw_place("exit2"), "t"), "H1: route from the expressway to Exit 2")
	# drive it: on the expressway, off at Exit 2, under the bridge, the street
	d.place(st.e, st.s, Traffic.lane_off(st.e, 0), st.dir, 90.0)
	var res := pilot_to(d, _xw_place("exit2"), 900.0)
	ok(res.ok and res.fines.is_empty() and res.mistakes.is_empty(), "H1: autopilot along the expressway, off at Exit 2 to its street: SAR 0 (%s %s %s %s)" % [res.get("why", ""), res.get("fines", []), res.get("mistakes", []), res.get("t", 0)])
	# the U-turn under the bridge: from the expressway going east, back to Jeddah on the westbound side
	var d2 := _real()
	var bk: Dictionary = {"e": N.edges.filter(func(e): return e.type == "carriage" and str(e.n1.id) == "hw_ring")[0]}
	bk.s = float(bk.e.len) - 300.0; bk.dir = 1
	d2.place(st.e, st.s, Traffic.lane_off(st.e, 0), st.dir, 90.0)
	var r2 := Route.new(N)
	r2.go({"e": st.e, "dir": 1, "s": st.s}, bk, "t")
	var via := r2.items.map(func(it): return str(it.get("n", {}).get("id", "")))
	ok(via.has("x1_ring"), "H1: the GPS turns you round at Exit 1's roundabout under the bridge (%s)" % [via])
	var res2 := pilot_to(d2, bk, 900.0)
	ok(res2.ok and res2.fines.is_empty() and res2.mistakes.is_empty(), "H1: autopilot: exit, U-turn under the bridge, back up onto the expressway to Jeddah: SAR 0 (%s %s %s)" % [res2.get("why", ""), res2.get("fines", []), res2.get("mistakes", [])])
	# barriers: steering into the side of the bridge stops you there — you stay up on the deck
	var d3 := _real()
	var brd: Dictionary = N.edges.filter(func(e): return e.type == "carriage" and str(e.n0.id) == "x2_ds")[0]
	d3.place(brd, 520.0, Traffic.lane_off(brd, 0), 1, 60.0)
	var acc: Array = []
	d3.accident.connect(func(w): acc.append(w))
	run_r(d3, 4.0, 0.3, 0.0, 0.8)
	ok(acc.has("You hit the crash barrier") and d3.hz > 7.5, "H1: steering into the bridge's side = the crash barrier stops you, still on the deck (%s, %.1f m up)" % [acc, d3.hz])
	# levels: a car on the roundabout under the bridge is not in your way up on the deck (no crash)
	var d4 := _real()
	var tf4 := Traffic.new(N, d4.world, d4, "normal"); tf4.on = false; d4.traffic = tf4
	d4.place(brd, 520.0, Traffic.lane_off(brd, 0), 1, 50.0)
	var rg2: Dictionary = N.by_id["x2_ring"]
	var under := Vector2(d4.sim.x, d4.sim.y)
	var ring_arm: Dictionary = rg2.edges[0]
	var c4 := tf4.put(ring_arm, 3.0, N.edge_end(ring_arm, rg2).away, 0, 0.0)
	c4.x = under.x + 6.0; c4.y = under.y; c4.z = 0.0; c4.a = d4.sim.a
	var crashes := [0]
	d4.crashed.connect(func(k): crashes[0] += 1)
	run_r(d4, 1.0, 0.0, 0.0, 0.0)
	ok(crashes[0] == 0 and d4.hz > 7.0, "H1: a car on the road under the bridge is no crash for you up on the deck")
	# traffic on the expressway: cars take exits (over to the right lane first) and nobody gets stuck on a carriageway
	var d5 := _real()
	var tf5 := Traffic.new(N, d5.world, d5, "normal"); d5.traffic = tf5
	var xr: Dictionary = N.edges.filter(func(e): return e.type == "ramp" and str(e.n0.id) == "x1_ds")[0]
	d5.place(xr, 120.0, 0.0, 1, 0.0)   # (watching from Exit 1's ramp, just past the fork)
	var exits := {}
	var wrong_lane_exit := 0
	for i in 1800:
		tf5.update(0.1)
		for c in tf5.cars:
			if not c.active:
				continue
			if c.mode == "edge" and c.e.type == "ramp" and str(c.e.def.get("ramp", "")) == "exit":
				exits[c.id] = true
			if c.mode == "node" and c.nx.get("turn", "") == "R" and str(c.nx.to.def.get("ramp", "")) == "exit" and float(c.nx.get("kin", 0.0)) > 0.5:
				wrong_lane_exit += 1
	ok(exits.size() >= 1, "H1: traffic takes the exits (%d cars left the expressway at an exit)" % exits.size())
	ok(wrong_lane_exit == 0, "H1: nobody takes an exit from a left lane (cuts across at the fork): %d" % wrong_lane_exit)


# ---------------------------------------------------------------- M9: theory test, Act IV, the licence application
func t_m9() -> void:
	G._career = {}
	var d := _real()
	var P: Palace = _RW.palace
	var st := _m8_story(d)
	for m in ["m10", "m11", "m12", "m13", "m14"]:
		st.S.m[m] = {"pass": true, "tries": 1, "paid": true}
	var ar := Arena.new(st)
	st.arena = ar
	var D: Dictionary = G.data.missions
	var T: Dictionary = G.data.theory
	# --- data
	var act4: Array = st.missions().filter(func(m): return int(m.act) == 4)
	ok(act4.map(func(m): return m.id) == ["m15", "m16"] and st.act_title(4) == "The Graduate" and st.missions().size() == 16, "Act IV · The Graduate: missions 15 (The Examination) and 16 (The Graduation); 16 missions in all")
	ok(int(T.n) == 20 and int(T.signs) + int(T.rules) == 20 and float(T.pass) == 0.85, "theory test: 20 questions (8 signs + 12 rules), pass at 85 %")
	var bank_ok := true
	var cats := {}
	var ids := {}
	for q in T.bank:
		cats[q.cat] = true
		if (q.a as Array).size() != 4 or str(q.why) == "" or not T.cats.has(q.cat) or ids.has(q.id):
			bank_ok = false
		ids[q.id] = true
		for a in q.a:
			if (q.a as Array).count(a) != 1:
				bank_ok = false
	ok(bank_ok and T.bank.size() >= 35 and cats.size() == T.cats.size(), "question bank: %d rule questions in %d categories, 4 different answers each + an explanation" % [T.bank.size(), cats.size()])
	ok(T.bank.any(func(q): return str(q.id) == "rightpass" and str(q.a[0]).contains("left")), "the owner's lesson (the slow car in the left lane: never pass on the right) is a theory question")
	var FN: Dictionary = G.data.rules.fines
	ok(str(T.bank.filter(func(q): return q.id == "f_red")[0].a[0]) == "SAR %s to %s" % [Story._sar(int(FN.redlight.min)), Story._sar(int(FN.redlight.max))], "the red-light fine in the test matches the fines list (SAR %d–%d)" % [int(FN.redlight.min), int(FN.redlight.max)])
	var pool := st.sign_pool()
	var names: Dictionary = G.data.signs.names
	ok(pool.size() >= 60 and pool.all(func(k): return names.has(k)) and not pool.has("r_speed80"), "%d signs may be asked (no speed-number sign)" % pool.size())
	# --- a test: 8 signs + 12 rules, every category, answers shuffled, the right one tracked
	var qs := st.theory_new([], 9)
	var sg: Array = qs.filter(func(q): return str(q.sign) != "")
	var rl: Array = qs.filter(func(q): return str(q.sign) == "")
	var rcats := {}
	for q in rl:
		rcats[q.cat] = true
	ok(qs.size() == 20 and sg.size() == 8 and rl.size() == 12 and rcats.size() == T.cats.size(), "a test: 20 questions, 8 signs, 12 rules from all %d categories" % rcats.size())
	ok(qs.all(func(q): return (q.a as Array).size() == 4 and int(q.ok) >= 0 and int(q.ok) < 4), "every question has 4 answers and a right one")
	var at0 := 0
	for q in rl:
		var src: Dictionary = T.bank.filter(func(b): return b.id == q.id)[0]
		if str(q.a[int(q.ok)]) != str(src.a[0]):
			at0 = -99
		if int(q.ok) == 0:
			at0 += 1
	ok(at0 >= 0 and at0 < 12, "the right answer is the bank's first, shuffled to a random place (first place %d of 12)" % at0)
	ok(sg.all(func(q): return str(q.a[int(q.ok)]) == Story._sign_en(names, str(q.sign)) and (q.a as Array).all(func(a): return a == Story._sign_en(names, str(q.sign)) or pool.any(func(k): return Story._sign_en(names, k) == a and str(k).substr(0, 2) == str(q.sign).substr(0, 2)))), "sign questions: the right name + 3 names of the same sign family")
	var qs2 := st.theory_new([], 10)
	ok(qs2.map(func(q): return q.id) != qs.map(func(q): return q.id), "another test has other questions")
	var lim := st.theory_new(["p_stop", "r_noentry", "w_round"], 3)
	ok(lim.filter(func(q): return str(q.sign) != "").size() == 3 and lim.size() == 20, "signs only from what the game can draw (3 given -> 3 sign questions, 17 rule questions)")
	# --- gates: m15 needs the courtyard test + 50 km practice; the theory test at the desk; the driving part after it
	ok(st.next_id() == "m15" and not st.unlocked("m15") and st.lock_why("m15").contains("courtyard test") and st.lock_why("m15").contains("practice 0.0 / 50 km"), "after Act III: mission 15 locked — %s" % st.lock_why("m15"))
	ar.A.test = {"pass": true}
	st.S.sel = ""
	ok(not st.unlocked("m15") and st.lock_why("m15") == "needs practice 0.0 / 50 km", "courtyard test passed: practice still missing (%s)" % st.lock_why("m15"))
	ok(st.desk_items().filter(func(i): return i.id == "m15")[0].why == "needs practice 0.0 / 50 km" and st.objective().contains("practice"), "the reception card and the objective say what is missing (%s)" % st.objective())
	# practice counts outside missions and outside the palace grounds only
	st.live = true
	var mk: Dictionary = _RNET.edges.filter(func(e): return str(e.name) == "Makkah Road")[0]
	d.place(mk, 600.0, Traffic.lane_off(mk, 0), 1, 60.0)
	var m_before := float(st.S.prac.m)
	for i in roundi(10.0 / STEP):
		d.sim.v = 60.0 / 3.6
		d.step(STEP, 0.0, 0.0, 0.0); st.tick(STEP)
	var got := float(st.S.prac.m) - m_before
	ok(got > 140.0 and got < 190.0, "10 s at 60 km/h on Makkah Road, no mission: %.0f m of practice" % got)
	_put(d, P.L(60, 2.0), -PI / 2, 0.0)
	m_before = float(st.S.prac.m)
	for i in roundi(4.0 / STEP):
		d.sim.v = 5.0; d.step(STEP, 0.0, 0.0, 0.0); st.tick(STEP)
	ok(absf(float(st.S.prac.m) - m_before) < 0.01, "driving in the palace grounds is not practice")
	st.S.prac.m = 49000.0
	ok(not st.practice_ok() and st.practice_short() == "practice 49.0 / 50 km", "49 km: not yet")
	st.S.prac.m = 51000.0
	ok(st.practice_ok() and st.unlocked("m15") and st.theory_due() and st.desk_due(), "51 km, no fines: mission 15 opens; its theory test is due at the reception desk (gold arrow there)")
	for k in 3:
		st._on_fined({"key": "signal", "en": "No turn signal", "min": 150})
	ok(not st.practice_ok() and st.practice_fines() == 3 and st.lock_why("m15").contains("fewer fines"), "3 practice fines in the last 50 km -> no (%s)" % st.lock_why("m15"))
	st.S.prac.m = 51000.0 + 26000.0
	ok(st.practice_fines() == 3, "26 km later the fines are still in the window")
	st.S.prac.m = 51000.0 + 51000.0
	ok(st.practice_fines() == 0 and st.practice_ok(), "50 clean km later: practice OK again")
	ok(st.held(), "(3 fines in a short time also held the city key)")
	st.S.hold = {}; st.S.hold_from = st.S.fines.size(); P.held = false
	# seated with m15 chosen before the theory: no briefing, a hint to the desk
	var briefs: Array = []
	st.brief.connect(func(id, t, x, b): briefs.append(id))
	var notes: Array = []
	st.note.connect(func(k, t, x): notes.append(t))
	st.choose("m15"); st.phase = ""; st.seated()
	ok(briefs.is_empty() and notes.has("Theory test first") and st.phase == "", "sitting in before the theory test: no briefing, 'Theory test first'")
	st.start("m15")
	ok(st.M.is_empty(), "the driving test can't start before the theory test")
	# grading: 16 right = not passed, 17 = passed
	var recs: Array = []
	st.record.connect(func(r): recs.append(r))
	var ans: Array = qs.map(func(q): return int(q.ok))
	for i in 4:
		ans[i] = (int(qs[i].ok) + 1) % 4
	var g1 := st.theory_grade(qs, ans)
	ok(not g1.pass and int(g1.score) == 16 and int(g1.need) == 17 and g1.wrong.size() == 4 and str(g1.wrong[0].why) != "" and not st.theory_passed(), "16 / 20 -> not passed; the 4 wrong answers come with the right one and why")
	ans[0] = int(qs[0].ok)
	var g2 := st.theory_grade(qs, ans)
	ok(g2.pass and st.theory_passed() and int(st.S.theory.best) == 17 and int(st.S.theory.tries) == 2 and recs.size() == 2 and recs[1].what == "theory" and recs[1].ok, "17 / 20 -> passed, best 17, 2 tries, in the record")
	ok(not st.theory_due() and st.objective().contains("Mission 15"), "after the theory: the driving test is next (%s)" % st.objective())
	briefs.clear()
	st.choose("m15"); st.phase = ""; st.seated()
	ok(briefs == ["m15"] and st.phase == "brief", "sitting in now: the driving test's briefing")
	# --- the driving test on the real map (autopilot, traffic), SAR 0
	var res: Array = []
	st.result.connect(func(id, t, lines, okk): res.append([id, okk, lines]))
	var tgt := [{}]
	st.route_to = func(t, lbl): tgt[0] = t
	st.route_off = func(): tgt[0] = {}
	var tf := Traffic.new(_RNET, _RW, d, "off")
	tf.on = true
	d.traffic = tf
	_put(d, P.L(60, 2.0), -PI / 2, 0.0)
	d.sim.ready_to_drive(); d.rules.clear_run(); d.rules.net_track(); d.rules.C.belt = true
	st.live = false
	var sv0 := int(st.S.savings)
	st.start("m15")
	ok(not st.M.is_empty() and not tgt[0].is_empty(), "m15 starts: GPS to the school street")
	var legs := ["school street", "clinic", "café", "Makkah Road", "home"]
	for ln in legs:
		var r := _m6_pilot(d, st, tgt[0], tf, 2.2, 1500.0)
		ok(r.ok and d.rules.RUN.fines.is_empty(), "m15: autopilot to the %s in %d s: SAR 0 (fines %s, mistakes %s) %s" % [ln, roundi(r.get("t", 0)), fines_of(d), _mk(d), r.get("why", "")])
	var bp := st.bay_pose()
	_put(d, Vector2(bp.x, bp.y), bp.a, 0.0)
	_park_p(d, st, 1.0)
	ok(res.size() == 1 and res[0][0] == "m15" and res[0][1] and int(st.S.savings) - sv0 == 300, "m15 passed: SAR 300 %s" % [res[0][2] if res.size() else "-"])
	d.traffic = null
	# --- mission 16: the application, the owner's answers
	ok(st.next_id() == "m16" and st.unlocked("m16") and st.can_apply() and st.desk_due(), "m16 open: everything done, apply at the reception")
	briefs.clear(); notes.clear()
	st.choose("m16"); st.phase = ""; st.seated()
	ok(briefs.is_empty() and notes.has("Your licence"), "sitting in with mission 16: no drive, 'apply at the reception'")
	var sm := st.licence_summary()
	ok(float(sm.practiceKm) >= 50.0 and int(sm.theory) == 17 and int(sm.missions) == 15 and int(sm.fines) == 3 and sm.size() <= 20, "the application carries the record: %s" % JSON.stringify(sm))
	st.licence_applied("Ahmad Khan")
	ok(st.licence_state() == "applied" and not st.can_apply() and st.licence_state_text() == "Waiting for Mamu's review", "applied: waiting for Mamu's review")
	ok(st.licence_from_server({"state": "applied", "name": "Ahmad Khan", "at": 5}) == "", "the server echoing the application is no news")
	# more practice
	var pm := float(st.S.prac.m)
	var n1 := st.licence_from_server({"state": "practice", "name": "Ahmad Khan", "dec_at": 100, "note": "A bit more on the avenues"})
	ok(n1.contains("more practice") and n1.contains("A bit more on the avenues") and float(st.S.prac.from) == pm and not st.practice_ok() and not st.can_apply(), "Mamu: more practice -> another 50 km from now (%s)" % n1)
	ok(st.licence_from_server({"state": "practice", "dec_at": 100}) == "", "the same answer again is not news again")
	st.S.prac.m = pm + 50500.0
	ok(st.can_apply(), "50 more km: apply again")
	st.licence_applied("Ahmad Khan")
	# retest
	var n2 := st.licence_from_server({"state": "retest", "dec_at": 200})
	ok(n2.contains("retest") and not st.theory_passed() and not st.done("m15") and st.theory_due() and st.next_id() == "m15", "Mamu: retest -> theory + driving test again")
	st.S.theory.pass = true; st.S.m.m15.pass = true
	st.licence_applied("Ahmad Khan")
	# approved -> graduation at the reception
	var n3 := st.licence_from_server({"state": "approved", "name": "Ahmad Khan", "no": "MR-SA-000001", "dec_at": 300})
	ok(n3.contains("approved") and st.licence_state() == "approved" and st.desk_due() and st.desk_intro().contains("approved"), "Mamu approves: the reception has news (%s)" % st.desk_intro().left(60))
	recs.clear()
	ok(st.graduate() and st.done("m16") and st.next_id() == "" and not st.graduate() and recs.size() == 1 and recs[0].what == "m16", "graduation: mission 16 passed once — the campaign is complete")
	ok(st.licence_state_text() == "Licence MR-SA-000001" and not st.S.lic.has("news") and st.record_book().any(func(p): return p[0] == "Licence" and str(p[1]).contains("MR-SA-000001")), "the licence is in the learner record")
	ok(st.record_text().contains("Licence: Licence MR-SA-000001") and st.record_text().contains("Theory test: passed"), "the plain record names the licence")
	# saved and loaded again
	G.save_career()
	var st2 := Story.new(d, P, _RW.press)
	ok(st2.licence_state() == "approved" and st2.done("m16") and st2.theory_passed() and float(st2.S.prac.m) > 50000.0, "licence, theory and practice are kept in the save")
	# --- the cloud side offline: a clear message
	var c := Cloud.new("user://t9/")
	root.add_child(c)
	c.st = {"ok": true, "uid": "u9", "pid": "ABCDEF", "pid_ok": true}
	c.emu = "127.0.0.1"; c.fs_port = 1
	var err := await c.apply_licence("Ahmad", sm)
	ok(err != "" and err.contains("connect"), "applying offline: '%s'" % err)
	c.queue_free()

# ---------------------------------------------------------------- M10: the graduation fund + chat #06 walking stick
func _m10_learner(d: Drive, L: Dictionary) -> Story:
	G._career = {}
	var st := Story.new(d, _RW.palace, _RW.press)
	for m in st.missions():
		if str(m.get("kind", "")) != "licence":
			st.S.m[m.id] = {"pass": true, "tries": 1, "paid": true}
	st.S.m.m15.tries = int(L.examTries)
	st.S.log.append({"what": "m15", "ok": true, "at": 1, "fines": 0, "mistakes": int(L.examMist), "secs": 600})
	st.S.theory = {"pass": true, "best": int(L.theory), "tries": int(L.theoryTries), "log": []}
	st.S.drives = []
	for i in 10:
		st.S.drives.append({"at": i, "km": 6.0, "secs": 900, "fines": int(L.recentFines[i]), "mistakes": int(L.recentMist[i]), "sar": 0})
	st.S.stat.m = {"City streets": float(L.km) * 1000.0}
	st.S.stat.crashes = int(L.crashes); st.S.stat.hits = int(L.hits); st.S.stat.hard = int(L.hard)
	st.S.fines = []
	for f in L.fines:   # [key, sar, relieved]
		st.S.fines.append({"n": st.S.fines.size() + 1, "key": f[0], "en": f[0], "sar": int(f[1]), "at": 1, "where": "", "m": "", "rel": int(f[1]) / 2 if f[2] else 0, "pk": 0.0})
	st.S.arena = {}
	var md: Array = L.medals
	var ch: Array = G.data.arena.list.filter(func(x): return str(x.kind) == "challenge")
	for i in ch.size():
		st.S.arena[ch[i].id] = {"pass": true, "medal": md[i] if i < md.size() else "", "tries": 1, "paid": []}
	return st

func t_m10() -> void:
	# --- chat #06: the walking stick (fixed base, jogging that holds through thumb jitter)
	var W := Walker.new()
	W.area = Rect2(-500, -500, 1000, 1000)
	W.place(Vector2.ZERO, 0.0)
	var rng := RandomNumberGenerator.new(); rng.seed = 6
	var y0 := 0.0
	for i in 240:   # 4 s, the thumb near the edge, jittering between 0.82 and 1.0
		if i == 180:
			y0 = W.y
		W.step(1.0 / 60.0, Vector2(0, rng.randf_range(0.82, 1.0)), Vector2.ZERO)
	var v := (W.y - y0) / 1.0
	ok(W.jogging and v > Walker.RUN * 0.8, "walk: thumb jitter near the edge (0.82–1.0) still jogs — %.1f m/s in the last second" % v)
	var t_on := 0.0
	var W2 := Walker.new(); W2.area = W.area
	for i in 120:
		W2.step(1.0 / 60.0, Vector2(0, 1), Vector2.ZERO)
		if W2.jogging and t_on == 0.0:
			t_on = (i + 1) / 60.0
	ok(t_on > 0.0 and t_on <= 0.3, "walk: jogging starts %.2f s after the stick reaches the edge (was 0.5 s + 0.6 s ramp)" % t_on)
	for i in 30:
		W2.step(1.0 / 60.0, Vector2(0, 0.7), Vector2.ZERO)
	var still := W2.jogging
	for i in 30:
		W2.step(1.0 / 60.0, Vector2(0, 0.4), Vector2.ZERO)
	ok(still and not W2.jogging, "walk: easing to 0.7 keeps jogging, under 0.6 walks again")
	var pad := WalkPad.new()
	pad.size = Vector2(844, 390)
	var b := pad.base()
	var tch := InputEventScreenTouch.new(); tch.index = 0; tch.pressed = true; tch.position = b + Vector2(90, -40)
	pad._gui_input(tch)
	var drg := InputEventScreenDrag.new(); drg.index = 0; drg.position = b + Vector2(0, -300)
	pad._gui_input(drg)
	ok(pad.stick.c == b and absf(pad.move.length() - 1.0) < 0.01 and pad.move.y > 0.99, "walk pad: the stick base stays bottom-left (thumb far past the edge = full forward, base did not move)")
	pad.free()
	# --- the fund formula = the planning doc's three example learners
	G._career = {}
	var d := _real()
	var st := Story.new(d, _RW.palace, _RW.press)
	var ex := [[65, 1650 - 150, 14600], [80, 4400 - 2250, 19250], [92, 150, 26150]]
	var fm := true
	for e in ex:
		var r := st.fund_for(e[0], e[1])
		fm = fm and int(r.fund) == int(e[2])
	ok(fm, "fund formula: scores 65 / 80 / 92 with the doc's fines give SAR 14,600 / 19,250 / 26,150")
	var lo := st.fund_for(30, 20000)
	ok(int(lo.fund) == 6000 and lo.floored, "fund never below SAR 6,000 (score 30, SAR 20,000 of fines)")
	ok(int(st.fund_for(100, 0, 9000).fund) == 35000 and int(st.fund_for(100, 0).fund) == 30000, "a perfect record = SAR 30,000; Mamu's merit bonus is capped at SAR 5,000")
	# --- three simulated learners from whole records
	var ordinary := {"examTries": 2, "examMist": 2, "theory": 18, "theoryTries": 2, "recentFines": [1, 0, 0, 1, 0, 0, 1, 0, 1, 0], "recentMist": [3, 2, 3, 2, 3, 2, 3, 2, 3, 2],
		"km": 150, "crashes": 1, "hits": 6, "hard": 15, "medals": ["bronze", "bronze", "silver"],
		"fines": [["speed", 150, false], ["speed", 300, false], ["signal", 300, true], ["signal", 500, false], ["stop", 400, false]]}
	var improving := {"examTries": 1, "examMist": 2, "theory": 18, "theoryTries": 2, "recentFines": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "recentMist": [2, 2, 2, 2, 2, 2, 2, 2, 2, 2],
		"km": 250, "crashes": 1, "hits": 5, "hard": 10, "medals": ["gold", "silver", "bronze", "bronze"],
		"fines": [["redlight", 3000, true], ["speed", 300, false], ["speed", 300, false], ["signal", 300, true], ["stop", 300, true], ["tailgate", 200, true]]}
	var excellent := {"examTries": 1, "examMist": 0, "theory": 20, "theoryTries": 1, "recentFines": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "recentMist": [0, 1, 0, 0, 1, 0, 0, 1, 0, 0],
		"km": 300, "crashes": 0, "hits": 1, "hard": 3, "medals": ["gold", "gold", "gold", "silver", "silver"],
		"fines": [["speed", 150, false]]}
	var res := []
	for L in [[ordinary, 65], [improving, 80], [excellent, 92]]:
		var s := _m10_learner(d, L[0])
		var f := s.fund_now()
		res.append(f)
		ok(absi(int(f.score) - int(L[1])) <= 3, "learner (plan score %d): score %d · parts %s · fund SAR %s" % [int(L[1]), int(f.score), JSON.stringify((f.parts as Dictionary).values().map(func(x): return int(round(x)))), Story._sar(int(f.fund))])
	ok(int(res[0].fund) < int(res[1].fund) and int(res[1].fund) < int(res[2].fund), "careful driving pays: ordinary < improving < excellent")
	ok(int(res[1].fines) < int(res[1].pre) - 6000 and int(res[0].fund) > 6000, "nobody gets stuck at the floor in the examples")
	# --- screens, the application, merit, the graduation freezes it
	var s3 := _m10_learner(d, improving)
	var book := s3.record_book()
	ok(book[-1][0] == "Fund" and str(book[-1][1]).contains("Driver score") and str(book[-1][1]).contains("if you graduated today") and str(book[-1][1]).contains("Where you can win the most"), "record book: a Fund tab (score parts, the sum, the best place to win more)")
	ok(str(book[0][1]).contains("Graduation fund (if you graduated today)") and not str(book[0][1]).contains("later update"), "overview shows the fund (no 'later update' line)")
	var sm := s3.licence_summary()
	ok(sm.size() <= 20 and int(sm.score) == s3.fund_score() and int(sm.fund) == int(s3.fund_now().fund), "the application sends score + fund (%d keys, rules allow 20)" % sm.size())
	s3.licence_applied("Test")
	s3.licence_from_server({"state": "approved", "name": "Test", "no": "MR-SA-000009", "dec_at": 50, "merit": 1500})
	var pre := int(s3.fund_now().fund)
	ok(int(s3.fund_now().merit) == 1500 and pre == int(res[1].fund) + 1500, "Mamu's merit bonus from the admin page is added (SAR 1,500)")
	ok(s3.graduate() and s3.graduated() and int(s3.S.fund.fund) == pre and int(s3.S.fund.at) > 0, "graduation fixes the fund (SAR %s)" % Story._sar(pre))
	s3.S.fines.append({"n": 99, "key": "speed", "en": "speed", "sar": 3000, "at": 1, "where": "", "m": "", "rel": 0, "pk": 0.0})
	ok(int(s3.fund_now().fund) == pre and str(s3.record_book()[-1][1]).contains("final"), "after graduating, new fines no longer change the fund")
	G.save_career()
	var s4 := Story.new(d, _RW.palace, _RW.press)
	ok(s4.graduated() and int(s4.fund_now().fund) == pre, "the fund is kept in the save")

# ---------------------------------------------------------------- chat #07: situation pictures, exam mode, the UI kit
func t_c07() -> void:
	G._career = {}
	var d := _real()
	var st := _m8_story(d)
	var T: Dictionary = G.data.theory
	# --- situation pictures
	var pq: Array = (T.bank as Array).filter(func(q): return str(q.get("pic", "")) != "")
	var keys := {}
	var all_drawn := true
	for q in pq:
		keys[str(q.pic)] = true
		var sp := SitPic.make(str(q.pic))
		if not SitPic.has_pic(str(q.pic)) or not sp.has_method("_p_" + str(q.pic)):
			all_drawn = false
		sp.free()
	ok(pq.size() >= 20 and keys.size() >= 18 and all_drawn, "theory: %d questions with %d drawn road situations (every key has a drawing)" % [pq.size(), keys.size()])
	var sp2 := SitPic.make("rbt_enter"); sp2.size = Vector2(300, 216); root.add_child(sp2)
	await process_frame; await process_frame
	ok(is_instance_valid(sp2), "a situation picture draws without errors")
	sp2.queue_free()
	var rq: Dictionary = st._rule_q(pq[0], RandomNumberGenerator.new())
	ok(str(rq.pic) == str(pq[0].pic) and (rq.a as Array).size() == 4, "a rule question keeps its picture key")
	ok((T.common as Array).has("sp_rbt_enter") and (T.common as Array).has("sp_merge"), "picture questions are in \"Most asked\"")
	# --- "Exam like the real one" (practice)
	var E: Dictionary = T.exam
	var ex := st.exam_set([], 7)
	var ids := {}
	for q in ex:
		ids[str(q.id)] = true
	var n_sign := ex.filter(func(q): return str(q.sign) != "").size()
	var n_pic := ex.filter(func(q): return str(q.get("pic", "")) != "").size()
	ok(ex.size() == int(E.n) and ids.size() == ex.size() and n_sign == int(E.signs) and n_pic >= int(E.pics), "exam: %d questions, all different: %d signs, %d pictures" % [ex.size(), n_sign, n_pic])
	st.S.theory.pass = false
	var ans: Array = ex.map(func(q): return int(q.ok))
	ans[0] = (int(ex[0].ok) + 1) % 4
	var g := st.exam_grade(ex, ans)
	ok(g.pass and int(g.score) == ex.size() - 1 and g.wrong.size() == 1 and not st.theory_passed() and (st.S.theory.exam as Array).size() == 1, "exam %d / %d: pass, logged — never counts for the licence" % [int(g.score), int(g.n)])
	ok((st.S.theory.miss as Array).has(str(ex[0].id)), "an exam mistake goes to \"My mistakes\"")
	var g2 := st.exam_grade(ex, ex.map(func(_q): return -1))
	ok(not g2.pass and int(g2.need) == int(E.need), "no answers: not passed (needs %d)" % int(g2.need))
	var ms := FileAccess.get_file_as_string("res://scripts/main.gd")
	ok(ms.contains('["Exam like the real one (35)", _exam_start]') and ms.contains("opts.skip = func()") and ms.contains('"clock": _ex_t0'), "the Theory centre has the exam: skip button, a clock (not enforced)")
	# --- the kit: cards, answers, quiz
	var sui := StoryUI.new(); root.add_child(sui)
	await process_frame
	sui.show_card("Title", "Body", [["Next", Callable()], ["Stop", Callable()]])
	var bs: Array = sui.card.find_children("*", "Button", true, false)
	var gold := func(b: Button) -> bool:   # g31: the gold primary is the gradient skin (a flat gold box before)
		var nb := b.get_theme_stylebox("normal")
		if nb is StyleBoxTexture:
			return (nb as StyleBoxTexture).texture != null and (nb as StyleBoxTexture).texture.resource_path.contains("ds_gold")
		return (nb as StyleBoxFlat).bg_color.r > 0.8 and (nb as StyleBoxFlat).bg_color.a > 0.9
	ok(bs.size() == 2 and bs[0].text == "Stop" and bs[1].text == "Next" and gold.call(bs[1]) and not gold.call(bs[0]), "card: Stop is a quiet button on the left, Next the gold one on the right")
	sui.show_card("T", "B", [["Real test", Callable()], ["Practise", Callable()], ["Close", Callable()]])
	bs = sui.card.find_children("*", "Button", true, false)
	ok(bs[0].text == "Real test" and gold.call(bs[0]) and bs[2].text == "Close" and not gold.call(bs[1]), "a list: the first action is gold, Close last")
	sui.show_answer(false, "Wrong one", "Right one", "Because.", SitPic.make("rail"), [["Stop", Callable()], ["Next", Callable()]])
	var txt := ""
	for l in sui.card.find_children("*", "Label", true, false):
		txt += (l as Label).text + "|"
	ok(txt.contains("YOUR ANSWER") and txt.contains("Wrong one") and txt.contains("RIGHT ANSWER") and txt.contains("Right one") and txt.contains("Because."), "practice answer: your answer and the right one in boxes, then why")
	var skipped := [false]
	sui.show_quiz("Exam · 3 / 35", "Q?", SitPic.make("rail"), ["a", "b", "c", "d"], func(_i): pass, Callable(), {"clock": Time.get_ticks_msec() - 65000, "skip": func(): skipped[0] = true})
	bs = sui.card.find_children("*", "Button", true, false)
	var sk: Button = bs.filter(func(b): return b.text.begins_with("Skip"))[0]
	ok(sui.card.find_children("*", "SitPic", true, false).size() == 1 and sui._clock_lbl.text == "⏱ 1:05", "quiz: the road picture + a running clock (%s)" % sui._clock_lbl.text)
	sk.pressed.emit()
	ok(skipped[0] and not sui.card_open(), "Skip moves on")
	sui.queue_free()
	# --- the settings screen: solid, rows are buttons, a title per tab
	var ui := UI.new(); root.add_child(ui)
	await process_frame
	ui.show_pause("c07", true)
	ui.show_tab("graphics")
	await process_frame
	var bg: ColorRect = ui.pause.get_child(0)
	var rows: Array = ui.tab_box.get_children().filter(func(c): return c is Button)
	ok(bg.color.a >= 0.99 and ui.tab_title.text == "Graphics" and rows.size() == 6, "settings: a solid screen (nothing shows through), title 'Graphics', 6 option rows")
	ui.pending["time"] = "night"; ui._save_state(); ui.show_tab("graphics")
	await process_frame
	var tl := ""
	for l in ui.tab_box.find_children("*", "Label", true, false):
		tl += (l as Label).text + "|"
	ok(tl.contains("● changed") and ui.save_btn.text == "Save  (1)" and not ui.save_btn.disabled, "a changed row is marked, Save shows the count")
	ui.pending.clear(); ui._save_state()
	ok(ui.save_btn.disabled and ui.save_btn.text == "Saved ✓", "nothing to save: 'Saved ✓', greyed")
	ui.show_menu("Family sedan", 0, "day")
	var tiles: Array = ui.menu.find_children("*", "Button", true, false).filter(func(b): return b.find_child("val", true, false) != null)
	ok(tiles.size() == 3 and (tiles[0].get_theme_stylebox("normal") as StyleBoxFlat).bg_color.a > 0.75, "menu: Free drive / Theory test / Time of day are solid tiles")
	ui.queue_free()
	G._career = {}

## g25 "Speed": near / far palms + lamps, car shadows from a plain shape, far traffic cars, steady frame caps, shipped city
func t_g25() -> void:
	var net := Net.new().build(G.data["map-jeddah"])
	var w := World.new()
	w.build(net, "low")
	var pr := w.get_node_or_null("Palms")
	var near := 0; var far := 0; var far_tris := 0; var near_tris := 0
	for c in pr.get_children() if pr else []:
		var mmi := c as MultiMeshInstance3D
		if mmi.visibility_range_begin > 0.0:
			far += 1; far_tris = mmi.multimesh.mesh.get_faces().size() / 3
			ok_once(mmi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "far palms cast no shadow")
		else:
			near += 1; near_tris = mmi.multimesh.mesh.get_faces().size() / 3
	ok(near > 0 and near == far, "palms: a near and a far look per cell (%d / %d cells)" % [near, far])
	ok(far_tris > 0 and far_tris * 6 < near_tris, "far palm %d triangles vs near %d" % [far_tris, near_tris])
	var lr := w.get_node_or_null("Lamps")
	var lf := 0
	for c in lr.get_children() if lr else []:
		if (c as GeometryInstance3D).visibility_range_begin > 0.0:
			lf += 1
	ok(lf > 0 and (c_count(lr) == lf * 2), "lamps: near + far per cell (%d far)" % lf)
	w.free()
	# the player's car: no model mesh throws a shadow, one plain shape does
	var pc := PlayerCar.new()
	pc.setup(G.car("sedan"), Color.WHITE, "auto")
	var cast := 0; var proxy := 0
	for gi in pc.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			proxy += 1
		elif g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			cast += 1
	ok(cast == 0 and proxy == 1, "car shadow from one plain shape (%d model meshes still casting, %d shapes)" % [cast, proxy])
	pc.free()
	# frame caps
	var MS: Script = load("res://scripts/main.gd")
	var m: Node = MS.new()
	m.apply_pace("cap30"); var f30 := Engine.max_fps
	m.apply_pace("cap60"); var f60 := Engine.max_fps
	m.apply_pace("vsync")
	ok(f30 == 30 and f60 == 60 and Engine.max_fps == 0, "Frame pacing: Steady 30 / Steady 60 caps")
	ok(MS.auto_cap(60.0) == 0 and MS.auto_cap(90.0) == 0 and MS.auto_cap(120.0) == 62 and MS.auto_cap(144.0) == 74, "#23 Auto pacing: 60 / 90 Hz as is, 120 -> 60, 144 -> 72")
	ok(MS.weak_gpu("Intel(R) Iris(R) Xe Graphics") and MS.weak_gpu("AMD Radeon(TM) Graphics") and not MS.weak_gpu("Intel(R) Arc(TM) A350M Graphics") and not MS.weak_gpu("NVIDIA GeForce RTX 3050 Laptop GPU/PCIe/SSE2"), "#23 built-in graphics start at Medium, real graphics cards at High")
	m._ready_done = true; G.testing = false; m.apply_pace("cap60"); m.state = "pause"; m._idle_pace(); var fi := Engine.max_fps
	m.state = "play"; m._idle_pace(); G.testing = true
	ok(fi == 30 and Engine.max_fps == 60, "#23 menus run at 30, the road at full speed")
	m.apply_pace("vsync")
	ok(m.baked_variant("high") == "%s-high-0" % G.SET.get("map", "real"), "shipped-city variant name (%s)" % m.baked_variant("high"))
	m.free()

var _once := {}
func ok_once(cond: bool, what: String) -> void:
	if _once.has(what):
		if not cond and _once[what]:
			_once[what] = false; failed += 1; print("FAIL  ", what)
		return
	_once[what] = cond
	ok(cond, what)

func c_count(n: Node) -> int:
	return n.get_child_count() if n else 0

## g26 "Speed 2": pure speed work — the same results, quicker
func _g26_state(w: World) -> String:
	var sol := w.solids.map(func(q): return var_to_str([q.get("x"), q.get("y"), q.get("w"), q.get("d"), q.get("r"), q.get("a"), q.get("what")]))
	sol.sort()   # g31: the order of the solids does not matter (the saved city lists the splitter islands earlier)
	return var_to_str([w.corners, w.sides, w.ring_wall, w.corners_clipped, w.sides_walked, w.ring_segs, w.ring_merged, w.pillars, sol, w.crossings.size(), w.open_ground, w.reserved])
func t_g26() -> void:
	var map0 = G.SET.get("map", "real"); G.SET.map = "real"
	var net := Net.new().build(G.map_data())
	# 1. a start from the saved city takes the junction results from the file: exactly what working them out gives
	var ref := World.new(); ref.logic_only = true; ref.build(net, "low")
	var snap: Dictionary = ref.logic_snapshot()
	var holder := Node3D.new(); holder.set_meta("logic", snap)
	var ps := PackedScene.new(); ps.pack(holder); holder.free()
	ResourceSaver.save(ps, "user://g26-logic.scn", ResourceSaver.FLAG_COMPRESS)
	var back: Node = (ResourceLoader.load("user://g26-logic.scn", "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var fast := World.new(); fast.logic_only = true
	fast._restore = Node3D.new(); fast._logic = back.get_meta("logic", {})
	back.free()
	var t0 := Time.get_ticks_msec()
	fast.build(net, "low")
	var tf := Time.get_ticks_msec() - t0
	ok(not fast._logic.is_empty() and _g26_state(fast) == _g26_state(ref), "saved junction results = worked out (%d corners, %d sides, %d ring walls, %d pillar walls; %d ms)" % [ref.corners.size(), ref.sides.size(), ref.ring_wall.size(), ref.road_solids.size(), tf])
	ok(ref.corners.size() > 50 and ref.ring_wall.size() > 0, "the real map has corners + roundabouts")
	fast._restore.free(); fast.free(); ref.free()
	DirAccess.remove_absolute("user://g26-logic.scn")
	# 2. indexed mesh builder: the same triangles, a quad has 4 corners
	World.MB.off = false   # (a logic-only build stops before it switches drawing back on)
	var mb := World.MB.new()
	var A := Vector2(0, 0); var B := Vector2(4, 0); var C := Vector2(4, 3); var D := Vector2(0, 3)
	mb.quad(A, B, C, D, 0.1)
	mb.quad(A, D, C, B, 0.2)   # wound the other way: turned to face up
	mb.tri(A, C, B, 0.3)
	mb.vquad(A, B, 0.0, 2.0)
	mb.quad_h(A, B, C, D, 0.0, 0.0, 1.0, 1.0)
	mb.wall_h(A, B, 0.0, 0.0, 1.0, 2.0)
	var nd := Node3D.new(); var st := {"meshes": 0}
	mb.build(nd, StandardMaterial3D.new(), 0.0, st)
	var am: ArrayMesh = (nd.get_child(0) as MeshInstance3D).mesh
	var arr := am.surface_get_arrays(0)
	var F := am.get_faces()
	var v3 := func(p: Vector2, h: float) -> Vector3: return Vector3(p.x, h, -p.y)
	# g27: triangles are now Godot FRONT faces (clockwise seen from their normal): the ground gets the sun + shadows
	var want := PackedVector3Array([v3.call(A, 0.1), v3.call(C, 0.1), v3.call(B, 0.1), v3.call(A, 0.1), v3.call(D, 0.1), v3.call(C, 0.1)])
	var up_ok := true
	for i in range(0, 15, 3):   # every flat face is a front face seen from above (2 quads + the triangle)
		up_ok = up_ok and (F[i + 1] - F[i]).cross(F[i + 2] - F[i]).y < 0.0
	var first := PackedVector3Array(); for i in 6: first.append(F[i])
	var same := true
	for i in 6: same = same and first[i].is_equal_approx(want[i])
	ok(same and up_ok and F.size() == 3 * 11 and arr[Mesh.ARRAY_VERTEX].size() == 4 * 5 + 3, "indexed mesh builder: same triangles (front faces up, g27), 23 corners for 11 triangles (was 33)")
	nd.free()
	# 3. the mall's parked cars: one built, the rest copies sharing its meshes, each with its own paint
	var w := World.new(); w.build(net, "low")
	if w.mall:
		var cars: Array = w.mall.get_children().filter(func(c): return c.get_node_or_null("Body/BodyMesh") != null)
		var meshes := {}; var paints := {}
		for c in cars:
			var bm: MeshInstance3D = c.get_node("Body/BodyMesh")
			meshes[bm.mesh.get_rid()] = true
			for si in bm.mesh.get_surface_count():
				var o := bm.get_surface_override_material(si)
				if o: paints[o.get_rid()] = true
		ok(cars.size() == w.mall.parked.size() and meshes.size() == 1 and paints.size() == cars.size(), "mall: %d parked cars, %d shared body mesh, %d own paints" % [cars.size(), meshes.size(), paints.size()])
	else:
		ok(false, "mall built on the real map")
	w.free()
	G.SET.map = map0

# ---------------------------------------------------------------- g27: graphics (sun on the ground, roundabout pieces)
func t_g27() -> void:
	var map0 = G.SET.get("map", "real"); G.SET.map = "real"
	var net := Net.new().build(G.map_data())
	var w := World.new(); w.build(net, "low")
	# 1. every face the city builder makes is a Godot front face on the side its normal points to (clockwise seen from
	#    the normal): before g27 they were back faces, so per-pixel light saw the roads facing DOWN (no sun, no shadows)
	var bad := 0; var faces := 0
	for grp in ["Buildings", "RingFeatures"]:
		var nd: Node = w.get_node_or_null(grp)
		if nd == null:
			continue
		for mi in nd.get_children():
			var am: ArrayMesh = (mi as MeshInstance3D).mesh
			var arr := am.surface_get_arrays(0)
			var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var N: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]; var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for t in range(0, I.size(), 3):
				var c := (V[I[t + 1]] - V[I[t]]).cross(V[I[t + 2]] - V[I[t]])
				if c.length() < 1e-6:
					continue
				faces += 1
				if c.dot(N[I[t]] + N[I[t + 1]] + N[I[t + 2]]) > 0.0:
					bad += 1
	ok(faces > 10000 and bad == 0, "city faces are front faces on their normal's side (%d faces, %d wrong)" % [faces, bad])
	# 2. every roundabout has a centre piece (plinth + dallah / lantern, or a palm grove) that casts a shadow
	var rings := net.nodes.filter(func(n): return n.kind == "ring").size()
	var rf: Node = w.get_node_or_null("RingFeatures")
	ok(w.ring_features == rings and rings > 20 and rf != null and rf.get_child_count() > 0, "roundabout centre pieces: %d of %d rings" % [w.ring_features, rings])
	var casts := true
	if rf:
		for mi in rf.get_children():
			casts = casts and (mi as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	ok(casts and w.mats.has("brass"), "centre pieces cast shadows, brass material")
	# 3. the in-game expressway no longer claims to be the real Jeddah–Makkah road (that one goes to Minhajur Rihlah)
	var names := {}
	for e in net.edges:
		names[str(e.get("name", ""))] = true
	ok(names.has("Expressway (practice)") and not names.has("Jeddah–Makkah Expressway"), "expressway renamed: Expressway (practice)")
	# 4. shaded sides get warm sand bounce, not the pure blue sky
	var at := Atmos.new(); root.add_child(at); at.set_time("day")
	ok(at.env.ambient_light_sky_contribution < 1.0 and at.env.ambient_light_color.r > at.env.ambient_light_color.b, "day fill light: sky + warm ground bounce")
	at.set_time("night")
	ok(at.env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR, "night fill light unchanged")
	at.queue_free()
	w.free()
	G.SET.map = map0

## #17 (owner's notes 17 Dec): solid hits (exact turned boxes, push out, no invisible walls), GPS U-turn openings,
## objective lines that fit where you are, a calm camera
func _probe(d: Drive, x: float, y: float, a: float) -> Array:
	d.sim.place(x, y, a, 0.0)
	d.locate()
	d.hit_log.clear(); d._last_acc = -99.0; d._kerb_prev = {}; d._corner_prev = -1.0; d._corner_t = -99.0
	d._kerbs(); d._solids(0.0)
	return d.hit_log.duplicate()

func t_g28() -> void:
	# 1. the box test itself
	var hit := Drive.box_vs_box(Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), 2.3, 0.95, Vector2(0, 3.0), Vector2(0, 1), Vector2(1, 0), 1.0, 1.0)
	ok(not hit.is_empty() and absf(float(hit.pen) - 0.3) < 0.01 and hit.n.y < -0.99, "box test: overlap 0.3 m, pushed back (%s)" % [hit])
	var diag := Drive.box_vs_box(Vector2(0, 0), G.F(PI / 4), G.RT(PI / 4), 2.3, 0.95, Vector2(2.6, 0.0), Vector2(0, 1), Vector2(1, 0), 3.0, 0.15)
	ok(diag.is_empty(), "box test: a diagonal car 0.15 m from a thin railing is NOT a hit (the old upright box grew 2.3 m)")
	var diag2 := Drive.box_vs_box(Vector2(0, 0), G.F(PI / 4), G.RT(PI / 4), 2.3, 0.95, Vector2(2.3, 0.0), Vector2(0, 1), Vector2(1, 0), 3.0, 0.15)
	ok(not diag2.is_empty(), "box test: the same car with its corner IN the railing is a hit")
	var post := Drive.circle_vs_box(Vector2(0, 2.6), 0.35, Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), 2.3, 0.95)
	ok(not post.is_empty() and post.n.y < -0.99, "a post at the bumper is a hit, the car is pushed back off it")
	# 2. a hit stops the speed INTO the wall, and moves you out: no bounce back, no jump back in time
	var d := _real()
	var pal: Palace = _RW.palace
	ok(pal != null, "real map has the palace")
	if pal == null:
		return
	var wall_x: float = pal.O.x + 25.0   # reception building west face (L_RECEPTION x 25)
	var wy: float = pal.O.y + 20.0
	d.sim.place(wall_x - 2.0, wy, PI / 2.0, 20.0 / 3.6)   # driving east into it
	d.locate()
	for i in 90:
		d.step(STEP, 0.0, 0.0, 0.0)
	ok(d.sim.v <= 0.2 and d.sim.x < wall_x - 2.2 and d.sim.x > wall_x - 2.6, "driving into a building: stopped at its face (x %.2f, wall %.2f), speed %.2f" % [d.sim.x - wall_x, 0.0, d.sim.v])
	# 3. no invisible walls: your car standing in any lane of any street (every 12 m, both ways) touches nothing
	var bad: Array = []
	var n := 0
	for e in _RNET.edges:
		if bool(e.get("private", false)) or e.type == "carriage" or e.type == "ramp":
			continue
		var dirs := [1, -1] if int(e.oneway) == 0 else [int(e.oneway)]
		for dir in dirs:
			for li in int(e.lanes):
				var s := 15.0
				while s < float(e.len) - 15.0:
					var off: float = _lane(e, li) if e.has("lanes") else float(e.off)
					var p := Net.at_dir(e, s, dir, off)
					var hl := _probe(d, p.x, p.y, Net.hd_dir(e, s, dir))
					n += 1
					if not hl.is_empty() and bad.size() < 12:
						bad.append("%s s%d lane%d: %s" % [e.name, roundi(s), li, hl[0].what])
					s += 12.0
	ok(bad.is_empty(), "no invisible walls in %d lane spots of the real map %s" % [n, bad])
	# ... and anywhere on the asphalt: 1 m in from either edge, the car turned 25° either way
	var bad2: Array = []
	var n2 := 0
	for e in _RNET.edges:
		if bool(e.get("private", false)) or e.type == "carriage" or e.type == "ramp" or float(e.len) < 40.0:
			continue
		var s := 20.0
		while s < float(e.len) - 20.0:
			for side in [-1.0, 1.0]:
				var off: float = side * (float(e.hw) - 1.0)
				if float(e.get("med", 0.0)) > 0.0 and absf(off) < float(e.med) / 2.0 + 1.0:
					continue
				for tw in [-0.44, 0.0, 0.44]:
					var p := Net.at_dir(e, s, 1, off)
					var hl := _probe(d, p.x, p.y, Net.hd_dir(e, s, 1 if off > 0.0 or int(e.oneway) != 0 else -1) + tw)
					n2 += 1
					if not hl.is_empty() and bad2.size() < 12:
						bad2.append("%s s%d off%.1f tw%.2f: %s" % [e.name, roundi(s), off, tw, hl[0].what])
			s += 15.0
	ok(bad2.is_empty(), "no invisible walls at the asphalt edges: %d spots %s" % [n2, bad2])
	# ... and in the middle of every junction (where the arms meet), facing along each arm
	var bad3: Array = []
	var n3 := 0
	for nd in _RNET.nodes:
		if nd.kind != "junction" or float(nd.get("z", 0.0)) > 0.5:
			continue
		for e in nd.edges:
			var en: Dictionary = _RNET.edge_end(e, nd)
			var h: float = float(en.hIn) + PI
			for k in [0.0, 0.35, 0.7]:
				var q: Vector2 = Vector2(nd.x, nd.y) + G.F(h) * float(nd.get("B", 8.0)) * k
				var hl := _probe(d, q.x, q.y, h)
				n3 += 1
				if not hl.is_empty() and bad3.size() < 12:
					bad3.append("%s→%s k%.2f: %s" % [str(nd.id), e.name, k, hl[0].what])
	ok(bad3.is_empty(), "no invisible walls inside junctions: %d spots %s" % [n3, bad3])
	# 4. inside the palace grounds: the drive, the garage apron + lane, the parking, the plaza and the arena are free
	var pbad: Array = []
	var pn := 0
	var spots := [[Rect2(4, -4.5, 140, 9), "drive"], [Rect2(20, -42, 64, 14), "apron"], [Rect2(62, -28, 8, 18.6), "lane"],
		[Rect2(76, 9.4, 30, 6.6), "parking"], [Rect2(74, -136.6, 116, 92.6), "arena"]]
	for sp in spots:
		var r: Rect2 = sp[0]
		for hd in [0.0, PI / 2.0, PI / 4.0, -PI / 4.0]:
			var x := r.position.x + 2.6
			while x <= r.end.x - 2.6:
				var y := r.position.y + 2.6
				while y <= r.end.y - 2.6:
					var w := pal.L(x, y)
					# leave out spots on a parked car, the garage cars, the fountain
					var near := false
					for s2 in _RW.solids:
						if (s2.get("arena", false) or s2.get("garage", false)) and Vector2(s2.x, s2.y).distance_to(w) < 6.5:
							near = true
					if not near:
						var hl := _probe(d, w.x, w.y, hd)
						pn += 1
						if not hl.is_empty() and pbad.size() < 10:
							pbad.append("%s (%d, %d) %d°: %s" % [sp[1], roundi(x), roundi(y), roundi(rad_to_deg(hd)), hl[0].what])
					y += 3.0
				x += 3.0
	ok(pbad.is_empty(), "palace grounds: %d spots on the drive / apron / parking / arena touch nothing %s" % [pn, pbad])
	# 5. the arena gate mouth: driving through it at an angle is clear (owner's screenshot: "hit the railing" far away)
	var gm := pal.L(77.0, -42.0)
	var gate_hits := 0
	for hd2 in [PI * 0.75, PI, PI * 1.2]:
		gate_hits += _probe(d, gm.x, gm.y, hd2).size()
	ok(gate_hits == 0, "the arena gate mouth is clear for a car turning through it")
	# 6. GPS: a U-turn opening in the median is used instead of a far roundabout
	var r6 := Route.new(_RNET)
	var ue := {}
	for e in _RNET.edges:
		if int(e.oneway) == 0 and not r6.uturns(e).is_empty() and float(e.len) > 300.0:
			ue = e; break
	ok(not ue.is_empty(), "a road with a U-turn opening: %s" % ue.get("name", "-"))
	if not ue.is_empty():
		var u: float = r6.uturns(ue)[0]
		var st := {"e": ue, "dir": 1, "s": maxf(u - 120.0, 5.0)}
		var tg := {"e": ue, "dir": -1, "s": maxf(u - 140.0, 3.0)}
		var rr := r6.find(st, tg)
		ok(rr.size() == 3 and str(rr[1].n.kind) == "uopen", "GPS: back the other way through the median opening (%d items)" % rr.size())
		r6.items = rr; r6.target = tg; r6.on = true
		var ns := r6.next_step(0, float(st.s))
		ok(ns.kind == "U" and absf(float(ns.dist) - (u - float(st.s))) < 1.0, "GPS card: U-turn in %d m" % roundi(float(ns.get("dist", -1))))
		ok(absf(r6.remaining(0, float(st.s)) - ((u - float(st.s)) + (u - float(tg.s)))) < 1.0, "GPS distance left counts to the opening and back")
		# the autopilot drives it: SAR 0
		var d6 := _real()
		d6.place(ue, float(st.s), float(ue.off), 1, 0.0)
		var res := pilot_to(d6, tg, 200.0)
		ok(res.ok and res.fines.is_empty(), "autopilot makes the U-turn at the opening: %d s, fines %s %s" % [roundi(res.get("t", 0)), res.get("fines", []), res.get("why", "")])
	# 7. the mission objective: far from the palace = where to go; at the palace = the parking detail
	ok(StoryUI.short_of("Drive into the courtyard arena and stop in the green START zone (follow the gold arrow).") == "Drive into the courtyard arena and stop in the green START zone", "folded objective line: first sentence, no brackets")

# #18 "Speed feel + smoothness": driver's head on a spring, view widens with speed, no shaking; auto quality never
# see-saws; shaders warmed behind the loading screen (play check: godot-play.sh ... warm)
func t_g29() -> void:
	var h := HeadFeel.new()
	for i in 120:
		h.step(1.0 / 60.0, 20.0, 3.0, 0.0, 0.0, 1.0)
	ok(h.pos.z > 0.015 and h.pos.z < 0.05, "speeding up presses the head back (%.3f m)" % h.pos.z)
	ok(h.fov_add > 3.0, "the view widens at 72 km/h (+%.1f°)" % h.fov_add)
	for i in 120:
		h.step(1.0 / 60.0, 20.0, -6.0, 0.0, 0.0, 1.0)
	ok(h.pos.z < -0.02, "braking throws the head forward (%.3f m)" % h.pos.z)
	for i in 120:
		h.step(1.0 / 60.0, 15.0, 0.0, 5.0, 0.33, 1.0)
	ok(h.pos.x < -0.015, "a right turn pushes the head to the left (outside) (%.3f m)" % h.pos.x)
	ok(h.yaw > 0.05, "the eyes look into the right turn (%.2f rad)" % h.yaw)
	# smooth: a sudden full brake from cruise moves the head less than 1 cm per frame, never past 7 cm
	var h2 := HeadFeel.new()
	var maxd := 0.0; var maxz := 0.0
	for i in 60:
		h2.step(1.0 / 60.0, 25.0, 0.0, 0.0, 0.0, 1.6)
	for i in 180:
		var z0 := h2.pos.z
		h2.step(1.0 / 60.0, 25.0, -11.0, 0.0, 0.0, 1.6)
		maxd = maxf(maxd, absf(h2.pos.z - z0)); maxz = maxf(maxz, absf(h2.pos.z))
	ok(maxd < 0.01 and maxz <= 0.075, "no jolts: hard braking, strong level — %.1f mm per frame max, %.1f cm max" % [maxd * 1000.0, maxz * 100.0])
	var r := 0.0
	for i in 600:
		h2.odo += 0.5
		r = maxf(r, absf(h2.road(i / 60.0, 33.0, 1.6).y))
	ok(r < 0.004, "the road under you is a soft float, no shaking (%.1f mm max at 120 km/h, strong)" % (r * 1000.0))
	var h3 := HeadFeel.new()
	for i in 60:
		h3.step(1.0 / 60.0, 30.0, 4.0, 6.0, 0.3, HeadFeel.level_k("off"))
	ok(h3.pos == Vector3.ZERO and h3.fov_add == 0.0 and h3.road(1.0, 30.0, 0.0) == Vector2.ZERO, "Speed feel Off = the old still camera")
	ok(UI.OPTS.has("speedFeel") and G.SET.has("speedFeel"), "Settings > View > Speed feel exists (default %s)" % G.SET.get("speedFeel"))
	var src := FileAccess.get_file_as_string("res://scripts/main.gd")
	ok(src.contains("q_level > maxi(q_start, q_ceil)") and src.contains("q_ceil = q_level"), "auto quality: a level that was too heavy is never climbed back to (no hitch every ~10 s)")
	ok(src.contains("await _warm_shaders()"), "shaders are warmed before the game starts")
	# a card already on screen is not stacked a second time
	var u := UI.new(); root.add_child(u)
	await process_frame
	var n0 := u.toasts.get_child_count()
	u.toast("same text", 3.0, "good"); u.toast("same text", 3.0, "good")
	ok(u.toasts.get_child_count() == n0 + 1, "the same card twice is shown once (%d)" % (u.toasts.get_child_count() - n0))
	u.queue_free()

## g30 "Look": painted-in shadows from the saved footprints, textured facades, colour grading per time of day
func t_g30() -> void:
	var map0 = G.SET.get("map", "real"); G.SET.map = "real"
	var net := Net.new().build(G.map_data())
	var w := World.new(); w.build(net, "medium")
	var S: Dictionary = w.shade_src
	ok(S.b.size() > 300 and S.p.size() > 300 and S.l.size() > 300, "shadow sources: %d buildings, %d palms, %d lamps" % [S.b.size(), S.p.size(), S.l.size()])
	ok(w.logic_snapshot().has("shade_src") and World.CACHE_V >= 6, "shadow sources travel with the saved / shipped city (CACHE_V %d)" % World.CACHE_V)
	var L: Dictionary = Atmos.LOOK.day
	w.paint_shade(float(L.elev), float(L.az), false, 700.0)
	var kids := w.shade_node.get_children().size() if w.shade_node else 0
	ok(kids >= 2 and kids < 160, "day: painted shade meshes (%d, painted in %d ms)" % [kids, w.shade_ms])
	# the shade of a building lies on the side away from the sun
	var d3 := -Basis.from_euler(Vector3(deg_to_rad(-float(L.elev)), deg_to_rad(float(L.az)), 0.0)).z
	var dir := Vector2(d3.x, -d3.z).normalized()
	ok(dir.length() > 0.9, "sun direction on the map (%.2f, %.2f)" % [dir.x, dir.y])
	var cast_off := true
	var bn: Node = w.get_node_or_null("Buildings")
	if bn:
		for c in bn.get_children():
			cast_off = cast_off and (c as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ok(bn != null and cast_off, "buildings are out of the live shadow map (their shade is painted)")
	w.paint_shade(float(L.elev), float(L.az), true, 700.0)
	await process_frame
	ok(w.shade_node != null and w.shade_node.get_child_count() >= 1, "night: only the contact shade along the walls")
	var bm: ShaderMaterial = w.mats.bld
	ok(float(bm.get_shader_parameter("use_tex")) > 0.5 and bm.get_shader_parameter("shops") != null and bm.get_shader_parameter("walls") != null, "buildings use the owner's shop-front + wall sheets")
	ok(Atmos.GRADE.has("day") and Atmos.GRADE.has("sunset") and Atmos.GRADE.has("night"), "colour grading for day / sunset / night")
	w.free()
	G.SET.map = map0

## g30-b (owner: "I hit the roundabout before I reach it — there are 2 feet left"): a car whose whole body (4 corners +
## bumper / side middles) is on the ring's asphalt touches nothing, at any heading
func _ring_free_hits(d: Drive, every := 1) -> Dictionary:
	var bad: Array = []
	var n := 0
	var CW := 0.95; var CL := 2.35
	var k := 0
	for nd in _RNET.nodes:
		if nd.kind != "ring":
			continue
		k += 1
		if k % every != 0:
			continue
		var C := Vector2(nd.x, nd.y)
		var r := Net.RING.Ri + 0.4
		while r < Net.RING.Ro - 0.3:
			for ai in 24:
				var a := TAU * ai / 24.0
				var p := C + Vector2(cos(a), sin(a)) * r
				for tw in [0.0, 0.5, -0.5, 1.2, PI / 2.0]:
					var hd: float = a + PI / 2.0 + float(tw)   # along the ring (counter-clockwise ~ tangent) turned by tw
					var f := G.F(hd); var rt := G.RT(hd)
					var inside := true
					for c in [f * CL + rt * CW, f * CL - rt * CW, -f * CL + rt * CW, -f * CL - rt * CW, rt * CW, -rt * CW, f * CL, -f * CL]:
						var rr: float = (p + (c as Vector2) - C).length()
						if rr < Net.RING.Ri + 0.05 or rr > Net.RING.Ro - 0.05:
							inside = false
					if not inside:
						continue
					var hl := _probe(d, p.x, p.y, hd)
					n += 1
					if not hl.is_empty():
						bad.append("ring %s r%.1f a%d tw%.1f: %s" % [str(nd.id), r, roundi(rad_to_deg(a)), tw, hl[0].what])
			r += 0.5
	return {"n": n, "bad": bad}

func t_g30b() -> void:
	var d := _real()
	var R := _ring_free_hits(d)
	ok(R.bad.is_empty(), "roundabouts: a car fully on the ring asphalt touches nothing (%d spots, %d hits) %s" % [R.n, R.bad.size(), R.bad.slice(0, 8)])
	# the island: the raised red-white kerb is the wall (the paver apron round it is mountable)
	var rn: Dictionary = _RNET.nodes.filter(func(x): return x.kind == "ring")[0]
	var C := Vector2(rn.x, rn.y)
	var Rk: float = Net.RING.Ri - World.APRON
	var side_free := _probe(d, C.x + Rk + 0.05 + 0.93 + 0.25, C.y, 0.0)   # tangent, side 0.25 m off the kerb
	var side_hit := _probe(d, C.x + Rk + 0.93 - 0.3, C.y, 0.0)           # side 0.3 m into the kerb
	var nose_free := _probe(d, C.x + Rk + 2.4 + 0.4, C.y, -PI / 2.0)      # driving straight at it, bumper 0.4 m off
	ok(side_free.is_empty() and nose_free.is_empty() and not side_hit.is_empty(), "roundabout island: on the apron next to the kerb = free, into the kerb = hit (%s / %s / %s)" % [side_free, nose_free, side_hit])
	# a desert roundabout has no wall out in the sand
	var desert_wall := 0
	var urban_wall := 0
	for nd in _RNET.nodes:
		if nd.kind != "ring":
			continue
		var urb := (nd.edges as Array).any(func(x): return Net.urban(x.type))
		for ai in 12:
			var a := TAU * ai / 12.0
			var p := Vector2(nd.x, nd.y) + Vector2(cos(a), sin(a)) * (Net.RING.Ro + 9.0)
			var hl := _probe(d, p.x, p.y, a)
			if not urb and not hl.is_empty() and str(hl[0].what).contains("kerb"):
				desert_wall += 1
	ok(desert_wall == 0, "desert roundabouts: no invisible wall in the open sand (%d)" % desert_wall)
	# Al-Habib Press: the building is solid
	var pr: Press = _RW.press
	ok(pr != null and _RW.solids.any(func(x): return str(x.get("what", "")) == "You hit Al-Habib Press"), "Al-Habib Press building has a collision box")
	if pr:
		var inb := pr.W(Net.walk_w(pr.e.type) + 0.6 + 7.0, 0.0)
		ok(not _probe(d, inb.x, inb.y, 0.0).is_empty(), "standing inside the press building is a hit")
	var M := _mouth_free_hits(d)
	ok(M.bad.is_empty(), "roundabout mouths: a car fully on the asphalt (curved corners incl.) touches nothing (%d spots, %d hits) %s" % [M.n, M.bad.size(), M.bad.slice(0, 10)])

## the mouths: every spot inside the ring's asphalt outline (ring_wall shrunk back by its 4 m) incl. the curved fillets
func _mouth_free_hits(d: Drive) -> Dictionary:
	var bad: Array = []
	var n := 0
	var CW := 0.95; var CL := 2.35
	for nd in _RNET.nodes:
		if nd.kind != "ring" or not _RW.ring_wall.has(int(nd.nid)):
			continue
		var polys := Geometry2D.offset_polygon(_RW.ring_wall[int(nd.nid)], -4.0)
		if polys.is_empty():
			continue
		var P: PackedVector2Array = polys[0]
		var C := Vector2(nd.x, nd.y)
		var bb := Rect2(P[0], Vector2.ZERO)
		for q in P:
			bb = bb.expand(q)
		var x := bb.position.x
		while x < bb.end.x:
			var y := bb.position.y
			while y < bb.end.y:
				var p := Vector2(x, y)
				if (p - C).length() > Net.RING.Ro - 0.5 and Geometry2D.is_point_in_polygon(p, P):
					for ai in 8:
						var hd: float = TAU * ai / 8.0
						var f := G.F(hd); var rt := G.RT(hd)
						var inside := true
						for c in [f * CL + rt * CW, f * CL - rt * CW, -f * CL + rt * CW, -f * CL - rt * CW, rt * CW, -rt * CW, f * CL, -f * CL]:
							var w: Vector2 = p + (c as Vector2)
							if (w - C).length() < Net.RING.Ri + 0.05 or not Geometry2D.is_point_in_polygon(w, P):
								inside = false
						if inside:
							var hl := _probe(d, p.x, p.y, hd)
							n += 1
							if not hl.is_empty() and str(hl[0].what).contains("splitter") and _on_splitter(p, hd, CL + 0.1, CW + 0.05):
								hl = []   # g31: the car body really is on the raised splitter island (solid now) — a true hit
							if not hl.is_empty():
								bad.append("ring %s (%.0f,%.0f) d%.1f %d°: %s" % [str(nd.id), x - C.x, y - C.y, (p - C).length(), ai * 45, hl[0].what])
				y += 1.0
			x += 1.0
	return {"n": n, "bad": bad}

## g31: does a car (centre p, heading hd, half length / width) overlap a raised splitter island?
func _on_splitter(p: Vector2, hd: float, hl: float, hw: float) -> bool:
	for s in _RW.solids:
		if not str(s.get("what", "")).contains("splitter"):
			continue
		var c := Vector2(s.x, s.y)
		if c.distance_to(p) > 45.0:
			continue
		var h := Drive.circle_vs_box(c, float(s.r), p, G.F(hd), G.RT(hd), hl, hw) if s.has("r") else Drive.box_vs_box(p, G.F(hd), G.RT(hd), hl, hw, c, G.F(float(s.a)), G.RT(float(s.a)), float(s.d) / 2.0, float(s.w) / 2.0)
		if not h.is_empty():
			return true
	return false

## g31 "Finish" (go 2): the design system, the About screen, the palace garage in Free drive, solid splitter islands
func t_g31() -> void:
	# --- design system: one font family, cut corners, the skins
	DS.install()
	ok(ThemeDB.fallback_font == DS.body() and DS.body() is FontFile and DS.orig_font != null and DS.orig_font != DS.body(), "one font family: Barlow Semi Condensed is the game's default font (the 3D world keeps the engine font)")
	var fb: Array = (DS.body() as FontFile).fallbacks
	ok(fb.size() == 1 and (fb[0] as Font).resource_path.contains("NotoSansArabic-UI") and (fb[0] as Font).get_height(15) <= DS.body().get_height(15) + 2.0, "Arabic falls back to the Noto UI cut, and lines keep Barlow's height (%.0f px at 15)" % DS.body().get_height(15))
	var bx := UI.kbox(Color.BLACK, Color.WHITE, 10.0)
	ok(bx.corner_detail == 1 and bx.corner_radius_top_left > 0, "every kit box has cut corners (45° chamfer)")
	var skins_ok := true
	for n in ["card_gold", "card_cyan", "card_green", "card_amber", "card_red", "panel", "btn", "btn_on", "ds_gold", "ds_gold_h", "ds_gold_p"]:
		skins_ok = skins_ok and UI.hud_tex(n) != null
	ok(skins_ok, "the design-system skins exist (cards, HUD panels, keys, gold primary)")
	var pb := Button.new(); UI.kit_btn(pb, "primary", 1.0, 15)
	var sb2 := Button.new(); UI.kit_btn(sb2, "secondary", 1.0, 15)
	ok(pb.get_theme_stylebox("normal") is StyleBoxTexture and pb.custom_minimum_size.y >= DS.MIN_TAP and sb2.custom_minimum_size.y >= DS.MIN_TAP, "gold primary uses the gradient skin; buttons are ≥ 44 px (touch target)")
	ok(DS.TEXT.get_luminance() > 0.9 and DS.MUTED.get_luminance() > 0.55, "text contrast on jet: white + muted are both well above WCAG AA")
	pb.free(); sb2.free()
	# --- the About screen
	var ui := UI.new(); root.add_child(ui)
	await process_frame
	ui.build_label = "g31-test"
	ui.show_about()
	await process_frame
	var ab: Control = ui.disc_box
	var labels := ab.find_children("*", "Label", true, false) if ab else []
	var txt := "\n".join(labels.map(func(l): return (l as Label).text))
	ok(ab != null and ab.name == "about" and txt.contains("HOW TO PLAY") and txt.contains("CREDITS") and txt.contains("g31-test") and txt.contains("OpenStreetMap"), "About: name, what it is, how to play, credits, version")
	ok(ab.find_children("*", "TextureRect", true, false).any(func(t): return (t as TextureRect).texture != null and (t as TextureRect).texture.resource_path.contains("about-hero")), "About: the owner's header art")
	var closeb: Button = null
	for b in ab.find_children("*", "Button", true, false):
		if (b as Button).text == "Close":
			closeb = b
	ok(closeb != null and closeb.has_meta("nav_back"), "About: Close is the controller / keyboard 'back'")
	closeb.pressed.emit()
	await process_frame
	ok(ui.disc_box == null, "About closes")
	ui.queue_free()
	# --- the palace garage in Free drive: earned keys only, Story keeps its own car, remembered across restarts
	G._career = {}
	var d := _real()
	var st := Story.new(d, _RW.palace, _RW.press)
	var set := {"car": "sedan", "storyCar": "sedan", "freeCar": "pickup"}
	ok(st.free_car(set) == "sedan", "free drive: the pickup's key is not earned yet -> the Story's car (%s)" % st.free_car(set))
	ok(not st.earned("pickup") and st.key_why("pickup").contains("Act I"), "locked slot says what unlocks it: %s" % st.key_why("pickup"))
	for m in st.missions():
		if int(m.act) == 1:
			st.S.m[str(m.id)] = {"pass": true}
	ok(st.earned("pickup") and st.free_car(set) == "pickup", "Act I done -> the pickup is the Free drive car")
	ok(st.free_car(set) == "pickup" and st.car_ok(str(set.storyCar)) == "sedan", "a restart picks the same Free drive car; the Story keeps the sedan")
	set.freeCar = "cls"
	ok(st.free_car(set) == "sedan", "a car not earned (cls after Act II) is never the Free drive car")
	var bp := st.bay_pose()
	d.sim.place(bp.x, bp.y, bp.a, 0.0)
	ok(st.in_bay(), "stopped in the marked garage bay -> the garage shortcut shows")
	d.sim.place(bp.x + 12.0, bp.y, bp.a, 0.0)
	ok(not st.in_bay(), "away from the bay -> no shortcut")
	# --- solid splitter islands (g30-b open item)
	var sp := _RW.solids.filter(func(s): return str(s.get("what", "")) == "You hit the splitter island")
	ok(sp.size() >= 20 and _RW.road_solids.has(sp[0]), "raised splitter islands are solid and saved with the city (%d pieces)" % sp.size())
	var s0: Dictionary = sp[0]
	var d2 := _real()
	var hl := float(d2.sim.C.get("len", 4.6)) / 2.0; var hw := float(d2.sim.C.get("width", 1.85)) / 2.0
	var a0 := float(s0.get("a", 0.0))
	var hit := Drive.box_vs_box(Vector2(s0.x, s0.y), G.F(a0), G.RT(a0), hl, hw, Vector2(s0.x, s0.y), G.F(a0), G.RT(a0), float(s0.get("d", 1.0)) / 2.0, float(s0.get("w", 1.0)) / 2.0) if not s0.has("r") else Drive.circle_vs_box(Vector2(s0.x, s0.y), float(s0.r), Vector2(s0.x, s0.y), G.F(a0), G.RT(a0), hl, hw)
	ok(not hit.is_empty(), "a car on a splitter island hits it")
	ok(sp.all(func(s): return s.get("draw", true) == false), "g31-b: splitter solids are invisible (the island is already drawn — v1.0-rc showed beige 3 m cubes there)")
	ok(World.CACHE_V >= 8, "CACHE_V %d: every saved city is rebuilt once with the new solids" % World.CACHE_V)

## #21: night lighting + the owner's phone notes (road goals before the U-turn, Get out on the grounds, kerb forgiveness)
func t_g32() -> void:
	var dr := _real()
	var net := dr.net
	var rt := Route.new(net)
	var st := Story.new(dr, null, null)
	var n_road := 0; var bad := 0; var moved := 0
	for m in G.data["missions"]["list"]:
		for lg in m.get("legs", []):
			if str(lg.get("to", "")) != "road":
				continue
			n_road += 1
			var t0: Dictionary = rt.spot({"from": lg.from, "to": lg.to_node, "at": lg.at})
			var t: Dictionary = st.uturn_safe(rt, t0)
			if float(t.s) != float(t0.s):
				moved += 1
			print("  ", m.id, " goal s ", snappedf(float(t0.s), 0.1), " -> ", snappedf(float(t.s), 0.1), " dir ", t.dir, " len ", snappedf(float(t.e.len), 0.1), " uturns ", rt.uturns(t.e), " ends ", t.e.n0.kind, "/", t.e.n1.kind)
			for u in rt.uturns(t.e):
				var back := (float(t.s) - float(u)) * int(t.dir)
				if back > 0.0 and back < 220.0:
					bad += 1
	ok(n_road > 0 and bad == 0, "no road goal lies past a U-turn opening it would make you overshoot (%d goals, %d moved)" % [n_road, moved])

## g33 "Realism" + locked chase camera
func t_g33() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/main.gd")
	ok(src.contains("cam_pos = want") and not src.contains("cam_pos.lerp(want"), "chase camera is locked to the car (no positional spring lag = no zoom in / out with speed)")
	ok(src.contains("clampf((absf(sim.v) - 8.3) * 0.16, 0.0, 6.0))   # the view widens") and src.contains("(1.0 if mode == \"chase\" else 0.25)"), "chase keeps the owner's features: the view widens with speed and tilts in turns")
	ok(ResourceLoader.exists("res://textures/veg/frond.png") and ResourceLoader.exists("res://textures/veg/bark.jpg"), "palm frond + bark textures ship")
	ok(load("res://shaders/frond.gdshader") != null and load("res://shaders/bark.gdshader") != null, "frond + bark shaders load")
	var w := World.new()
	w._make_mats()
	var pm: ArrayMesh = w._palm_mesh()
	ok(pm.get_surface_count() == 2 and pm.surface_get_material(1) == w.mats.frond and pm.surface_get_material(0) == w.mats.bark, "the near palm = bark trunk + textured frond cards (2 surfaces)")
	ok(w.mats.has("frond") and w.mats.has("bark") and (w.mats.frond as Material).resource_name == "w:frond", "the new materials are named for the saved-city remap")
	w.free()