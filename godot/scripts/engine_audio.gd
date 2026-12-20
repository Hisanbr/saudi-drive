class_name EngineAudio
extends Node
## Car sounds — the web's Sound v2 (js/src/09-audio-feel.js): two recorded V8 loops (idle ~930 rpm, high ~4,830 rpm)
## crossfaded and pitched by rpm, load (gas) opens a low-pass filter and raises the volume, overrun muffled, a short cut at
## each up-shift, rev limiter, crackles on lift-off (car sound.pops), turbo whistle + blow-off (sound.turbo), wind ∝ v²,
## road rumble (×3 on sand), tyre squeal, impact, starter, indicator tick, horn held as long as you hold it, and a cabin
## low-pass in the cockpit / driver views.
## v0.95 sound pack (tools/sound-pack.py): real recordings — a car with sound.loops has several engine loops crossfaded by
## rpm (each pitched by rpm / its own rpm), its own start (crank + catch) and shut-off recordings, its own held horn
## (attack + looping sustain, short fade on release), and real indicator / belt / gear / door / key clicks.

var low := AudioStreamPlayer.new()
var high := AudioStreamPlayer.new()
var wind := AudioStreamPlayer.new()
var rumble := AudioStreamPlayer.new()
var squeal := AudioStreamPlayer.new()
var whistle := AudioStreamPlayer.new()
var horn := AudioStreamPlayer.new()
var starter := AudioStreamPlayer.new()
var oneshots: Array = []
var bus_eng := 0
var bus_master := 0
var lp_eng: AudioEffectLowPassFilter
var lp_cabin: AudioEffectLowPassFilter
var C: Dictionary
var on := true
var _gas_prev := 0.0
var _pop_t := 0.0
var _pops_left := 0
var sfx := {}
var own := false   # this car has its own engine loops (then they play at their real pitch: base 1.0)
var loops: Array = []      # v0.95: [{p: AudioStreamPlayer, rpm}] (sound.loops)
var start_snd := AudioStreamPlayer.new()
var stop_snd := AudioStreamPlayer.new()
var _was_on := false
var _was_crank := false
var _ign := 1.0            # engine loops fade in after the catch (the start recording carries the catch)
var _off_t := 0.0          # run-down after switch-off (cars without a shut-off recording)
var _off_rpm := 0.0
var _horn_db := -4.0
const OFF_T := 0.7

const R_LOW := 930.0
const R_HIGH := 4830.0

func setup(car: Dictionary) -> void:
	C = car
	# one "Engine" bus for the whole game (v0.75 fix: a car change used to add another bus + another cabin filter each time,
	# and the players kept feeding the first bus, so the load filter of the new car did nothing)
	bus_eng = AudioServer.get_bus_index("Engine")
	if bus_eng < 0:
		AudioServer.add_bus(); bus_eng = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_eng, "Engine"); AudioServer.set_bus_send(bus_eng, "Master")
	while AudioServer.get_bus_effect_count(bus_eng) > 0:
		AudioServer.remove_bus_effect(bus_eng, 0)
	lp_eng = AudioEffectLowPassFilter.new(); lp_eng.cutoff_hz = 2500
	AudioServer.add_bus_effect(bus_eng, lp_eng)
	while AudioServer.get_bus_effect_count(0) > 0:
		AudioServer.remove_bus_effect(0, 0)
	lp_cabin = AudioEffectLowPassFilter.new(); lp_cabin.cutoff_hz = 20000
	AudioServer.add_bus_effect(0, lp_cabin)
	# v0.75: each car its own engine (cars.js sound.engine -> audio/eng-<engine>-low/high.ogg, made at exactly R_LOW / R_HIGH
	# by tools/engine-synth.py); without one, the recorded V8 (CLS)
	var LP: Array = C.sound.get("loops", [])
	if LP.size() >= 2:
		# v0.95: recorded loops (low / high = the first and last, for the older tests + code)
		own = true
		low.free(); high.free()
		for L in LP:
			var p := AudioStreamPlayer.new()
			p.stream = _loop_wav("res://audio/%s.wav" % L.f, 0.0); p.bus = "Engine"; p.volume_db = -80; add_child(p)
			loops.append({"p": p, "rpm": float(L.rpm)})
		low = loops[0].p; high = loops[loops.size() - 1].p
	else:
		var en: String = str(C.sound.get("engine", ""))
		own = en != "" and ResourceLoader.exists("res://audio/eng-%s-low.ogg" % en)
		var lo: AudioStream = load("res://audio/eng-%s-low.ogg" % en if own else "res://audio/eng-low-v1.ogg")
		var hi: AudioStream = load("res://audio/eng-%s-high.ogg" % en if own else "res://audio/eng-high-v1.ogg")
		for pr in [[low, lo], [high, hi]]:
			var s: AudioStream = pr[1]
			if s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			pr[0].stream = s; pr[0].bus = "Engine"; pr[0].volume_db = -80; add_child(pr[0])
	wind.stream = _noise(2.0, 0.0, true); wind.volume_db = -80; add_child(wind)
	rumble.stream = _noise(2.0, 0.92, true); rumble.volume_db = -80; add_child(rumble)
	var sk: AudioStream = load("res://audio/skid.mp3")
	if sk is AudioStreamMP3:
		(sk as AudioStreamMP3).loop = true
	squeal.stream = sk; squeal.volume_db = -80; add_child(squeal)
	whistle.stream = _tone([5200.0], 1.0, 0.25, true); whistle.volume_db = -80; whistle.bus = "Engine"; add_child(whistle)
	var hn: String = str(C.sound.get("horn", ""))
	if hn != "" and ResourceLoader.exists("res://audio/%s.wav" % hn):
		horn.stream = _loop_wav("res://audio/%s.wav" % hn, float(C.sound.get("hornLoop", 0.0))); _horn_db = -3.0
	else:
		horn.stream = _tone([415.0, 520.0], 1.0, 0.5, true, true); _horn_db = -6.0
	horn.volume_db = _horn_db; add_child(horn)
	starter.stream = _starter(); starter.volume_db = -4; add_child(starter)
	for pr in [[start_snd, "start"], [stop_snd, "stop"]]:
		var f: String = str(C.sound.get(pr[1], ""))
		if f != "" and ResourceLoader.exists("res://audio/%s.ogg" % f):
			pr[0].stream = load("res://audio/%s.ogg" % f)
		pr[0].volume_db = -2.0; add_child(pr[0])
	sfx.impact = load("res://audio/impact.mp3")
	sfx.tick = _click(2600.0, 0.012); sfx.tock = _click(1900.0, 0.012)
	# v0.95 recorded clicks (fall back to the made-in-code ones)
	for nm in ["tick", "tock", "stalk", "belt-on", "belt-off", "gear", "door", "key"]:
		if ResourceLoader.exists("res://audio/%s.ogg" % nm):
			sfx[nm.replace("-", "_")] = load("res://audio/%s.ogg" % nm)
	sfx.pop = _noise(0.05, 0.6, false)
	sfx.blow = _noise(0.35, 0.2, false)
	sfx.thump = _tone([70.0, 40.0], 0.22, 0.9, false)
	sfx.good = _notes([[784.0, 0.0, 0.16], [1046.5, 0.12, 0.3]], 0.35)      # soft 2-note chime (web good-job chime)
	sfx.fine = _notes([[330.0, 0.0, 0.18], [247.0, 0.16, 0.36]], 0.55)      # low two-tone
	sfx.mistake = _notes([[440.0, 0.0, 0.2]], 0.35)
	sfx.over = _notes([[1318.0, 0.0, 0.08]], 0.25)                          # over-limit beep
	# v0.85 traffic horns: recorded ones if they are in audio/ (owner's Drive, licence-checked), else synthesized
	sfx.honk_car = _tone([420.0, 525.0], 0.45, 0.5, false, true)
	sfx.honk_long = _tone([400.0, 500.0], 1.1, 0.5, false, true)
	sfx.honk_truck = _tone([290.0, 365.0], 0.6, 0.5, false, true)
	for pr in [["honk_car", "horn-car"], ["honk_long", "horn-car2"], ["honk_truck", "horn-truck"]]:
		for ext in ["ogg", "mp3", "wav"]:
			var hp := "res://audio/%s.%s" % [pr[1], ext]
			if ResourceLoader.exists(hp):
				sfx[pr[0]] = load(hp); break
	for i in 6:
		var p := AudioStreamPlayer.new(); add_child(p); oneshots.append(p)
	for p in [low, high, wind, rumble, squeal, whistle]:
		p.play()
	for L in loops:
		if not L.p.playing:
			L.p.play()

func play(name: String, vol_db := 0.0, pitch := 1.0) -> void:
	if not on or not sfx.has(name):
		return
	for p in oneshots:
		if not p.playing:
			p.stream = sfx[name]; p.volume_db = vol_db; p.pitch_scale = pitch; p.play(); return

## each frame: sim = your car, cabin = cockpit / driver view, horn_on held, onsand
func update(sim: CarSim, dt: float, cabin: bool, horn_on: bool, onsand: bool, active: bool) -> void:
	var live := on and active
	var SD: Dictionary = C.sound
	var red := float(SD.redline)
	var rpm := sim.rpm
	var gas := sim.feel_gas
	var engine_audible := live and (sim.engine or sim.cranking)
	# v0.95: key, start recording (crank + catch), engine loops fade in after the catch; shut-off recording or a run-down
	if sim.cranking and not _was_crank and live:
		play("key", -6.0)
		if start_snd.stream:
			start_snd.play()
	if sim.engine and not _was_on:
		_ign = 0.0 if (start_snd.stream and _was_crank) else 1.0
		stop_snd.stop(); _off_t = 0.0
	if _was_on and not sim.engine and live:
		play("key", -8.0)
		if stop_snd.stream:
			stop_snd.play(); _off_t = 0.0
		else:
			_off_t = OFF_T; _off_rpm = maxf(rpm, float(SD.get("idle", 750)))
	if not live:
		start_snd.stop(); stop_snd.stop(); _off_t = 0.0
	_was_crank = sim.cranking; _was_on = sim.engine
	_ign = minf(1.0, _ign + dt / 0.45)
	var run_down := 0.0
	if _off_t > 0.0 and not sim.engine:
		_off_t = maxf(0.0, _off_t - dt)
		run_down = pow(_off_t / OFF_T, 1.5)
		rpm = _off_rpm * (0.3 + 0.7 * _off_t / OFF_T); engine_audible = live
	# starter (made in code) only for cars without a start recording
	if sim.cranking and not starter.playing and live and not start_snd.stream:
		starter.play()
	if not engine_audible or rpm < 50.0 or (sim.cranking and start_snd.stream):
		low.volume_db = -80; high.volume_db = -80; whistle.volume_db = -80
		for L in loops:
			L.p.volume_db = -80
	else:
		var base := 1.0 if own else float(SD.get("base", 1.0))
		var k := clampf((rpm - R_LOW) / (R_HIGH - R_LOW), 0.0, 1.0)
		var load_k := clampf(gas, 0.0, 1.0)
		var vol := 0.55 + 0.45 * load_k
		if sim.cut > 0.0:
			vol *= 0.35
		if sim.lim_t > 0.0:
			vol *= 0.6 + 0.4 * absf(sin(sim.lim_t * 45.0))
		vol *= _ign if sim.engine else run_down
		if loops.size() > 0:
			var i := 0
			while i < loops.size() - 2 and rpm > float(loops[i + 1].rpm):
				i += 1
			var ra := float(loops[i].rpm); var rb := float(loops[i + 1].rpm)
			var kk := clampf((rpm - ra) / (rb - ra), 0.0, 1.0)
			for j in loops.size():
				var L: Dictionary = loops[j]
				var g := 0.0
				if j == i:
					g = cos(kk * PI / 2)
				elif j == i + 1:
					g = sin(kk * PI / 2)
				L.p.volume_db = linear_to_db(maxf(0.0001, vol * g))
				L.p.pitch_scale = clampf(rpm / float(L.rpm), 0.3, 4.0)
		else:
			low.pitch_scale = clampf(rpm / R_LOW * base, 0.3, 4.0)
			high.pitch_scale = clampf(rpm / R_HIGH * base, 0.3, 4.0)
			low.volume_db = linear_to_db(maxf(0.0001, vol * cos(k * PI / 2)))
			high.volume_db = linear_to_db(maxf(0.0001, vol * sin(k * PI / 2)))
		# load opens the filter; overrun (off the gas at high revs) is muffled
		var cut := 700.0 + 5200.0 * load_k + 2600.0 * (rpm / red) * (0.35 + 0.65 * load_k)
		lp_eng.cutoff_hz = lerpf(lp_eng.cutoff_hz, cut, 1.0 - exp(-10.0 * dt))
		var turbo := float(SD.get("turbo", 0.0))
		whistle.volume_db = linear_to_db(maxf(0.0001, turbo * 0.05 * load_k * clampf((rpm - 2200.0) / 2500.0, 0.0, 1.0)))
		whistle.pitch_scale = 0.7 + rpm / red * 0.6
		# lift-off: crackles + blow-off
		if _gas_prev > 0.6 and gas < 0.1 and rpm > 3000.0:
			_pops_left = roundi(float(SD.get("pops", 0.0)) * 6.0)
			if turbo > 0.3:
				play("blow", -10.0 + turbo * 4.0, 1.0)
		_pop_t -= dt
		if _pops_left > 0 and _pop_t <= 0.0:
			_pops_left -= 1; _pop_t = randf_range(0.04, 0.13)
			play("pop", -6.0, randf_range(0.7, 1.3))
	_gas_prev = gas
	var v := absf(sim.v)
	wind.volume_db = linear_to_db(maxf(0.0001, minf(0.5, v * v * 0.00028))) if live else -80.0
	wind.pitch_scale = clampf(0.7 + v * 0.02, 0.7, 1.6)   # #18: the wind rises in pitch with speed (speed feel)
	rumble.pitch_scale = clampf(0.75 + v * 0.012, 0.75, 1.3)
	rumble.volume_db = linear_to_db(maxf(0.0001, minf(0.6, v * 0.012 * (3.0 if onsand else 1.0)))) if live else -80.0
	var lat := absf(sim.feel_lat)
	# g24: past the tyre limit (understeer) the fronts squeal even when the car hardly turns
	squeal.volume_db = linear_to_db(clampf(maxf((lat - 5.5) / 3.0, 0.25 + maxf(sim.slide, absf(sim.drift) * 3.0) * 0.55 if maxf(sim.slide, absf(sim.drift) * 3.0) > 0.02 else 0.0), 0.0001, 0.8)) if live and v > 3.0 else -80.0
	# horn: sounds as long as it is held (looping sustain), short fade on release
	if horn_on and live:
		if not horn.playing or horn.volume_db < _horn_db - 0.5:
			horn.volume_db = _horn_db; horn.play()
	elif horn.playing:
		horn.volume_db -= dt * 400.0
		if horn.volume_db < -40.0:
			horn.stop(); horn.volume_db = _horn_db
	lp_cabin.cutoff_hz = 2400.0 if cabin else 20000.0

## a recorded WAV that loops from `from_s` to its end (v0.95 engine loops + horns)
func _loop_wav(path: String, from_s: float) -> AudioStream:
	var w: AudioStream = load(path)
	if w is AudioStreamWAV:
		var a := (w as AudioStreamWAV).duplicate() as AudioStreamWAV
		var n := int(round(a.get_length() * a.mix_rate))
		a.loop_mode = AudioStreamWAV.LOOP_FORWARD; a.loop_begin = int(from_s * a.mix_rate); a.loop_end = n
		a.set_meta("src", path)
		return a
	return w

# ---------------------------------------------------------------- tiny synths (16-bit mono WAV)
func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = 22050; w.stereo = false
	var b := PackedByteArray(); b.resize(samples.size() * 2)
	for i in samples.size():
		b.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	w.data = b
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = samples.size()
	return w

func _noise(secs: float, lowpass: float, loop: bool) -> AudioStreamWAV:
	var n := int(22050 * secs)
	var s := PackedFloat32Array(); s.resize(n)
	var y := 0.0
	for i in n:
		y = lowpass * y + (1.0 - lowpass) * randf_range(-1.0, 1.0)
		var env := 1.0 if loop else pow(1.0 - float(i) / n, 2.0)
		s[i] = y * env * (3.0 if lowpass > 0.8 else 1.0)
	return _wav(s, loop)

func _tone(freqs: Array, secs: float, vol: float, loop: bool, square := false) -> AudioStreamWAV:
	var n := int(22050 * secs)
	var s := PackedFloat32Array(); s.resize(n)
	for i in n:
		var t := float(i) / 22050.0
		var v := 0.0
		if freqs.size() == 2 and not square and not loop:
			var f := lerpf(freqs[0], freqs[1], t / secs)
			v = sin(TAU * f * t) * pow(1.0 - t / secs, 2.0)
		else:
			for f in freqs:
				var ph := sin(TAU * float(f) * t)
				v += (signf(ph) * 0.6 + ph * 0.4) if square else ph
			v /= freqs.size()
		s[i] = v * vol
	return _wav(s, loop)

func _notes(notes: Array, vol: float) -> AudioStreamWAV:
	## [[freq, start, end], ...] soft sine notes with a gentle fade
	var end := 0.0
	for n in notes:
		end = maxf(end, float(n[2]))
	var N := int(22050 * (end + 0.05))
	var s := PackedFloat32Array(); s.resize(N)
	for n in notes:
		var f: float = n[0]; var a: int = int(22050 * float(n[1])); var b: int = int(22050 * float(n[2]))
		for i in range(a, mini(b, N)):
			var t := float(i - a) / 22050.0
			var len := float(b - a) / 22050.0
			var env := minf(1.0, t * 60.0) * pow(1.0 - t / len, 1.5)
			s[i] += sin(TAU * f * t) * env * vol
	return _wav(s, false)

func _click(f: float, secs: float) -> AudioStreamWAV:
	var n := int(22050 * secs)
	var s := PackedFloat32Array(); s.resize(n)
	for i in n:
		s[i] = sin(TAU * f * i / 22050.0) * (1.0 - float(i) / n) * 0.5
	return _wav(s, false)

func _starter() -> AudioStreamWAV:
	var n := int(22050 * 0.8)
	var s := PackedFloat32Array(); s.resize(n)
	for i in n:
		var t := float(i) / 22050.0
		var wob := 0.5 + 0.5 * sin(TAU * 11.0 * t)
		s[i] = (sin(TAU * 95.0 * t) * 0.5 + randf_range(-0.3, 0.3)) * wob * 0.6 * minf(1.0, (0.8 - t) * 6.0)
	return _wav(s, false)
