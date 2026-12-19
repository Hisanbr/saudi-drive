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
## g10 speed: the visible sky is a vertex-coloured dome drawn AFTER the city (only the pixels nothing else covers) instead
## of a full-screen sky shader pass before it. Same gradient (worked out per vertex, rings packed at the horizon). The sky
## resource stays for the fill light / reflections (worked out once per change, not per frame).
var dome := MeshInstance3D.new()
var dome_mat := StandardMaterial3D.new()
var sun_glow := MeshInstance3D.new()   # chat #11: a soft sun in the sky (one quad)
var clouds := MeshInstance3D.new()     # chat #11: a few soft clouds low on the dome (one mesh, one draw)
var glow_mat := StandardMaterial3D.new()
var cloud_mat := StandardMaterial3D.new()
var fx := false                        # PC High extras (glow, finer + softer shadows)

const LOOK := {
	# chat #11: warm Jeddah light — a deeper sky overhead, a hazy warm horizon, a warm sun
	"day": {"top": Color(0.3, 0.5, 0.8), "hor": Color(0.84, 0.84, 0.81), "gnd": Color(0.78, 0.7, 0.58), "sun": Color(1.0, 0.93, 0.8), "e": 1.18,
		"elev": 52.0, "az": 145.0, "amb": 0.56, "fog": Color(0.86, 0.85, 0.82)},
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
	env.background_mode = Environment.BG_COLOR   # g10: the dome draws the sky (the colour is what the mirrors show)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.6
	env.fog_sky_affect = 0.0
	we.environment = env
	add_child(we)
	dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dome_mat.vertex_color_use_as_albedo = true; dome_mat.vertex_color_is_srgb = true
	dome_mat.disable_fog = true
	dome_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # drawn after every solid thing, only where nothing covers
	dome_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dome_mat.render_priority = -100
	dome.material_override = dome_mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.extra_cull_margin = 16384.0
	dome.name = "SkyDome"
	add_child(dome)
	_sky_extras()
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
	env.ambient_light_energy = float(L.amb) * (1.12 if fx else 1.0)
	# night: the black sky gives no fill light, so use a moonlit blue fill (the web's night look)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if time == "night" else Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.32, 0.36, 0.5)
	if time != "night":
		# g27: now that the ground really gets the sun, shadows showed the pure blue sky fill; real shade in Jeddah is
		# also lit by the bright sand and walls around it: 30 % warm ground bounce in the fill light
		env.ambient_light_color = Color(0.86, 0.76, 0.62) if time == "day" else Color(0.9, 0.62, 0.45)
		env.ambient_light_sky_contribution = 0.7
	if time == "night":
		env.ambient_light_energy = 0.42   # #21: a darker night so the street lamps and headlights carry the scene
	env.fog_light_color = L.fog
	env.background_color = L.hor
	_dome_mesh(L)
	_sky_colors(L)
	set_fog(fog_far)
	_grade()

## the sky colour in direction y (same curves as the SKY shader above)
static func sky_col(L: Dictionary, y: float) -> Color:
	var v := acos(clampf(y, -1.0, 1.0))
	if y >= 0.0:
		var c := 1.0 - v / (PI * 0.5)
		return (L.hor as Color).lerp(L.top, clampf(1.0 - pow(maxf(1.0 - c, 0.0), 6.6667), 0.0, 1.0))
	var g := (v - PI * 0.5) / (PI * 0.5)
	return (L.hor as Color).lerp(L.gnd, clampf(1.0 - pow(maxf(1.0 - g, 0.0), 50.0), 0.0, 1.0))

func _dome_mesh(L: Dictionary) -> void:
	var el := [-30.0, -6.0, -2.0, 0.0, 1.0, 2.5, 4.5, 7.0, 10.0, 14.0, 20.0, 28.0, 40.0, 56.0, 72.0, 90.0]
	var seg := 24
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in el.size() - 1:
		var e0 := deg_to_rad(float(el[j])); var e1 := deg_to_rad(float(el[j + 1]))
		var c0 := sky_col(L, sin(e0)); var c1 := sky_col(L, sin(e1))
		for i in seg:
			var a0 := TAU * i / seg; var a1 := TAU * (i + 1) / seg
			var p := [Vector3(cos(a0) * cos(e0), sin(e0), sin(a0) * cos(e0)), Vector3(cos(a1) * cos(e0), sin(e0), sin(a1) * cos(e0)),
				Vector3(cos(a1) * cos(e1), sin(e1), sin(a1) * cos(e1)), Vector3(cos(a0) * cos(e1), sin(e1), sin(a0) * cos(e1))]
			var cs := [c0, c0, c1, c1]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(cs[k]); st.add_vertex(p[k])
	dome.mesh = st.commit()

func set_fog(far: float) -> void:
	fog_far = far
	dome.scale = Vector3.ONE * (far + 30.0)   # inside the camera's far plane (fog + 60)
	env.fog_depth_begin = far * 0.3   # distant buildings fade into the haze (like the web)
	env.fog_depth_end = far

func set_shadows(on: bool, size_far := 90.0) -> void:
	sun.shadow_enabled = on
	sun.directional_shadow_max_distance = size_far

## keep the shadow map around the player
func follow(p: Vector3) -> void:
	sun.global_position = p

## g10: the sky dome stays centred on the camera
func follow_cam(p: Vector3) -> void:
	if dome.is_inside_tree():
		dome.global_position = p
		# the sun glow sits on the dome where the sun is (the light comes from +Z of the sun's basis)
		var d := sun.global_transform.basis.z.normalized()
		var r := dome.scale.x * 0.93
		sun_glow.global_position = p + d * r
		sun_glow.scale = Vector3.ONE * r * 0.16
		sun_glow.look_at(p, Vector3.UP if absf(d.y) < 0.98 else Vector3.FORWARD)

# ---------------------------------------------------------------- chat #11: sun glow + clouds + PC extras
func _sky_extras() -> void:
	var q := QuadMesh.new(); q.size = Vector2(2, 2); sun_glow.mesh = q
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; glow_mat.disable_fog = true; glow_mat.no_depth_test = false
	glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED; glow_mat.render_priority = -98
	glow_mat.albedo_texture = _radial_tex(); glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sun_glow.material_override = glow_mat; sun_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sun_glow.extra_cull_margin = 16384.0; sun_glow.name = "SunGlow"
	add_child(sun_glow)
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.disable_fog = true; cloud_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED; cloud_mat.render_priority = -99
	cloud_mat.albedo_texture = _cloud_tex(); cloud_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloud_mat.vertex_color_use_as_albedo = true
	clouds.material_override = cloud_mat; clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clouds.extra_cull_margin = 16384.0; clouds.name = "Clouds"
	clouds.mesh = _cloud_mesh()
	dome.add_child(clouds)   # follows the camera + the fog distance with the dome (unit sphere space)

func _sky_colors(L: Dictionary) -> void:
	var t := time
	glow_mat.albedo_color = {"day": Color(1.0, 0.92, 0.75, 0.55), "sunset": Color(1.0, 0.6, 0.3, 0.85), "night": Color(0.6, 0.68, 0.9, 0.12)}[t]
	cloud_mat.albedo_color = {"day": Color(1.0, 0.99, 0.97, 0.75), "sunset": Color(1.0, 0.72, 0.55, 0.8), "night": Color(0.25, 0.28, 0.38, 0.35)}[t]

## 12 soft clouds on a ring, 4–16 degrees above the horizon, standing upright and facing the middle
func _cloud_mesh() -> ArrayMesh:
	var r := RandomNumberGenerator.new(); r.seed = 1427
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var az := TAU * (float(i) + r.randf_range(-0.3, 0.3)) / 12.0
		var el := deg_to_rad(r.randf_range(4.0, 15.0))
		var c := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el)) * 0.92
		var right := Vector3(-sin(az), 0, cos(az))
		var w := r.randf_range(0.16, 0.34); var h := w * r.randf_range(0.22, 0.32)
		var up := Vector3.UP
		var u0 := 0.5 * float(i % 2)   # two cloud shapes in the picture (left / right half)
		var P := [c - right * w - up * h * 0.35, c + right * w - up * h * 0.35, c + right * w + up * h, c - right * w + up * h]
		var U := [Vector2(u0, 1), Vector2(u0 + 0.5, 1), Vector2(u0 + 0.5, 0), Vector2(u0, 0)]
		var a := r.randf_range(0.55, 1.0)
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1, 1, 1, a)); st.set_uv(U[k]); st.add_vertex(P[k])
	return st.commit()

static func _radial_tex() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for i in n:
		for j in n:
			var d := Vector2(i - n / 2.0 + 0.5, j - n / 2.0 + 0.5).length() / (n / 2.0)
			var core := clampf((0.11 - d) / 0.03, 0.0, 1.0)
			var halo := pow(clampf(1.0 - d, 0.0, 1.0), 3.0) * 0.55
			img.set_pixel(i, j, Color(1, 1, 1, clampf(core + halo, 0.0, 1.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## two soft cumulus shapes side by side (fbm noise inside a flat-bottomed puffy outline)
static func _cloud_tex() -> ImageTexture:
	var W := 256; var H := 64
	var fn := FastNoiseLite.new(); fn.seed = 11; fn.frequency = 1.0 / 18.0; fn.fractal_octaves = 4
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for x in W:
		for y in H:
			var lx := float(x % 128) / 128.0
			var v := float(y) / H        # 0 top, 1 bottom
			var cx := 2.0 * lx - 1.0
			var dome_h := 1.0 - cx * cx  # puffy top, flat bottom
			var top := 1.0 - dome_h * (0.75 + 0.25 * fn.get_noise_2d(x * 0.6, 3.0))
			var n := fn.get_noise_2d(x, y) * 0.5 + 0.5
			var inside := smoothstep(top - 0.05, top + 0.25, v) * smoothstep(1.0, 0.82, v) * smoothstep(0.0, 0.25, dome_h)
			var a := clampf(inside * (0.55 + 0.6 * n), 0.0, 1.0)
			var shade := lerpf(1.0, 0.82, v)   # undersides a little greyer
			img.set_pixel(x, y, Color(shade, shade, shade * 1.02, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## PC High (desktop only, never phones or the browser): soft bloom on bright lamps / the sun, sharper + softer shadows,
## a touch of contrast. The Compatibility renderer has no SSAO; MSAA is set on the viewport by main.
func set_fx(on: bool) -> void:
	fx = on
	env.glow_enabled = on
	if on:
		env.glow_intensity = 0.55; env.glow_strength = 1.0; env.glow_bloom = 0.03
		env.glow_hdr_threshold = 1.0; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# g24 light pass (owner: graphics look "cheap Vice City"): a film-like tone curve that rolls bright sand / white
	# walls off softly instead of clipping them (AgX), calmer colours (less saturation), a touch more contrast
	# g33 "Realism": the film curve (AgX) on every device (the tone curve is a few instructions, free on phones too)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.14 if on else 1.1
	env.tonemap_white = 6.0
	_grade()
	# sun shadows: two cascades (sharp near the car, still there 150 m away) instead of one blurry map, and the
	# bias lowered so shadows sit on the ground instead of floating / going missing under kerbs and cars
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_split_1 = 0.18
	sun.directional_shadow_blend_splits = on
	sun.shadow_bias = 0.04 if on else 0.1
	sun.shadow_normal_bias = 1.1 if on else 2.5
	sun.shadow_blur = 1.5 if on else 1.2
	RenderingServer.directional_shadow_atlas_set_size(4096 if on else 2048, true)
	# warmer, stronger sky fill on PC: shaded sides of buildings read as lit by a blue sky, not flat grey
	env.ambient_light_sky_contribution = 0.7 if time != "night" else 1.0
	if time != "night":
		env.ambient_light_energy = float(LOOK[time].amb) * (1.12 if on else 1.0)
	pc_light.emit(on)

## g30 "Look": colour grading per time of day (desktop + browser; phones skip the extra full-screen pass). A per-channel
## curve: day = clean, slightly cool shade + warm cream highlights; sunset = violet shade + golden highlights; night =
## deep blue shade + warm sodium lamps. Plus contrast / saturation per time.
const GRADE := {
	"day": {"lo": Color(0.185, 0.2, 0.235), "hi": Color(0.83, 0.81, 0.765), "con": 1.06, "sat": 0.9},   # g33: calmer, photo-like colours
	"sunset": {"lo": Color(0.2, 0.17, 0.25), "hi": Color(0.86, 0.79, 0.68), "con": 1.08, "sat": 0.98},
	"night": {"lo": Color(0.16, 0.19, 0.27), "hi": Color(0.84, 0.79, 0.7), "con": 1.12, "sat": 0.92},
}
var grade_on := true
var _grade_tex := {}
func _grade() -> void:
	var on := grade_on   # g33: phones too (contrast + saturation are part of the tone pass, no extra cost)
	env.adjustment_enabled = on
	if not on:
		return
	var R: Dictionary = GRADE.get(time, GRADE.day)
	if not _grade_tex.has(time):
		var gr := Gradient.new()
		gr.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
		gr.colors = PackedColorArray([Color(0, 0, 0), R.lo, R.hi, Color(1, 1, 1)])
		var gt := GradientTexture1D.new(); gt.gradient = gr; gt.width = 256
		_grade_tex[time] = gt
	# g30-b (owner: "everything gets an orange tint when the car starts"): the per-channel colour curve (LUT) is read
	# differently by some graphics chips — dropped; grading is contrast + saturation only (same on every chip)
	env.adjustment_color_correction = null
	env.adjustment_contrast = float(R.con) * (1.03 if fx else 1.0)
	env.adjustment_saturation = float(R.sat)
	env.adjustment_brightness = 1.0

signal pc_light(on: bool)   # g24: world swaps building lighting (per pixel on PC High)
