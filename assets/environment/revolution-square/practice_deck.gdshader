shader_type spatial;

uniform vec4 paint : source_color = vec4(0.0);
uniform bool target = false;
varying vec2 world;
varying vec2 local;
varying flat vec2 half_size;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	local = VERTEX.xz * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
	half_size = abs(local);
}

void fragment() {
	// Stagger the boards in world space so the grain continues through the paint.
	vec2 p = world / vec2(4.0, 0.5);
	p.x += floor(p.y) * 0.37;
	float tone = fract(sin(dot(floor(p), vec2(7.37, 31.83))) * 1827.0);
	vec2 seam = (0.5 - abs(fract(p) - 0.5)) * vec2(4.0, 0.5);
	float aa = max(0.001, max(fwidth(world.x), fwidth(world.y)));
	float joint = 1.0 - smoothstep(0.002, 0.013 + aa, min(seam.x, seam.y));
	float grain = sin(68.0 * p.y + 3.0 * sin(4.0 * p.x + 5.0 * p.y));
	vec2 border = half_size - abs(local);
	float edge = min(border.x, border.y);
	vec3 cream = vec3(0.95, 0.76, 0.43);
	vec3 wood = vec3(0.42, 0.244, 0.124);
	if (paint.a > 0.0) {
		float trim = min(abs(edge - 0.21) - 0.045, abs(edge - 0.36) - 0.013);
		float corner = dot(abs(border - 0.36), vec2(1.0)) - 0.14;
		float ink = min(trim, corner);
		if (target) {
			float radius = length(local);
			ink = min(ink, min(radius - 0.35, min(abs(radius - 1.1), abs(radius - 2.12)) - 0.10));
		}
		wood = mix(paint.rgb, cream, 1.0 - smoothstep(-aa, aa, ink));
		wood *= mix(0.5, 1.0, smoothstep(0.07 - aa, 0.07 + aa, edge));
	} else {
		// Inlaid rehearsal ring, with a matching mark at the crown drop.
		float radius = length(world);
		float lane = abs(radius - 17.0);
		float trim = min(abs(lane - 0.67) - 0.056, abs(edge - 3.5) - 0.072);
		float center = min(abs(radius - 1.82) - 0.053, abs(radius - 2.13) - 0.029);
		float compass = min(abs(world.x), abs(world.y)) + lane * 0.68 - 0.62;
		float rim = min(lane - 0.87, abs(edge - 3.5) - 0.21);
		wood *= 1.0 - 0.16 * smoothstep(17.0, 19.0, radius);
		wood = mix(wood, vec3(0.17, 0.122, 0.112), 1.0 - smoothstep(-aa, aa, rim));
		float inlay = min(min(trim, center), compass);
		wood = mix(wood, cream, 0.68 * (1.0 - smoothstep(-aa, aa, inlay)));
		// A painted warning band runs along the four open drops.
		float stripe = (border.x < border.y ? world.y : world.x) + edge;
		vec3 band = mix(vec3(0.44, 0.064, 0.036), cream, smoothstep(0.45 - aa, 0.45 + aa, fract(stripe * 0.8)));
		wood = mix(band, wood, smoothstep(0.56 - aa, 0.56 + aa, edge));
		wood = mix(wood, vec3(0.115, 0.048, 0.025), 1.0 - smoothstep(0.10 - aa, 0.10 + aa, abs(edge - 0.65)));
	}
	ALBEDO = wood * (0.91 + 0.17 * tone + (0.03 * grain - 0.38 * joint) * (1.0 - smoothstep(0.005, 0.11, aa)));
	ROUGHNESS = 0.88;
}
