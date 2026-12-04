// Traffic cars: all lamp glass in one draw. Vertex colour = lamp colour; vertex alpha = which lamp (0 head, 0.33 tail,
// 0.66 left indicator, 1 right indicator). Per-car instance uniform lamps = how bright each one is now.
shader_type spatial;
render_mode cull_disabled;
instance uniform vec4 paint : source_color, instance_index(0) = vec4(0.9, 0.9, 0.9, 1.0);
instance uniform vec4 lamps : instance_index(1) = vec4(0.0);
void fragment() {
	float k = COLOR.a;
	float e = k < 0.16 ? lamps.x : (k < 0.5 ? lamps.y : (k < 0.83 ? lamps.z : lamps.w));
	ALBEDO = COLOR.rgb * 0.45;
	ROUGHNESS = 0.2;
	EMISSION = COLOR.rgb * e;
}
