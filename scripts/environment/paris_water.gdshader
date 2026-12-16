shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec2 river;

void vertex() {
	river = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// The horizontal strokes follow the current; filter them out at grazing angles.
	vec2 p = river + vec2(TIME * 0.23, 0.0);
	float curl = sin(p.x * 0.33 + p.y * 0.19) + 0.6 * sin(p.x * 0.67 - p.y * 0.28);
	float phase = p.y * 4.2 + curl + 0.26 * TIME;
	float crest = smoothstep(0.78, 0.96, sin(phase));
	float patch = smoothstep(0.18, 0.92, sin(p.x * 0.57 + cos(p.y * 1.35)) * 0.68 + cos(p.y * 0.73) * 0.32);
	float ripples = crest * patch * (1.0 - smoothstep(0.3, 2.6, fwidth(phase)));
	float bent_z = river.y - 23.0 * sign(river.x) * smoothstep(135.0, 260.0, abs(river.x));
	float bank_distance = min(bent_z - 52.0, 80.0 - bent_z);
	vec3 water = mix(vec3(0.105, 0.265, 0.27), vec3(0.16, 0.38, 0.41), smoothstep(0.0, 7.0, bank_distance));
	ALBEDO = water + 0.007 * curl + vec3(0.15, 0.18, 0.15) * ripples;
}
