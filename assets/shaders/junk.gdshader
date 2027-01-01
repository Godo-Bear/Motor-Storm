shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

// Abandoned cars. COLOR.a picks the finish as in car.gdshader; INSTANCE_CUSTOM holds the old paint
// and, in a, how far the car has been crushed.
uniform float flat_height = 0.4;
// Height of the design origin above the ground.
uniform float lift = 0.52;
uniform vec3 rust : source_color = vec3(0.36, 0.17, 0.08);

varying vec3 local_pos;
varying vec3 paint;
varying float crushed;
varying float seed;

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

void vertex() {
	local_pos = VERTEX;
	paint = INSTANCE_CUSTOM.rgb;
	crushed = INSTANCE_CUSTOM.a;
	seed = floor(MODEL_MATRIX[3].x * 3.0);
	float height = VERTEX.y + lift;
	// The roof folds down onto the sills, and the metal creases and spreads.
	float low = flat_height * (1.0 - exp(-max(height, 0.0) / flat_height));
	vec3 at = VERTEX * 2.6 + seed;
	vec3 crease = vec3(blotch(at), blotch(at + 19.0), blotch(at + 41.0)) - 0.5;
	float loose = crushed * smoothstep(0.05, 0.5, height);
	VERTEX.y = mix(height, low, crushed) + crease.y * 0.16 * loose;
	VERTEX.xz = VERTEX.xz * (1.0 + 0.05 * crushed) + crease.xz * 0.24 * loose;
}

void fragment() {
	float finish = COLOR.a;
	vec3 raw = pow(COLOR.rgb, vec3(2.2));
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	facet *= dot(facet, VIEW) < 0.0 ? -1.0 : 1.0;
	NORMAL = normalize(mix(NORMAL, facet, crushed * 0.85));
	float patches = blotch(local_pos * 2.2 + seed) * 0.6 + blotch(local_pos * 7.0 + seed) * 0.28 + blotch(local_pos * 23.0) * 0.12;
	float low = smoothstep(0.25, -0.25, local_pos.y);
	vec3 base = raw;
	float eaten = smoothstep(0.58, 0.68, patches + low * 0.16 + crushed * 0.03);
	ROUGHNESS = 0.55;
	METALLIC = 0.0;
	if (finish > 0.95) {
		base = pow(paint, vec3(2.2)) * (0.8 + 0.4 * patches);
	} else if (finish > 0.75) {
		ROUGHNESS = 0.9;
		// Rubber and trim rot, but do not rust.
		eaten = 0.0;
	} else if (finish > 0.65) {
		// Window frames in paint, and holes where the glass was.
		float edge = min(COLOR.r, COLOR.g);
		bool hole = edge > 0.10;
		base = hole ? vec3(0.012) : pow(paint, vec3(2.2));
		eaten *= hole ? 0.0 : 1.0;
	} else {
		METALLIC = 0.5;
		ROUGHNESS = 0.45;
	}
	vec3 oxide = rust * (0.45 + 0.9 * blotch(local_pos * 11.0));
	ALBEDO = mix(base, oxide, eaten);
	ROUGHNESS = mix(ROUGHNESS, 0.95, eaten);
	METALLIC *= 1.0 - eaten;
}
