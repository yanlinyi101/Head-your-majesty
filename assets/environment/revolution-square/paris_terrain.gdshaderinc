float ridge(float radius, float crest, float width) {
	float t = (radius - crest) / width;
	return exp(-t * t);
}

float paris_ground_height(vec2 p) {
	float radius = length(p);
	float angle = atan(p.y, p.x + 0.0001);
	float valley = 0.5 + 0.5 * sin(3.0 * angle - 0.75);
	float undulation = sin(0.024 * p.x + 0.014 * p.y) * cos(0.018 * p.y);
	float near_hill = ridge(radius, 420.0 + 60.0 * sin(3.0 * angle), 93.0);
	float far_hill = ridge(radius, 695.0 + 73.0 * cos(4.0 * angle), 120.0);
	float height = near_hill * (49.0 + 32.0 * valley + 17.0 * undulation)
			+ far_hill * (116.0 + 35.0 * sin(5.0 * angle + 1.8) + 20.0 * undulation);
	return -12.0 + (height + 9.0) * smoothstep(254.0, 326.0, radius);
}
