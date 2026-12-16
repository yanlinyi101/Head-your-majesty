shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform bool heavy = false;
uniform float progress = 0.0;
uniform vec4 accent : source_color;
uniform vec4 ink : source_color = vec4(0.07, 0.09, 0.18, 1.0);
uniform vec4 gold : source_color = vec4(1.0, 0.75, 0.14, 1.0);

void vertex() {
	// Bring the glint past the two bodies without moving it off the contact point.
	vec4 center = MODELVIEW_MATRIX[3];
	center.xyz *= 1.0 - 0.96 / max(-center.z, 2.0);
	// Face each split-screen camera. Cap the size when the spring arm retracts.
	MODELVIEW_MATRIX = mat4(vec4(1.,0.,0.,0.), vec4(0.,1.,0.,0.), vec4(0.,0.,1.,0.), center);
	VERTEX.xy *= clamp(-center.z / 4.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) / (heavy ? 1.0 : 0.74);
	p.y *= 1.24;
	float r = length(p);
	float t = 1.0 - (1.0 - progress) * (1.0 - progress);
	float angle = atan(p.y, p.x) + PI + 0.07;
	float sectors = heavy ? 13.0 : 8.0;
	float ray = angle * sectors / TAU;
	float id = mod(floor(ray), sectors);
	float variation = fract(id * 0.618 + 0.31);
	// Paper wedges fly out, then contract from the inside to reveal the hit.
	float start = 0.07 + t * (0.38 + 0.21 * variation);
	float end = (0.60 + 0.40 * t) * (0.60 + 0.40 * variation);
	float side = (fract(ray) - 0.5) * TAU / sectors * r;
	float width = min(0.068, max(0.0, end - start) * 0.20);
	float u = clamp((r - start) / max(end - start, 0.001), 0., 1.);
	float edge = abs(side + width * (u - variation)) - width * min(u * 4.0, (1.0 - u) * 1.4);
	float wedge = max(edge, max(start - r, r - end));
	vec3 paper = mod(id, 3.0) < 1.0 ? accent.rgb : (heavy ? gold.rgb : vec3(1.0));
	vec3 fill = (side < -0.008 && mod(id, 2.0) < 1.0) ? vec3(1.0) : paper;
	// Momentary white glint confined to the contact point.
	float glint = r * (1.0 + 0.57 * cos(4.0 * angle)) - 0.17 + progress * 0.70;
	float shape = min(wedge, glint);
	if (glint < wedge) {
		fill = vec3(1.0);
	}
	if (heavy) {
		float ring = abs(r - (0.14 + 0.54 * t)) - 0.026 * (1.0 - t);
		ring = max(ring, sin(angle * 5.0 + t * 2.0) * 0.06);
		if (ring < shape) {
			shape = ring;
			fill = vec3(1.0);
		}
	}
	float aa = max(fwidth(r) * 0.55, 0.001);
	float stroke = 0.016 * (1.0 - progress);
	ALBEDO = mix(fill, ink.rgb, smoothstep(-aa, aa, shape));
	ALPHA = (1.0 - smoothstep(stroke - aa, stroke + aa, shape)) * (1.0 - smoothstep(0.52, 1.0, progress));
}
