shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/nightlight.gdshaderinc"
// M3 (owner: "the sand looks ugly"): desert ground without the visible repeat — the sand photo at two scales, big soft
// light/dark patches and fine wind ripples from a small noise picture, all in world coordinates (any mesh can use it).
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile = 4.0;
uniform float has_tex = 1.0;
uniform vec3 base : source_color = vec3(0.87, 0.77, 0.59);
varying vec2 wp;
varying float wy;
void vertex() {
	vec3 w3 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp = w3.xz; wy = w3.y;
}
void fragment() {
	vec3 a = texture(tex, wp / tile).rgb;
	vec3 b = texture(tex, wp / (tile * 6.1) + vec2(0.37, 0.11)).rgb;
	vec3 c = mix(mix(a, b, 0.45) * tint, base, 1.0 - has_tex);
	float n = texture(noise, wp / 310.0).r;
	float n2 = texture(noise, wp / 47.0 + vec2(0.5, 0.21)).r;
	c *= mix(0.78, 1.1, n) * mix(0.92, 1.05, n2);
	c = mix(c, c * vec3(1.03, 0.97, 0.9), smoothstep(0.55, 0.8, n));   // warmer, redder patches
	float n3 = texture(noise, wp * vec2(1.0 / 95.0, 1.0 / 13.0) + vec2(0.13, 0.71)).r;   // chat #11: long wind streaks
	c *= mix(0.94, 1.05, n3);
	float rip = sin(dot(wp, vec2(0.83, 0.55)) * 2.6 + n2 * 9.0) * 0.5 + 0.5;
	float near = 1.0 - smoothstep(0.04, 0.25, length(fwidth(wp)));   // g27: ripples + grit only close by (no far moire)
	c *= 1.0 - (0.04 + 0.05 * near) * rip;
	c *= 1.0 + (fract(sin(dot(floor(wp * 22.0), vec2(12.99, 78.23))) * 43758.5) - 0.5) * 0.12 * near;   // grit
	// g27: the ground now gets the full sun (it only had sky light before) — warm pale Jeddah sand, a little darker
	// so it does not burn out white, and less grey than the old fix for the orange look
	c = mix(c, vec3(dot(c, vec3(0.3333))), 0.18) * vec3(0.96, 0.92, 0.84);
	ALBEDO = c;
	ROUGHNESS = 0.96;
	EMISSION = c * night_light(vec3(wp.x, wy, wp.y), vec3(0.0, 1.0, 0.0));
}
