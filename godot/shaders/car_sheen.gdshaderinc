// v0.85 car look (owner, Dec 2026): "clean and solid", satin paint — not Forza/NFS gloss. A baked studio reflection:
// sky colour above, ground colour below, a soft horizon line, stronger at grazing angles (fresnel). No real reflections
// (the phone can't afford them and they made the paint look dented). Numbers: js/tuning.js carLook.
uniform float sheen = 0.3;
uniform float env = 1.0;
uniform vec3 sky_col : source_color = vec3(0.78, 0.86, 0.96);
uniform vec3 ground_col : source_color = vec3(0.32, 0.29, 0.26);

vec3 car_sheen(vec3 n_view, vec3 v_view, mat4 inv_view) {
	vec3 r = reflect(-v_view, n_view);
	vec3 rw = normalize((inv_view * vec4(r, 0.0)).xyz);
	float up = smoothstep(-0.25, 0.45, rw.y);
	vec3 envc = mix(ground_col, sky_col, up);
	float band = exp(-pow((rw.y - 0.06) / 0.07, 2.0));
	float fres = pow(1.0 - clamp(dot(n_view, v_view), 0.0, 1.0), 3.0);
	return (envc * (0.2 + 0.8 * fres) + vec3(band * 0.3)) * sheen * env;
}
