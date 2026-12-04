// City buildings (G1): sandy walls with a window grid drawn from the world position (no textures to load),
// shop band on the ground floor, lit windows at night (random per window).
shader_type spatial;
render_mode cull_disabled;
uniform float night = 0.0;
varying vec3 wp;
varying vec3 wn;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 base = COLOR.rgb;
	ROUGHNESS = 0.85;
	ALBEDO = base;
	if (abs(wn.y) < 0.5) {
		float u = abs(wn.x) > 0.5 ? wp.z : wp.x;
		float fl = wp.y / 3.3;
		vec2 cell = vec2(floor(u / 3.2), floor(fl));
		float fu = fract(u / 3.2), fv = fract(fl);
		bool shop = wp.y < 3.3;
		bool win = !shop && fu > 0.24 && fu < 0.76 && fv > 0.32 && fv < 0.82;
		bool top = fract(wp.y) > 0.0 && wp.y > 0.0;
		if (shop) {
			bool glass = fu > 0.08 && fu < 0.92 && wp.y > 0.35 && wp.y < 2.6;
			if (glass) { ALBEDO = vec3(0.16, 0.19, 0.22); ROUGHNESS = 0.2; METALLIC = 0.3; }
			if (wp.y > 2.75 && wp.y < 3.2) { ALBEDO = mix(vec3(0.15, 0.35, 0.55), vec3(0.6, 0.15, 0.12), step(0.5, hash(cell + 7.0))); }
			if (glass && night > 0.5 && hash(cell + 5.3) > 0.35) { EMISSION = vec3(1.0, 0.85, 0.6) * 0.22; }
		} else if (win) {
			ALBEDO = vec3(0.2, 0.24, 0.28); ROUGHNESS = 0.25; METALLIC = 0.2;
			// Hijazi wooden screen on some windows
			if (hash(cell + 3.1) > 0.82) { ALBEDO = vec3(0.42, 0.28, 0.17) * (0.8 + 0.2 * step(0.5, fract(u * 3.0))); ROUGHNESS = 0.8; METALLIC = 0.0; }
			if (night > 0.5 && hash(cell) > 0.45) { EMISSION = vec3(1.0, 0.82, 0.55) * (0.35 + 0.35 * hash(cell + 1.7)); }
		}
	}
}
