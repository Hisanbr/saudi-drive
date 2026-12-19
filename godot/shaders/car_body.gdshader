// Traffic cars: the whole body in one draw. Vertex colour = the part's own colour, its alpha = 1 on paint (the car's
// colour). g6-b: paint / lamps are plain uniforms — each traffic car has its own copy of this material (the phone's GL
// driver lost or swapped instance uniforms = cars flashing / changing colour). Wheels use the shared copy (alpha 0).
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/car_sheen.gdshaderinc"
#include "res://shaders/nightlight.gdshaderinc"
uniform vec4 paint : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform float rough = 0.42;
uniform float metal = 0.12;
void fragment() {
	float m = COLOR.a;
	ALBEDO = mix(COLOR.rgb, paint.rgb, m);
	ROUGHNESS = mix(0.6, rough, m);
	METALLIC = mix(0.05, metal, m);
	EMISSION = car_sheen(NORMAL, VIEW, INV_VIEW_MATRIX) * mix(vec3(0.45), mix(vec3(1.0), paint.rgb, 0.25), m);
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION += ALBEDO * night_light(wpos, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz));
}
