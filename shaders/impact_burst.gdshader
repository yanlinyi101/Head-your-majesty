shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform bool heavy = false;
uniform bool blocked = false;
uniform vec4 blue : source_color = vec4(0.14, 0.24, 0.83, 1.0);
uniform float progress = 0.0;
uniform vec3 travel;
uniform vec4 accent : source_color;
uniform vec4 ink : source_color = vec4(0.07, 0.09, 0.18, 1.0);
uniform vec4 gold : source_color = vec4(1.0, 0.75, 0.14, 1.0);

void vertex() {
	// Bring the glint past both bodies, keeping the center on the contact.
	vec4 center = MODELVIEW_MATRIX[3];
	center.xyz *= 1.0 - 1.2 / max(-center.z, 2.0);
	// Project the same impact independently into each split-screen view.
	float side = (mat3(VIEW_MATRIX) * travel).x;
	MODELVIEW_MATRIX = mat4(vec4(1.,0.,0.,0.), vec4(0.,1.,0.,0.), vec4(0.,0.,1.,0.), center);
	VERTEX.y += VERTEX.x * 0.18 * side;
	VERTEX.x += (blocked ? -0.38 : 0.40) * side * progress;
	VERTEX.xy *= clamp(-center.z / 4.8, 0.0, 1.0);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) / (heavy ? 1.0 : 0.68);
	p.y *= 1.31;
	float r = length(p);
	float t = 1.0 - (1.0 - progress) * (1.0 - progress);
	float angle = atan(p.y, p.x) + PI + 0.10;
	float sectors = heavy ? 11.0 : 7.0;
	float ray = angle * sectors / TAU;
	float id = mod(floor(ray), sectors);
	float variation = fract(id * 0.618 + 0.31);
	float side = (fract(ray) - 0.5) * TAU / sectors * r;

	// A solid, two-tone paper flash breaks into individually tapered rays.
	float start = 0.9 * smoothstep(0.12, 0.83, progress) - 0.03;
	float end = (0.62 + 0.35 * t) * (0.64 + 0.36 * variation);
	float width = (heavy ? 0.102 : 0.108) * (1.0 - 0.64 * t);
	float u = clamp((r - start) / max(end - start, 0.001), 0., 1.);
	float taper = min(1.0 - u, 5.0 * u + 1.0 - smoothstep(0.08, 0.29, progress));
	float tip = abs(side + width * (u - 0.3) * (variation - 0.5)) - width * taper;
	float shape = max(tip, max(start - r, r - end));
	vec3 paper = mod(id, 3.0) < 1.0 ? accent.rgb : (heavy ? gold.rgb : vec3(1.0));
	// Open up the center as the puppets separate.
	float flash = r + abs(side) * 3.5 - 0.34 + smoothstep(0.10, 0.28, progress) * 0.42;
	shape = min(shape, flash);
	vec3 fill = mix(vec3(1.0), paper, smoothstep(-0.01, 0.01, flash));

	if (blocked) {
		// A blue escutcheon and two deflecting arcs replace every hit ray.
		vec2 q = vec2(abs(p.x), p.y * 0.76) / (0.85 + 0.2 * sin(PI * progress));
		shape = max(q.x - 0.29, max(-q.y + q.x * 0.24 - 0.33, q.y + q.x * 0.68 - 0.39));
		fill = mix(blue.rgb, gold.rgb, smoothstep(-0.06, -0.04, shape));
		if (q.x + abs(q.y) * 0.62 < 0.12) {
			fill = vec3(1.0);
		}
		float arc = max(abs(r - 0.45 - t * 0.55) - 0.034, abs(p.y) - 0.30);
		if (arc < shape) {
			shape = arc;
			fill = gold.rgb;
		}
	} else if (heavy) {
		float ring = abs(r - (0.22 + 0.48 * t)) - 0.033 * (1.0 - t);
		ring = max(ring, sin(angle * 3.0 + t * 2.0) * 0.08);
		if (ring < shape) {
			shape = ring;
			fill = vec3(1.0);
		}
		// A handful of gold four-point glints catch up with the outer rim.
		vec2 star = abs(vec2(p.x, p.y + p.x * 0.12));
		star = abs(star - vec2(0.82, 0.44) * (0.52 + 0.48 * t));
		float sparkle = star.x + star.y + 46.0 * star.x * star.y - (0.10 + 0.022 * sign(p.y * p.x)) * sin(PI * progress);
		if (sparkle * 0.5 < shape) {
			shape = sparkle * 0.5;
			fill = gold.rgb;
		}
	}
	float aa = max(fwidth(r) * 0.70, 0.001);
	float stroke = 0.020 * (1.0 - progress);
	ALBEDO = mix(fill, ink.rgb, smoothstep(-aa, aa, shape));
	ALPHA = (1.0 - smoothstep(stroke - aa, stroke + aa, shape)) * (1.0 - smoothstep(0.49, 0.95, progress));
}
