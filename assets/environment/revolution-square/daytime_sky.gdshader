shader_type sky;

float cloud_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float cloud_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 t = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	vec3 x = vec3(1.0, 0.0, 0.0);
	vec3 y = x.zxy;
	vec3 z = x.yzx;
	return mix(
		mix(mix(cloud_hash(cell), cloud_hash(cell+x), t.x), mix(cloud_hash(cell+y), cloud_hash(cell+x+y), t.x), t.y),
		mix(mix(cloud_hash(cell+z), cloud_hash(cell+x+z), t.x), mix(cloud_hash(cell+y+z), cloud_hash(cell+x+y+z), t.x), t.y), t.z);
}

void sky() {
	vec3 view = normalize(EYEDIR);
	float h = view.y;
	vec3 daylight = mix(vec3(0.54, 0.79, 0.94), vec3(0.09, 0.43, 0.86), smoothstep(0.0, 0.70, h));
	daylight = mix(daylight, vec3(0.35, 0.66, 0.87), 1.0 - smoothstep(-0.65, 0.0, h));
	if (h > 0.025) {
		vec3 p = view * vec3(5.0, 9.0, 5.0);
		float density = cloud_noise(p) * 0.65 + cloud_noise(p * 2.2) * 0.25 + cloud_noise(p * 5.0) * 0.10;
		float clouds = smoothstep(0.54, 0.73, density) * smoothstep(0.025, 0.17, h);
		daylight = mix(daylight, vec3(0.97, 0.98, 1.0), clouds * 0.92);
	}
	if (LIGHT0_ENABLED) {
		float sun = max(dot(view, LIGHT0_DIRECTION), 0.0);
		daylight += vec3(0.65, 0.49, 0.27) * pow(sun, 85.0);
		daylight = mix(daylight, vec3(2.2, 1.9, 1.35), smoothstep(0.9994, 0.9998, sun));
	}
	COLOR = daylight;
}
