shader_type spatial;

uniform vec4 maple : source_color = vec4(0.76, 0.54, 0.32, 1.0);
uniform vec4 coral : source_color = vec4(0.85, 0.28, 0.26, 1.0);
uniform vec4 teal : source_color = vec4(0.12, 0.56, 0.55, 1.0);
uniform vec4 ivory : source_color = vec4(0.98, 0.89, 0.69, 1.0);
varying vec2 court;

void vertex() {
	court = VERTEX.xz;
}

// Distances are in court metres. Fade sub-pixel inlays in far and split views.
float mark(float distance_to_line, float radius, float aa) {
	return (1.0 - smoothstep(radius - aa, radius + aa, distance_to_line)) * min(1.0, radius / aa);
}

// A tone-on-tone crown to either side of the rack, facing midfield.
float crown(vec2 p, float aa) {
	float tip = max(0.82 - 1.65 * p.x, p.x - 0.30);
	float body = max(max(p.y - tip, -0.32 - p.y), p.x - 0.85 - 0.22 * p.y);
	float base = max(p.x - 0.76, abs(p.y + 0.54) - 0.1);
	return 1.0 - smoothstep(-aa, aa, min(body, base));
}

void fragment() {
	vec2 pixel = max(fwidth(court) * 0.55, vec2(0.003));
	float aa = max(pixel.x, pixel.y);
	float x = abs(court.x);
	float z = abs(court.y);
	vec3 team = court.x < 0.0 ? coral.rgb : teal.rgb;
	vec3 walnut = vec3(0.21, 0.075, 0.033);

	vec2 board = court / vec2(3.8, 0.43);
	board.x += floor(board.y) * 0.37;
	float tint = sin(dot(floor(board), vec2(1.8, 5.91)));
	float fibre = board.y * 25.0 + tint + 2.4 * sin(4.0 * board.x + tint);
	float grain = sin(fibre + 1.5 * sin(fibre * 0.57 + board.x));
	vec2 seam = (0.5 - abs(fract(board) - 0.5)) * vec2(3.8, 0.43);
	float joint = max(mark(seam.x, 0.012, pixel.x), mark(seam.y, 0.01, pixel.y));
	float timber = 1.0 + 0.075 * tint - 0.24 * joint + 0.043 * grain * (1.0 - smoothstep(0.01, 0.04, pixel.y));
	vec3 finish = mix(maple.rgb, team, 0.82 * smoothstep(21.70 - pixel.x, 21.70 + pixel.x, x));

	// Small brass diamonds in the dark border, echoed on the rail clasps.
	float edge = min(28.0 - x, 8.0 - z);
	finish = mix(finish, walnut, mark(edge, 0.52, aa));
	float diamond = abs(mod(x, 2.0) - 1.0) * 0.48 + abs(z - 7.74);
	finish = mix(finish, vec3(0.86, 0.49, 0.13), mark(diamond, 0.13, aa));

	// Three ball spots, centred on RoyalBowling.ROWS.
	float spot = length(vec2(x, min(z, abs(z - 4.0))));
	float radius = z < 2.0 ? 1.18 : 0.96;
	finish = mix(finish, team, mark(spot, radius, aa) * 0.64);
	finish = mix(finish, walnut, mark(abs(spot - radius), 0.115, aa));
	float paint = mark(abs(spot - radius), 0.055, aa);
	paint = max(paint, mark(x, 0.05, pixel.x) * smoothstep(radius, radius + aa, spot));

	// Mirror the ten guard footprints (four equilateral rows, spaced 1.5 m).
	float row = clamp(round((x - 23.0) / 1.299038), 0.0, 3.0);
	float slot = clamp(round(z / 1.5 + 0.5 * row), 0.0, row);
	float pin = length(vec2(x - 23.0 - row * 1.299038, z - (slot - 0.5 * row) * 1.5));
	finish = mix(finish, walnut, 0.58 * mark(pin, 0.53, aa));
	finish = mix(finish, ivory.rgb, 0.30 * crown(vec2(abs(z - 5.1), x - 24.6), aa));
	paint = max(paint, mark(abs(pin - 0.48), 0.043, aa));
	paint = max(paint, mark(abs(edge - 0.52), 0.047, aa));
	paint = max(paint, mark(abs(x - 21.52), 0.06, pixel.x) * mark(z, 7.48, pixel.y));
	float chevron = abs(x - (14.4 - z * 0.70));
	finish = mix(finish, walnut, 0.66 * mark(chevron, 0.215, aa) * mark(z, 1.69, pixel.y));
	paint = max(paint, mark(chevron, 0.095, aa) * mark(z, 1.6, pixel.y));
	ALBEDO = mix(finish * timber, ivory.rgb, paint * 0.92) * mix(0.46, 1.0, smoothstep(0.0, 0.19, edge));
	ROUGHNESS = 0.65;
}
