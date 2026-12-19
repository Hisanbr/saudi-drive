shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/nightlight.gdshaderinc"
// #21: the plain city materials (pavement, palms / hedges / roundabout stone) as a shader, so the street lamps and your
// headlights reach them too (StandardMaterial3D can't take the night light). Same looks as before: a tiled photo with
// optional normal + roughness maps (pavement), or vertex colours (vegetation).
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rgh : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float uv_scale = 1.0;
uniform float has_tex = 0.0;
uniform float has_nrm = 0.0;
uniform float has_rgh = 0.0;
uniform float use_vc = 0.0;
uniform float rough = 0.9;
uniform float metal = 0.0;
uniform float normal_scale = 0.6;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 c = tint.rgb;
	if (has_tex > 0.5) { c *= texture(tex, uv).rgb; }
	if (use_vc > 0.5) { c *= COLOR.rgb; }
	ALBEDO = c;
	ROUGHNESS = has_rgh > 0.5 ? texture(rgh, uv).r : rough;
	METALLIC = metal;
#ifndef LITE
	if (has_nrm > 0.5) { NORMAL_MAP = texture(nrm, uv).rgb; NORMAL_MAP_DEPTH = normal_scale; }
#endif
	EMISSION = c * night_light(wp, normalize(wn));
}
