shader_type spatial;

varying vec2 basin;

void vertex() {
	basin = VERTEX.xz;
}

void fragment() {
	float r = length(basin);
	float wave = sin(19.0*r - TIME*3.5 + 0.42*sin(11.0*basin.x + TIME));
	float ripple = sin(26.0*r + TIME*2.0 + 0.6*sin(12.0*basin.y));
	float foam = smoothstep(0.73, 0.98, wave) * (0.5 + ripple*0.5);
	vec3 water = mix(vec3(0.035,0.37,0.50), vec3(0.12,0.60,0.69), smoothstep(0.08,0.92,r));
	ALBEDO = mix(water, vec3(0.76,0.98,0.99), foam*0.66 + 0.36*smoothstep(1.15,1.22,r));
	ROUGHNESS = 0.31;
}
