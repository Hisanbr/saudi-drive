shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/nightlight.gdshaderinc"
// g33 "Realism": the palm trunk — the leaf-base bark texture (textures/veg/bark.jpg) wrapped round it; COLOR.a = 0 on
// the date clusters (vertex colour only).
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 c = COLOR.rgb;
	if (COLOR.a > 0.5) {   // grey-brown, sun-bleached bark
		vec3 b = texture(tex, UV).rgb;
		c = mix(vec3(dot(b, vec3(0.333))), b, 0.8) * COLOR.rgb * 0.95;
	}
	ALBEDO = c;
	ROUGHNESS = 0.92;
	EMISSION = c * night_light(wp, normalize(wn));
}
