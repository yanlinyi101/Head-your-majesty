shader_type spatial;
render_mode cull_disabled;

void vertex() {
	// Solid joinery and the cord are fully pinned. Only the flag tips flutter.
	float loose = UV.x;
	float phase = VERTEX.x * 1.6 + VERTEX.z * 1.15 + TIME * 2.4;
	float wind = loose * (sin(phase) + 0.42 * sin(1.82 * phase - TIME));
	VERTEX += vec3(0.062, 0.014, 0.048) * wind;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.86;
}
