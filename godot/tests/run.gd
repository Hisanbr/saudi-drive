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
	var names := OS.get_cmdline_user_args()
	if names.is_empty():
		names = ["data", "net"]
	for n in names:
		print("== ", n)
		call("t_" + n)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)

func t_data() -> void:
	ok(G.data["cars"]["cars"].size() == 5, "5 cars")
	ok(G.data["rules"]["fines"].size() == 17, "17 fines")
	ok(G.data["rules"]["mistakes"].size() == 16, "16 mistakes (rules.js lists keepright twice)")
	ok(G.data["signs"]["svg"].size() == 104, "104 signs (%d)" % G.data["signs"]["svg"].size())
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
	ct.step(STEP, 0.0, 0.0, 1.0)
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

func _drive() -> Drive:
	var net := Net.new().build(G.data["map-jeddah"])
	var w := World.new(); w.build(net, "low")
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
	for i in roundi(3.0 / STEP):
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
	var sh: Rect2 = c.rects.shifter.r
	var got := []
	c.tapped.connect(func(w, a): got.append([w, a]))
	c._down(4, Vector2(sh.get_center().x, sh.position.y + sh.size.y * 0.9)); c._up(4)
	c._down(5, Vector2(sh.get_center().x, sh.position.y + sh.size.y * 0.1)); c._up(5)
	ok(got.size() == 2 and got[0][1] == "D" and got[1][1] == "K", "shifter: bottom cell = D, top cell = key (%s)" % [got])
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
	var h := clampf(390 * 0.27, 96, 200)
	var w := minf(span.y - span.x, h * 3.6)
	var dash := Rect2(Vector2((span.x + span.y) / 2 - w / 2, 390 - h), Vector2(w, h))
	var hitc := []
	for id in c.rects:
		if c.rects[id].r.intersects(dash):
			hitc.append(id)
	ok(hitc.is_empty() and w > 250, "cockpit dashboard (%d px wide) covers no control %s" % [w, hitc])
	ok(absf(float(G.tune("view.quickLook", 0)) - 1.0) < 0.001, "quick look turns 1.0 rad (~57°), from tuning.json")
	c.queue_free()

func t_car() -> void:
	for k in ["cls", "sedan", "pickup", "hatch", "suv"]:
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
