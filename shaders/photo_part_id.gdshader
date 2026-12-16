shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;

uniform vec4 ink : source_color;
uniform bool double_sided;

void fragment() {
	// Only the meter camera clears layer 20. The player cameras and the print
	// keep their original materials, including on the shutter frame.
	if ((CAMERA_VISIBLE_LAYERS & (1u << 19u)) != 0u) {
		discard;
	}
	// Cut faces on the animal parts use a separate, double-sided material.
	if (!FRONT_FACING && !double_sided) {
		discard;
	}
	ALBEDO = ink.rgb;
	ALPHA = 1.0;
}
