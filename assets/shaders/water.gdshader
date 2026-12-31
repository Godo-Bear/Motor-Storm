shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

// UV2.x = depth of the bed below the surface, in metres.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 shallow : source_color = vec3(0.30, 0.36, 0.28);
uniform vec3 deep : source_color = vec3(0.06, 0.20, 0.20);
uniform float rise = 0.0;
uniform vec2 flow = vec2(0.06, 0.012);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 a = p * 0.055 + flow * TIME;
	vec2 b = p * 0.13 - flow.yx * TIME * 1.7;
	const float STEP = 0.012;
	float h = texture(noise_tex, a).r + texture(noise_tex, b).r * 0.6;
	float hx = texture(noise_tex, a + vec2(STEP, 0.0)).r + texture(noise_tex, b + vec2(STEP, 0.0)).r * 0.6;
	float hz = texture(noise_tex, a + vec2(0.0, STEP)).r + texture(noise_tex, b + vec2(0.0, STEP)).r * 0.6;
	vec3 ripple = normalize(vec3(h - hx, 0.42, h - hz));
	NORMAL = normalize((VIEW_MATRIX * vec4(ripple, 0.0)).xyz);
	float depth = UV2.x + rise;
	float body = smoothstep(0.0, 1.1, depth);
	float foam = smoothstep(0.17, 0.02, depth - 0.04 + (h - 0.8) * 0.3);
	ALBEDO = mix(mix(shallow, deep, body), vec3(0.88, 0.83, 0.75), clamp(foam, 0.0, 1.0) * 0.65);
	ROUGHNESS = mix(0.12, 0.7, clamp(foam, 0.0, 1.0));
	SPECULAR = 0.7;
	METALLIC = 0.0;
	ALPHA = smoothstep(-0.02, 0.1, depth) * mix(0.7, 0.95, body);
}
