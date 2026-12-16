extends SceneTree

const OUTPUT_HOLDING := "res://artifacts/holding-head.png"
const OUTPUT_WEARING := "res://artifacts/wearing-head.png"
const WATCHDOG_SECONDS := 25.0

var _main: Node3D
var _started_at := 0.0

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("capture_grab_and_wear requires a rendering display; do not run headless")
		quit(1)
		return
	_started_at = Time.get_ticks_msec() / 1000.0
	call_deferred("_capture")

func _capture() -> void:
	var packed := load("res://scenes/Main.tscn") as PackedScene
	if packed == null:
		_finish(false, "Unable to load Main.tscn")
		return
	_main = packed.instantiate() as Node3D
	root.add_child(_main)
	await process_frame
	var player := _main.get_node_or_null("Player") as CharacterBody3D
	var bot := _main.get_node_or_null("Bot") as Node
	var bot_brain := _main.get_node_or_null("BotBrain") as Node
	var head := _main.get_node_or_null("KingHead") as RigidBody3D
	var controller := _main.get_node_or_null("PlayerController") as Node
	if player == null or bot == null or bot_brain == null or head == null or controller == null:
		_finish(false, "Main scene is missing capture nodes")
		return
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	bot_brain.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait_physics(60)
	player.reset_from_out_of_bounds(Vector3(-1.5, 2.5, 3.0))
	var rig := player.get_node_or_null("PhysicalRig")
	if rig != null and rig.has_method("reset_pose"):
		rig.reset_pose()
	head.global_position = player.global_position + Vector3(0.0, -0.4, -0.75)
	head.linear_velocity = Vector3.ZERO
	head.angular_velocity = Vector3.ZERO
	head.mark_landed()
	await physics_frame

	Input.action_press("grab_left")
	for _frame in range(30):
		await physics_frame
	if not _is_holding(player, head, "left"):
		_finish(false, "Real left hand input did not grab the landed head")
		return
	await _save_image(OUTPUT_HOLDING)

	Input.action_press("lift_arms")
	for _frame in range(240):
		await physics_frame
		if _expired():
			_finish(false, "Watchdog expired while raising the held head")
			return
	for _frame in range(30):
		await physics_frame
	if head.get("state") != 2:
		_finish(false, "Real grab and raise input did not wear the head")
		return
	if _is_holding(player, head, "left") or _is_holding(player, head, "right"):
		_finish(false, "WORN head remained held by a hand")
		return
	await _save_image(OUTPUT_WEARING)
	Input.action_release("lift_arms")
	Input.action_release("grab_left")
	_finish(true)

func _is_holding(player: Node, head: Node, side: String) -> bool:
	var grabber := player.get_node_or_null("PhysicalRig/%sHandGrabber" % side.capitalize())
	return grabber != null and grabber.has_method("is_holding") and grabber.is_holding(head)

func _save_image(path: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))
	var error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		_finish(false, "Unable to save %s (error %d)" % [path, error])

func _wait_physics(frames: int) -> void:
	for _frame in range(frames):
		await physics_frame
		if _expired():
			_finish(false, "Capture watchdog expired")
			return

func _expired() -> bool:
	return Time.get_ticks_msec() / 1000.0 - _started_at > WATCHDOG_SECONDS

func _finish(success: bool, reason := "") -> void:
	if not success:
		push_error(reason)
	if is_instance_valid(_main):
		_main.queue_free()
	await process_frame
	quit(0 if success else 1)
