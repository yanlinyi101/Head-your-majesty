extends Node

const Bindings := preload("res://scripts/util/control_bindings.gd")
const PAD_REWARDS := {JOY_BUTTON_A: "bowling", JOY_BUTTON_B: "delivery", JOY_BUTTON_X: "photo"}
const PAD_DEADZONE := 0.18
const PAD_LOOK_SPEED := 2.8
const LIFT_PITCH := 0.35
const FLIGHT_CAMERA_HEIGHT := 1.2
const FLIGHT_CAMERA_DISTANCE := 2.5
const PRESS_ACTIONS := ["jump", "lunge", "fore_skill", "ultra", "talon_grab", "move_left", "move_right"]
enum Source { LOCAL, CAPTURE, REMOTE }
var source := Source.LOCAL
var pending_presses := 0

@export var actor_path: NodePath
@export var camera_pivot_path: NodePath
@export var mouse_sensitivity := 0.003
@export var device_id := -1
var pad_profile := "pad"
var joycon_looking := false

@onready var actor: CharacterActor = get_node(actor_path)
@onready var camera_pivot: Node3D = get_node(camera_pivot_path)
@onready var _camera_arm := camera_pivot.get_node_or_null("CameraSpringArm") as SpringArm3D

var _yaw := 0.0
var _pitch := -0.35
var input_active := true
var _suppressed_grab_actions: Dictionary = {}
var _talon_grab_actions: Dictionary = {}
var _move_raw := Vector2.ZERO
var _look_raw := Vector2.ZERO
var _joy_buttons: Dictionary = {}
var _reward_modifier_held := false
var _reward_combo_consumed := false
var _reward_buttons_down: Dictionary = {}
var _camera_rest_length := 0.0
var _flight_camera_blend := 0.0
@onready var _hands: Array[HandGrabber] = [
	actor.get_node("PhysicalRig/LeftHandGrabber"), actor.get_node("PhysicalRig/RightHandGrabber")
]
var _head_to_lift: RigidBody3D

func _ready() -> void:
	add_to_group("player_controller")
	if source == Source.REMOTE:
		set_process_unhandled_input(false)
	elif device_id >= 0:
		pad_profile = Bindings.profile_for(device_id)
	_yaw = actor.rotation.y
	if _camera_arm != null:
		_camera_arm.add_excluded_object(actor.get_rid())
		_camera_rest_length = _camera_arm.spring_length
	camera_pivot.top_level = true
	if device_id < 0:
		var session := get_node_or_null("/root/OnlineSession")
		if session != null and (session.spectating or session.stream_guest > 0):
			return
		for action in ["grab_left", "grab_right", "lift_arms"]:
			Input.action_release(action)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if device_id >= 0:
		if not input_active:
			return
		if event is InputEventJoypadMotion and event.device == device_id:
			_handle_joypad_motion(event)
		elif event is InputEventJoypadButton and event.device == device_id:
			_handle_joypad_button(event)
			if event.pressed and _reward_buttons_down.has(Bindings.normalized_button(pad_profile, device_id, event.button_index)):
				get_viewport().set_input_as_handled()
		return
	if actor.has_meta("photo_frozen"):
		for action in ["grab_left", "grab_right"]:
			if event.is_action_released(action):
				_route_grab_input(action, false)
		return
	if input_active and DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_deactivate_input()
	if not input_active:
		if event is InputEventMouseButton and event.pressed:
			for action in ["grab_left", "grab_right"]:
				if event.is_action(action):
					_suppressed_grab_actions[action] = true
			for action in ["grab_left", "grab_right", "lift_arms"]:
				Input.action_release(action)
			var consumed_release := InputEventMouseButton.new()
			consumed_release.button_index = event.button_index
			consumed_release.pressed = false
			Input.parse_input_event(consumed_release)
			input_active = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		return
	if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
		_deactivate_input()
		return
	for action in ["grab_left", "grab_right"]:
		if event.is_action(action) and not event.is_echo():
			_route_grab_input(action, event.is_pressed())
	if event is InputEventMouseMotion:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, _minimum_look_pitch(), 1.1)
		if _pitch > LIFT_PITCH and (is_grab_pressed("grab_left") or is_grab_pressed("grab_right")):
			_head_to_lift = _held_head()
	if event.is_action_pressed("lift_arms"):
		_head_to_lift = _held_head()
	for action in PRESS_ACTIONS:
		if event.is_action_pressed(action):
			request_action(action)
	if source == Source.CAPTURE:
		return
	if event.is_action_pressed("reward_bowling") and not event.is_echo():
		_request_reward("bowling")
	if event.is_action_pressed("reward_delivery") and not event.is_echo():
		_request_reward("delivery")
	if event.is_action_pressed("reward_photo") and not event.is_echo():
		_request_reward("photo")

func _handle_joypad_motion(event: InputEventJoypadMotion) -> void:
	match event.axis:
		JOY_AXIS_LEFT_X:
			if joycon_looking:
				_look_raw.x = event.axis_value
			else:
				var axis := event.axis_value
				if not actor.has_meta("photo_frozen") and absf(axis) > 0.55 and (absf(_move_raw.x) <= 0.55 or signf(_move_raw.x) != signf(axis)):
					request_action("move_left" if axis < 0.0 else "move_right")
				_move_raw.x = event.axis_value
		JOY_AXIS_LEFT_Y:
			if joycon_looking:
				_look_raw.y = event.axis_value
			else:
				_move_raw.y = event.axis_value
		JOY_AXIS_RIGHT_X:
			if pad_profile != "joycon":
				_look_raw.x = event.axis_value
		JOY_AXIS_RIGHT_Y:
			if pad_profile != "joycon":
				_look_raw.y = event.axis_value
		JOY_AXIS_TRIGGER_LEFT:
			_handle_pad_press(Bindings.LEFT_TRIGGER, event.axis_value > 0.5)
		JOY_AXIS_TRIGGER_RIGHT:
			_handle_pad_press(Bindings.RIGHT_TRIGGER, event.axis_value > 0.5)

func _handle_joypad_button(event: InputEventJoypadButton) -> void:
	_handle_pad_press(Bindings.normalized_button(pad_profile, device_id, event.button_index), event.pressed)

func _handle_pad_press(code: int, pressed: bool) -> void:
	var was_pressed := bool(_joy_buttons.get(code, false))
	_joy_buttons[code] = pressed
	if pressed == was_pressed:
		return
	if not pressed and _reward_buttons_down.erase(code):
		return
	if actor.has_meta("photo_frozen"):
		# Record held/released buttons so thawing never replays a skill or leaves a grip stuck.
		if not pressed:
			for action in ["grab_left", "grab_right"]:
				if code == _pad_code(action):
					_route_grab_input(action, false)
			if code == _pad_code("camera_mode"):
				_reward_modifier_held = false
				_reward_combo_consumed = false
		return
	var camera_code := _pad_code("camera_mode")
	if code == camera_code:
		if pressed:
			_reward_modifier_held = _has_rewards()
			_reward_combo_consumed = false
			if pad_profile == "joycon" and not _reward_modifier_held:
				_toggle_joycon_camera()
		else:
			if pad_profile == "joycon" and _reward_modifier_held and not _reward_combo_consumed:
				_toggle_joycon_camera()
			_reward_modifier_held = false
			_reward_combo_consumed = false
		return
	if pressed and _reward_modifier_held and PAD_REWARDS.has(code):
		_reward_combo_consumed = true
		_reward_buttons_down[code] = true
		_request_reward(PAD_REWARDS[code])
		return
	for action in ["grab_left", "grab_right"]:
		if code == _pad_code(action):
			_route_grab_input(action, pressed)
	if not pressed:
		return
	for action in ["jump", "lunge", "fore_skill", "ultra", "talon_grab"]:
		if code == _pad_code(action):
			request_action(action)
			return

func request_action(action: String) -> void:
	if source == Source.CAPTURE:
		pending_presses |= 1 << PRESS_ACTIONS.find(action)
		return
	match action:
		"jump": actor.request_jump()
		"lunge": _request_primary_dive()
		"fore_skill": _request_fore_skill()
		"ultra": actor.request_ultra()
		"talon_grab": actor.request_head_grab()
		"move_left": actor.abilities.ram_crab.strafe("left")
		"move_right": actor.abilities.ram_crab.strafe("right")

func _request_primary_dive() -> void:
	if actor.abilities.is_eagle_flight_active() and actor.request_animal_dive():
		return
	actor.request_lunge()

func _request_fore_skill() -> void:
	var lateral := _move_raw.x if device_id >= 0 else _keyboard_move_axis().x
	actor.abilities.request_fore_skill("right" if lateral > PAD_DEADZONE else "left")

func _request_reward(mode: String) -> void:
	var game := actor.get_parent()
	var rewards := game.get_node_or_null("VictoryRewards") if game != null else null
	if rewards != null and rewards.has_method("activate"):
		rewards.activate(actor, mode)

func _toggle_joycon_camera() -> void:
	joycon_looking = not joycon_looking
	_move_raw = Vector2.ZERO
	_look_raw = Vector2.ZERO

func _has_rewards() -> bool:
	var game := actor.get_parent()
	var rewards := game.get_node_or_null("VictoryRewards") if game != null else null
	return rewards != null and rewards.has_method("has_rewards") and bool(rewards.has_rewards(actor))

func _apply_deadzone(value: Vector2) -> Vector2:
	if value.length() < PAD_DEADZONE:
		return Vector2.ZERO
	return value.limit_length(1.0)

func _physics_process(delta: float) -> void:
	if not actor._gameplay_enabled or actor.has_meta("photo_frozen"):
		return
	if input_active and device_id >= 0:
		var look_axis := _apply_deadzone(_look_raw)
		_yaw -= look_axis.x * PAD_LOOK_SPEED * delta
		_pitch = clampf(_pitch - look_axis.y * PAD_LOOK_SPEED * delta, _minimum_look_pitch(), 1.1)
	if not actor.abilities.is_eagle_flight_active() and _pitch < -0.9:
		_pitch = move_toward(_pitch, -0.9, 2.0 * delta)
	_update_camera(delta)
	if source == Source.CAPTURE:
		return
	if not input_active:
		actor.abilities.forward_held = false
		actor.set_move_direction(Vector3.ZERO)
		actor.set_flight_direction(Vector3.ZERO)
		actor.set_jump_held(false)
		return
	if device_id < 0 and DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		_deactivate_input()
		return
	var left_grip := is_grab_pressed("grab_left")
	var right_grip := is_grab_pressed("grab_right")
	var raising := _pad_action_pressed("lift_arms") if device_id >= 0 else Input.is_action_pressed("lift_arms")
	var lift_requested := raising or (_pitch > LIFT_PITCH and (left_grip or right_grip))
	var held := _held_head()
	if actor.can_interact() and lift_requested:
		_head_to_lift = held
	elif not actor.can_interact() or held != _head_to_lift:
		_head_to_lift = null
	actor.get_node("PhysicalRig").set_raised(actor.can_interact() and (lift_requested or _head_to_lift != null))
	actor.set_facing_yaw(_yaw)
	var input := _apply_deadzone(_move_raw) if device_id >= 0 else _keyboard_move_axis()
	actor.abilities.forward_held = input.y < -PAD_DEADZONE
	var facing_basis := Basis(Vector3.UP, _yaw)
	var forward := -facing_basis.z
	var right := facing_basis.x
	forward.y = 0.0
	right.y = 0.0
	var world_direction := (forward.normalized() * -input.y) + (right.normalized() * input.x)
	actor.set_move_direction(world_direction if actor.can_act() else Vector3.ZERO)
	var camera_forward := -camera_pivot.global_basis.z
	var camera_right := camera_pivot.global_basis.x
	var flight_direction := camera_forward * -input.y + camera_right * input.x
	if actor.abilities._eagle_dive_active:
		var camera := camera_pivot.get_node("CameraSpringArm/Camera3D") as Camera3D
		flight_direction = -camera.global_basis.z * -input.y + camera.global_basis.x * input.x
		if input == Vector2.ZERO:
			flight_direction = -camera.global_basis.z
	actor.set_flight_direction(flight_direction if actor.can_act() else Vector3.ZERO)
	var jump_held := _pad_action_pressed("jump") if device_id >= 0 else Input.is_action_pressed("jump")
	actor.set_jump_held(jump_held)

func _minimum_look_pitch() -> float:
	if actor.abilities.is_eagle_flight_active():
		var camera := camera_pivot.get_node("CameraSpringArm/Camera3D") as Camera3D
		return -PI * 0.5 - camera.rotation.x
	return minf(-0.9, _pitch)

func _update_camera(delta: float) -> void:
	var target := float(actor.is_eagle_air_pose_active())
	_flight_camera_blend = move_toward(_flight_camera_blend, target, 3.0 * delta)
	# Looking up must not let the longer spring arm lower the flight camera.
	var flight_height := FLIGHT_CAMERA_HEIGHT + FLIGHT_CAMERA_DISTANCE * maxf(0.0, sin(_pitch))
	camera_pivot.global_position = actor.global_position + Vector3(0.0, 1.2 + flight_height * _flight_camera_blend, 0.0)
	camera_pivot.global_basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	if _camera_arm != null:
		_camera_arm.spring_length = _camera_rest_length + FLIGHT_CAMERA_DISTANCE * _flight_camera_blend

func _keyboard_move_axis() -> Vector2:
	var input := Vector2.ZERO
	input.y -= Input.get_action_strength("move_forward")
	input.y += Input.get_action_strength("move_back")
	input.x -= Input.get_action_strength("move_left")
	input.x += Input.get_action_strength("move_right")
	return input.limit_length(1.0)

func _held_head() -> RigidBody3D:
	for hand in _hands:
		var body := hand.held_body
		if is_instance_valid(body) and (body is HeadSystem or body is AnimalHead):
			return body
	return null

func _pad_code(action: String) -> int:
	return Bindings.pad_code(pad_profile, action)

func _pad_action_pressed(action: String) -> bool:
	var code := _pad_code(action)
	return not _reward_buttons_down.has(code) and bool(_joy_buttons.get(code, false))

func is_grab_pressed(action: String) -> bool:
	if _talon_grab_actions.has(action):
		return false
	if device_id >= 0:
		return _pad_action_pressed(action)
	return Input.is_action_pressed(action)

func _route_grab_input(action: String, pressed: bool) -> void:
	if not pressed:
		_talon_grab_actions.erase(action)
		_suppressed_grab_actions.erase(action)
		return
	if source == Source.CAPTURE or _talon_grab_actions.has(action) or is_grab_suppressed(action) or actor.is_on_floor():
		return
	if not actor.is_eagle_air_pose_active() and not actor.abilities.is_eagle_flight_active():
		return
	var side := "left" if action == "grab_left" else "right"
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	if loadout.get_part("hind_" + side) != "eagle":
		return
	# Claim even a miss until this press is released; landing must not turn it into a hand grab.
	_talon_grab_actions[action] = true
	actor.abilities.head_abilities.request_claw(side)

func _release_hands() -> void:
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig == null:
		return
	rig.set_raised(false)
	for grabber in rig.get_children():
		if grabber.has_method("release"):
			grabber.release()
	if actor.abilities != null and actor.abilities.head_abilities != null:
		actor.abilities.head_abilities.release_carry()

func _deactivate_input() -> void:
	pending_presses = 0
	_suppressed_grab_actions.clear()
	_talon_grab_actions.clear()
	_head_to_lift = null
	input_active = false
	if device_id < 0:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		for action in ["grab_left", "grab_right", "lift_arms", "jump", "lunge", "fore_skill", "talon_grab", "reward_bowling", "reward_delivery", "reward_photo"]:
			Input.action_release(action)
	else:
		_clear_pad_state()
	if source == Source.CAPTURE:
		return
	actor.abilities.forward_held = false
	actor.abilities.clear_eagle_dive()
	_release_hands()
	actor.set_move_direction(Vector3.ZERO)
	actor.set_flight_direction(Vector3.ZERO)
	actor.set_jump_held(false)
	actor.wants_jump = false
	actor.wants_lunge = false

func reactivate_input() -> void:
	if device_id >= 0:
		_clear_pad_state()
	input_active = true
	if device_id < 0:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _clear_pad_state() -> void:
	_move_raw = Vector2.ZERO
	_look_raw = Vector2.ZERO
	joycon_looking = false
	_joy_buttons.clear()
	_reward_buttons_down.clear()
	_reward_modifier_held = false
	_reward_combo_consumed = false

func is_grab_suppressed(action: String) -> bool:
	if not _suppressed_grab_actions.has(action):
		return false
	if not Input.is_action_pressed(action):
		_suppressed_grab_actions.erase(action)
		return false
	return true

func _notification(what: int) -> void:
	if source == Source.REMOTE:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_deactivate_input()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and device_id >= 0:
		reactivate_input()
