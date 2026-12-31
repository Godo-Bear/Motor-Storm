shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// COLOR: r = road, g = mud, b = wet, a = rock. UV = (metres right of the centreline, metres along it).
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 sand_a : source_color = vec3(0.72, 0.46, 0.29);
uniform vec3 sand_b : source_color = vec3(0.58, 0.32, 0.19);
uniform vec3 road_a : source_color = vec3(0.70, 0.47, 0.31);
uniform vec3 road_b : source_color = vec3(0.50, 0.30, 0.19);
uniform vec3 rock_a : source_color = vec3(0.62, 0.25, 0.13);
uniform vec3 rock_b : source_color = vec3(0.36, 0.13, 0.08);
uniform vec3 rock_c : source_color = vec3(0.80, 0.52, 0.34);
uniform vec3 mud_a : source_color = vec3(0.20, 0.115, 0.07);
uniform vec3 mud_b : source_color = vec3(0.095, 0.055, 0.035);
uniform vec3 brush_tint : source_color = vec3(0.47, 0.42, 0.21);
uniform vec3 ice_a : source_color = vec3(0.52, 0.72, 0.80);
uniform vec3 ice_b : source_color = vec3(0.22, 0.42, 0.52);
uniform vec3 cover_color : source_color = vec3(0.80, 0.52, 0.34);
uniform float cover = 0.0;
uniform float strata = 1.0;
uniform float bump = 1.0;
uniform bool fine_ground = true;
// Ruts dug by the cars, and rain.
uniform sampler2D wear_tex : filter_linear, hint_default_black;
uniform float wear_span = 409.6;
uniform float wear_origin = 204.8;
uniform float wetness = 0.0;
uniform float snowfall = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = VERTEX;
	world_normal = NORMAL;
}

float noise(vec2 p) {
	return texture(noise_tex, p).r;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 n = normalize(world_normal);
	float macro = noise(p * 0.004);
	float mid = noise(p * 0.031 + 0.37);
	float fine = noise(p * 0.19);
	float grit = fine_ground ? noise(p * 0.83) : fine;

	float height_field = fine * 0.65 + grit * 0.35;
	vec3 color = mix(sand_b, sand_a, clamp(macro * 0.7 + mid * 0.75 - 0.15, 0.0, 1.0));
	color = mix(color, brush_tint * (0.7 + 0.6 * mid), UV2.x * smoothstep(0.3, 0.62, mid * 0.6 + fine * 0.5) * 0.7);
	color *= 0.80 + 0.42 * height_field;
	float rough = 0.95;

	// Packed road: compacted centre, two darker rut bands and streaks dragged along the route.
	float road = smoothstep(0.25, 0.75, COLOR.r + (fine - 0.5) * 0.5);
	float streak = noise(vec2(UV.x * 0.09, UV.y * 0.011));
	float streak_fine = fine_ground ? noise(vec2(UV.x * 0.31 + 0.2, UV.y * 0.05)) : mid;
	float lane = abs(UV.x + (noise(vec2(UV.y * 0.004, 0.5)) - 0.5) * 7.0);
	float ruts = smoothstep(1.3, 0.2, abs(lane - 1.6)) * 0.75;
	vec3 road_color = mix(road_b, road_a, clamp(streak * 0.7 + streak_fine * 0.25 + mid * 0.35 - 0.12, 0.0, 1.0));
	road_color *= (0.86 + 0.28 * grit) * (1.0 - ruts * 0.26);
	color = mix(color, road_color, road);
	height_field = mix(height_field, height_field * 0.6 + streak_fine * 0.18 - ruts * 0.2, road);

	// Layered sandstone wherever it is steep.
	float steep = smoothstep(0.86, 0.66, n.y + (fine - 0.5) * 0.12);
	float rock = clamp(max(steep, COLOR.a * smoothstep(0.98, 0.80, n.y + (mid - 0.5) * 0.25)), 0.0, 1.0);
	if (rock > 0.01) {
		vec3 blend = pow(abs(n), vec3(4.0));
		blend /= blend.x + blend.y + blend.z;
		float side = noise(world_pos.zy * vec2(0.05, 0.11)) * blend.x + noise(world_pos.xy * vec2(0.05, 0.11)) * blend.z + mid * blend.y;
		float side_fine = fine_ground ? noise(world_pos.zy * 0.24) * blend.x + noise(world_pos.xy * 0.24) * blend.z + fine * blend.y : side;
		float warp = noise(world_pos.xz * 0.009);
		float layer = world_pos.y * 0.62 + warp * 3.0 + side * 0.5;
		float band = noise(vec2(layer * 0.073, 0.13));
		float ledge = smoothstep(0.35, 0.5, fract(layer)) * smoothstep(1.0, 0.86, fract(layer));
		float massive = clamp(side * 1.3 - 0.12, 0.0, 1.0);
		band = mix(massive, band, strata);
		ledge = mix(0.75 + 0.25 * side_fine, ledge, strata);
		vec3 rock_color = mix(rock_b, rock_a, smoothstep(0.25, 0.6, band));
		rock_color = mix(rock_color, rock_c, smoothstep(0.6, 0.8, band) * 0.75);
		rock_color *= (0.62 + 0.38 * ledge) * (0.72 + 0.56 * side_fine);
		rock_color = mix(rock_color, cover_color * (0.8 + 0.3 * grit), cover * smoothstep(0.35, 0.72, n.y + (side_fine - 0.5) * 0.5));
		color = mix(color, rock_color, rock);
		height_field = mix(height_field, side_fine + ledge * 0.5, rock);
		rough = mix(rough, 0.86, rock);
	}

	float mud = smoothstep(0.2, 0.65, COLOR.g + (fine - 0.5) * 0.35);
	float pool = smoothstep(0.50, 0.36, mid * 0.6 + fine * 0.4) * mud;
	color = mix(color, mix(mud_a, mud_b, pool) * (0.7 + 0.6 * height_field), mud);
	rough = mix(rough, mix(0.62, 0.14, pool), mud);
	height_field = mix(height_field, (fine * 0.7 + grit * 0.5) * 1.3 * (1.0 - pool), mud);

	// UV2.y marks ice: glassy blue with pale cracks.
	if (UV2.y > 0.01) {
		float crack = smoothstep(0.035, 0.0, abs(noise(p * 0.021 + 0.7) - 0.5)) + 0.6 * smoothstep(0.03, 0.0, abs(noise(p * 0.057) - 0.48));
		vec3 ice = mix(ice_b, ice_a, clamp(mid * 0.9 + macro * 0.4 - 0.2, 0.0, 1.0)) + crack * 0.22;
		ice = mix(ice, sand_a, smoothstep(0.62, 0.78, mid * 0.7 + fine * 0.35));
		float glaze = smoothstep(0.3, 0.7, UV2.y + (fine - 0.5) * 0.4);
		color = mix(color, ice, glaze);
		rough = mix(rough, 0.16 + 0.3 * fine, glaze);
		height_field = mix(height_field, 0.5 + crack * 0.15, glaze);
	}

	float wear = texture(wear_tex, (p + wear_origin) / wear_span).r * (1.0 - rock);
	wear = smoothstep(0.04, 0.8, wear * (0.8 + 0.4 * grit));
	color = mix(color, mix(mud_b, color * 0.55, 0.6), wear * 0.8);
	height_field -= wear * 0.9;
	color = mix(color, cover_color * (0.86 + 0.2 * fine), snowfall * smoothstep(0.55, 0.9, n.y) * (1.0 - wear) * 0.75);
	float puddle = wetness * smoothstep(0.52, 0.34, mid * 0.6 + fine * 0.4 - wear * 0.25) * smoothstep(0.93, 0.99, n.y);
	rough = mix(rough, 0.12, puddle);

	float wet = max(COLOR.b, wetness * (0.55 + 0.45 * puddle));
	color *= 1.0 - 0.5 * wet;
	rough = mix(rough, 0.45, wet);

	// Bump from screen-space derivatives of the composed height, faded out with distance.
	if (fine_ground) {
	float distance_fade = 1.0 - smoothstep(25.0, 90.0, length(VERTEX));
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhdx = dFdx(height_field);
	float dhdy = dFdy(height_field);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 gradient = sign(det) * (dhdx * r1 + dhdy * r2);
	NORMAL = normalize(max(abs(det), 0.00001) * NORMAL - gradient * 0.14 * bump * distance_fade);
	}

	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = mix(0.25, 0.42, max(mud, wet));
	AO = mix(1.0, 0.55 + 0.45 * height_field, 0.6);
}
