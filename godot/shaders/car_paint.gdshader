// Your car's paint (one material per car; colour set from the game). Lit per pixel, also on phones.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/car_sheen.gdshaderinc"
uniform vec4 paint : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform float rough = 0.42;
uniform float metal = 0.12;
void fragment() {
	ALBEDO = paint.rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = car_sheen(NORMAL, VIEW, INV_VIEW_MATRIX) * mix(vec3(1.0), paint.rgb, 0.25);
}
