shader_type spatial;
render_mode cull_disabled;
// chat #11: road asphalt in world coordinates — the photo at two scales (no visible repeat), big soft light/dark
// variation, and here and there a darker repair patch. Phones (LITE) skip the second scale.
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile = 4.0;
uniform float has_tex = 1.0;
uniform vec3 base : source_color = vec3(0.22, 0.23, 0.24);
varying vec2 wp;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec3 a = texture(tex, wp / tile).rgb;
#ifndef LITE
	vec3 b = texture(tex, wp / (tile * 3.7) + vec2(0.31, 0.77)).rgb;
	a = mix(a, b, 0.4);
#endif
	// the photo is very dark (the standard material got its grey from the sky's sheen): lift it, cool it to a grey
	a = mix(a, vec3(dot(a, vec3(0.3333))), 0.6) * 2.6;
	vec3 c = mix(a * tint, base, 1.0 - has_tex);
	float n = texture(noise, wp / 180.0).r;
	float n2 = texture(noise, wp / 23.0 + vec2(0.4, 0.1)).r;
	c *= mix(0.86, 1.1, n) * mix(0.95, 1.05, n2);
	// repair patches: some 14 m cells hold a darker, greyer rectangle
	vec2 cell = floor(wp / 14.0);
	vec2 f = fract(wp / 14.0);
	if (hash(cell) > 0.8) {
		vec2 lo = vec2(0.1 + 0.35 * hash(cell + 1.3), 0.1 + 0.35 * hash(cell + 2.1));
		vec2 hi = lo + vec2(0.18 + 0.3 * hash(cell + 3.7), 0.15 + 0.3 * hash(cell + 4.9));
		if (f.x > lo.x && f.y > lo.y && f.x < hi.x && f.y < hi.y) {
			c *= 0.74; c = mix(c, vec3(dot(c, vec3(0.3333))), 0.35);
		}
	}
	ALBEDO = c;
	ROUGHNESS = mix(0.62, 0.82, n2);
}
