class_name LocalPlayers
extends Node

signal members_changed

const PlayerControllerScript := preload("res://scripts/characters/player_controller.gd")
const ActionCoach := preload("res://scripts/ui/action_coach.gd")
const TV := preload("res://scripts/ui/tv_graphics.gd")
const TVPlayer := preload("res://scripts/ui/tv_player_overlay.gd")
const ScoreStrip := preload("res://scripts/ui/tv_score_strip.gd")
const PlayerIdForm := preload("res://scripts/ui/player_id_form.gd")
const Flow := preload("res://scripts/game/playtest_flow.gd")
const LOCAL_PLAYER_LIMIT := 4
const BOT_JOIN_ORDER := ["ally_1", "Bot", "bot_2"]

var main: Node
var members: Array[Dictionary] = []
var player_ids := {}
var _join_form: PlayerIdForm
var _joining_device := -1
var _prior_mouse_mode: Input.MouseMode
var controllers_by_device: Dictionary = {}
var _viewports: Array[SubViewport] = []
var _split_layer: CanvasLayer
var _view_root: Control
var _keyboard_camera: Camera3D
var _configured := false
var _finished := false
var _focused := true
var _pause_snapshot: Dictionary = {}
var _paused_last_frame := false
var _single_layer: CanvasLayer
var _single_pointer: Label
var _feedback_by_actor: Dictionary = {}

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)

func setup(main_node: Node) -> void:
	if _configured or main_node == null:
		return
	main = main_node
	main.impact_confirmed.connect(_on_impact)
	var controller = main.get_node_or_null("PlayerController")
	var player: CharacterActor = controller.actor if controller != null else null
	if player != null:
		members.append({
			"device_id": controller.device_id,
			"actor": player,
			"controller": controller,
			"brain": null,
			"original_is_bot": player.is_bot,
			"original_brain_mode": Node.PROCESS_MODE_INHERIT,
			"camera_pivot": player.get_node_or_null("CameraPivot"),
			"camera_created": false,
			"label": null,
			"head_pointer": null,
			"view_camera": null,
			"source_camera": _camera_for(player),
		})
		controllers_by_device[controller.device_id] = controller
	_keyboard_camera = _camera_for(player)
	_configured = true
	_paused_last_frame = get_tree().paused
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_update_hud_count()
	_rebuild_views()

func join_device(device_id: int, preferred_actor: CharacterActor = null) -> bool:
	if controllers_by_device.has(device_id):
		return true
	if not _configured or device_id < 0 or members.size() >= LOCAL_PLAYER_LIMIT or _is_blocked():
		return false
	var actor := preferred_actor if is_instance_valid(preferred_actor) and preferred_actor.get_parent() == main and not _is_local_actor(preferred_actor) else _next_bot_actor()
	if actor == null:
		return false
	var brain := _brain_for(actor)
	var original_brain_mode := brain.process_mode if brain != null else Node.PROCESS_MODE_INHERIT
	var original_is_bot := actor.is_bot
	actor.is_bot = false
	if brain != null:
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	var camera_pivot := _ensure_camera_rig(actor)
	var controller = PlayerControllerScript.new()
	controller.name = "PadController_%d" % device_id
	controller.actor_path = NodePath("../%s" % actor.name)
	controller.camera_pivot_path = NodePath("../%s/CameraPivot" % actor.name)
	controller.device_id = device_id
	main.add_child(controller)
	controller.reactivate_input()
	var member := {
		"device_id": device_id,
		"actor": actor,
		"controller": controller,
		"brain": brain,
		"original_is_bot": original_is_bot,
		"original_brain_mode": original_brain_mode,
		"camera_pivot": camera_pivot,
		"camera_created": camera_pivot != null and camera_pivot.get_meta("local_players_created", false),
		"label": null,
		"head_pointer": null,
		"view_camera": null,
		"source_camera": _camera_for(actor),
	}
	members.append(member)
	controllers_by_device[device_id] = controller
	_update_hud_count()
	_rebuild_views()
	members_changed.emit()
	return true

func leave_device(device_id: int) -> void:
	if device_id < 0:
		return
	var index := _member_index(device_id)
	if index < 0:
		return
	var member := members[index]
	_pause_snapshot.erase(device_id)
	_deactivate_controller(member.controller, member.actor)
	var actor := member.actor as CharacterActor
	if is_instance_valid(actor):
		if actor.abilities.ram_crab.ultra_species != "" or actor.has_meta("held_by_crab"):
			actor.abilities.state.end_active_effect()
			actor.abilities.ram_crab.reset()
		actor.call("_release_incoming_grabs")
		actor.is_bot = bool(member.original_is_bot)
	var brain := member.brain as Node
	if is_instance_valid(brain):
		if _is_game_finished():
			brain.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			brain.process_mode = int(member.original_brain_mode)
	if bool(member.camera_created) and is_instance_valid(member.camera_pivot):
		member.camera_pivot.free()
	var controller := member.controller as Node
	if is_instance_valid(controller):
		controller.free()
	controllers_by_device.erase(device_id)
	player_ids.erase(device_id)
	members.remove_at(index)
	_update_hud_count()
	_rebuild_views()
	members_changed.emit()

func finish_players() -> void:
	_finished = true
	_pause_snapshot.clear()
	for member in members:
		_deactivate_controller(member.controller, member.actor)
		if is_instance_valid(member.get("overlay")):
			member.overlay.hide()
		if is_instance_valid(member.get("head_pointer")):
			member.head_pointer.hide()
	if is_instance_valid(_single_layer):
		_single_layer.hide()

func get_hud_rect(actor: CharacterActor) -> Rect2:
	for member in members:
		if member.actor == actor and is_instance_valid(member.get("overlay")):
			return member.overlay.get_global_rect()
	return Rect2()

func pulse_selection(actor: CharacterActor) -> void:
	for member in members:
		if member.actor == actor and is_instance_valid(member.get("overlay")):
			member.overlay.pulse_selection()
			return

func get_local_actors() -> Array[CharacterActor]:
	var result: Array[CharacterActor] = []
	for member in members:
		var actor := member.actor as CharacterActor
		if is_instance_valid(actor):
			result.append(actor)
	return result

func set_member_feedback(actor: CharacterActor, text: String, seconds := 1.2) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	_feedback_by_actor[actor.get_instance_id()] = {"text": text, "remaining": seconds}

func _process(_delta: float) -> void:
	if not _configured:
		return
	var paused := get_tree().paused
	if paused != _paused_last_frame:
		_paused_last_frame = paused
		if paused:
			_suspend_controllers()
		else:
			_resume_controllers()
	_sync_view_cameras()
	if members.size() == 1:
		_update_single_pointer()
	_update_member_labels()
	for actor_id in _feedback_by_actor.keys():
		var entry: Dictionary = _feedback_by_actor[actor_id]
		entry["remaining"] = maxf(0.0, float(entry.get("remaining", 0.0)) - _delta)
		if entry["remaining"] <= 0.0:
			_feedback_by_actor.erase(actor_id)
		else:
			_feedback_by_actor[actor_id] = entry

func _unhandled_input(event: InputEvent) -> void:
	if not _configured or _is_blocked() or not _focused:
		return
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed:
		if not get_tree().has_meta(Flow.ACTIVE):
			join_device(event.device)
		elif not controllers_by_device.has(event.device) and members.size() < LOCAL_PLAYER_LIMIT and _next_bot_actor() != null:
			_joining_device = event.device
			_prior_mouse_mode = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().paused = true
			_join_form = PlayerIdForm.new()
			# Receive cancel before the pause menu consumes Escape.
			main.add_child(_join_form)
			_join_form.setup(members.size() + 1, 1, "确认 ID 并加入")
			_join_form.confirmed.connect(_finish_join)
			_join_form.cancelled.connect(_finish_join)
		get_viewport().set_input_as_handled()

func _finish_join(ids: Array[String] = []) -> void:
	_join_form.queue_free()
	_join_form = null
	Input.mouse_mode = _prior_mouse_mode
	get_tree().paused = false
	if not ids.is_empty() and join_device(_joining_device):
		player_ids[_joining_device] = ids[0]
	_joining_device = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		_suspend_controllers()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true
		_resume_controllers()

func _on_joy_connection_changed(device_id: int, connected: bool) -> void:
	if not connected:
		if device_id == _joining_device:
			_finish_join()
		leave_device(device_id)

func _suspend_controllers() -> void:
	if _pause_snapshot.is_empty():
		for member in members:
			_pause_snapshot[member.device_id] = bool(member.controller.input_active)
	for member in members:
		_deactivate_controller(member.controller, member.actor)

func _resume_controllers() -> void:
	if get_tree().paused or not _focused or _is_game_finished():
		return
	for member in members:
		if bool(_pause_snapshot.get(member.device_id, false)):
			_reactivate_controller(member.controller)
	_pause_snapshot.clear()

func _reactivate_controller(controller: Node) -> void:
	if not is_instance_valid(controller):
		return
	controller.call("reactivate_input")

func _deactivate_controller(controller: Node, actor: CharacterActor) -> void:
	if is_instance_valid(controller):
		controller.call("_deactivate_input")
		return
	if not is_instance_valid(actor):
		return
	actor.set_move_direction(Vector3.ZERO)
	actor.set_flight_direction(Vector3.ZERO)
	if actor.has_method("set_jump_held"):
		actor.set_jump_held(false)
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig != null:
		rig.set_raised(false)
		for child in rig.get_children():
			if child.has_method("release"):
				child.release()
	if actor.abilities != null and actor.abilities.get("head_abilities") != null:
		actor.abilities.get("head_abilities").release_carry()

func _is_blocked() -> bool:
	return get_tree().paused or _finished or not _focused or _is_game_finished()

func _is_game_finished() -> bool:
	if _finished or not is_instance_valid(main):
		return _finished
	var match_controller := main.get_node_or_null("MatchController")
	return match_controller != null and bool(match_controller.get("_finished"))

func _next_bot_actor() -> CharacterActor:
	for actor_name in BOT_JOIN_ORDER:
		var actor := main.get_node_or_null(actor_name) as CharacterActor
		if actor != null and actor.is_bot and not _is_local_actor(actor):
			return actor
	return null

func _is_local_actor(actor: CharacterActor) -> bool:
	for member in members:
		if member.actor == actor:
			return true
	return false

func _brain_for(actor: CharacterActor) -> Node:
	for brain in get_tree().get_nodes_in_group("bot_brains"):
		if brain.get("actor") == actor:
			return brain
	return null

func _member_index(device_id: int) -> int:
	for index in range(members.size()):
		if members[index].device_id == device_id:
			return index
	return -1

func _ensure_camera_rig(actor: CharacterActor) -> Node3D:
	var pivot := actor.get_node_or_null("CameraPivot") as Node3D
	if pivot != null:
		return pivot
	pivot = Node3D.new()
	pivot.name = "CameraPivot"
	pivot.position = Vector3(0.0, 1.2, 0.0)
	var arm := SpringArm3D.new()
	arm.name = "CameraSpringArm"
	arm.position = Vector3(0.0, 1.7, 0.0)
	arm.spring_length = 5.5
	arm.margin = 0.15
	arm.collision_mask = 1
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.rotation = Vector3(-0.12, 0.0, 0.0)
	camera.current = false
	arm.add_child(camera)
	pivot.add_child(arm)
	pivot.set_meta("local_players_created", true)
	actor.add_child(pivot)
	return pivot

func _camera_for(actor: CharacterActor) -> Camera3D:
	if not is_instance_valid(actor):
		return null
	return actor.get_node_or_null("CameraPivot/CameraSpringArm/Camera3D") as Camera3D

func _rebuild_views() -> void:
	_clear_split()
	if members.size() <= 1:
		if is_instance_valid(_keyboard_camera):
			_keyboard_camera.make_current()
		_build_single_pointer()
		return
	if is_instance_valid(_keyboard_camera):
		_keyboard_camera.current = false
	_split_layer = CanvasLayer.new()
	_split_layer.name = "LocalPlayerViews"
	_split_layer.layer = 0
	add_child(_split_layer)
	_view_root = Control.new()
	_view_root.name = "ViewportGrid"
	_view_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fit_grid()
	get_viewport().size_changed.connect(_fit_grid)
	_view_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_split_layer.add_child(_view_root)
	var background := ColorRect.new()
	background.name = "SplitBackground"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color("111820")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view_root.add_child(background)
	var bounds := get_viewport().get_visible_rect().size
	for index in range(members.size()):
		var member := members[index]
		var cell := Control.new()
		cell.name = "LocalView_%d" % member.device_id
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_cell_layout(cell, index, members.size())
		_view_root.add_child(cell)
		var container := SubViewportContainer.new()
		container.name = "SharedWorldView"
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		container.stretch = true
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(container)
		var viewport := SubViewport.new()
		viewport.name = "SharedWorldViewport"
		viewport.screen_space_aa = get_viewport().screen_space_aa
		var cell_width := 0.5
		var cell_height := 1.0 if members.size() == 2 else 0.5
		viewport.size = Vector2i(maxi(1, int(bounds.x * cell_width)), maxi(1, int((bounds.y - _view_root.offset_top) * cell_height)))
		viewport.world_3d = main.get_world_3d()
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.gui_disable_input = true
		container.add_child(viewport)
		var view_camera := Camera3D.new()
		view_camera.name = "LocalViewCamera"
		view_camera.top_level = true
		view_camera.current = true
		viewport.add_child(view_camera)
		var label := Label.new()
		label.name = "PlayerStatus"
		label.position = Vector2(10.0, 8.0)
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
		label.add_theme_constant_override("shadow_offset_x", 2)
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(label)
		member.overlay = _add_player_overlay(cell, member.controller)
		var coach := ActionCoach.new()
		cell.add_child(coach)
		coach.setup(main, member.controller, true)
		var head_pointer := Label.new()
		head_pointer.name = "HeadPointer"
		head_pointer.add_theme_font_size_override("font_size", 18)
		head_pointer.add_theme_color_override("font_color", Color("f4b63e"))
		head_pointer.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
		head_pointer.add_theme_constant_override("shadow_offset_x", 2)
		head_pointer.add_theme_constant_override("shadow_offset_y", 2)
		head_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head_pointer.visible = false
		cell.add_child(head_pointer)
		member.label = label
		member.head_pointer = head_pointer
		member.view_camera = view_camera
		member.source_camera = _camera_for(member.actor)
		members[index] = member
		_viewports.append(viewport)
	if members.size() == 3:
		var empty_cell := Control.new()
		empty_cell.name = "JoinNextPlayer"
		empty_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_cell_layout(empty_cell, 3, 4)
		_view_root.add_child(empty_cell)
		var empty_background := ColorRect.new()
		empty_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		empty_background.color = Color("18232d")
		empty_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		empty_cell.add_child(empty_background)
		var prompt := Label.new()
		prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		prompt.text = "Start / Joy-Con − 或 + 加入"
		prompt.add_theme_font_size_override("font_size", 22)
		prompt.add_theme_color_override("font_color", Color("b8c7d5"))
		prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		empty_cell.add_child(prompt)
	_update_member_labels()

func _fit_grid() -> void:
	if is_instance_valid(_view_root):
		_view_root.offset_top = ScoreStrip.HEIGHT * TV.scale_for(get_viewport().get_visible_rect().size)

func _add_player_overlay(parent: Node, controller: Node) -> Control:
	var overlay := TVPlayer.new()
	overlay.name = "PlayerOverlay"
	parent.add_child(overlay)
	overlay.setup(main, controller)
	return overlay

func _set_cell_layout(cell: Control, index: int, player_count: int) -> void:
	if player_count == 2:
		cell.anchor_left = float(index) * 0.5
		cell.anchor_right = float(index + 1) * 0.5
		cell.anchor_top = 0.0
		cell.anchor_bottom = 1.0
	else:
		cell.anchor_left = float(index % 2) * 0.5
		cell.anchor_right = float(index % 2 + 1) * 0.5
		cell.anchor_top = float(index / 2) * 0.5
		cell.anchor_bottom = float(index / 2 + 1) * 0.5

func _on_impact(attacker: CharacterActor, target: Node3D, speed: float) -> void:
	if _finished:
		return
	var heavy := speed >= Tuning.KNOCKOFF_IMPACT_THRESHOLD
	var strength := clampf(speed / Tuning.KNOCKOFF_IMPACT_THRESHOLD, 0.4, 1.0)
	var direction := (target.global_position - attacker.global_position).normalized()
	for member in members:
		if member.actor != attacker and member.actor != target:
			continue
		var camera := member.source_camera as Camera3D
		var arm := camera.get_parent() as SpringArm3D
		var striking: bool = member.actor == attacker
		var side := direction.dot(camera.global_basis.x)
		var kick := Vector2(-side, 1.0).normalized() * (0.115 if heavy else 0.065 * strength)
		kick *= 1.0 if striking else -1.0
		kick *= clampf(camera.position.z / arm.spring_length, 0.45, 1.0)
		# Offset only the projection. Keep the spring arm, aim and input unchanged.
		if member.has("recoil"):
			member.recoil.kill()
		var offset := func(amount: float):
			camera.h_offset = kick.x * amount
			camera.v_offset = kick.y * amount
		offset.call(1.0)
		var recoil := camera.create_tween()
		member.recoil = recoil
		recoil.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		recoil.tween_method(offset, 1.0, -0.28, 0.066 if heavy else 0.045).set_delay(0.024)
		recoil.tween_method(offset, -0.28, 0.0, 0.09 if heavy else 0.065)
		if member.device_id >= 0 and Input.get_connected_joypads().has(member.device_id):
			var thud := (0.40 if striking else 0.55) if heavy else 0.12 * strength
			Input.start_joy_vibration(member.device_id, 0.48 if heavy else 0.28 * strength, thud, 0.10 if heavy else 0.055)

func _sync_view_cameras() -> void:
	for member in members:
		var source := member.source_camera as Camera3D
		var view := member.view_camera as Camera3D
		if not is_instance_valid(source) or not is_instance_valid(view):
			continue
		view.global_transform = source.global_transform
		view.projection = source.projection
		view.fov = source.fov
		view.h_offset = source.h_offset
		view.v_offset = source.v_offset
		view.size = source.size
		view.near = source.near
		view.far = source.far
		view.keep_aspect = source.keep_aspect
		view.cull_mask = source.cull_mask
		_update_head_pointer(member, view)

func _update_head_pointer(member: Dictionary, view: Camera3D) -> void:
	var pointer := member.get("head_pointer") as Label
	if not is_instance_valid(pointer) or not is_instance_valid(view):
		return
	var head := main.get_node("KingHead") as HeadSystem
	if _finished or not head.is_visible_in_tree():
		pointer.hide()
		return
	var target := head.global_position
	var viewport := view.get_parent() as SubViewport
	var size := Vector2(viewport.size) if viewport != null else get_viewport().get_visible_rect().size
	var projected := view.unproject_position(target)
	var inside := projected.x >= 0.0 and projected.y >= 0.0 and projected.x <= size.x and projected.y <= size.y and not view.is_position_behind(target)
	if inside:
		pointer.visible = false
		return
	var center := size * 0.5
	var delta := projected - center
	if view.is_position_behind(target):
		delta = -delta
	if delta.length_squared() < 0.01:
		delta = Vector2.UP
	var arrow := "→"
	if absf(delta.x) > absf(delta.y):
		arrow = "→" if delta.x > 0.0 else "←"
	else:
		arrow = "↓" if delta.y > 0.0 else "↑"
	pointer.text = "%s 国王头" % arrow
	var half_label := pointer.get_combined_minimum_size() * 0.5
	var y_margin := 24.0
	if delta.y > 0.0:
		y_margin = minf(size.y * 0.34, 80.0 if members.size() > 1 else 210.0)
	elif members.size() == 1:
		y_margin = minf(size.y * 0.28, 185.0)
	var extent := (center - half_label - Vector2(12, y_margin)).max(Vector2.ONE)
	var edge_scale := minf(extent.x / maxf(absf(delta.x), 0.001), extent.y / maxf(absf(delta.y), 0.001))
	pointer.position = center + delta * edge_scale - half_label
	pointer.visible = true

func _build_single_pointer() -> void:
	if is_instance_valid(_single_layer):
		return
	_single_layer = CanvasLayer.new()
	_single_layer.name = "SinglePlayerHeadPointer"
	_single_layer.layer = 5
	add_child(_single_layer)
	_single_pointer = Label.new()
	_single_pointer.name = "HeadPointer"
	_single_pointer.add_theme_font_size_override("font_size", 24)
	_single_pointer.add_theme_color_override("font_color", Color("f4b63e"))
	_single_pointer.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	_single_pointer.add_theme_constant_override("shadow_offset_x", 2)
	_single_pointer.add_theme_constant_override("shadow_offset_y", 2)
	_single_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_single_layer.add_child(_single_pointer)
	members[0].overlay = _add_player_overlay(_single_layer, members[0].controller)
	var coach := ActionCoach.new()
	_single_layer.add_child(coach)
	coach.setup(main, members[0].controller)

func _update_single_pointer() -> void:
	_build_single_pointer()
	if _single_pointer == null or members.is_empty():
		return
	var camera := members[0].get("source_camera") as Camera3D
	if camera == null:
		_single_pointer.visible = false
		return
	var pseudo_member := {"head_pointer": _single_pointer}
	_update_head_pointer(pseudo_member, camera)

func _update_member_labels() -> void:
	for member in members:
		var label := member.label as Label
		var actor := member.actor as CharacterActor
		if not is_instance_valid(label) or not is_instance_valid(actor):
			continue
		var lines := PackedStringArray()
		if member.controller.pad_profile == "joycon":
			var stick_mode := "视角" if member.controller.joycon_looking else "移动"
			lines.append("Joy-Con · 摇杆" + stick_mode)
		var entry: Dictionary = _feedback_by_actor.get(actor.get_instance_id(), {})
		if not entry.is_empty():
			lines.append(str(entry.text))
		var reward_status := _reward_status_for(member, actor)
		if reward_status != "":
			lines.append(reward_status)
		label.text = "\n".join(lines)
		label.visible = not lines.is_empty() and not _finished

func _reward_status_for(member: Dictionary, actor: CharacterActor) -> String:
	var rewards := main.get_node_or_null("VictoryRewards") if is_instance_valid(main) else null
	if rewards == null or not rewards.has_method("status_for"):
		return ""
	var profile := "keyboard"
	if int(member.get("device_id", -1)) >= 0:
		var controller := member.get("controller") as Node
		profile = str(controller.get("pad_profile")) if controller != null else "pad"
	return str(rewards.status_for(actor, profile))

func _update_hud_count() -> void:
	var hud: Node = main.get_node_or_null("HUD") if is_instance_valid(main) else null
	if hud != null and hud.has_method("set_local_player_count"):
		hud.set_local_player_count(members.size())

func _clear_split() -> void:
	if get_viewport().size_changed.is_connected(_fit_grid):
		get_viewport().size_changed.disconnect(_fit_grid)
	if is_instance_valid(_single_layer):
		_single_layer.free()
	_single_layer = null
	_single_pointer = null
	for member in members:
		member.label = null
		member.view_camera = null
		member.overlay = null
	if is_instance_valid(_split_layer):
		_split_layer.free()
	_split_layer = null
	_view_root = null
	_viewports.clear()

func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	for member in members:
		var actor := member.actor as CharacterActor
		var controller := member.controller as Node
		_deactivate_controller(controller, actor)
		if int(member.device_id) < 0:
			continue
		if is_instance_valid(actor):
			actor.is_bot = bool(member.original_is_bot)
		var brain := member.brain as Node
		if is_instance_valid(brain) and not _is_game_finished():
			brain.process_mode = int(member.original_brain_mode)
		if is_instance_valid(member.camera_pivot) and bool(member.camera_created):
			member.camera_pivot.queue_free()
		if is_instance_valid(controller):
			controller.queue_free()
	controllers_by_device.clear()
	members.clear()
	if is_instance_valid(_keyboard_camera):
		_keyboard_camera.make_current()
