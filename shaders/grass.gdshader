shader_type spatial;

// Grass tiles around the training lot and road (scripts/world/drive_world.gd).
// Two greens mixed by world-space noise, so tiles join without seams. No textures.

uniform vec3 grass_light : source_color = vec3(0.36, 0.5, 0.22);
uniform vec3 grass_dark : source_color = vec3(0.22, 0.36, 0.14);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y);
}

void fragment() {
	vec2 p = world_position.xz;
	float patches = noise(p * 0.08) * 0.6 + noise(p * 0.4) * 0.3 + noise(p * 3.0) * 0.1;
	ALBEDO = mix(grass_dark, grass_light, patches);
	ROUGHNESS = 0.95;
	METALLIC = 0.0;
}
