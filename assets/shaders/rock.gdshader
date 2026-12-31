shader_type spatial;
render_mode diffuse_burley;

// Boulders and distant mesas: the same strata as the terrain cliffs, in world space.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 rock_a : source_color = vec3(0.62, 0.25, 0.13);
uniform vec3 rock_b : source_color = vec3(0.36, 0.13, 0.08);
uniform vec3 rock_c : source_color = vec3(0.80, 0.52, 0.34);
uniform float strata_scale = 0.62;
uniform float strata = 1.0;
uniform vec3 cover_color : source_color = vec3(0.80, 0.52, 0.34);
uniform float cover = 0.0;
uniform float snow_line = 9999.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 blend = pow(abs(normalize(world_normal)), vec3(4.0));
	blend /= blend.x + blend.y + blend.z;
	float detail_scale = strata_scale * 0.57;
	float side = texture(noise_tex, world_pos.zy * detail_scale * 0.22).r * blend.x + texture(noise_tex, world_pos.xy * detail_scale * 0.22).r * blend.z + texture(noise_tex, world_pos.xz * detail_scale * 0.22).r * blend.y;
	float fine = texture(noise_tex, world_pos.zy * detail_scale).r * blend.x + texture(noise_tex, world_pos.xy * detail_scale).r * blend.z + texture(noise_tex, world_pos.xz * detail_scale).r * blend.y;
	float layer = world_pos.y * strata_scale + side * 0.7 + texture(noise_tex, world_pos.xz * strata_scale * 0.015).r * 3.0;
	float band = texture(noise_tex, vec2(layer * 0.073, 0.13)).r;
	float ledge = smoothstep(0.35, 0.5, fract(layer)) * smoothstep(1.0, 0.86, fract(layer));
	band = mix(clamp(side * 1.3 - 0.12, 0.0, 1.0), band, strata);
	ledge = mix(0.75 + 0.25 * fine, ledge, strata);
	vec3 color = mix(rock_b, rock_a, smoothstep(0.25, 0.6, band));
	color = mix(color, rock_c, smoothstep(0.6, 0.8, band) * 0.75);
	color = mix(color, rock_c * 0.85, blend.y * 0.45);
	color *= (0.68 + 0.32 * ledge) * (0.7 + 0.6 * fine);
	float up = normalize(world_normal).y;
	color = mix(color, cover_color * (0.75 + 0.4 * fine), cover * smoothstep(0.25, 0.7, up + (fine - 0.5) * 0.6));
	color = mix(color, vec3(0.90, 0.93, 0.97), smoothstep(-14.0, 14.0, world_pos.y - snow_line + (side - 0.5) * 60.0 + up * 16.0));
	ALBEDO = color;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
