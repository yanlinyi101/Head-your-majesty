extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const PracticeScene := preload("res://scenes/AbilityPlaytest.tscn")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	for mode in ["glide", "single_wing", "ultra"]:
		await _test_flight(mode)
	await _test_look_range()
	await _test_ground_and_jump()
	for change in ["landing", "no_claws", "cat", "empty", "crown", "reset", "freeze", "escape", "focus"]:
		await _test_exit(change)
	await _test_controls_and_independence()
	if failures.is_empty():
		print("PASS test_flight_view_head (%d checks)" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _world(height: float = 45.0, device: int = 0) -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	world.add_child(ground)
	# Reuse the shipped camera nodes and real controller instead of a test camera.
	var template := PracticeScene.instantiate()
	var actor := CharacterScene.instantiate() as CharacterActor
	actor.name = "Player"
	actor.position.y = height
	actor.add_child(template.get_node("Player/CameraPivot").duplicate())
	world.add_child(actor)
	var controller := template.get_node("PlayerController").duplicate()
	controller.device_id = device
	world.add_child(controller)
	# The unentered template creates this helper before _ready can parent it.
	template.get_node("Player/CatVisual")._tail.free()
	template.free()
	for slot in CharacterLoadout.SLOTS:
		actor.get_node("Loadout").set_part(slot, "eagle")
	await _frames(5)
	return world

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame

func _start(world: Node3D, mode: String = "glide") -> void:
	var actor := world.get_node("Player") as CharacterActor
	var controller = world.get_node("PlayerController")
	if mode == "single_wing":
		actor.get_node("Loadout").set_part("fore_right", "cat")
	if mode == "ultra":
		actor.add_rune_energy(100.0)
		_check(actor.request_ultra(), "Eagle Ultra starts.")
		controller._move_raw = Vector2(0.0, -1.0)
	else:
		controller._joy_buttons[JOY_BUTTON_A] = true
		controller._move_raw = Vector2(0.0, -1.0)

func _head_pose(actor: CharacterActor, eagle: bool = true) -> Transform3D:
	var visual := actor.get_node("CatVisual")
	var skeleton: Skeleton3D = visual._eagle_parts._skeleton if eagle else visual._skeleton
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head"))

func _head_forward(actor: CharacterActor) -> Vector3:
	var skeleton: Skeleton3D = actor.get_node("CatVisual")._eagle_parts._skeleton
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone("Head"))
	# build_eagle_fit.py rotates the source to Blender +Y; glTF imports that as -Z.
	return (_head_pose(actor).basis * rest.basis.inverse() * Vector3.FORWARD).normalized()

func _extra_height(world: Node3D) -> float:
	var actor := world.get_node("Player") as CharacterActor
	return actor.get_node("CameraPivot").global_position.y - actor.global_position.y - 1.2

func _test_flight(mode: String) -> void:
	var world := await _world()
	var actor := world.get_node("Player") as CharacterActor
	var controller = world.get_node("PlayerController")
	var camera := actor.get_node("CameraPivot/CameraSpringArm/Camera3D") as Camera3D
	var baseline_camera_height := camera.global_position.y - actor.global_position.y
	var initial_fov := camera.fov
	_start(world, mode)
	var max_angle := 0.0
	var min_height := INF
	var max_step := 0.0
	var max_camera_step := 0.0
	var max_neck_error := 0.0
	var max_scale_error := 0.0
	var previous_height := _extra_height(world)
	var previous_camera_height := baseline_camera_height
	var torso_pixel := Vector2.ZERO
	for frame in 72:
		await _frames(1)
		var height := _extra_height(world)
		max_step = maxf(max_step, absf(height - previous_height))
		previous_height = height
		var camera_height := camera.global_position.y - actor.global_position.y
		max_camera_step = maxf(max_camera_step, absf(camera_height - previous_camera_height))
		previous_camera_height = camera_height
		var source := _head_pose(actor, false)
		var head := _head_pose(actor)
		max_neck_error = maxf(max_neck_error, head.origin.distance_to(source.origin))
		max_scale_error = maxf(max_scale_error, head.basis.get_scale().distance_to(source.basis.get_scale()))
		if frame >= 55:
			max_angle = maxf(max_angle, rad_to_deg(acos(clampf(_head_forward(actor).dot(Vector3.FORWARD), -1.0, 1.0))))
			min_height = minf(min_height, camera.global_position.y - actor.global_position.y - baseline_camera_height)
			torso_pixel = camera.unproject_position(actor.get_node("PhysicalRig").get_upper_body().global_position)
	_check(actor.is_eagle_air_pose_active(), "%s has a real active flight pose." % mode)
	_check(min_height >= 1.0, "%s camera rises >=1m (%.3f)." % [mode, min_height])
	_check(_extra_height(world) >= 1.0, "%s raises the camera pivot by at least 1m." % mode)
	_check(max_step <= 0.2, "%s camera height blends <=0.2m/frame (%.3f)." % [mode, max_step])
	_check(max_camera_step <= 0.2, "%s actual camera rise blends <=0.2m/frame (%.3f)." % [mode, max_camera_step])
	_check(max_angle <= 15.0, "%s actual eagle face points forward <=15deg (%.2f)." % [mode, max_angle])
	_check(max_neck_error <= 0.01, "%s neck pivot is unchanged (%.6f)." % [mode, max_neck_error])
	_check(max_scale_error <= 0.001, "%s head scale is unchanged (%.6f)." % [mode, max_scale_error])
	_check(is_equal_approx(controller._pitch, -0.35) and is_zero_approx(controller._yaw) and camera.fov == initial_fov, "%s preserves raw look and FOV." % mode)
	_check(torso_pixel.x >= 100.0 and torso_pixel.x <= 1180.0 and torso_pixel.y >= 180.0 and torso_pixel.y <= 565.0, "%s torso stays above HUD at %s." % [mode, torso_pixel])
	print("FLIGHT_VIEW %s rise=%.3f max_pivot_step=%.3f max_camera_step=%.3f head_angle=%.3f neck=%.6f scale=%.6f torso=%s" % [mode, min_height, max_step, max_camera_step, max_angle, max_neck_error, max_scale_error, torso_pixel])
	if mode == "glide":
		var skeleton: Skeleton3D = actor.get_node("CatVisual")._eagle_parts._skeleton
		print("IMPORTED_HEAD rest=%s skeleton_basis=%s mesh_aabb=%s" % [skeleton.get_bone_global_rest(skeleton.find_bone("Head")), skeleton.basis, actor.get_node("CatVisual")._eagle_parts.get_head_mesh().get_aabb()])
	world.free()
	await process_frame

func _test_ground_and_jump() -> void:
	var world := await _world(1.5)
	var actor := world.get_node("Player") as CharacterActor
	for slot in CharacterLoadout.SLOTS:
		actor.get_node("Loadout").set_part(slot, "cat")
	await _frames(100)
	_check(absf(_extra_height(world)) < 0.001, "Ground camera keeps its original height.")
	actor.request_jump()
	await _frames(12)
	_check(absf(_extra_height(world)) < 0.001, "Ordinary jump keeps original camera height.")
	_check(_head_pose(actor).is_equal_approx(_head_pose(actor, false)), "Cat head does not receive eagle compensation.")
	world.free()
	await process_frame

func _test_look_range() -> void:
	for pitch in [-0.9, -0.35, 0.0, 0.35, 1.1]:
		var world := await _world()
		var actor := world.get_node("Player") as CharacterActor
		var controller = world.get_node("PlayerController")
		var camera := actor.get_node("CameraPivot/CameraSpringArm/Camera3D") as Camera3D
		controller._pitch = pitch
		await _frames(5)
		var baseline := camera.global_position.y - actor.global_position.y
		var previous_height := baseline
		var max_step := 0.0
		_start(world)
		for frame in 72:
			await _frames(1)
			var height := camera.global_position.y - actor.global_position.y
			max_step = maxf(max_step, absf(height - previous_height))
			previous_height = height
		var rise := previous_height - baseline
		var expected := -(Basis(Vector3.UP, controller._yaw) * Basis(Vector3.RIGHT, pitch)).z
		_check(rise >= 1.0, "Actual camera rises >=1m at raw pitch %.2f (%.3f)." % [pitch, rise])
		_check(max_step <= 0.2, "Camera rise remains smooth at pitch %.2f (%.3f)." % [pitch, max_step])
		_check(is_equal_approx(controller._pitch, pitch) and actor._flight_direction.distance_to(expected) < 0.001, "Camera height preserves raw look and flight direction at pitch %.2f." % pitch)
		print("FLIGHT_LOOK pitch=%.2f rise=%.3f max_camera_step=%.3f" % [pitch, rise, max_step])
		world.free()
		await process_frame

func _test_exit(change: String) -> void:
	var world := await _world(12.0 if change in ["landing", "no_claws", "escape", "focus"] else 45.0)
	var actor := world.get_node("Player") as CharacterActor
	var controller = world.get_node("PlayerController")
	_start(world)
	await _frames(65)
	var frozen_head := _head_pose(actor)
	var frozen_body := actor.global_transform
	var frozen_camera: Transform3D = actor.get_node("CameraPivot").global_transform
	var previous_height := _extra_height(world)
	controller._joy_buttons.clear()
	controller._move_raw = Vector2.ZERO
	match change:
		"no_claws":
			actor.get_node("Loadout").set_part("hind_left", "cat")
			actor.get_node("Loadout").set_part("hind_right", "cat")
		"cat": actor.get_node("Loadout").set_part("head", "cat")
		"empty": actor.get_node("Loadout").set_part("head", "")
		"crown": actor.set_carrier_enabled(true)
		"reset": actor.reset_from_out_of_bounds(Vector3(0.0, 2.0, 0.0))
		"freeze": actor.disable_actions()
		"escape":
			controller.device_id = -1
			var escape := InputEventKey.new()
			escape.keycode = KEY_ESCAPE
			escape.pressed = true
			controller._unhandled_input(escape)
		"focus": controller._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var max_step := 0.0
	var max_pitch_step := 0.0
	var previous_head := _head_forward(actor)
	for frame in (30 if change == "freeze" else 150):
		await _frames(1)
		var height := _extra_height(world)
		max_step = maxf(max_step, absf(height - previous_height))
		previous_height = height
		max_pitch_step = maxf(max_pitch_step, rad_to_deg(previous_head.angle_to(_head_forward(actor))))
		previous_head = _head_forward(actor)
		if change == "no_claws" and actor.is_on_floor():
			_check(actor.action_state == CharacterActor.ActionState.FALLEN, "No-claw flight ends in normal fall.")
			break
	if change == "freeze":
		_check(_head_pose(actor).is_equal_approx(frozen_head), "Settlement freezes the compensated head.")
		_check(actor.global_transform.is_equal_approx(frozen_body), "Active controller retains frozen actor pose.")
		_check(actor.get_node("CameraPivot").global_transform.is_equal_approx(frozen_camera), "Settlement retains camera offset.")
	else:
		if change == "no_claws":
			await _frames(40)
		if change in ["cat", "empty"]:
			_check(actor.is_eagle_air_pose_active() and _extra_height(world) >= 1.0, "%s keeps the flight camera while wings still carry the actor." % change)
			_check(actor.get_node("CatVisual").get_head_mesh() != null if change == "cat" else actor.get_node("CatVisual").get_head_mesh() == null, "%s selects the correct visible head." % change)
		else:
			_check(absf(_extra_height(world)) < 0.01, "%s clears the flight camera offset (%.3f)." % [change, _extra_height(world)])
		_check(_head_pose(actor).basis.is_equal_approx(_head_pose(actor, false).basis), "%s returns eagle bone to normal relative pose." % change)
		_check(max_step <= 0.2, "%s camera returns smoothly (%.3f)." % [change, max_step])
		if change == "landing":
			_check(actor.is_on_floor() and max_pitch_step < 15.0, "Landing head returns progressively (max %.2f deg/frame)." % max_pitch_step)
		if change in ["escape", "focus"]:
			_check(not controller.input_active, "%s really deactivated input." % change)
			_check(absf(actor.get_node("CameraPivot").global_position.y - actor.global_position.y - 1.2) < 0.01, "%s camera continues following the falling actor." % change)
			controller.reactivate_input()
			await _frames(2)
			_check(controller.input_active and absf(_extra_height(world)) < 0.01, "%s reactivation retains the normal camera." % change)
	print("FLIGHT_EXIT %s offset=%.3f max_step=%.3f head_step=%.3f" % [change, _extra_height(world), max_step, max_pitch_step])
	world.free()
	await process_frame

func _test_controls_and_independence() -> void:
	var first := await _world(45.0, 0)
	var second := await _world(45.0, 1)
	var actor := first.get_node("Player") as CharacterActor
	var controller = first.get_node("PlayerController")
	_start(first, "ultra")
	await _frames(65)
	_check(_extra_height(first) >= 1.0 and absf(_extra_height(second)) < 0.001, "Each local controller owns its camera flight offset.")
	var look := InputEventJoypadMotion.new()
	look.device = 0
	look.axis = JOY_AXIS_RIGHT_Y
	look.axis_value = -0.7
	controller._unhandled_input(look)
	await _frames(8)
	look.axis_value = 0.0
	controller._unhandled_input(look)
	await _frames(2)
	var expected: Vector3 = -(Basis(Vector3.UP, controller._yaw) * Basis(Vector3.RIGHT, controller._pitch)).z
	_check(actor._flight_direction.distance_to(expected) < 0.001, "Pad flight uses the unchanged raw camera pitch/yaw.")
	controller.device_id = -1
	Input.action_press("move_forward")
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(50.0, -35.0)
	controller._unhandled_input(mouse)
	await _frames(2)
	expected = -(Basis(Vector3.UP, controller._yaw) * Basis(Vector3.RIGHT, controller._pitch)).z
	_check(actor._flight_direction.distance_to(expected) < 0.001, "Mouse flight uses the unchanged raw camera pitch/yaw.")
	Input.action_release("move_forward")
	_check(controller.LIFT_PITCH == 0.35, "Flight presentation keeps the grab lift threshold.")
	controller._yaw = PI * 0.5
	await _frames(45)
	var yaw_forward := Basis(Vector3.UP, PI * 0.5) * Vector3.FORWARD
	var yaw_error := rad_to_deg(_head_forward(actor).angle_to(yaw_forward))
	_check(yaw_error <= 15.0, "Eagle head follows actual body yaw at 90 degrees (%.2f)." % yaw_error)
	print("FLIGHT_YAW head_error=%.3f" % yaw_error)
	first.free()
	second.free()
	await process_frame

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
