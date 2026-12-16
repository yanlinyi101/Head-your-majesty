extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const PracticeScene: PackedScene = preload("res://scenes/AbilityPlaytest.tscn")

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Rune and practice capture requires a graphical Godot display.")
		quit(1)
		return
	var size := Vector2i(1280, 720)
	DisplayServer.window_set_size(size)
	get_root().size = size
	var output_dir := ProjectSettings.globalize_path("res://artifacts/team-playtest")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var team: Node3D = TeamScene.instantiate()
	root.add_child(team)
	await process_frame
	for _frame in range(90):
		await physics_frame
	await RenderingServer.frame_post_draw
	if not _save_capture(output_dir + "/team-runes-running-1280x720.png"):
		quit(1)
		return
	team.free()
	await process_frame
	var practice: Node3D = PracticeScene.instantiate()
	root.add_child(practice)
	await process_frame
	practice.get_node("Player").add_rune_energy(30.0)
	for _frame in range(60):
		await physics_frame
	await RenderingServer.frame_post_draw
	if not _save_capture(output_dir + "/ability-practice-running-1280x720.png"):
		quit(1)
		return
	print("CAPTURED running team and practice screens in ", output_dir)
	quit(0)

func _save_capture(path: String) -> bool:
	var error := get_root().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("Failed to save capture: %s (%s)" % [path, error])
		return false
	print("CAPTURED ", path)
	return true
