extends SceneTree

const MAIN_SCENE_PATH := "res://scenes/Main.tscn"
const OUTPUT_PATH := "res://artifacts/physical-character.png"
const SETTLE_PHYSICS_FRAMES := 120
const WATCHDOG_SECONDS := 20.0

var _main: Node3D
var _started_at := 0.0

func _initialize() -> void:
	_started_at = Time.get_ticks_msec() / 1000.0
	call_deferred("_capture")

func _capture() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		_finish(false, "Unable to load %s" % MAIN_SCENE_PATH)
		return

	_main = packed.instantiate() as Node3D
	if _main == null:
		_finish(false, "Main scene root is not Node3D")
		return
	root.add_child(_main)
	await process_frame

	var player := _main.get_node_or_null("Player") as Node3D
	var bot := _main.get_node_or_null("Bot") as Node
	var bot_brain := _main.get_node_or_null("BotBrain") as Node
	if player == null or bot == null or bot_brain == null:
		_finish(false, "Main scene is missing Player, Bot, or BotBrain")
		return

	bot.process_mode = Node.PROCESS_MODE_DISABLED
	bot_brain.process_mode = Node.PROCESS_MODE_DISABLED
	for _frame in range(SETTLE_PHYSICS_FRAMES):
		await physics_frame
		if _watchdog_expired():
			_finish(false, "Capture watchdog expired while settling physics")
			return
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.global_position = Vector3(0.0, 2.0, 0.0)
	var player_rig := player.get_node_or_null("PhysicalRig")
	if player_rig != null and player_rig.has_method("reset_pose"):
		player_rig.reset_pose()

	var original_camera := _main.get_node_or_null("Player/CameraPivot/CameraSpringArm/Camera3D") as Camera3D
	if original_camera != null:
		original_camera.current = false

	var environment := WorldEnvironment.new()
	environment.name = "CaptureEnvironment"
	var world := Environment.new()
	world.background_mode = Environment.BG_COLOR
	world.background_color = Color("#202838")
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = Color("#aab9d4")
	world.ambient_light_energy = 0.8
	environment.environment = world
	_main.add_child(environment)

	var fill := OmniLight3D.new()
	fill.name = "CaptureFillLight"
	fill.light_color = Color("#d6e5ff")
	fill.light_energy = 4.0
	fill.omni_range = 18.0
	fill.position = player.position + Vector3(2.0, 5.0, 3.0)
	_main.add_child(fill)

	var camera := Camera3D.new()
	camera.name = "CaptureCamera"
	_main.add_child(camera)
	camera.global_position = player.global_position + Vector3(4.0, 2.5, -6.0)
	camera.look_at(player.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	camera.current = true
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

	var output_dir := ProjectSettings.globalize_path("res://artifacts")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var image := root.get_texture().get_image()
	var output_path := ProjectSettings.globalize_path(OUTPUT_PATH)
	var error := image.save_png(output_path)
	if error != OK:
		_finish(false, "Unable to save %s (error %d)" % [OUTPUT_PATH, error])
		return
	print("PHYSICAL SCENE CAPTURED: %s" % output_path)
	_finish(true)

func _watchdog_expired() -> bool:
	return Time.get_ticks_msec() / 1000.0 - _started_at > WATCHDOG_SECONDS

func _finish(success: bool, reason := "") -> void:
	if not success:
		push_error(reason)
	if is_instance_valid(_main):
		_main.queue_free()
	await process_frame
	quit(0 if success else 1)
