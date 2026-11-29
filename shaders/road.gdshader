shader_type spatial;

// Road tiles built by scripts/world/drive_world.gd: asphalt, white edge lines and a dashed
// yellow center line. Each tile passes its direction, so dashes line up across tiles.
// Lines are anti-aliased with fwidth() so they stay crisp without shimmering.

instance uniform vec2 road_direction = vec2(0.0, -1.0);  // world XZ direction of travel
instance uniform float center_line = 1.0;                // 0 on the corner square
instance uniform float edge_lines = 1.0;
instance uniform float road_width = 8.0;          // set per tile: town streets are narrower
uniform vec3 asphalt_color : source_color = vec3(0.25, 0.24, 0.225);
uniform vec3 edge_color : source_color = vec3(0.93, 0.92, 0.86);
uniform vec3 center_color : source_color = vec3(0.95, 0.75, 0.1);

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

float stripe(float distance_from_centre, float half_width) {
	float edge = max(fwidth(distance_from_centre), 1e-4);
	return 1.0 - smoothstep(half_width - edge, half_width + edge, abs(distance_from_centre));
}

void fragment() {
	vec2 p = world_position.xz;
	float across = (UV.x - 0.5) * road_width;        // metres from the middle
	float along = dot(p, normalize(road_direction));  // metres along the road

	float grain = noise(p * 28.0) * 0.5 + noise(p * 7.0) * 0.3 + noise(p * 1.3) * 0.2;
	vec3 color = asphalt_color * (0.82 + 0.3 * grain);
	// Slightly darker wheel tracks in each lane.
	float tracks = stripe(abs(across) - 2.0, 0.6);
	color *= 1.0 - 0.08 * tracks;

	float edges = edge_lines * stripe(abs(across) - (road_width * 0.5 - 0.35), 0.07);
	float dash = step(0.5, fract(along / 6.0));       // 3 m dash, 3 m gap
	float centre = center_line * dash * stripe(across, 0.08);
	float wear = smoothstep(0.2, 0.5, noise(p * 9.0 + 3.0));
	edges *= mix(0.6, 1.0, wear);
	centre *= mix(0.6, 1.0, wear);

	color = mix(color, edge_color, edges);
	color = mix(color, center_color, centre);
	ALBEDO = color;
	ROUGHNESS = mix(0.88, 0.6, max(edges, centre));
	METALLIC = 0.0;
}
