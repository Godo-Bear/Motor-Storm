shader_type canvas_item;

uniform vec4 tint : source_color = vec4(1.0, 0.16, 0.03, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float edge = length((UV - 0.5) * vec2(1.75, 1.6));
	COLOR = vec4(tint.rgb, smoothstep(0.55, 1.3, edge) * strength);
}
