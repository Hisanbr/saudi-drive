class_name CarFX
## v0.85 car look: the shared paint / body / lamp materials (godot/shaders/car_*.gdshader) with their numbers from
## data/tuning.json carLook, and the time-of-day sheen. Every material made here is remembered so time of day and
## later tuning reach all of them.

static var _mats: Array = []          # every car ShaderMaterial made (weak enough: a handful)
static var _body: ShaderMaterial
static var _lamp: ShaderMaterial
static var _glass: StandardMaterial3D
static var _env := 1.0

static func _apply(m: ShaderMaterial) -> void:
	var L: Dictionary = G.tune("carLook", {})
	m.set_shader_parameter("rough", float(L.get("rough", 0.42)))
	m.set_shader_parameter("metal", float(L.get("metal", 0.12)))
	m.set_shader_parameter("sheen", float(L.get("sheen", 0.3)))
	var sky: Array = L.get("sky", [0.78, 0.86, 0.96])
	var gr: Array = L.get("ground", [0.32, 0.29, 0.26])
	m.set_shader_parameter("sky_col", Color(sky[0], sky[1], sky[2]))
	m.set_shader_parameter("ground_col", Color(gr[0], gr[1], gr[2]))
	m.set_shader_parameter("env", _env)

## your car's paint: one material per car (set_paint changes its colour)
static func paint(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/car_paint.gdshader")
	_apply(m)
	m.set_shader_parameter("paint", c)
	_mats.append(m)
	return m

static func set_paint(m: Material, c: Color) -> void:
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("paint", c)
	elif m is BaseMaterial3D:
		(m as BaseMaterial3D).albedo_color = c

## traffic: the shared body material (template + wheels); each traffic car draws its body with car_body() (own copy)
static func body() -> ShaderMaterial:
	if _body == null:
		_body = ShaderMaterial.new(); _body.shader = load("res://shaders/car_body.gdshader")
		_apply(_body); _mats.append(_body)
	return _body

## g6-b: one body + one lamp material per traffic car (plain uniforms "paint" / "lamps"; set only when they change)
static func car_body() -> ShaderMaterial:
	var m: ShaderMaterial = body().duplicate()
	_mats.append(m)
	return m

static func car_lamp() -> ShaderMaterial:
	return lamp().duplicate()

static func forget(m: Material) -> void:
	_mats.erase(m)

static func lamp() -> ShaderMaterial:
	if _lamp == null:
		_lamp = ShaderMaterial.new(); _lamp.shader = load("res://shaders/car_lamp.gdshader")
	return _lamp

## traffic glass: dark tint (traffic cars have no interior)
static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.05, 0.07, 0.09, 0.9); _glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.08; _glass.metallic = 0.3; _glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glass

## time of day: the baked sheen fades at sunset and nearly goes at night
static func set_time(t: String) -> void:
	var E: Dictionary = G.tune("carLook.env", {})
	_env = float(E.get(t, 1.0))
	for m in _mats:
		if m:
			(m as ShaderMaterial).set_shader_parameter("env", _env)
