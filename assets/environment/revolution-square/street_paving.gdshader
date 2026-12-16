shader_type spatial;

varying vec2 street_position;

void vertex() {
	street_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = street_position / vec2(1.85, 1.05);
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 tile = floor(p);
	float tone = fract(sin(dot(tile, vec2(13.53, 47.1))) * 1837.0);
	vec2 edge = 0.5 - abs(fract(p) - 0.5);
	vec2 grout = smoothstep(vec2(0.008), vec2(0.018) + fwidth(p), edge);
	ALBEDO = mix(vec3(0.30, 0.21, 0.15), mix(vec3(0.48, 0.35, 0.24), vec3(0.60, 0.46, 0.32), tone), grout.x * grout.y);
	ROUGHNESS = 0.97;
}
