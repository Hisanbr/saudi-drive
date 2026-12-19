// #21 night lighting (owner: "headlights look like a cheap torch; street lamps light nothing — in Saudi, street lights
// beautifully illuminate everything"). Real lights are too dear in this renderer (every light draws the objects near it
// again), so the light is worked out in the surfaces' own shaders and added as EMISSION = albedo × light:
//  - STREET LAMPS: a top-down light map of the whole city (World.night_map: every lamp head splatted as a soft pool,
//    stretched along its road, summed as 1 - exp(-sum) so pools overlap without burning out). Lights the ground fully,
//    walls / car sides less, and fades out above the lamp heads (~8 m).
//  - YOUR HEADLIGHTS: a real low-beam projector in maths — wide flood, brighter centre, the sharp cut-off line (flat on
//    the oncoming side, kicking up on the kerb side), reach set by the inverse square; the high beam has no cut-off and
//    throws twice as far. Lights the road, kerbs, walls, signs and the cars ahead (only the sides turned to you).
// Globals are set by main.gd (World.night_map for the map, main._night_globals for the beam) — see project.godot.
global uniform float nl_on;        // 0 day / sunset, 1 night
global uniform sampler2D nl_map;   // street-lamp light map (R)
global uniform vec4 nl_rect;       // map: x0, z0, 1 / width, 1 / depth (world metres)
global uniform vec4 nl_car;        // headlamp face: x, z, forward x, forward z
global uniform vec4 nl_right;      // right x, right z, beam (0 off / 1 low / 2 high), lamp height
global uniform vec4 nl_gain;       // street gain, headlight gain, -, -

float nl_head(vec3 p, vec3 n) {
	float mode = nl_right.z;
	if (mode < 0.5) { return 0.0; }
	vec2 d = p.xz - nl_car.xy;
	float fw = dot(d, nl_car.zw);
	if (fw < 0.15) { return 0.0; }
	float x = dot(d, nl_right.xy);
	float h = nl_right.w;
	bool hi = mode > 1.5;
	float a = abs(x) / (fw + 2.2);
	float spread = 1.0 - smoothstep(hi ? 0.42 : 0.6, hi ? 0.72 : 0.95, a);
	float cw = hi ? 0.09 * fw + 0.8 : 0.13 * fw + 0.9;
	float centre = exp(-(x / cw) * (x / cw));
	float ang = spread * (0.4 + 0.6 * centre);
	float cut = hi ? h + 0.04 * fw : h - 0.011 * fw + max(x, 0.0) * 0.27;
	float vert = 1.0 - smoothstep(cut - 0.06, cut + 0.1 + fw * 0.004, p.y);
	float r = hi ? 40.0 : 20.0;
	float dist = smoothstep(-0.5, 5.5, fw) / (1.0 + (fw / r) * (fw / r));
	vec3 L = normalize(vec3(d.x, p.y - h, d.y));
	float face = clamp(n.y * 0.9 + dot(n, -L) * 1.3, 0.0, 1.0);
	return ang * vert * dist * face * (hi ? 1.2 : 1.0);
}

float nl_street(vec3 p, vec3 n) {
	vec2 uv = (p.xz - nl_rect.xy) * nl_rect.zw;
	float s = texture(nl_map, uv).r;
	float hf = 1.0 - smoothstep(4.5, 12.0, p.y);
	float face = clamp(0.4 + 0.6 * n.y, 0.0, 1.0);
	return s * hf * face;
}

// light (linear colour) falling on a surface at world position p with world normal n
vec3 night_light(vec3 p, vec3 n) {
	if (nl_on < 0.5) { return vec3(0.0); }
	return vec3(1.0, 0.78, 0.52) * (nl_street(p, n) * nl_gain.x) + vec3(0.93, 0.96, 1.0) * (nl_head(p, n) * nl_gain.y);
}
