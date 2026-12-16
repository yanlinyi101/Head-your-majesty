shader_type spatial;
render_mode specular_disabled, cull_disabled;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	bool paving = abs(normalize(world_normal).y) > 0.65;
	vec2 uv = paving ? world_pos.xz / vec2(1.34, 0.73)
			: vec2(abs(world_normal.z) > abs(world_normal.x) ? world_pos.x : world_pos.z, world_pos.y) / vec2(1.85, 0.76);
	uv.x += 0.5 * mod(floor(uv.y), 2.0);
	vec2 id = floor(uv);
	float grain = fract(sin(dot(id, vec2(23.17, 48.3))) * 1241.9);
	vec2 edge = 0.5 - abs(fract(uv) - 0.5);
	vec2 aa = max(fwidth(uv), vec2(0.006));
	vec2 mortar = smoothstep(vec2(0.014) - aa, vec2(0.021) + aa, edge);
	float far_blend = smoothstep(0.12, 0.7, max(aa.x, aa.y));
	float shade = mix((0.90 + grain * 0.14) * mix(0.74, 1.0, mortar.x * mortar.y), 0.96, far_blend);
	vec3 limestone = paving ? vec3(0.49, 0.375, 0.255) : vec3(0.41, 0.32, 0.235);
	ALBEDO = mix(vec3(0.17, 0.23, 0.19), limestone, smoothstep(-8.4, -6.8, world_pos.y)) * shade;
	ROUGHNESS = 0.97;
}
