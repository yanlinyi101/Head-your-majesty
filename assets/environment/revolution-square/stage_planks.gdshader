shader_type spatial;

// The short axis of each tread runs across the grain. Bolt heads stay
// centred in the blue straps on both widths of ramp and on the stairs.
uniform float half_span = 1.56;
uniform bool deck = false;
varying vec2 board;
varying float phase;

void vertex() {
	board = deck ? VERTEX.zx : VERTEX.xz;
	phase = dot(MODEL_MATRIX[3].xyz, vec3(2.0, 4.6, 2.1));
}

void fragment() {
	float edge = half_span - abs(board.x);
	float aa = clamp(0.52 * length(fwidth(board)), 0.003, 0.07);
	float grain = board.y*38.0 + 0.62*sin(board.x*4.0 + phase) + phase;
	float light = 0.92 + 0.079*sin(phase) + 0.046*sin(grain) + 0.032*cos(grain*2.2);
	vec3 oak = vec3(0.524, 0.239, 0.081) * light;
	float strap = abs(edge - 0.19);
	vec3 trim = mix(vec3(0.041,0.074,0.135), vec3(0.81,0.449,0.127), smoothstep(0.081-aa,0.082+aa,strap));
	oak = mix(trim, oak, smoothstep(0.116-aa,0.117+aa,strap));
	float d = length(vec2(strap, board.y));
	float stud = 1.0 - smoothstep(0.051-aa,0.053+aa,d);
	ALBEDO = mix(oak, vec3(0.97,0.65,0.215), stud);
	METALLIC = 0.38 * stud;
	ROUGHNESS = 0.81 - 0.4 * stud;
}
