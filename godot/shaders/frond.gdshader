shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/nightlight.gdshaderinc"
// g33 "Realism": date-palm fronds as textured cards (textures/veg/frond.png: leaflets with gaps, cut out by alpha) in
// place of the flat cartoon triangles. Vertex colour tints each frond (greens, a few dry ones); light shines through.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * COLOR.rgb * vec3(0.9, 0.85, 0.8);   // sun-dusted, deep date-palm green
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	BACKLIGHT = vec3(0.12, 0.14, 0.05);
	EMISSION = ALBEDO * night_light(wp, normalize(wn));
}
