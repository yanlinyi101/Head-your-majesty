shader_type spatial;

uniform vec4 maple : source_color = vec4(0.83, 0.63, 0.40, 1.0);
uniform vec4 coral : source_color = vec4(0.85, 0.28, 0.26, 1.0);
uniform vec4 teal : source_color = vec4(0.12, 0.56, 0.55, 1.0);
uniform vec4 ivory : source_color = vec4(0.98, 0.89, 0.69, 1.0);
varying vec2 court;

void vertex() {
	court = VERTEX.xz;
}

void fragment() {
	float strip = floor(court.y / 0.43);
	float timber = sin(strip * 7.13) * 0.035 + sin(court.x * 1.4 + strip) * 0.011;
	vec2 plank = fract(vec2(court.x / 3.8 + strip * 0.37, court.y / 0.43));
	vec2 seam = min(plank, 1.0 - plank) * vec2(3.8, 0.43);
	float joint = 1.0 - smoothstep(0.004, 0.019, min(seam.x, seam.y));
	vec3 finish = maple.rgb * (1.0 + timber - joint * 0.16);
	vec3 team = court.x < 0.0 ? coral.rgb : teal.rgb;
	float x = abs(court.x);
	float z = abs(court.y);
	finish = mix(finish, team, 0.70 * smoothstep(21.84, 21.88, x));
	float center_ring = abs(length(court) - 1.18);
	float stripes = min(min(x, abs(x - 21.52)), min(abs(z - 7.80), center_ring));
	float paint = 1.0 - smoothstep(0.030, 0.055, stripes);
	// Paired chevrons point from midfield toward each bank of guards.
	float chevron = abs(x - (14.4 - z * 0.70));
	paint = max(paint, (1.0 - smoothstep(0.045, 0.085, chevron)) * (1.0 - smoothstep(1.54, 1.60, z)));
	ALBEDO = mix(finish, ivory.rgb, paint * 0.86);
	ROUGHNESS = 0.72;
}
