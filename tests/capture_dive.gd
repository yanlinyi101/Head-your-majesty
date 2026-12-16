extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const CharacterActorScript := preload("res://scripts/characters/character_actor.gd")

var capture_failed := false

func _initialize() -> void:
	call_deferred("_capture_dive_sequence")

func _capture_dive_sequence() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Dive pose capture requires a graphical Godot display; rerun without --headless.")
		quit(1)
		return
	var capture_size := Vector2i(1280, 720)
	DisplayServer.window_set_size(capture_size)
	get_root().size = capture_size
	get_root().content_scale_size = capture_size
	var output_dir := ProjectSettings.globalize_path("res://artifacts/dive_capture")
	var directory_error := DirAccess.make_dir_recursive_absolute(output_dir)
	if directory_error != OK:
		push_error("Could not create dive capture directory: %s" % output_dir)
		quit(1)
		return

	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var player: CharacterActor = main.get_node("Player")
	main.get_node("BotBrain").set_physics_process(false)
	player.global_position = Vector3(0.0, 2.5, 2.0)
	main.get_node("Bot").global_position = Vector3(0.0, 2.5, 5.0)
	var capture_camera := Camera3D.new()
	capture_camera.name = "DiveCaptureCamera"
	capture_camera.fov = 48.0
	main.add_child(capture_camera)
	capture_camera.global_position = Vector3(12.0, 3.5, 3.5)
	capture_camera.look_at(Vector3(0.0, 1.9, 3.5), Vector3.UP)
	capture_camera.current = true
	for _frame in range(60):
		await physics_frame
	if player.action_state != CharacterActorScript.ActionState.STANDING:
		push_error("Player did not settle to STANDING before dive capture.")
		capture_failed = true
	else:
		await _save_capture(main, "standing")

	player.request_lunge()
	if not await _wait_for_state(player, CharacterActorScript.ActionState.DIVING, 3):
		push_error("Player did not enter DIVING after request_lunge().")
		capture_failed = true
	else:
		for _frame in range(9):
			await physics_frame
		if player.action_state != CharacterActorScript.ActionState.DIVING:
			push_error("Player left DIVING before the mid-action pose capture.")
			capture_failed = true
		else:
			await _save_capture(main, "diving_09_frames")

	if not await _wait_for_state(player, CharacterActorScript.ActionState.FALLEN, 120):
		push_error("Player did not land in FALLEN during the dive capture sequence.")
		capture_failed = true
	else:
		for _frame in range(10):
			await physics_frame
		await _save_capture(main, "fallen_10_frames")

	if not await _wait_for_state(player, CharacterActorScript.ActionState.GETTING_UP, 90):
		push_error("Player did not enter GETTING_UP during the dive capture sequence.")
		capture_failed = true
	else:
		for _frame in range(18):
			await physics_frame
		if player.action_state != CharacterActorScript.ActionState.GETTING_UP:
			push_error("Player left GETTING_UP before the middle-pose capture.")
			capture_failed = true
		else:
			await _save_capture(main, "getting_up_18_frames")

	if not await _wait_for_state(player, CharacterActorScript.ActionState.STANDING, 90):
		push_error("Player did not recover to STANDING during the dive capture sequence.")
		capture_failed = true
	else:
		for _frame in range(2):
			await physics_frame
		await _save_capture(main, "recovered_standing")
	main.free()
	await process_frame
	quit(1 if capture_failed else 0)

func _wait_for_state(actor: CharacterActor, wanted_state: int, max_frames: int) -> bool:
	for _frame in range(max_frames):
		if actor.action_state == wanted_state:
			return true
		await physics_frame
	return actor.action_state == wanted_state

func _save_capture(main: Node, suffix: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := get_root().get_texture().get_image()
	var file_path := "%s/dive_%s.png" % [ProjectSettings.globalize_path("res://artifacts/dive_capture"), suffix]
	var error := image.save_png(file_path)
	if error != OK:
		push_error("Failed to save dive screenshot: %s" % file_path)
		capture_failed = true
	else:
		var player: CharacterActor = main.get_node("Player")
		print("CAPTURED ", suffix, " state=", player.action_state, " ", file_path)
