extends RefCounted
class_name Walker
## M3: walking in first person (no body): position on the ground, turn + look up/down, slides along walls.
## The eye is always EYE metres above the floor (floors are flat), so you can never fall through it.
## Obstacles: axis-aligned boxes (Rect2), circles {c, r} and turned boxes {c, a, hl, hw} (the parked car), all in world
## metres (x east, y north). `area` keeps you inside (Zone A outdoors, or the room you are in).

const EYE := 1.65
const R := 0.3            # your own radius
const SPEED := 6.5        # m/s at full stick (First Hour: 1.9 was "insufferable"; chat #06: 4.2 still slow)
const RUN := 11.0         # m/s jogging: the stick pushed near its edge for a moment
const JOG_ON := 0.85      # chat #06: stick past this for JOG_T s = jog; jogging lasts until the stick drops under JOG_OFF
const JOG_OFF := 0.6
const JOG_T := 0.25
const JOG_RAMP := 0.3     # s from walking speed to jogging speed (and back)

var x := 0.0
var y := 0.0
var yaw := 0.0            # heading, 0 = north, + clockwise (like the car)
var pitch := 0.0          # + = look up
var floor_h := 0.0
var area := Rect2()
var boxes: Array = []     # Rect2
var circles: Array = []   # {c: Vector2, r}
var turned: Array = []    # {c: Vector2, a, hl, hw}
var walked := 0.0
var _push_t := 0.0
var jogging := false      # the pad draws a JOG ring while this is on
var _jog_k := 0.0

func place(p: Vector2, a: float) -> void:
	x = p.x; y = p.y; yaw = a; pitch = -0.08

func pos() -> Vector2:
	return Vector2(x, y)

## one frame: move = stick (x right, y forward, -1..1), look = (yaw, pitch) change in radians
func step(dt: float, move: Vector2, look: Vector2) -> void:
	yaw = wrapf(yaw + look.x, -PI, PI)
	pitch = clampf(pitch + look.y, -1.1, 0.9)
	if move.length() > 1.0:
		move = move.normalized()
	var ml := move.length()
	if jogging:
		if ml < JOG_OFF:   # hysteresis: thumb jitter near the edge never drops you back to walking
			jogging = false; _push_t = 0.0
	else:
		if ml > JOG_ON:
			_push_t += dt
		elif ml < JOG_OFF:
			_push_t = 0.0   # a dip between JOG_OFF and JOG_ON (thumb jitter) only pauses the count, never resets it
		if _push_t >= JOG_T:
			jogging = true
	_jog_k = move_toward(_jog_k, 1.0 if jogging else 0.0, dt / JOG_RAMP)
	var sp := lerpf(SPEED, RUN, _jog_k)
	if jogging and ml > 0.01:
		move = move / ml   # jogging = full speed in the stick's direction (a thumb at 0.85 runs as fast as one at the edge)
	var f := Vector2(sin(yaw), cos(yaw)); var rt := Vector2(cos(yaw), -sin(yaw))
	var dv := (f * move.y + rt * move.x) * sp * dt
	# small sub-steps so a fast frame never jumps through a thin wall
	var n := maxi(1, ceili(dv.length() / 0.12))
	for i in n:
		var p0 := Vector2(x, y)
		var p := _resolve(p0 + dv / n)
		walked += p.distance_to(p0)
		x = p.x; y = p.y

func _resolve(p: Vector2) -> Vector2:
	for k in 3:   # a corner can push into a second box: settle in a few passes
		if area.size != Vector2.ZERO:
			p.x = clampf(p.x, area.position.x + R, area.end.x - R)
			p.y = clampf(p.y, area.position.y + R, area.end.y - R)
		for b in boxes:
			var r: Rect2 = b
			var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
			var d := p - q
			if d.length_squared() < R * R:
				if d.length_squared() < 1e-8:   # centre inside the box: out by the shortest side
					var outs := [p.x - r.position.x, r.end.x - p.x, p.y - r.position.y, r.end.y - p.y]
					var m: float = outs.min()
					match outs.find(m):
						0: p.x = r.position.x - R
						1: p.x = r.end.x + R
						2: p.y = r.position.y - R
						_: p.y = r.end.y + R
				else:
					p = q + d.normalized() * R
		for c in circles:
			var d: Vector2 = p - c.c
			var rr: float = float(c.r) + R
			if d.length() < rr:
				p = c.c + (d.normalized() if d.length() > 1e-4 else Vector2.RIGHT) * rr
		for t in turned:
			var F := Vector2(sin(t.a), cos(t.a)); var RT := Vector2(cos(t.a), -sin(t.a))
			var rel: Vector2 = p - t.c
			var lf := rel.dot(F); var lr := rel.dot(RT)
			var qf := clampf(lf, -t.hl, t.hl); var qr := clampf(lr, -t.hw, t.hw)
			var d := Vector2(lr - qr, lf - qf)
			if d.length() < R:
				if d.length() < 1e-4:
					if absf(t.hw - absf(lr)) < absf(t.hl - absf(lf)):
						lr = signf(lr if lr != 0.0 else 1.0) * (t.hw + R)
					else:
						lf = signf(lf if lf != 0.0 else 1.0) * (t.hl + R)
				else:
					var nd := d.normalized() * R
					lr = qr + nd.x; lf = qf + nd.y
				p = t.c + F * lf + RT * lr
	return p

## is the point free (tests: never inside an obstacle)?
func free_at(p: Vector2) -> bool:
	if area.size != Vector2.ZERO and not area.grow(0.01).has_point(p):
		return false
	for b in boxes:
		if (b as Rect2).grow(R - 0.02).has_point(p):
			var r: Rect2 = b
			var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
			if p.distance_to(q) < R - 0.02:
				return false
	for c in circles:
		if p.distance_to(c.c) < float(c.r) + R - 0.02:
			return false
	return true

func eye() -> Vector3:
	return G.v3(x, y, floor_h + EYE)

func apply_camera(cam: Camera3D) -> void:
	cam.position = eye()
	var f := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	cam.look_at(cam.position + f, Vector3.UP)

## which of the spots {id, p, r, label} is in front of you (closest, within its radius, roughly ahead)
func spot_ahead(spots: Array) -> Dictionary:
	var best := {}
	var bd := 1e9
	var f := Vector2(sin(yaw), cos(yaw))
	for s in spots:
		var d: Vector2 = s.p - Vector2(x, y)
		var L := d.length()
		# #22 (owner: "the door buttons don't work until you stand in the perfect position"): a wider reach (1.6x, at least
		# 2.8 m) and you only need to be roughly facing it (not with your back to it)
		if L > maxf(float(s.r) * 1.6, 2.8):
			continue
		if L > 1.6 and d.normalized().dot(f) < -0.25:
			continue
		var sc := L - (d.normalized().dot(f) * 1.2 if L > 0.01 else 1.2)   # the nearest one, the one in front first
		if sc < bd:
			bd = sc; best = s
	return best
