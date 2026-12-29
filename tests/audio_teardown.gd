extends RefCounted

# Fixed-FPS simulation can finish before the audio thread releases stopped voices.
static func drain(tree: SceneTree) -> void:
	for frame in 16:
		await tree.process_frame
		OS.delay_msec(12)
