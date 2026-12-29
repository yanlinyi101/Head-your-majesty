shader_type spatial;

uniform bool end_rail = false;
varying vec2 face;
varying float half_width;

void vertex() {
	// The brass bands wrap from the face across the top of each rail.
	vec3 p = end_rail ? VERTEX.zyx : VERTEX;
	bool top = abs(NORMAL.y) > 0.5;
	face = top ? p.xz : p.xy;
	half_width = top ? (end_rail ? 0.09 : 0.08) : (end_rail ? 0.225 : 0.11);
}

void fragment() {
	float aa = max(0.002, 0.55 * fwidth(face.x));
	float grain = sin(face.y * 92.0 + 1.8 * sin(face.x * 2.2));
	vec3 wood = vec3(0.175, 0.052, 0.023) * (1.0 + 0.08 * grain * (1.0 - smoothstep(0.01, 0.04, fwidth(face.y))));
	float rim = (half_width - abs(face.y)) / half_width;
	float bevel = mix(1.58, 0.75, smoothstep(0.0, 0.16, rim)) + 0.25 * smoothstep(0.16, 0.33, rim);
	wood *= mix(bevel, 1.0, smoothstep(0.05, 0.30, fwidth(rim)));

	float joint = abs(mod(face.x + 2.0, 4.0) - 2.0);
	float band = (1.0 - smoothstep(0.125 - aa, 0.125 + aa, joint)) * min(1.0, 0.125 / aa);
	float stud = length(vec2(joint, face.y));
	vec3 brass = vec3(0.72, 0.33, 0.07) * mix(1.3, 0.57, smoothstep(0.065 - aa, 0.11 + aa, joint));
	brass *= 1.0 - 0.82 * (1.0 - smoothstep(0.029 - aa, 0.034 + aa, stud)) * min(1.0, 0.034 / aa);
	ALBEDO = mix(wood, brass, band);
	METALLIC = band * 0.36;
	ROUGHNESS = mix(0.75, 0.48, band);
}
