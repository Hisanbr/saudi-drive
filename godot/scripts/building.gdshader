// City buildings (G1): sandy walls with windows drawn from the world position (no textures to load), a shop band with
// coloured signboards on the ground floor, Hijazi wooden screens, lit windows at night. COLOR.a = facade style
// (0 standard, 0.5 wide windows, 1 tall narrow windows with more screens). Lit per corner (cheap on phones).
shader_type spatial;
render_mode cull_disabled, vertex_lighting;
uniform float night = 0.0;
varying vec3 wp;
varying vec3 wn;
// v0.90: hash without sin() (cheaper and steady on phone GPUs)
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 base = COLOR.rgb;
	float style = COLOR.a;
	ROUGHNESS = 0.85;
	ALBEDO = base;
	if (abs(wn.y) < 0.5 && base.r != base.b) {
		float u = abs(wn.x) > 0.95 ? wp.z : (abs(wn.z) > 0.95 ? wp.x : dot(wp.xz, normalize(vec2(-wn.z, wn.x))));   // along the wall (turned walls too)
		float bay = style > 0.75 ? 2.4 : (style > 0.25 ? 4.2 : 3.2);
		float fl = wp.y / 3.3;
		vec2 cell = vec2(floor(u / bay), floor(fl));
		float fu = fract(u / bay), fv = fract(fl);
		bool shop = wp.y < 3.3;
		float w0 = style > 0.75 ? 0.3 : (style > 0.25 ? 0.12 : 0.24);
		float v0 = style > 0.75 ? 0.22 : 0.32;
		bool win = !shop && fu > w0 && fu < 1.0 - w0 && fv > v0 && fv < 0.82;
		bool frame = !shop && fu > w0 - 0.05 && fu < 1.05 - w0 && fv > v0 - 0.06 && fv < 0.88 && !win;
		if (shop) {
			float su = fract(u / 6.0);
			vec2 scell = vec2(floor(u / 6.0), 0.0);
			bool glass = su > 0.06 && su < 0.94 && wp.y > 0.35 && wp.y < 2.45;
			if (glass) { ALBEDO = vec3(0.13, 0.15, 0.18); ROUGHNESS = 0.2; }
			if (su < 0.06 || su > 0.94) { ALBEDO = base * 0.82; }
			if (wp.y > 2.55 && wp.y < 3.22) {
				float hc = hash(scell + 7.0);
				vec3 sign = hc < 0.3 ? vec3(0.08, 0.45, 0.2) : (hc < 0.55 ? vec3(0.62, 0.1, 0.1) : (hc < 0.8 ? vec3(0.1, 0.3, 0.6) : vec3(0.85, 0.45, 0.1)));
				// white 'lettering' marks in the middle of the board
				float lu = fract(u * 1.6), lv = (wp.y - 2.55) / 0.67;
				bool letter = su > 0.2 && su < 0.8 && lv > 0.35 && lv < 0.68 && lu > 0.25 && hash(vec2(floor(u * 1.6), scell.x)) > 0.3;
				ALBEDO = letter ? vec3(0.95) : sign;
				if (night > 0.5) { EMISSION = (letter ? vec3(1.0) : sign) * 0.5; }
			}
			if (glass && night > 0.5 && hash(scell + 5.3) > 0.35) { EMISSION = vec3(1.0, 0.85, 0.6) * 0.22; }
		} else if (win) {
			// chat #11: glass reflects the sky — lighter towards the top, each window a little different, some curtains
			float g = clamp((fv - v0) / (0.82 - v0), 0.0, 1.0);
			ALBEDO = mix(vec3(0.08, 0.1, 0.14), vec3(0.34, 0.42, 0.52), g * g) * (0.85 + 0.3 * hash(cell + 9.0)); ROUGHNESS = 0.2;
			if (hash(cell + 4.4) > 0.8) { ALBEDO = mix(ALBEDO, vec3(0.78, 0.72, 0.6), 0.75 * step(0.35, g)); ROUGHNESS = 0.7; }
			float screens = style > 0.75 ? 0.55 : 0.82;
			if (hash(cell + 3.1) > screens) { ALBEDO = vec3(0.4, 0.26, 0.15) * (0.8 + 0.2 * step(0.5, fract(u * 3.0))); ROUGHNESS = 0.8; }
			if (night > 0.5 && hash(cell) > 0.45) { EMISSION = vec3(1.0, 0.82, 0.55) * (0.35 + 0.35 * hash(cell + 1.7)); }
		} else if (frame) {
			ALBEDO = base * 0.55 + vec3(0.06, 0.04, 0.02);
		} else if (!shop && fu > 0.52 && fu < 0.86 && fv > 0.06 && fv < 0.25 && hash(cell + 2.2) > 0.55) {
			// a split air-conditioner under the window (every Jeddah block has them): white box, dark fan grille
			vec2 q = vec2((fu - 0.69) / 0.17, (fv - 0.155) / 0.095);
			ALBEDO = vec3(0.84, 0.84, 0.82);
			if (length(q * vec2(1.6, 1.0)) < 0.62) { ALBEDO = vec3(0.32, 0.33, 0.34); }
			if (fv < 0.075) { ALBEDO = vec3(0.45); }
			ROUGHNESS = 0.6;
		}
		// a thin cornice line at each floor + darker band at the top
		if (!shop && fv < 0.05) { ALBEDO = base * 0.86; }
		// g27 weathering: soft plaster mottling, a dark streak running down from each sill (fades towards the floor line)
		if (!win) {
			ALBEDO *= mix(0.92, 1.04, vnoise(vec2(u * 0.45, wp.y * 0.3)));
			if (!shop && !frame && fv < v0 - 0.06 && fu > w0 && fu < 1.0 - w0) {
				float t = clamp((v0 - 0.06 - fv) / (v0 - 0.06), 0.0, 1.0);
				ALBEDO *= 1.0 - (1.0 - t) * 0.16 * hash(cell + 6.6) * (0.6 + 0.4 * vnoise(vec2(u * 6.0, fv * 2.0)));
			}
		}
		// soft darkening where the wall meets the ground
		ALBEDO *= mix(0.7, 1.0, smoothstep(0.0, 1.5, wp.y));
	}
}
