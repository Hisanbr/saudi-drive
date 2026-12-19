// #21: the soft glow round a street-lamp head (quads in a MultiMesh, turned to face the camera, added on top).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.8, 0.55);
uniform float strength = 0.55;
varying float fade;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float dist = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	fade = 1.0 - smoothstep(220.0, 400.0, dist);
	// far away a lamp would shrink to a dot: keep it a few pixels big
	VERTEX *= 1.0 + clamp(dist / 120.0, 0.0, 1.5);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float g = pow(max(1.0 - d, 0.0), 2.4);
	float core = pow(max(1.0 - d * 3.2, 0.0), 2.0);
	ALBEDO = (col * g * strength + vec3(1.0, 0.95, 0.85) * core * 0.8) * fade;
}
