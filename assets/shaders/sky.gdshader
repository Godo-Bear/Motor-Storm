shader_type sky;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 zenith : source_color = vec3(0.13, 0.30, 0.55);
uniform vec3 middle : source_color = vec3(0.45, 0.62, 0.74);
uniform vec3 horizon : source_color = vec3(0.93, 0.74, 0.54);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.62, 0.32);
uniform vec3 cloud_color : source_color = vec3(1.0, 0.92, 0.84);
uniform float cloud_cover = 0.35;
uniform float stars = 0.0;
uniform vec3 ground : source_color = vec3(0.45, 0.26, 0.16);

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	vec3 color = mix(horizon, middle, smoothstep(0.0, 0.22, up));
	color = mix(color, zenith, smoothstep(0.15, 0.85, up));
	float toward_sun = max(dot(dir, LIGHT0_DIRECTION), 0.0);
	color += sun_glow * (pow(toward_sun, 6.0) * 0.22 + pow(toward_sun, 60.0) * 0.4);
	if (stars > 0.0 && dir.y > 0.02) {
		vec2 cell = dir.xz / (dir.y + 0.35) * 70.0;
		vec2 id = floor(cell);
		float seed = fract(sin(dot(id, vec2(127.1, 311.7))) * 43758.5453);
		float size = length(fract(cell) - 0.5 - (vec2(fract(seed * 91.7), fract(seed * 37.3)) - 0.5) * 0.6);
		color += vec3(0.85, 0.9, 1.0) * step(0.93, seed) * smoothstep(0.12, 0.02, size) * stars * smoothstep(0.05, 0.4, dir.y) * 1.6;
	}
	if (dir.y > 0.01) {
		vec2 plane = dir.xz / (dir.y + 0.12);
		float cloud = texture(noise_tex, plane * vec2(0.05, 0.12)).r * 0.65 + texture(noise_tex, plane * vec2(0.13, 0.31) + 0.4).r * 0.35;
		cloud = smoothstep(0.695 - cloud_cover * 0.5, 0.955 - cloud_cover * 0.5, cloud) * smoothstep(0.02, 0.25, dir.y);
		color = mix(color, cloud_color * (0.92 + pow(toward_sun, 8.0) * 0.6), cloud * 0.7);
	}
	color += mix(sun_glow, vec3(1.0, 0.95, 0.85), 0.6) * smoothstep(0.9994, 0.9998, toward_sun) * 14.0;
	COLOR = mix(color, ground, smoothstep(0.0, -0.12, dir.y));
}
