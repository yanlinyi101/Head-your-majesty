shader_type spatial;

uniform vec3 paint : source_color = vec3(0.78, 0.33, 0.17);
uniform bool pillar = false;
uniform bool ramp = false;
varying vec2 face;
varying flat vec2 half_size;
varying flat float normal_y;

void vertex() {
	normal_y = abs(NORMAL.y);
	bool top = normal_y > 0.5;
	face = top ? VERTEX.xz : (abs(NORMAL.x) > 0.5 ? VERTEX.zy : VERTEX.xy);
	half_size = abs(face);
	if (pillar) {
		face = top ? VERTEX.xz : vec2(UV.x * TAU, VERTEX.y);
	}
}

void fragment() {
	bool top = normal_y > 0.5;
	vec3 oak = vec3(0.15, 0.062, 0.036);
	vec3 brass = vec3(0.88, 0.48, 0.095);
	vec3 ivory = vec3(0.94, 0.79, 0.49);
	vec3 color = paint;
	float aa = clamp(max(fwidth(face.x), fwidth(face.y)), 0.001, 0.06);
	if (pillar) {
		float rim = top ? 0.55 - length(face) : 1.7 - abs(face.y);
		float spiral = cos(4.0 * face.x + 3.8 * face.y);
		color = mix(vec3(0.52, 0.086, 0.05), ivory, smoothstep(-aa * 5.0, aa * 5.0, spiral));
		if (top || rim < 0.32) {
			color = mix(oak, brass, 1.0 - smoothstep(0.063 - aa, 0.063 + aa, abs(rim - 0.17)));
		}
	} else {
		vec2 border = half_size - abs(face);
		float rim = min(border.x, border.y);
		float seam = abs(fract(face.y * 2.0 + 0.5) - 0.5);
		color *= 0.88 + 0.12 * mod(floor(face.y * 2.0), 2.0);
		color *= mix(0.58, 1.0, smoothstep(0.005, 0.027 + aa, seam));
		if (ramp && top && abs(face.x) < 0.79 && abs(face.y) < 3.0) {
			float arrow = abs(fract((face.y - abs(face.x) * 0.65) / 1.9 + 0.5) - 0.5);
			color = mix(color, ivory, 1.0 - smoothstep(0.072 - aa, 0.072 + aa, arrow));
		}
		vec3 frame = mix(oak, brass, 1.0 - smoothstep(0.016 - aa, 0.016 + aa, abs(rim - 0.155)));
		float stud = length(border - 0.085);
		frame = mix(frame, brass, 1.0 - smoothstep(0.043 - aa, 0.043 + aa, stud));
		color = mix(frame, color, smoothstep(0.19 - aa, 0.19 + aa, rim));
	}
	ALBEDO = color;
	ROUGHNESS = 0.77;
}
