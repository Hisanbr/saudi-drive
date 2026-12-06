// Traffic cars: all lamp glass in one draw. Vertex colour = lamp colour; vertex alpha = which lamp (0 head, 0.33 tail,
// 0.66 left indicator, 1 right indicator). Per-car uniform lamps (g6-b: own material per car, no instance uniforms) = how bright each one is now.
shader_type spatial;
render_mode cull_disabled;
uniform vec4 lamps = vec4(0.0);
void fragment() {
	float k = COLOR.a;
	float e = k < 0.16 ? lamps.x : (k < 0.5 ? lamps.y : (k < 0.83 ? lamps.z : lamps.w));
	ALBEDO = COLOR.rgb * 0.45;
	ROUGHNESS = 0.2;
	EMISSION = COLOR.rgb * e;
}
