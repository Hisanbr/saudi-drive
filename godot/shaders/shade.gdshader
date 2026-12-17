// g30 "Look": painted-in sun shadows + contact darkening on the ground. Drawn once per time of day from the building
// footprints, palms and lamps (no shadow map): phones get real-looking shade at ~no cost. Multiplies what is under it.
// The stencil keeps overlapping shadows from two buildings from getting darker where they cross (one shade, as in life).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 3;
uniform vec3 tint = vec3(0.55, 0.58, 0.68);
uniform float strength = 1.0;
uniform float far = 400.0;
// g30-b: plain alpha blending (a dark shade laid over the ground) instead of a multiply: a multiply depends on how each
// graphics chip stores HDR (with glow the buffer holds 1/4 brightness) and could tint or blacken the picture
uniform float boost = 1.0;   // unused, kept so old materials still load
varying float dist;
void vertex() { dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz); }
void fragment() {
	float k = COLOR.a * strength * (1.0 - smoothstep(far * 0.45, far, dist));
	ALBEDO = tint * 0.18;
	ALPHA = clamp(k * 0.44, 0.0, 0.9);
}
