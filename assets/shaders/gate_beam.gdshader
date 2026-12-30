shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.55, 0.12);
uniform float strength = 0.0;

void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	float rise = fract(UV.y * 5.0 + TIME * 0.6);
	ALBEDO = color * strength;
	ALPHA = edge * pow(UV.y, 1.6) * (0.55 + 0.45 * smoothstep(0.0, 0.5, rise) * smoothstep(1.0, 0.5, rise));
}
