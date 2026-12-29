extends "res://scripts/game/local_players.gd"

const HELD_ACTIONS := ["grab_left", "grab_right", "lift_arms", "jump"]
const PRESSES := PlayerControllerScript.PRESS_ACTIONS

var _local: PlayerControllerScript
var _remote := {}
var _last_input := {}
var _blocked := false
var _stream_guest := false
var _watch_label: Label

func setup_online(game: Node, seat: int, seats: Array, device: int, hosting: bool) -> void:
	game.player = game.actors[maxi(0, seat)]
	_stream_guest = game.online != null and game.online.stream_guest > 0
	var labels := {}
	for i in game.actors.size():
		var actor: CharacterActor = game.actors[i]
		actor.set_meta(&"online_seat", i)
		actor.is_bot = not seats.has(i)
		labels[actor.participant_id] = "你" if seat == i else "P%d" % (i + 1)
		var brain := _brain_for(actor)
		if brain != null and (not hosting or not actor.is_bot):
			brain.process_mode = Node.PROCESS_MODE_DISABLED
		if hosting and not actor.is_bot and seat != i:
			# A non-current aim rig gives the host the same flight and frog targeting rays.
			_remote[i] = _controller(game, actor, i, true)
	game.get_node("PlayerController").free()
	game.hud.configure_team_display({"coral": "珊瑚队", "teal": "青绿队"}, labels)
	game.hud.set_process_unhandled_input(false)
	game.hud.get_node("%ResetButton").hide()
	game.get_node("AssemblyPanel").process_mode = Node.PROCESS_MODE_DISABLED
	set_process_unhandled_input(false)
	if seat < 0:
		main = game
		_watch_label = Label.new()
		_watch_label.add_theme_constant_override("outline_size", 6)
		game.hud.get_node("Root").add_child(_watch_label)
		_watch_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_watch_label.position += Vector2(20, -26)
		watch(0)
		return
	_local = _controller(game, game.player, device, false)
	if not hosting:
		_local.source = PlayerControllerScript.Source.CAPTURE
	if _stream_guest:
		_local.set_process_unhandled_input(false)
		game.get_node("PartPicks/PickPanel").set_process_input(false)
	super.setup(game)

func watch(slot: int) -> void:
	if _watch_label == null or not _remote.has(slot):
		return
	main.player = main.actors[slot]
	_camera_for(main.player).make_current()
	_watch_label.text = "观战 P%d   ·   数字键 1–%d 切换玩家" % [slot + 1, main.online.stream_slots if main.online != null else _remote.size()]

func _controller(game: Node, actor: CharacterActor, device: int, remote: bool) -> PlayerControllerScript:
	_ensure_camera_rig(actor)
	var controller := PlayerControllerScript.new()
	controller.name = "RemoteController_%d" % device if remote else "PlayerController"
	controller.actor_path = NodePath("../%s" % actor.name)
	controller.camera_pivot_path = NodePath("../%s/CameraPivot" % actor.name)
	controller.device_id = device
	if remote:
		controller.source = PlayerControllerScript.Source.REMOTE
	game.add_child(controller)
	# The former BOT spawns have no initial viewing direction.
	var offset: Vector3 = actor.global_position - game.king_head.drop_origin
	controller._yaw = atan2(offset.x, offset.z)
	controller._update_camera(0.0)
	return controller

func join_device(_device_id: int, _preferred_actor: CharacterActor = null) -> bool:
	return false

func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected or device != _local.device_id or _finished:
		return
	_local._deactivate_input()
	controllers_by_device.clear()
	_local.device_id = -1
	controllers_by_device[-1] = _local
	members[0].device_id = -1
	set_input_blocked(_blocked)
	members_changed.emit()
	main.hud.set_context_feedback("手柄已断开，已切换至键鼠")

func set_input_blocked(blocked: bool) -> void:
	_blocked = blocked
	if blocked or _is_blocked():
		_suspend_controllers()
	else:
		_resume_controllers()

func _suspend_controllers() -> void:
	if _local == null or _stream_guest:
		return
	_local._deactivate_input()
	_local.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _resume_controllers() -> void:
	if _local == null or _stream_guest:
		return
	if not _blocked and not _is_blocked():
		_local.process_mode = Node.PROCESS_MODE_INHERIT
		_local.reactivate_input()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func capture_input() -> Array:
	if _local.source != PlayerControllerScript.Source.CAPTURE or _finished:
		return []
	var aim := Vector2(wrapf(_local._yaw, -PI, PI), _local._pitch)
	var presses := _local.pending_presses
	_local.pending_presses = 0
	if _blocked or not _local.input_active or not _focused or get_tree().paused:
		return [Vector2.ZERO, aim, 0, 0]
	var pad := _local.device_id >= 0
	var axis := _local._apply_deadzone(_local._move_raw) if pad else _local._keyboard_move_axis()
	var held := 0
	for i in HELD_ACTIONS.size():
		var action: String = HELD_ACTIONS[i]
		var down := _local._pad_action_pressed(action) if pad else Input.is_action_pressed(action)
		if down and not _local.is_grab_suppressed(action):
			held |= 1 << i
	return [axis, aim, held, presses]

# Only a connection's assigned seat may reach this method. No transforms come from clients.
func apply_input(seat: int, data: Array) -> void:
	if _finished or not _remote.has(seat) or data.size() != 4:
		return
	if not (data[0] is Vector2 and data[1] is Vector2 and data[2] is int and data[3] is int):
		return
	var axis: Vector2 = data[0]
	var aim: Vector2 = data[1]
	var held: int = data[2]
	var presses: int = data[3]
	if not axis.is_finite() or axis.length_squared() > 1.001 or not aim.is_finite() or absf(aim.x) > PI + 0.001 or absf(aim.y) > PI / 2:
		return
	if held < 0 or held >= (1 << HELD_ACTIONS.size()) or presses < 0 or presses >= (1 << PRESSES.size()):
		return
	var controller: PlayerControllerScript = _remote[seat]
	_last_input[seat] = Time.get_ticks_msec()
	controller._move_raw = axis
	controller._yaw = aim.x
	controller._pitch = clampf(aim.y, controller._minimum_look_pitch(), 1.1)
	controller._update_camera(0.0)
	for i in HELD_ACTIONS.size():
		var action: String = HELD_ACTIONS[i]
		var down := bool(held & (1 << i))
		if controller._pad_action_pressed(action) != down:
			controller._joy_buttons[controller._pad_code(action)] = down
			if action.begins_with("grab_"):
				controller._route_grab_input(action, down)
	for i in PRESSES.size():
		if presses & (1 << i):
			controller.request_action(PRESSES[i])

func expire_inputs(now: int) -> void:
	for seat in _last_input.keys():
		if now - _last_input[seat] >= 400:
			var controller: PlayerControllerScript = _remote[seat]
			apply_input(seat, [Vector2.ZERO, Vector2(controller._yaw, controller._pitch), 0, 0])
			_last_input.erase(seat)

func replace_with_bot(seat: int) -> void:
	if seat < 0 or seat >= main.actors.size():
		return
	var actor: CharacterActor = main.actors[seat]
	if (actor == main.player and _watch_label == null) or actor.is_bot:
		return
	actor.is_bot = true
	main.hud.set_context_feedback("P%d 已离开，电脑接管" % (seat + 1))
	if _remote.has(seat):
		var controller: PlayerControllerScript = _remote[seat]
		_last_input.erase(seat)
		_remote.erase(seat)
		if actor == main.player and not _remote.is_empty():
			watch(_remote.keys()[0])
		controller._deactivate_input()
		for side in ["left", "right"]:
			actor.get_node("PhysicalRig").set_hand_reaching(side, false)
		controller.process_mode = Node.PROCESS_MODE_DISABLED
		controller.camera_pivot.queue_free()
		controller.queue_free()
		if not _finished:
			var brain := _brain_for(actor)
			if brain == null:
				# The original P1 spawn is the only one with no built-in BOT.
				brain = preload("res://scripts/characters/bot_brain.gd").new()
				brain.actor_path = NodePath("../Player")
				brain.player_path = NodePath("../Bot")
				brain.head_path = NodePath("../KingHead")
				main.add_child(brain)
			brain.process_mode = Node.PROCESS_MODE_INHERIT
	members_changed.emit()
