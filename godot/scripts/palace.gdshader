// M2 palace (Qasr al-Hisan, Zone A): sandstone with arched windows, gold, bronze lattice gates, water, dark doors.
// COLOR.a = style: 1 plain stone, 0.8 stone with arched windows (4.2 m floors), 0.6 gold, 0.4 water,
// 0.2 bronze gate with a gold diamond lattice, 0.1 dark door (wood slats), 0.52 polished ruby stone (#22 name stone). Lit per corner (cheap on phones).
shader_type spatial;
render_mode cull_disabled, vertex_lighting;
#include "res://shaders/nightlight.gdshaderinc"
uniform float night = 0.0;
varying vec3 wp;
varying vec3 wn;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 base = COLOR.rgb;
	float sty = COLOR.a;
	ALBEDO = base;
	ROUGHNESS = 0.85;
	float u = abs(wn.x) > 0.95 ? wp.z : (abs(wn.z) > 0.95 ? wp.x : dot(wp.xz, normalize(vec2(-wn.z, wn.x))));
	bool wall = abs(wn.y) < 0.5;
	if (sty < 0.15) {
		ALBEDO = base * (0.8 + 0.2 * step(0.5, fract(wp.y * 3.0)));
		ROUGHNESS = 0.6;
	} else if (sty < 0.3) {
		float g1 = abs(fract((u + wp.y) / 1.15) - 0.5);
		float g2 = abs(fract((u - wp.y) / 1.15) - 0.5);
		bool line = g1 > 0.43 || g2 > 0.43;
		ALBEDO = line ? vec3(0.84, 0.66, 0.27) : base;
		METALLIC = line ? 0.85 : 0.4;
		ROUGHNESS = line ? 0.3 : 0.55;
	} else if (sty < 0.5) {
		ALBEDO = vec3(0.16, 0.4, 0.5);
		ROUGHNESS = 0.05;
		METALLIC = 0.1;
	} else if (sty < 0.56) {
		// #22 polished ruby: deep red with soft darker veins, glossy, a faint inner glow so it reads red in the shade
		float vein = sin(u * 2.3 + wp.y * 3.1 + sin(u * 0.7) * 2.0) * 0.5 + 0.5;
		ALBEDO = base * (0.78 + 0.3 * vein * vein);
		ROUGHNESS = 0.14;
		METALLIC = 0.08;
		SPECULAR = 0.7;
		EMISSION = base * (0.07 + 0.05 * vein);
	} else if (sty < 0.7) {
		ALBEDO = vec3(0.84, 0.65, 0.26);
		METALLIC = 0.85;
		ROUGHNESS = 0.3;
		if (night > 0.5) { EMISSION = vec3(0.35, 0.25, 0.08); }
	} else if (sty < 0.9 && wall) {
		float bay = 3.6;
		float xm = (fract(u / bay) - 0.5) * bay;
		float ym = mod(wp.y, 4.2);
		vec2 cell = vec2(floor(u / bay), floor(wp.y / 4.2));
		bool win = abs(xm) < 0.62 && ym > 1.0 && (ym < 2.7 || length(vec2(xm, ym - 2.7)) < 0.62);
		bool frame = abs(xm) < 0.8 && ym > 0.85 && (ym < 2.7 || length(vec2(xm, ym - 2.7)) < 0.8) && !win;
		if (win) {
			ALBEDO = vec3(0.11, 0.14, 0.18);
			ROUGHNESS = 0.2;
			if (hash(cell + 2.3) > 0.7) { ALBEDO = vec3(0.42, 0.28, 0.16); ROUGHNESS = 0.8; }   // wooden mashrabiya
			if (night > 0.5 && hash(cell) > 0.3) { EMISSION = vec3(1.0, 0.8, 0.5) * 0.45; }
		} else if (frame) {
			ALBEDO = base * 0.78;
		}
	}
	if (night > 0.5 && sty > 0.65 && wall && wp.y < 6.0) {
		EMISSION += base * 0.06;   // a little uplight on the stone
	}
	EMISSION += ALBEDO * night_light(wp, normalize(wn));
}
