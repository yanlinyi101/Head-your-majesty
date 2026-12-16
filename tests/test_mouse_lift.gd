extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const HeadSystem := preload("res://scripts/game/head_system.gd")

var failures: Array[String] = []

func _initialize() -> void:
	# Use the shipped HUD so the developer reset button cannot intercept mouse motion.
	set_meta(preload("res://scripts/game/playtest_flow.gd").ACTIVE, "res://scenes/Main.tscn")
	get_root().size = Vector2i(1280, 720)
	get_root().content_scale_size = Vector2i(1280, 720)
	await _run_mouse_lift_flow()
	if failures.is_empty():
		print("MOUSE LIFT TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _run_mouse_lift_flow() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var player = main.get_node("Player")
	var bot = main.get_node("Bot")
	var head: HeadSystem = main.get_node("KingHead")
	main.get_node("BotBrain").set_physics_process(false)
	bot.set_physics_process(false)
	player.reset_from_out_of_bounds(Vector3(0, 2.5, 0))
	head.mark_landed()
	for _frame in range(30):
		await physics_frame
	var rig = player.get_node("PhysicalRig")
	head.global_position = player.global_position + Vector3(0, -0.4, -0.75)
	Input.action_press("grab_left")
	Input.action_press("grab_right")
	for _frame in range(30):
		await physics_frame
	if not rig.get_node("LeftHandGrabber").is_holding(head) or not rig.get_node("RightHandGrabber").is_holding(head):
		failures.append("Mouse lift: both real grab actions did not hold the head.")
	await _send_mouse_motion(Vector2(0, -300))
	for _frame in range(3):
		await physics_frame
	var controller = main.get_node("PlayerController")
	var camera: Camera3D = main.get_node("Player/CameraPivot/CameraSpringArm/Camera3D")
	if absf(controller._pitch - 0.55) >= 0.01:
		failures.append("Mouse lift: actual mouse motion did not move pitch to 0.55.")
	if (-camera.global_transform.basis.z).y <= 0.4:
		failures.append("Mouse lift: camera forward vector did not look clearly upward.")
	if not rig.raised:
		failures.append("Mouse lift: holding both grab buttons while looking up did not raise the rig.")
	for _frame in range(600):
		await physics_frame
		if head.state == HeadSystem.State.WORN:
			break
	if head.state != HeadSystem.State.WORN or not player.is_carrier:
		failures.append("Mouse lift: real two-hand grab plus mouse look-up did not wear the head without R.")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := get_root().get_texture().get_image()
		image.save_png(ProjectSettings.globalize_path("artifacts/mouse-lift.png"))
	await _send_mouse_motion(Vector2(0, 300))
	for _frame in range(3):
		await physics_frame
	if rig.raised:
		failures.append("Mouse lift: looking down while holding grab buttons left arms raised.")
	await _send_mouse_motion(Vector2(0, -300))
	for _frame in range(3):
		await physics_frame
	if not rig.raised:
		failures.append("Mouse lift: looking up while still holding grab buttons did not raise the rig.")
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	await physics_frame
	await physics_frame
	if rig.raised:
		failures.append("Mouse lift: releasing grab buttons left arms raised without R.")
	await _send_mouse_motion(Vector2(0, -2000))
	for _frame in range(3):
		await physics_frame
	print("MOUSE LIFT CAMERA max_pitch=%.3f y=%.3f" % [controller._pitch, camera.global_position.y])
	if controller._pitch > 1.1001:
		failures.append("Mouse lift: pitch exceeded the maximum clamp.")
	if camera.global_position.y < 1.45:
		failures.append("Mouse lift: maximum look-up placed the camera below the arena floor.")
	await _send_escape()
	if main.get_node("PlayerController").input_active or rig.raised:
		failures.append("Mouse lift: Escape did not deactivate input and lower the rig.")
	main.get_node("PlayerController").input_active = true
	main.get_node("PlayerController")._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	if main.get_node("PlayerController").input_active or rig.raised:
		failures.append("Mouse lift: focus loss did not deactivate input and lower the rig.")
	main.free()
	await process_frame

	# Each single hand uses the same view-driven lift condition and can wear.
	for side in ["left", "right"]:
		main = MainScene.instantiate()
		root.add_child(main)
		await process_frame
		player = main.get_node("Player")
		bot = main.get_node("Bot")
		head = main.get_node("KingHead")
		main.get_node("BotBrain").set_physics_process(false)
		bot.set_physics_process(false)
		player.reset_from_out_of_bounds(Vector3(0, 2.5, 0))
		head.mark_landed()
		for _frame in range(30):
			await physics_frame
		rig = player.get_node("PhysicalRig")
		head.global_position = player.global_position + Vector3(0, -0.4, -0.75)
		var action := "grab_%s" % side
		Input.action_press(action)
		for _frame in range(30):
			await physics_frame
		await _send_mouse_motion(Vector2(0, -300))
		for _frame in range(600):
			await physics_frame
			if head.state == HeadSystem.State.WORN:
				break
		if head.state != HeadSystem.State.WORN or not player.is_carrier:
			failures.append("Mouse lift: single %s hand did not wear while looking up." % side)
		Input.action_release(action)
		await physics_frame
		main.get_node("PlayerController")._deactivate_input()
		if rig.raised:
			failures.append("Mouse lift: deactivated input left the single %s hand raised." % side)
		main.free()
		await process_frame

	# The legacy R shortcut remains available without a grab.
	main = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	rig = main.get_node("Player/PhysicalRig")
	Input.action_press("lift_arms")
	# The controller samples the key during physics, independently of render FPS.
	await physics_frame
	await physics_frame
	if not rig.raised:
		failures.append("Mouse lift: R compatibility shortcut no longer raises arms.")
	Input.action_release("lift_arms")
	main.get_node("PlayerController")._deactivate_input()
	main.free()
	await process_frame

func _send_mouse_motion(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	event.velocity = relative * 60.0
	event.position = get_root().get_viewport().get_visible_rect().size * 0.5
	event.global_position = event.position
	get_root().push_input(event)
	await process_frame

func _send_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	get_root().push_input(event)
	await process_frame
