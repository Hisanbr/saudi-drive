class_name Atmos
extends Node3D
## Sky, sun, fog and time of day (day / sunset / night) — the web's 15-daynight + the HDR-lit look.
## The visible sky is a clean gradient (the photo skies are not Jeddah); the sun follows the player for shadows.

var env := Environment.new()
var sky_mat := ShaderMaterial.new()   # v0.90: the procedural sky's gradient only (no sun disc maths per pixel: cheaper on phones)
var sun := DirectionalLight3D.new()
var we := WorldEnvironment.new()
var time := "day"
var fog_far := 560.0

const LOOK := {
	"day": {"top": Color(0.33, 0.55, 0.86), "hor": Color(0.82, 0.86, 0.9), "gnd": Color(0.78, 0.7, 0.58), "sun": Color(1.0, 0.96, 0.88), "e": 1.1,
		"elev": 52.0, "az": 145.0, "amb": 0.5, "fog": Color(0.83, 0.85, 0.86)},
	"sunset": {"top": Color(0.24, 0.32, 0.55), "hor": Color(0.98, 0.62, 0.36), "gnd": Color(0.55, 0.42, 0.34), "sun": Color(1.0, 0.66, 0.38), "e": 0.95,
		"elev": 9.0, "az": 255.0, "amb": 0.55, "fog": Color(0.86, 0.62, 0.45)},
	"night": {"top": Color(0.02, 0.03, 0.07), "hor": Color(0.07, 0.08, 0.13), "gnd": Color(0.03, 0.03, 0.04), "sun": Color(0.55, 0.62, 0.85), "e": 0.12,
		"elev": 40.0, "az": 200.0, "amb": 0.22, "fog": Color(0.05, 0.06, 0.1)},
}

## same curves as Godot's ProceduralSkyMaterial (sky_curve 0.15, ground_curve 0.02), without the sun loops
const SKY := """shader_type sky;
uniform vec3 top : source_color;
uniform vec3 hor : source_color;
uniform vec3 gnd : source_color;
void sky() {
	float v = acos(clamp(EYEDIR.y, -1.0, 1.0));
	float c = 1.0 - v / (PI * 0.5);
	vec3 s = mix(hor, top, clamp(1.0 - pow(max(1.0 - c, 0.0), 6.6667), 0.0, 1.0));
	float g = (v - PI * 0.5) / (PI * 0.5);
	vec3 gr = mix(hor, gnd, clamp(1.0 - pow(max(1.0 - g, 0.0), 50.0), 0.0, 1.0));
	COLOR = EYEDIR.y >= 0.0 ? s : gr;
}"""

func _ready() -> void:
	var sky := Sky.new()
	var sh := Shader.new()
	sh.code = SKY
	sky_mat.shader = sh
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY   # radiance (fill light) worked out once per change, not every frame
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.6
	env.fog_sky_affect = 0.0
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 2.5
	sun.shadow_blur = 1.2
	add_child(sun)
	set_time(time)

func set_time(t: String) -> void:
	time = t if LOOK.has(t) else "day"
	var L: Dictionary = LOOK[time]
	sky_mat.set_shader_parameter("top", L.top); sky_mat.set_shader_parameter("hor", L.hor); sky_mat.set_shader_parameter("gnd", L.gnd)
	sun.light_color = L.sun; sun.light_energy = L.e
	sun.rotation_degrees = Vector3(-L.elev, L.az, 0)
	env.ambient_light_energy = L.amb
	# night: the black sky gives no fill light, so use a moonlit blue fill (the web's night look)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if time == "night" else Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.32, 0.36, 0.5)
	if time == "night":
		env.ambient_light_energy = 0.55
	env.fog_light_color = L.fog
	set_fog(fog_far)

func set_fog(far: float) -> void:
	fog_far = far
	env.fog_depth_begin = far * 0.3   # distant buildings fade into the haze (like the web)
	env.fog_depth_end = far

func set_shadows(on: bool, size_far := 90.0) -> void:
	sun.shadow_enabled = on
	sun.directional_shadow_max_distance = size_far

## keep the shadow map around the player
func follow(p: Vector3) -> void:
	sun.global_position = p
