extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const OUTPUT_PATH := "res://artifacts/puppet-team-opening/team-main-revolution-square.png"

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("TeamMain graphical capture requires a windowed Godot display.")
		quit(1)
		return
	var size := Vector2i(1280, 720)
	DisplayServer.window_set_size(size)
	get_root().size = size
	var main := TeamScene.instantiate() as Node3D
	root.add_child(main)
	await process_frame
	var actors: Array[CharacterActor] = []
	for name in ["Player", "Bot", "ally_1", "bot_2"]:
		var actor := main.get_node(name) as CharacterActor
		actors.append(actor)
		var loadout := actor.get_node("Loadout") as CharacterLoadout
		for slot in CharacterLoadout.SLOTS:
			loadout.set_part(slot, "")
	# Keep TeamMain's authored spawn points, camera, bots, HUD and physics running.
	var camera := main.get_node("Player/CameraPivot/CameraSpringArm/Camera3D") as Camera3D
	camera.current = true
	# Let the real opening play for roughly two seconds before capturing.
	for _frame in range(120):
		await physics_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var output_dir := ProjectSettings.globalize_path("res://artifacts/puppet-team-opening")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var image := camera.get_viewport().get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	if error != OK:
		push_error("Failed to save TeamMain opening capture: %s" % error_string(error))
		quit(1)
		return
	print("TEAMMAIN REVOLUTION SQUARE CAPTURED: %s" % ProjectSettings.globalize_path(OUTPUT_PATH))
	quit(0)
