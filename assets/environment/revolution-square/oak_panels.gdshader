shader_type spatial;

// Local metres keep the plank seams and fittings aligned on every face.
uniform bool crate = false;
varying vec2 face;
varying vec2 half_size;

void vertex() {
	vec3 size = crate ? vec3(0.5) : vec3(3.8, 1.8, 0.55);
	if (abs(NORMAL.y) > 0.5) {
		face = VERTEX.xz;
		half_size = size.xz * 0.5;
	} else if (abs(NORMAL.x) > 0.5) {
		face = VERTEX.zy;
		half_size = size.zy * 0.5;
	} else {
		face = VERTEX.xy;
		half_size = size.xy * 0.5;
	}
}

void fragment() {
	vec2 p = face / half_size;
	vec2 edge = half_size - abs(face);
	float trim = crate ? 0.065 : 0.14;
	float row = (p.y + 1.0) * (crate ? 2.0 : 2.5);
	float grain = sin(45.0 * row + 2.0 * sin(5.0 * p.x + floor(row)));
	vec3 oak = vec3(0.37, 0.153, 0.052) * (0.94 + 0.08 * mod(floor(row), 2.0) + 0.034 * grain);
	float seam = abs(fract(row + 0.5) - 0.5);
	oak *= mix(0.50, 1.0, smoothstep(0.0, 0.035 + fwidth(row), seam));
	float rim = min(edge.x, edge.y) / trim;
	if (crate) {
		rim = min(rim, abs(abs(p.x) - abs(p.y)) * 5.5);
	}
	vec3 frame = crate ? vec3(0.70, 0.337, 0.089) : vec3(0.16, 0.058, 0.032);
	if (rim < 1.0) {
		oak = frame * (rim > 0.82 ? 0.55 : 1.0);
	}
	float stud = length(edge / trim - 0.5);
	ALBEDO = mix(vec3(0.91, 0.56, 0.14), oak, smoothstep(0.19, 0.29, stud));
	ROUGHNESS = 0.84;
}
