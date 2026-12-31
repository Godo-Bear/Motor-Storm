shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

// Leaves and grass. COLOR is the per-instance tint; UV.y runs from the root (0) to the tip (1).
uniform vec3 shade : source_color = vec3(0.10, 0.17, 0.07);
uniform vec3 light : source_color = vec3(0.30, 0.42, 0.14);
uniform vec3 cover_color : source_color = vec3(0.93, 0.95, 0.98);
uniform float cover = 0.0;
uniform float sway = 0.05;

varying vec3 local_normal;
varying float patchy;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = TIME * 1.7 + origin.x * 0.31 + origin.z * 0.23;
	float bend = UV.y * UV.y * sway;
	VERTEX.x += (sin(phase) + 0.4 * sin(phase * 2.7 + VERTEX.y)) * bend;
	VERTEX.z += cos(phase * 0.83 + VERTEX.y * 0.5) * bend;
	local_normal = NORMAL;
	patchy = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 color = mix(shade, light, clamp(UV.y * 0.85 + local_normal.y * 0.3 + (patchy - 0.5) * 0.3, 0.0, 1.0));
	color *= COLOR.rgb;
	float snow = cover * smoothstep(0.05, 0.6, local_normal.y + (UV.y - 0.5) * 0.3);
	ALBEDO = mix(color, cover_color, snow);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = color * 0.35 * (1.0 - snow);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
