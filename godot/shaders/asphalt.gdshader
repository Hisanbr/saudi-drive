shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/nightlight.gdshaderinc"
// chat #11: road asphalt in world coordinates — the photo at two scales (no visible repeat), big soft light/dark
// variation, and here and there a darker repair patch. Phones (LITE) skip the second scale.
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile = 4.0;
uniform float has_tex = 1.0;
uniform vec3 base : source_color = vec3(0.22, 0.23, 0.24);
varying vec2 wp;
varying float wy;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
void vertex() {
	vec3 w3 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp = w3.xz; wy = w3.y;
}
void fragment() {
	vec3 a = texture(tex, wp / tile).rgb;
#ifndef LITE
	vec3 b = texture(tex, wp / (tile * 3.7) + vec2(0.31, 0.77)).rgb;
	a = mix(a, b, 0.4);
#endif
	// the photo is dark: lift it to a sun-baked mid grey (g27: the ground now gets the sun — was ×2.6 for sky light only),
	// slightly warm (dust) instead of blue
	a = mix(a, vec3(dot(a, vec3(0.3333))), 0.75) * 2.15 * vec3(1.05, 1.0, 0.93);   // g33: sun-bleached, dusty grey (not blue-black)
	vec3 c = mix(a * tint, base, 1.0 - has_tex);
	float n = texture(noise, wp / 180.0).r;
	float n2 = texture(noise, wp / 23.0 + vec2(0.4, 0.1)).r;
	c *= mix(0.86, 1.1, n) * mix(0.95, 1.05, n2);
	// repair patches: some 14 m cells hold a darker, greyer rectangle
	vec2 cell = floor(wp / 14.0);
	vec2 f = fract(wp / 14.0);
	if (hash(cell) > 0.84) {   // g27: fewer, softer-edged, less black (they read as square holes from above)
		vec2 lo = vec2(0.1 + 0.35 * hash(cell + 1.3), 0.1 + 0.35 * hash(cell + 2.1));
		vec2 hi = lo + vec2(0.18 + 0.3 * hash(cell + 3.7), 0.15 + 0.3 * hash(cell + 4.9));
		float e = 0.012;
		float inside = smoothstep(lo.x, lo.x + e, f.x) * smoothstep(hi.x, hi.x - e, f.x) * smoothstep(lo.y, lo.y + e, f.y) * smoothstep(hi.y, hi.y - e, f.y);
		c = mix(c, c * 0.82, inside);
	}
	// g27: fine aggregate — tiny light / dark grains near the camera (fade with distance, no shimmer far away)
	float grain = hash(floor(wp * 18.0)) - 0.5;
	c *= 1.0 + grain * 0.1 * (1.0 - smoothstep(0.03, 0.12, length(fwidth(wp))));
	// g33 "Realism": big dusty / oily streaks running along the road direction of travel are unknown here, so two
	// stretched noise layers at right angles give long weathered patches; sand dust settles in the low spots
	float st1 = texture(noise, wp * vec2(1.0 / 60.0, 1.0 / 7.0) + vec2(0.2, 0.9)).r;
	float st2 = texture(noise, wp * vec2(1.0 / 7.0, 1.0 / 60.0) + vec2(0.6, 0.3)).r;
	c *= mix(0.92, 1.06, max(st1, st2));
	c = mix(c, vec3(0.58, 0.53, 0.46), smoothstep(0.62, 0.9, texture(noise, wp / 41.0 + vec2(0.35, 0.15)).r) * 0.22);
	ALBEDO = c;
	ROUGHNESS = mix(0.62, 0.82, n2);
	EMISSION = c * 2.3 * night_light(vec3(wp.x, wy, wp.y), vec3(0.0, 1.0, 0.0));
}
