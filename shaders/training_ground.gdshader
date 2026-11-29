shader_type spatial;

// Training-lot ground, drawn on the 24 x 24 m TrainingFloor in scenes/main/main.tscn.
//
//   - Asphalt with fine grain and faint stains, made from noise (no texture files).
//   - White parking-bay lines for the pickup truck, ambulance and car, and a border line.
//   - A yellow hatched loading box behind the ambulance's rear ramp.
//   - A concrete kerb band around the edge of the lot, open where roads leave (north, east).
//
// Everything is placed in world metres, so if vehicles move in main.tscn, move the
// matching numbers below too. Lines are anti-aliased with fwidth() so they stay crisp
// on the iPad without shimmering.

uniform vec3 asphalt_color : source_color = vec3(0.25, 0.24, 0.225);
uniform vec3 line_color : source_color = vec3(0.93, 0.92, 0.86);
uniform vec3 loading_color : source_color = vec3(0.95, 0.72, 0.1);
uniform vec3 kerb_color : source_color = vec3(0.62, 0.62, 0.6);
uniform float lot_half_size = 12.0;   // floor is 24 x 24 m, centred on the origin

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Smooth value noise in 0..1.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y);
}

// 1 inside a stripe of the given half-width around distance 0, with a soft 1-pixel edge.
float stripe(float distance_from_centre, float half_width) {
	float edge = max(fwidth(distance_from_centre), 1e-4);
	return 1.0 - smoothstep(half_width - edge, half_width + edge, abs(distance_from_centre));
}

// 1 between lo and hi, with a soft 1-pixel edge.
float between(float v, float lo, float hi) {
	float edge = max(fwidth(v), 1e-4);
	return smoothstep(lo - edge, lo + edge, v) * (1.0 - smoothstep(hi - edge, hi + edge, v));
}

// 1 inside the box [lo, hi], with a soft 1-pixel edge.
float inside(vec2 p, vec2 lo, vec2 hi) {
	vec2 edge = max(fwidth(p), vec2(1e-4));
	vec2 a = smoothstep(lo - edge, lo + edge, p);
	vec2 b = 1.0 - smoothstep(hi - edge, hi + edge, p);
	return a.x * a.y * b.x * b.y;
}

void fragment() {
	vec2 p = world_position.xz;

	// --- Asphalt -------------------------------------------------------------------
	float grain = noise(p * 28.0) * 0.5 + noise(p * 7.0) * 0.3 + noise(p * 1.3) * 0.2;
	float stains = smoothstep(0.62, 0.85, noise(p * 0.45 + 17.0));
	vec3 color = asphalt_color * (0.82 + 0.3 * grain) * (1.0 - 0.18 * stains);
	float roughness = 0.88 - 0.12 * stains;

	// --- White lines: lot border and parking bays -----------------------------------
	float border_distance = lot_half_size - 0.6;
	float lines = stripe(max(abs(p.x), abs(p.y)) - border_distance, 0.05);
	// Gaps in the border and kerb where roads leave the lot: north (|x| < 4 m) and east.
	float north_exit = between(p.x, -4.0, 4.0) * (1.0 - between(p.y, -lot_half_size + 1.2, lot_half_size));
	// The whole east side is open too: the town's yard connector street runs along it.
	float east_exit = 1.0 - between(p.x, -lot_half_size, lot_half_size - 1.2);
	float road_exit = max(north_exit, east_exit);
	lines *= 1.0 - road_exit;
	// Bay dividers either side of the truck (x = -3), ambulance (x = 0) and car (x = 3).
	float in_bay_rows = between(p.y, -11.3, -0.6);
	lines = max(lines, in_bay_rows * stripe(abs(p.x) - 1.8, 0.05));
	lines = max(lines, in_bay_rows * stripe(abs(p.x) - 4.8, 0.05));

	// --- Yellow hatched loading box behind the ambulance ramp -----------------------
	vec2 box_lo = vec2(-1.5, -3.3);
	vec2 box_hi = vec2(1.5, -0.8);
	float in_box = inside(p, box_lo, box_hi);
	float box_outline = in_box * (1.0 - inside(p, box_lo + 0.1, box_hi - 0.1));
	// Diagonal stripes every 0.6 m; abs(fract - 0.5) has no seam, so no 1-pixel artefacts.
	float hatch = in_box * stripe((0.5 - abs(fract((p.x + p.y) / 0.6) - 0.5)) * 0.6, 0.07);
	float loading = max(box_outline, hatch);

	// Paint is a little worn so it doesn't look like a sticker.
	float wear = smoothstep(0.25, 0.55, noise(p * 9.0 + 3.0));
	lines *= mix(0.55, 1.0, wear);
	loading *= mix(0.55, 1.0, wear);
	color = mix(color, line_color, lines);
	color = mix(color, loading_color, loading);
	roughness = mix(roughness, 0.6, max(lines, loading));

	// --- Concrete kerb band around the edge ------------------------------------------
	float kerb = (1.0 - inside(p, vec2(-lot_half_size + 0.35), vec2(lot_half_size - 0.35))) * (1.0 - road_exit);
	color = mix(color, kerb_color * (0.9 + 0.15 * grain), kerb);
	roughness = mix(roughness, 0.8, kerb);

	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
}
