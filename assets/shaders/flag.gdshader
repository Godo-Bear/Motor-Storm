shader_type spatial;
render_mode cull_disabled;

// UV.x runs from the pole (0) to the free edge (1).
uniform vec3 color_a : source_color = vec3(1.0, 0.36, 0.05);
uniform vec3 color_b : source_color = vec3(0.96, 0.93, 0.86);

void vertex() {
	float phase = TIME * 7.0 + (MODEL_MATRIX[3].x + MODEL_MATRIX[3].z) * 0.7 - UV.x * 5.0 - UV.y * 1.3;
	VERTEX.z += sin(phase) * 0.17 * UV.x;
	NORMAL = normalize(vec3(cos(phase) * 0.6 * UV.x, 0.0, 1.0));
}

void fragment() {
	float stripe = step(0.5, fract((UV.y + UV.x * 0.35) * 2.0));
	ALBEDO = mix(color_a, color_b, stripe);
	ROUGHNESS = 0.8;
	BACKLIGHT = ALBEDO * 0.35;
}
