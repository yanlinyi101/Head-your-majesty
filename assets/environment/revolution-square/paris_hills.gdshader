shader_type spatial;
render_mode unshaded, cull_disabled;

#include "paris_terrain.gdshaderinc"

varying vec3 countryside;

void vertex() {
	VERTEX.y = paris_ground_height(VERTEX.xz);
	countryside = VERTEX;
}

void fragment() {
	vec2 p = countryside.xz;
	// Shallow wooded folds and open meadows stay broad enough to read at distance.
	float folds = sin(dot(p, vec2(0.031, 0.014)) + sin(p.y * 0.024));
	float woods = smoothstep(-0.45, 0.65, folds + 0.48 * cos(p.y * 0.047) - countryside.y * 0.009);
	vec3 meadow = vec3(0.39, 0.46, 0.26);
	vec3 woodland = vec3(0.16, 0.32, 0.27);
	float distance_band = smoothstep(290.0, 765.0, length(p));
	vec3 normal = normalize(cross(dFdy(countryside), dFdx(countryside)));
	float sunward = dot(normal * sign(normal.y), normalize(vec3(-0.43, 0.78, 0.46)));
	vec3 land = mix(meadow, woodland, woods) * (0.68 + 0.40 * sunward);
	ALBEDO = mix(land, vec3(0.42, 0.57, 0.65), distance_band * 0.87);
}
