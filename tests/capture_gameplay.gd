extends SceneTree

const OUTPUT_PATH := "res://artifacts/gameplay-default.png"
const WAIT_PHYSICS_FRAMES := 120
const WATCHDOG_SECONDS := 20.0

var _main: Node
var _started_at := 0.0

func _initialize() -> void:
	_started_at = Time.get_ticks_msec() / 1000.0
	call_deferred("_capture")

func _capture() -> void:
	var packed := load("res://scenes/Main.tscn") as PackedScene
	if packed == null:
		_finish(false, "Unable to load Main.tscn")
		return
	_main = packed.instantiate()
	root.add_child(_main)
	await process_frame
	var block_a := _main.get_node_or_null("CarryBlockA") as Node
	var block_b := _main.get_node_or_null("CarryBlockB") as Node
	if block_a == null or block_b == null or not block_a.is_in_group("grabbable") or not block_b.is_in_group("grabbable"):
		_finish(false, "CarryBlockA/B must both belong to the grabbable group")
		return
	for _frame in range(WAIT_PHYSICS_FRAMES):
		await physics_frame
		if _expired():
			_finish(false, "Gameplay capture watchdog expired")
			return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var output_dir := ProjectSettings.globalize_path("res://artifacts")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var image := root.get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	if error != OK:
		_finish(false, "Unable to save gameplay capture (error %d)" % error)
		return
	print("DEFAULT GAMEPLAY CAPTURED: %s" % ProjectSettings.globalize_path(OUTPUT_PATH))
	_finish(true)

func _expired() -> bool:
	return Time.get_ticks_msec() / 1000.0 - _started_at > WATCHDOG_SECONDS

func _finish(success: bool, reason := "") -> void:
	if not success:
		push_error(reason)
	if is_instance_valid(_main):
		_main.queue_free()
	await process_frame
	quit(0 if success else 1)
