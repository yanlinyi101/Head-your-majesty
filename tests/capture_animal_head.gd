extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const OUTPUT_PATH := "res://artifacts/animal-head-drop.png"

func _initialize() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Animal head capture requires a rendering display")
		quit(1)
		return
	call_deferred("_capture")

func _capture() -> void:
	var main := MainScene.instantiate() as Node3D
	root.add_child(main)
	await process_frame
	var player := main.get_node("Player") as CharacterActor
	var bot := main.get_node("Bot") as CharacterActor
	main.get_node("BotBrain").set_physics_process(false)
	bot.set_physics_process(false)
	main.call("_wear_head", player)
	var animal: RigidBody3D
	for child in main.get_children():
		if child.is_in_group("animal_heads"):
			animal = child
			break
	if animal == null:
		push_error("King head wear did not spawn the physical animal head")
		quit(1)
		return
	for _frame in 90:
		await physics_frame
	var original_camera := main.get_node("Player/CameraPivot/CameraSpringArm/Camera3D") as Camera3D
	original_camera.current = false
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.global_position = animal.global_position + Vector3(4.0, 2.5, 8.0)
	camera.look_at(animal.global_position, Vector3.UP)
	camera.fov = 55.0
	camera.current = true
	var light := OmniLight3D.new()
	main.add_child(light)
	light.light_energy = 2.5
	light.omni_range = 8.0
	light.global_position = animal.global_position + Vector3(1.5, 2.5, 2.0)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))
	var error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	if error != OK:
		push_error("Failed to save animal head capture: %d" % error)
		quit(1)
		return
	print("ANIMAL HEAD CAPTURED: ", OUTPUT_PATH)
	quit(0)
