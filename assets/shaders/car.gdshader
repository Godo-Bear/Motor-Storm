shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// One material for a whole car, so a car is a handful of draw calls. COLOR.a picks the finish:
// 1.0 paint with livery, 0.9 accent paint, 0.8 matte trim (rgb), 0.7 cabin (r, g = distance from
// the window edges), 0.6 plain paint, 0.5 dark glass, 0.4 metal (rgb), 0.2 lamp (rgb).
uniform vec3 paint : source_color = vec3(0.0, 0.56, 0.70);
uniform vec3 accent : source_color = vec3(0.95, 0.93, 0.86);
uniform vec3 soil : source_color = vec3(0.62, 0.40, 0.26);
uniform float dirt : hint_range(0.0, 1.0) = 0.3;
uniform float lamp_energy = 2.4;
uniform bool is_wheel = false;
// Bodywork drawn larger than it was designed keeps its livery in proportion.
uniform float art_scale = 1.0;
// Livery: 0 bonnet stripes + slash, 1 two-tone waist, 2 fade of bars.
uniform int livery = 0;
// Door outline: z start, z end, y bottom, y top. Zero width = none.
uniform vec4 door = vec4(0.0);
// Number disc: z, y, radius.
uniform vec3 roundel = vec3(0.0);

varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX / art_scale;
	local_normal = NORMAL;
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float blotch(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash(i), hash(i + vec3(1, 0, 0)), f.x);
	float b = mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x);
	float c = mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x);
	float d = mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

// Anti-aliased "x is above edge".
float above(float edge, float x) {
	float w = fwidth(x) + 0.0005;
	return smoothstep(edge - w, edge + w, x);
}

float band(float from, float to, float x) {
	return above(from, x) * (1.0 - above(to, x));
}

vec3 decorate(vec3 p, vec3 n) {
	vec3 color = paint;
	float side = smoothstep(0.45, 0.6, abs(n.x));
	float top = smoothstep(0.5, 0.65, n.y);
	float mask = 0.0;
	if (livery == 0) {
		mask = max(top * band(0.10, 0.27, abs(p.x)), side * (band(-0.12, 0.10, p.z * 0.6 + p.y - 0.52) + band(0.15, 0.20, p.z * 0.6 + p.y - 0.52)));
	} else if (livery == 1) {
		mask = side * (1.0 - above(0.06 + p.z * 0.07, p.y)) + top * above(0.42, abs(p.x)) * (1.0 - above(-0.75, p.z));
	} else {
		float s = p.z * 0.9 - p.y * 0.8;
		mask = side * above(0.35 + s * 0.28, fract(s * 4.5)) * above(0.0, s) + top * band(-0.16, 0.16, p.x);
	}
	color = mix(color, accent, clamp(mask, 0.0, 1.0));
	if (roundel.z > 0.0) {
		float r = length(p.zy - roundel.xy);
		color = mix(color, vec3(0.93), side * (1.0 - above(roundel.z, r)));
		color = mix(color, vec3(0.02), side * band(roundel.z, roundel.z + 0.012, r));
	}
	return color;
}

float panel_gaps(vec3 p, vec3 n) {
	if (door.x == door.y || abs(n.x) < 0.45) {
		return 0.0;
	}
	vec2 middle = vec2(door.x + door.y, door.z + door.w) * 0.5;
	vec2 extent = vec2(door.y - door.x, door.w - door.z) * 0.5 - 0.06;
	vec2 q = abs(p.zy - middle) - extent;
	float d = abs(length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.06);
	float handle = max(abs(p.z - door.y + 0.12) - 0.05, abs(p.y - door.w + 0.09) - 0.012);
	return max(1.0 - above(0.006, d), 1.0 - above(0.0, handle));
}

void fragment() {
	float finish = COLOR.a;
	vec3 raw = pow(COLOR.rgb, vec3(2.2));
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 base = raw;
	bool glossy = false;
	bool glass = false;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	if (finish > 0.95) {
		base = decorate(local_pos, local_normal);
		base = mix(base, vec3(0.01), panel_gaps(local_pos, local_normal));
		glossy = true;
	} else if (finish > 0.85) {
		base = accent;
		glossy = true;
	} else if (finish > 0.75) {
		ROUGHNESS = 0.8;
		SPECULAR = 0.3;
	} else if (finish > 0.65) {
		float edge = min(COLOR.r, COLOR.g);
		glass = edge > 0.13;
		glossy = edge < 0.10;
		base = glossy ? paint : vec3(0.012);
		ROUGHNESS = 0.6;
	} else if (finish > 0.55) {
		base = paint;
		glossy = true;
	} else if (finish > 0.45) {
		glass = true;
	} else if (finish > 0.3) {
		METALLIC = 0.75;
		ROUGHNESS = 0.34;
	}
	if (glossy) {
		// Base coat under lacquer: richer toward grazing angles.
		base *= mix(0.6, 1.1, pow(facing, 0.8));
		METALLIC = 0.2;
		ROUGHNESS = 0.22;
		SPECULAR = 0.8;
		RIM = 0.25;
		RIM_TINT = 0.4;
	} else if (glass) {
		base = mix(vec3(0.05, 0.075, 0.09), vec3(0.012, 0.018, 0.024), facing);
		ROUGHNESS = 0.05;
		SPECULAR = 1.0;
	}
	ALBEDO = base;
	if (finish < 0.3) {
		ROUGHNESS = 0.2;
		EMISSION = base * lamp_energy * (0.45 + 0.55 * facing);
	} else {
		// Dust settles low down and on top, thrown on in blotches.
		float low = is_wheel ? 0.55 : smoothstep(0.35, -0.35, local_pos.y);
		float patches = blotch(local_pos * 5.0) * 0.65 + blotch(local_pos * 17.0) * 0.35;
		float grime = clamp((low + max(local_normal.y, 0.0) * 0.1) * dirt * 1.7 - (1.0 - patches) * 0.5, 0.0, 0.9);
		grime *= glass ? 0.4 : 1.0;
		ALBEDO = mix(ALBEDO, soil * (0.6 + 0.5 * patches), grime);
		ROUGHNESS = mix(ROUGHNESS, 0.95, grime);
		METALLIC *= 1.0 - grime;
	}
}
