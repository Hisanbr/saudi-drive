class_name CarSim
extends RefCounted
## Your car's physics — an exact port of the web game's "Classic" model (js/src/11-physics.js) plus the gearbox
## (09-audio-feel gearboxStep) and the ignition / P R N D rules (10-input). Pure maths on the 2D map plane, so the
## feel numbers match the web version exactly and the tests are repeatable. Godot draws the body lean on top (Player).
## Tuning numbers come from data/tuning.json and data/cars.json — never type them here.

signal message(text: String, secs: float)

var C: Dictionary          # car data (cars.json)
var TP: Dictionary         # tuning.pedal
var ST: Dictionary         # tuning.steer (g24: tyre limit, yaw build-up)
# state (names as on the web: P.x, P.y, P.a, P.v, P.steer ...)
var x := 0.0
var y := 0.0
var a := 0.0               # heading, 0 = north, + clockwise
var v := 0.0               # m/s, + forward
var steer := 0.0           # -1..1, what the front wheels do (eased towards the wheel)
var engine := false
var park := true
var sel := "P"
var gear := 0              # 1 = D, -1 = R, 0 = P/N
var cranking := false
var braking := false
var g_ped := 0.0           # player's throttle after the curve (0 under creep / autopilot)
var push := Vector2.ZERO   # crash slide (m/s)
var spin := 0.0            # crash spin (rad/s)
var yaw_rate := 0.0
var slide := 0.0           # g24: 0..1 how far past the front tyres' limit (understeer): squeal, wheel buzz, tests
var turn_ask := 0.0        # g24: side force the wheel asks for (m/s²) before the tyre limit
var drift := 0.0           # #22: how far the nose points past the way the car is travelling (rad, + = to the right)
# gearbox / engine (SG on the web)
var rpm := 0.0
var gi := 1
var cut := 0.0
var start_t := 0.0
var lim_t := 0.0
var up_shift := false
# feel (FEEL on the web): smoothed accelerations for lean, camera, squeal
var feel_lon := 0.0
var feel_lat := 0.0
var feel_gas := 0.0
var hard_brake_vib := false
var _vib_t := 0.0
var auto := false          # autopilot drives (no creep, no brake-beats-gas, starts itself)

func _init(car: Dictionary) -> void:
	C = car
	TP = G.tuning().get("pedal", {})
	ST = G.tuning().get("steer", {})

func kmax() -> float:
	return float(C.get("steer", 1.0)) / 4.6

static func steer_gain(av: float) -> float:
	return 2.3 * clampf(av / 1.5, 0.0, 1.0) / (1.0 + av * 0.065)

func gas_curve(p: float) -> float:
	return 0.0 if p <= 0.02 else pow(p, float(TP.get("gasExp", 0.9)))

func creep_v() -> float:
	return float(TP.get("creepKmh", 7)) / 3.6

func hold_loss(sp: float, g: float) -> float:
	return float(TP.get("holdMax", 0.6)) * pow(minf(1.0, maxf(0.0, sp) / float(TP.get("holdV", 28))), float(TP.get("holdExp", 0.7))) * (1.0 - g)

## curvature (1/m) the car follows with the wheel as it is now (aids, practice panel, tests)
func preview_k() -> float:
	var av := maxf(absf(v), 1.5)
	return clampf(steer * steer_gain(av) * float(C.steer) / av, -kmax(), kmax())

## #23: how far the front wheels / the cockpit wheel are SHOWN turned (-1..1). With the stick, `steer` is only the small
## part of the old wheel range that the car needs, so show the bend itself (full = tightest circle), a little enlarged
var stick := false
var shown := 0.0
func _show_step(dt: float) -> void:
	var tg := steer
	if stick:
		var r := clampf(preview_k() / kmax(), -1.0, 1.0)
		tg = signf(r) * pow(absf(r), 0.7)
	shown += (tg - shown) * (1.0 - exp(-(14.0 if stick else 40.0) * dt))

var sand_k := 1.0   # g5-b: packed sand at the edge of town drags less than desert sand (set by Drive)

## one fixed step. pedal_gas / pedal_brake = 0..1 (raw pedal), target_steer = -1..1, sand = off the road in the sand
func step(dt: float, pedal_gas: float, pedal_brake: float, target_steer: float, sand := false) -> void:
	var tgt := clampf(target_steer, -1.0, 1.0)
	var want := (tgt - steer) * (1.0 - exp(-9.0 * dt))
	var mx := (3.4 / (1.0 + absf(v) * 0.035)) * dt
	steer += clampf(want, -mx, mx)
	_show_step(dt)
	if auto and (not engine or gear == 0):
		engine = true; park = false
		if gear == 0:
			gear = 1
		sel = "D" if gear > 0 else "R"
	var br := clampf(pedal_brake, 0.0, 1.0)
	var gp := 0.0 if (br > 0.08 and not auto) else clampf(gas_curve(pedal_gas) if not auto else pedal_gas, 0.0, 1.0)
	if park:
		br = 1.0
	var drive := engine and gear != 0
	var g := gp if drive else 0.0
	g_ped = gp if (drive and not auto) else 0.0
	if drive and br == 0.0 and not auto:
		g = maxf(g, 0.18 * clampf((creep_v() - absf(v)) / 0.6, 0.0, 1.0))
	var Vt := float(C.top) / 3.6
	var av0 := absf(v)
	var resist := 0.16 + 0.00034 * av0 * av0 + ((2.2 + 0.006 * av0 * av0) * sand_k if sand else 0.0)
	var nv := v
	if br > 0.0:
		var b := (float(C.brake) * br + resist) * dt
		nv = 0.0 if absf(nv) <= b else nv - signf(nv) * b
	elif g > 0.0:
		if gear > 0:
			if nv < 0.0:
				nv = minf(0.0, nv + 7.0 * g * dt)
			else:
				# #22 (owner: "a family sedan should not easily reach 160+"): everyday cars run out of breath above 100 km/h
				# (cars.json `fade`: share of the pull lost by the top speed; 0 = sports car). Town feel unchanged (0-100 the
				# same); sedan 0-160 ~30 s, flat out ~165 km/h
				var pull := float(C.accel) * g * maxf(0.0, 1.0 - pow(nv / (Vt * 1.12), 2.2))
				if nv > 27.78 and float(C.get("fade", 0.0)) > 0.0:
					pull *= maxf(0.0, 1.0 - float(C.fade) * pow(minf(1.0, (nv - 27.78) / maxf(1.0, Vt - 27.78)), 1.3))
				nv += (pull - resist - (hold_loss(nv, g) if g_ped > 0.0 else 0.0)) * dt
				nv = maxf(0.0, nv)
		else:
			if nv > 0.0:
				nv = maxf(0.0, nv - 7.0 * g * dt)
			else:
				nv = maxf(-5.0, nv - 2.2 * g * dt)
	else:
		var drag := (resist + 0.75) * dt
		nv = 0.0 if absf(nv) <= drag else nv - signf(nv) * drag
	var lon_a := (nv - v) / dt
	feel_lon += (lon_a - feel_lon) * (1.0 - exp(-6.0 * dt))
	_vib_t -= dt
	hard_brake_vib = false
	if lon_a < -11.0 and absf(nv) > 6.0 and _vib_t <= 0.0:
		hard_brake_vib = true; _vib_t = 1.2
	feel_gas = gp if engine else 0.0
	v = nv
	braking = pedal_brake > 0.0 and not park
	gearbox_step(dt)
	var av := absf(v)
	# what the wheel asks for (the web model): turn rate from the wheel, the steering lock (smallest circle) on top
	var ask := steer * steer_gain(av) * float(C.steer) * (signf(v) if v != 0.0 else 1.0)
	ask = clampf(ask, -av * kmax(), av * kmax())
	# g24: the tyre limit — past it the fronts slide (understeer): less turn the more you crank, squeal, speed scrubs off
	var yt := ask
	slide = 0.0; turn_ask = absf(ask) * av
	if auto:
		# the autopilot is a test robot tuned on the old instant model (map / rule tests in traffic): it keeps it
		if av > 3.0:
			yt = clampf(ask, -8.5 / av, 8.5 / av)
		yaw_rate = yt
	elif av > 3.0:
		var lim := float(ST.get("grip", 8.5)) * float(C.get("grip", 1.0))
		lim *= 1.0 + float(ST.get("brakeTurn", 0.06)) * br - float(ST.get("gasTurn", 0.05)) * g
		if turn_ask > lim:
			var r := turn_ask / lim
			var plough := 1.0 - float(ST.get("plough", 0.14)) * minf(1.0, (r - 1.0) / float(ST.get("ploughSpan", 0.8)))
			yt = signf(ask) * lim * plough / av
			slide = clampf((r - 1.0) / 0.5, 0.0, 1.0)
			var sc := float(ST.get("scrub", 0.35)) * (minf(turn_ask, 2.0 * lim) - lim * plough) * dt
			v = signf(v) * maxf(0.0, av - sc); av = absf(v)
	# g24: the car takes a moment to start turning at speed (tyres build side force); at walking pace it is instant
	if not auto:
		var tau := float(ST.get("yawLag0", 0.03)) + float(ST.get("yawLagV", 0.0042)) * av
		yaw_rate += (yt - yaw_rate) * (1.0 - exp(-dt / maxf(tau, 0.001)))
	# #22 (owner: "add drift, but not too much"): past the tyre limit above ~40 km/h the REAR lets go a little — the nose
	# swings into the turn (up to driftMax, ~11°) while the car keeps travelling along its path; gas or brake in the
	# slide adds to it, counter-steering catches it, grip brings it back. Speed scrubs off while sideways.
	var d0 := drift
	if not auto:
		var dmax := float(ST.get("driftMax", 0.2))
		var dtg := 0.0
		if slide > 0.0 and v > 0.0 and av * 3.6 > float(ST.get("driftKmh", 40.0)):
			dtg = signf(ask) * dmax * minf(1.0, slide * (0.55 + 0.45 * maxf(g, br)))
			if steer * dtg < -0.05:
				dtg *= 0.3
		var rate := float(ST.get("driftIn", 2.5)) if absf(dtg) > absf(drift) else float(ST.get("driftOut", 2.0)) * (1.8 if steer * drift < 0.0 else 1.0)
		drift += (dtg - drift) * (1.0 - exp(-rate * dt))
		if av < 3.0:
			drift *= exp(-8.0 * dt)
		if absf(drift) > 0.01:
			v = signf(v) * maxf(0.0, av - float(ST.get("driftScrub", 1.4)) * absf(drift) * dt * av * 0.1); av = absf(v)
	else:
		drift = 0.0
	a = G.wrapA(a + yaw_rate * dt + (drift - d0))
	var f := G.F(a - drift)
	x += f.x * v * dt; y += f.y * v * dt
	feel_lat += (v * yaw_rate - feel_lat) * (1.0 - exp(-8.0 * dt))
	if push != Vector2.ZERO:
		x += push.x * dt; y += push.y * dt
		push *= exp(-3.5 * dt)
		if push.length() < 0.05:
			push = Vector2.ZERO
	if spin != 0.0:
		a = G.wrapA(a + spin * dt); spin *= exp(-2.2 * dt)
		if absf(spin) < 0.02:
			spin = 0.0

func gearbox_step(dt: float) -> void:
	var SD: Dictionary = C.sound
	var kpr: Array = SD.kpr
	var kmh := absf(v) * 3.6
	var gas := feel_gas
	var idle := float(SD.get("idle", 780))
	var red := float(SD.redline)
	var nG := kpr.size() - 1
	start_t = maxf(0.0, start_t - dt)
	cut = maxf(0.0, cut - dt)
	if cranking and start_t <= 0.0:
		cranking = false; engine = true; rpm = idle * 1.6
		message.emit("Engine on ✓ Hold the brake and shift to D", 2.6)
	var target := 0.0
	if not engine:
		target = (250.0 + 150.0 * sin(start_t * 40.0)) if start_t > 0.0 else 0.0
	elif gear == 0:
		target = idle + gas * (red * 0.9 - idle)
	else:
		var rpm_at := func(g: int) -> float: return (kmh / float(kpr[g])) * 1000.0
		var ng := clampi(gi, 1, nG)
		var up_at := 1700.0 + (red * 0.92 - 1700.0) * pow(gas, 1.4)
		if gear < 0 or kmh < 2.0:
			ng = 1
		else:
			while ng < nG and rpm_at.call(ng) > up_at and rpm_at.call(ng + 1) > 1150.0:
				ng += 1
			while ng > 1 and (rpm_at.call(ng) < 1050.0 or (gas > 0.8 and rpm_at.call(ng - 1) < red * 0.85 and rpm_at.call(ng) < red * 0.5)):
				ng -= 1
		if ng != gi:
			if ng > gi:
				cut = 0.13; up_shift = true
			elif braking:
				rpm += (red - idle) * 0.12
			gi = ng
		target = maxf(rpm_at.call(gi), maxf(idle, (idle + gas * 1700.0 * clampf(1.0 - kmh / 20.0, 0.0, 1.0)) if gi == 1 else 0.0))
		if gas > 0.9 and kmh > float(C.top) * 0.97:
			target = red * 1.02
	rpm += (target - rpm) * (1.0 - exp(-((7.0 + gas * 6.0) if target > rpm else 5.0) * dt))
	lim_t = (lim_t + dt) if (engine and rpm > red * 0.995) else 0.0

# ---- ignition + P R N D (rules exactly as js/src/10-input.js)
func select_gear(s: String, brake_held: bool) -> bool:
	if s == sel:
		return false
	if not engine and s != "P" and s != "N":
		message.emit("Start the engine first: hold the brake and tap 🔑", 2.4); return false
	if park and not brake_held:
		message.emit("Hold the brake to shift out of P", 2.0); return false
	var moving := absf(v) > 0.6
	if moving and (s == "P" or s == "R" or (s == "D" and gear < 0)):
		message.emit("Stop first, then change gear", 1.6); return false
	sel = s; park = s == "P"; gear = 1 if s == "D" else (-1 if s == "R" else 0)
	return true

func toggle_gear(brake_held: bool) -> bool:
	return select_gear("D" if sel == "R" else "R", brake_held)

func ignition(brake_held: bool) -> void:
	if engine:
		if not park or absf(v) > 0.5:
			message.emit("Stop and put it in P first, then switch off", 2.0); return
		engine = false; message.emit("Engine off", 1.4); return
	if cranking:
		return
	if not park and gear != 0:
		message.emit("Put it in P to start the engine", 2.0); return
	if not brake_held:
		message.emit("Hold the brake, then tap 🔑 START", 2.2); return
	cranking = true; start_t = float(C.sound.get("crank", 0.75))   # v0.95: each car its own crank time (its start recording)

## ready to drive (test hook SDZ.start on the web): engine on, D
func ready_to_drive() -> void:
	engine = true; park = false; sel = "D"; gear = 1; rpm = float(C.sound.get("idle", 780))

func place(px: float, py: float, heading: float, speed := 0.0) -> void:
	x = px; y = py; a = heading; v = speed; steer = 0.0; push = Vector2.ZERO; spin = 0.0; yaw_rate = 0.0; slide = 0.0; drift = 0.0
	if not park:
		gear = 1 if gear >= 0 else gear
