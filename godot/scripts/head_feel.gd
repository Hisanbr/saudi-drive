class_name HeadFeel
extends RefCounted
## #18 (owner: "the car does not feel fast, especially in driver's eye — it looks like a still cardboard dashboard in
## front of me"): the driver's head is a body on a spring, not glued to the cabin. Speeding up presses it back, braking
## throws it forward, a turn pushes it to the outside and tilts it, the eyes look a little into the turn, and the road
## under you is only a slow soft float (owner #18: no shaking). The cabin then
## moves in the picture against the road, which is what sells the speed.
## Everything is smooth (springs), so it never shakes like the chat #12 cabin lean did. Level: Settings > View >
## "Speed feel" (off = the old still camera, normal, strong).

var pos := Vector3.ZERO     # head offset, car-local metres (+x right, +y up, +z back)
var vel := Vector3.ZERO
var pitch := 0.0            # radians, + = looks up
var roll := 0.0             # radians, + = head tilts right
var yaw := 0.0              # radians, + = looks right (into a right turn)
var odo := 0.0              # metres driven (bump rhythm)
var fov_add := 0.0          # degrees, widening with speed

const FREQ := 2.2           # spring frequency (Hz): weight, not wobble
const ZETA := 0.75          # a hint of overshoot when you lift off / brake, no bounce
var _tgt := Vector3.ZERO    # where the body pushes the head, eased in (a step in the pedals is no jolt)

static func level_k(level: String) -> float:
	match level:
		"off": return 0.0
		"strong": return 1.6
	return 1.0

func reset() -> void:
	pos = Vector3.ZERO; vel = Vector3.ZERO; _tgt = Vector3.ZERO
	pitch = 0.0; roll = 0.0; yaw = 0.0; fov_add = 0.0

## v m/s (signed), lon / lat = smoothed accelerations (m/s², lat + = towards the right), yaw_rate rad/s (+ = right),
## k = level_k(); fov_max = widest extra field of view at highway speed (degrees, before k)
func step(dt: float, v: float, lon: float, lat: float, yaw_rate: float, k: float, fov_max := 11.0) -> void:
	dt = clampf(dt, 0.0, 0.05)
	var av := absf(v)
	odo += av * dt
	if k <= 0.0:
		reset(); return
	var kk := minf(k, 1.6)
	# where the body wants the head: back when speeding up, forward when braking, outward in a turn
	var tgt := Vector3(
		clampf(-lat * 0.0065 * kk, -0.06, 0.06),
		clampf(-absf(lat) * 0.0012 * kk, -0.012, 0.0),
		clampf(lon * 0.0075 * kk, -0.07, 0.05))
	_tgt += (tgt - _tgt) * (1.0 - exp(-4.0 * dt))
	var w := TAU * FREQ
	var acc := (_tgt - pos) * w * w - vel * 2.0 * ZETA * w
	vel += acc * dt
	pos += vel * dt
	# head rotation follows the same push: tilts out of the turn, nods on braking
	var r_t := clampf(-lat * 0.0028 * kk, -0.035, 0.035)
	var p_t := clampf(lon * 0.0022 * kk, -0.03, 0.025)
	roll += (r_t - roll) * (1.0 - exp(-5.0 * dt))
	pitch += (p_t - pitch) * (1.0 - exp(-5.0 * dt))
	# eyes into the turn (a driver looks where the car is going), only once rolling
	var y_t := clampf(yaw_rate * 0.32 * minf(1.0, av / 6.0) * minf(kk, 1.3), -0.13, 0.13)
	yaw += (y_t - yaw) * (1.0 - exp(-3.0 * dt))
	# speed widens the view: from 20 km/h, full at ~140 km/h
	var f_t := clampf((av - 5.5) / 33.5, 0.0, 1.0) * fov_max * minf(kk, 1.4)
	fov_add += (f_t - fov_add) * (1.0 - exp(-1.5 * dt))

## the road under the wheels, metres (sideways, up). Owner (#18): "no crazy shaking, real cars can be quiet stable" —
## so no buzz at all: only a slow, soft float tied to distance driven (a millimetre or two at highway speed)
func road(_t: float, v: float, k: float) -> Vector2:
	if k <= 0.0:
		return Vector2.ZERO
	var sp := clampf(absf(v) / 30.0, 0.0, 1.0)
	var d := odo
	var bump := (sin(d * 0.37) * 0.7 + sin(d * 0.91 + 1.3) * 0.3) * 0.0016 * sp
	return Vector2(0.0, bump) * minf(k, 1.6)
