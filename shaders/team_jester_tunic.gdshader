shader_type spatial;
render_mode cull_back;

uniform sampler2D base_texture : source_color;
uniform sampler2D normal_texture : hint_normal;
uniform sampler2D roughness_texture;
uniform vec4 primary_color : source_color;
uniform vec4 secondary_color : source_color;

vec3 preserve_texture_detail(vec3 source, vec3 target) {
	float source_luma = dot(source, vec3(0.299, 0.587, 0.114));
	float target_luma = max(dot(target, vec3(0.299, 0.587, 0.114)), 0.05);
	return clamp(target * source_luma / target_luma, vec3(0.0), vec3(1.0));
}

void fragment() {
	vec4 source = texture(base_texture, UV);
	// Identify the cloth dye even in dark folds on the back of the tunic.
	vec3 pigment = source.rgb / max(max(source.r, max(source.g, source.b)), 0.004);
	float red_mask = smoothstep(0.08, 0.30, pigment.r - max(pigment.g, pigment.b));
	float blue_mask = smoothstep(0.08, 0.30, pigment.b - max(pigment.r, pigment.g));
	vec3 remapped = mix(source.rgb, preserve_texture_detail(source.rgb, primary_color.rgb), red_mask);
	remapped = mix(remapped, preserve_texture_detail(source.rgb, secondary_color.rgb), blue_mask);
	ALBEDO = remapped;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	vec4 metal_rough = texture(roughness_texture, UV);
	ROUGHNESS = metal_rough.g;
	METALLIC = metal_rough.b;
}
