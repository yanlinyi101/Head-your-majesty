shader_type spatial;
render_mode unshaded, world_vertex_coords;
#include "paris_terrain.gdshaderinc"

varying vec3 leaves;

void vertex() {
	VERTEX.y += paris_ground_height(VERTEX.xz);
	float light = 0.81 + 0.19 * dot(normalize(NORMAL), normalize(vec3(-0.4, 0.8, 0.44)));
	leaves = mix(vec3(0.14, 0.28, 0.22), vec3(0.29, 0.37, 0.22), INSTANCE_CUSTOM.r) * light;
}

void fragment() {
	ALBEDO = leaves;
}
