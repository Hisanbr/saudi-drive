// Traffic cars: the whole body in one draw. Vertex colour = the part's own colour, its alpha = 1 on paint (the car's
// colour is a per-car instance uniform, so every traffic car shares this one material).
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/car_sheen.gdshaderinc"
instance uniform vec4 paint : source_color, instance_index(0) = vec4(0.9, 0.9, 0.9, 1.0);
instance uniform vec4 lamps : instance_index(1) = vec4(0.0);
uniform float rough = 0.42;
uniform float metal = 0.12;
void fragment() {
	float m = COLOR.a;
	ALBEDO = mix(COLOR.rgb, paint.rgb, m);
	ROUGHNESS = mix(0.6, rough, m);
	METALLIC = mix(0.05, metal, m);
	EMISSION = car_sheen(NORMAL, VIEW, INV_VIEW_MATRIX) * mix(vec3(0.45), mix(vec3(1.0), paint.rgb, 0.25), m);
}
