shader_type spatial;

varying vec3 pos;
varying vec3 normal;
varying float height;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal = MODEL_NORMAL_MATRIX * NORMAL;
	height = VERTEX.y + 0.575;
}

void fragment() {
	float run = abs(normal.x) > abs(normal.z) ? pos.z : pos.x;
	float row = floor((height - 0.16) / 0.39);
	vec2 p = vec2(run / 1.21 + 0.5 * row, (height - 0.16) / 0.39);
	vec2 edge = (0.5 - abs(fract(p) - 0.5)) * vec2(1.21, 0.39);
	float aa = clamp(length(fwidth(pos)) * 0.44, 0.003, 0.06);
	float seam = smoothstep(0.009-aa, 0.023+aa, min(edge.x, edge.y));
	float tone = fract(dot(floor(p), vec2(0.382, 0.179)));
	vec3 stone = vec3(0.565, 0.422, 0.306) * (0.93 + 0.14*tone) * mix(0.65, 1.0, seam);
	vec3 slate = vec3(0.094, 0.133, 0.195);
	stone = mix(slate, stone, smoothstep(0.16-aa, 0.16+aa, height));
	stone = mix(stone, slate, smoothstep(0.905-aa, 0.905+aa, height));
	stone = mix(stone, vec3(0.75, 0.415, 0.145), 1.0-smoothstep(0.017-aa, 0.018+aa, abs(height-0.966)));
	ALBEDO = mix(stone, vec3(0.69,0.543,0.386), smoothstep(1.037-aa,1.037+aa,height));
	ROUGHNESS = 0.94;
}
