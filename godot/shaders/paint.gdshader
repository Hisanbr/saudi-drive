shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/nightlight.gdshaderinc"
// chat #11: vertex-coloured road paint, kerbs, aprons. White / yellow markings are worn in noisy patches; the
// roundabout truck apron (its colour = World.PAVER) gets a brick paver pattern that fades out with distance.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec2 wp;
varying float wy;
varying vec3 wn;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
void vertex() {
	vec3 w3 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp = w3.xz; wy = w3.y;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 c = COLOR.rgb;
	ROUGHNESS = 0.75;
	bool marking = (c.r > 0.88 && c.g > 0.88) || (c.r > 0.9 && c.g > 0.7 && c.g < 0.85 && c.b < 0.3);
	if (marking) {
		float w = texture(noise, wp / 2.3).r * 0.6 + texture(noise, wp / 0.55 + vec2(0.3, 0.6)).r * 0.4;
		c = mix(c, vec3(0.42, 0.42, 0.43), smoothstep(0.5, 0.25, w) * 0.65);
		c *= 0.9 * mix(0.9, 1.0, texture(noise, wp / 7.0 + vec2(0.7, 0.2)).r);   // g33: road dust on the paint
		c = mix(c, vec3(dot(c, vec3(0.333))), 0.12);
	}
	if (abs(c.r - 0.74) < 0.015 && abs(c.g - 0.70) < 0.015 && abs(c.b - 0.62) < 0.015) {
		// running-bond pavers, 20 x 10 cm, two tones, mortar lines
		vec2 q = wp / vec2(0.2, 0.1);
		q.x += 0.5 * mod(floor(q.y), 2.0);
		vec2 id = floor(q);
		vec2 fq = fract(q);
		float h = hash(id);
		vec3 brick = mix(vec3(0.6, 0.42, 0.36), vec3(0.62, 0.6, 0.56), step(0.55, h)) * (0.9 + 0.18 * hash(id + 3.1));
		float edge = step(fq.x, 0.07) + step(fq.y, 0.12);
		brick = mix(brick, vec3(0.45, 0.43, 0.4), clamp(edge, 0.0, 1.0));
		float far = smoothstep(0.02, 0.06, length(fwidth(wp)));
		c = mix(brick, vec3(0.6, 0.5, 0.45), far);
	}
	if (abs(c.r - 0.33) < 0.015 && abs(c.g - 0.5) < 0.015 && abs(c.b - 0.22) < 0.015) {
		// g27: median / roundabout grass (World.GREEN): watered lawn — deep green, lighter and drier patches, blades close by
		float g1 = texture(noise, wp / 9.0).r;
		float g2 = texture(noise, wp / 1.7 + vec2(0.21, 0.63)).r;
		// g33 "Realism": a real watered median lawn in Jeddah sun — olive green, never cartoon green; dusty dry patches
		c = mix(vec3(0.16, 0.24, 0.09), vec3(0.27, 0.32, 0.14), g1);
		c = mix(c, vec3(0.42, 0.39, 0.25), smoothstep(0.6, 0.85, g2) * 0.6);   // dry spots
		c = mix(c, vec3(0.36, 0.3, 0.2), smoothstep(0.55, 0.95, texture(noise, wp / 31.0 + vec2(0.11, 0.5)).r) * 0.35);   // bare earth
		float blade = hash(floor(wp * vec2(26.0, 9.0) + vec2(0.0, floor(wp.x * 26.0) * 0.37)));
		c *= 0.86 + 0.28 * blade * (1.0 - smoothstep(0.02, 0.09, length(fwidth(wp))));
		ROUGHNESS = 0.92;
	}
	if (abs(c.r - 0.72) < 0.015 && abs(c.g - 0.16) < 0.015 && abs(c.b - 0.14) < 0.015) {
		// g33: kerb red, sun-faded towards pink-brown, grimy at the road edge
		c = vec3(0.5, 0.2, 0.17) * mix(0.78, 1.0, texture(noise, wp / 3.0).r) * mix(0.88, 1.0, texture(noise, wp * 1.7).r);
	}
	ALBEDO = c;
	EMISSION = c * night_light(vec3(wp.x, wy, wp.y), normalize(wn));
}
