shader_type spatial;

// Metres in the square. The upper and lower stonework meet at the three ramps.
uniform sampler2D inlay : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float fleck(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
			mix(hash(i + vec2(0,1)), hash(i + 1.0), f.x), f.y) - 0.5;
}

float band(float d, float center, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(d - center));
}

void fragment() {
	vec2 p = world.xz;
	vec2 pixel = fwidth(p);
	float aa = max(0.003, 0.5 * max(pixel.x, pixel.y));
	float side = 15.0 - abs(p.x);
	float curb = min(side, 15.0 + p.y);
	if (p.y > 37.0) {
		curb = min(curb, max(39.0 - p.y, 6.0 - abs(p.x)));
	}
	// The outside courses turn the corners. Keep the open run between levels clear.
	vec2 cell = vec2(1.34, 0.96);
	vec2 uv = p + vec2(0.19, 0.22);
	if (curb < 1.16) {
		uv = vec2(curb == side ? p.y : p.x, curb);
		cell = vec2(0.65, 0.29);
	}
	uv.x += cell.x * 0.5 * mod(floor(uv.y / cell.y), 2.0);
	vec2 id = floor(uv / cell);
	vec2 local = (fract(uv / cell) - 0.5) * cell;
	float grain = fleck(p * 2.8) + 0.47 * fleck(p * 12.0) + 0.21 * fleck(p * 43.0);
	vec2 inside = cell * 0.5 - abs(local);
	float d = min(inside.x, inside.y) - max(0.0, 0.048 - max(inside.x, inside.y)) * 0.45 + 0.012 * grain;
	float grout = smoothstep(0.011 - aa, 0.022 + aa, d);
	float bevel = band(d, 0.029, 0.011, aa);
	float detail = 1.0 - smoothstep(0.026, 0.11, aa);
	vec3 tile = mix(vec3(0.376, 0.28, 0.212), vec3(0.456, 0.369, 0.282), hash(id));
	vec3 slate = vec3(0.148, 0.177, 0.208);
	vec3 brass = vec3(0.75, 0.413, 0.124);
	tile *= mix(vec3(0.91, 0.84, 0.79), vec3(1.0), smoothstep(0.09, 1.5, curb));
	tile = mix(tile, slate, band(curb, 0.58, 0.307, aa) * 0.81);
	tile = mix(tile, brass, band(abs(curb - 0.58), 0.22, 0.028, aa));
	if (world.y > 1.0) {
		vec4 crest = texture(inlay, p / vec2(10.0, 8.0) + 0.5);
		tile = mix(tile, crest.rgb, crest.a * 0.95);
	}
	// A painted lip facing the player, visible before they reach the drop.
	float lip = 42.0 - p.y;
	float stripes = abs(fract((p.x - lip * 0.63) / 0.96) - 0.5);
	vec3 stripe = mix(vec3(0.94, 0.69, 0.34), vec3(0.62, 0.069, 0.041), smoothstep(0.16-aa, 0.17+aa, stripes));
	tile = mix(tile, slate, band(lip, 0.45, 0.35, aa));
	tile = mix(tile, stripe, band(lip, 0.45, 0.225, aa));
	tile *= 1.0 + 0.11 * grain;
	tile *= mix(0.97, 0.63 + 0.37 * grout + bevel * 0.13, detail);
	ALBEDO = tile;
	ROUGHNESS = 0.89;
}
