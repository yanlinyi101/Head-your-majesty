extends Control

const Bindings := preload("res://scripts/util/control_bindings.gd")
const TV := preload("res://scripts/ui/tv_graphics.gd")
const PlaytestFlow := preload("res://scripts/game/playtest_flow.gd")
const IDLE_DELAY := 4.0
const SHOW_SECONDS := 3.0
const REPEAT_DELAY := 9.0

var _game: Node
var _actor: CharacterActor
var _controller: Node
var _view: Viewport
var _bubble := PanelContainer.new()
var _key := Label.new()
var _verb := Label.new()
var _tags: Array[Dictionary] = []
var _idle := 0.0
var _shown := 0.0
var _ultra_hint_left := SHOW_SECONDS
var _next_prompt := IDLE_DELAY
var _probe_in := 0.0
var _last_position := Vector3.ZERO
var _last_held: RigidBody3D
var _last_raised := false
var _last_aim := Vector2.ZERO
var _lesson: Label
var _lesson_time := 0.0
var _crowned_seconds := 0.0

func setup(game: Node, controller: Node, split := false) -> void:
	name = "ActionCoach"
	_game = game
	_controller = controller
	_actor = controller.actor
	_view = get_parent().get_node("SharedWorldView/SharedWorldViewport") as Viewport if split else get_viewport()
	_last_position = _actor.global_position
	_last_aim = Vector2(controller._yaw, controller._pitch)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bubble)
	var panel := StyleBoxFlat.new()
	panel.bg_color = TV.LIME
	panel.content_margin_left = 8
	panel.content_margin_right = 14
	panel.content_margin_top = 7
	panel.content_margin_bottom = 7
	panel.shadow_color = TV.INK
	panel.shadow_size = 1
	panel.shadow_offset = Vector2(3, 3)
	_bubble.add_theme_stylebox_override("panel", panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	_bubble.add_child(row)
	var cap := StyleBoxFlat.new()
	cap.bg_color = TV.INK
	cap.set_corner_radius_all(3)
	cap.content_margin_left = 4
	cap.content_margin_right = 4
	_key.custom_minimum_size = Vector2(32, 30)
	_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_key.add_theme_stylebox_override("normal", cap)
	_key.add_theme_font_override("font", TV.font(true))
	_key.add_theme_color_override("font_color", TV.WHITE)
	_key.add_theme_font_size_override("font_size", 23)
	_verb.add_theme_font_override("font", TV.font())
	_verb.add_theme_font_size_override("font_size", 20)
	_verb.add_theme_color_override("font_color", TV.INK)
	row.add_child(_key)
	row.add_child(_verb)
	for shadow in [true, false]:
		var tail := Polygon2D.new()
		tail.polygon = PackedVector2Array([Vector2.ZERO, Vector2(13, 0), Vector2(0, 12)])
		tail.color = TV.INK if shadow else TV.LIME
		_bubble.add_child(tail)
		var offset := Vector2(2, 1) if shadow else Vector2(0, -1)
		_bubble.resized.connect(func(): tail.position = Vector2(_bubble.size.x / 2, _bubble.size.y) + offset)
	_bubble.hide()
	if game.practice_mode and get_tree().has_meta(PlaytestFlow.ACTIVE):
		_lesson_time = 30.0
		_lesson = Label.new()
		_lesson.name = "Lesson"
		_lesson.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lesson.add_theme_font_override("font", TV.font())
		_lesson.add_theme_color_override("font_color", TV.WHITE)
		var strip := StyleBoxFlat.new()
		strip.bg_color = TV.INK
		strip.set_content_margin_all(9)
		_lesson.add_theme_stylebox_override("normal", strip)
		add_child(_lesson)
		_actor.lunge_started.connect(func(actor: CharacterActor):
			if lesson_active() and actor.is_carrier:
				skip_lesson())
	hide()

func lesson_active() -> bool:
	return _lesson_time > 0.0

func skip_lesson() -> void:
	_lesson_time = 0.0
	_lesson.hide()
	_restart_idle()
	hide()

func _update_lesson(delta: float) -> void:
	_lesson_time -= delta
	if not lesson_active():
		skip_lesson()
		return
	var progress := "抓举教学  %d 秒  ·  键鼠或手柄" % ceili(_lesson_time)
	if _actor.is_carrier:
		_crowned_seconds += delta
		progress = "戴冠每秒 +1  ·  练习得分 %d" % int(_crowned_seconds)
	_lesson.text = progress + "     Esc / Start 暂停后可跳过"
	var factor := TV.scale_for(size)
	_lesson.add_theme_font_size_override("font_size", maxi(14, roundi(20 * factor)))
	_lesson.reset_size()
	_lesson.position = Vector2((size.x - _lesson.size.x) / 2, 78 * factor).round()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_actor) or not is_instance_valid(_controller) or get_tree().paused or _game.match_controller._finished or not _controller.input_active:
		_restart_idle()
		hide()
		return
	var camera := _view.get_camera_3d()
	_update_tags(camera)
	if lesson_active():
		_update_lesson(delta)
		if not lesson_active():
			return
	var held: RigidBody3D = _controller._held_head()
	var raised: bool = _actor.get_node("PhysicalRig").raised
	var moved := _actor.global_position.slide(Vector3.UP).distance_squared_to(_last_position.slide(Vector3.UP))
	var aim := Vector2(_controller._yaw, _controller._pitch)
	var looking := aim.distance_squared_to(_last_aim) > 0.0004
	if looking:
		_last_aim = aim
	var progressing := looking or (_actor.desired_direction.length_squared() > 0.01 and moved > 0.000001) or held != _last_held or raised != _last_raised
	_last_position = _actor.global_position
	_last_held = held
	_last_raised = raised
	var state: UltraState = _actor.abilities.state
	if state.stored_species.is_empty() or _actor.has_meta(&"ultra_wheel_spinning") or state.crowned:
		_ultra_hint_left = SHOW_SECONDS
	var priority := _priority_hint(held)
	if not _actor.can_act():
		_restart_idle()
	elif not priority.is_empty():
		_idle = 0.0
		_set_hint(priority)
	elif _actor.has_meta(&"ultra_wheel_spinning"):
		_restart_idle()
	else:
		if state.stored_species != "" and state.active_species == "" and not state.crowned and _ultra_hint_left > 0.0:
			_ultra_hint_left -= delta
			if _ultra_hint_left > 0.0:
				_set_hint(["ultra", TV.ultra_effect(_actor, state.stored_species)])
			else:
				_restart_idle()
		elif state.active_species == "cat":
			_set_hint(_sprint_hint())
		elif state.active_species == "frog" and _actor.abilities.frog.tongue_uses_remaining > 0 and _actor.abilities.frog._free_hand() != null:
			_set_hint(["talon_grab", "拉头×%d" % _actor.abilities.frog.tongue_uses_remaining])
		elif (state.active_species == "eagle" and not state.eagle_grab_chance_used and _game.match_controller.match_mode == "crown"
				and not _actor._both_hands_occupied() and not is_instance_valid(_actor.abilities.head_abilities.held_head)
				and _actor.abilities.head_abilities._can_ultra_target(_game.king_head)):
			_set_hint(["talon_grab", "抓冠"])
		elif progressing or not _actor.is_on_floor() or state.active_species != "":
			_restart_idle()
		else:
			_update_idle_hint(delta)
	if _bubble.visible:
		# The first practice crown sits directly above the puppet in the starting camera.
		var point := size * Vector2(0.5, 0.34) if lesson_active() else _head_point(_actor, camera)
		if not point.is_finite() and not priority.is_empty():
			point = size * Vector2(0.5, 0.4)
		if point.is_finite():
			_bubble.scale = Vector2.ONE * maxf(0.67, TV.scale_for(size))
			var pos := point - Vector2(_bubble.size.x / 2.0, _bubble.size.y + 11) * _bubble.scale
			_bubble.position = pos.clamp(Vector2(6, 6), size - _bubble.size * _bubble.scale - Vector2(6, 14)).round()
		else:
			_bubble.hide()
	visible = _bubble.visible or not _tags.is_empty() or lesson_active()

func _priority_hint(held: RigidBody3D) -> PackedStringArray:
	var rules: MatchController = _game.match_controller
	if rules._held_participants.size() > 1 and _actor.participant_id in rules._held_participants:
		for id in rules._held_participants:
			if rules.participant_teams[id] != _actor.team_id:
				return ["contest", "计分暂停，抢下国王头"]
		return ["contest", "计分暂停，一人松手去拦追兵"]
	if held != null:
		return ["lift_arms", "按住举头，抓取别松手"]
	if lesson_active():
		if _actor.is_carrier:
			return ["lunge", "飞扑能抢冠，戴冠飞扑会掉冠"] if _crowned_seconds >= 2.0 and _can_lunge() else []
		var grip := _grab_hint(_game.king_head)
		if not grip.is_empty():
			return [grip[0], "按住抓取，别松手"]
		# At rest the hands hang beside the body. Holding grab extends them forward.
		var offset: Vector3 = _actor.to_local(_game.king_head.global_position)
		if absf(offset.x) < 0.9 and absf(offset.y) < 1.0 and offset.z < 0.0 and offset.z >= -1.4:
			return ["grab_right" if offset.x > 0.1 else "grab_left", "按住抓取，别松手"]
		return _movement_hint(_game.king_head.global_position, "靠近国王头")
	if rules.match_mode == "photo" and _actor.get_node("Loadout").get_part("head") != "":
		var objective: Node3D = _game.round_objective
		var mark: Vector3 = objective._station_position()
		var diff := mark - _actor.global_position
		if absf(diff.x) > objective.FRAME_HALF_SIZE.x or absf(diff.z) > objective.FRAME_HALF_SIZE.y:
			return _movement_hint(mark, "进入黄框")
	return []

func _restart_idle() -> void:
	_idle = 0.0
	_next_prompt = IDLE_DELAY
	_shown = 0.0
	_probe_in = 0.0
	_bubble.hide()

func _update_idle_hint(delta: float) -> void:
	_idle += delta
	if _idle < _next_prompt:
		_bubble.hide()
		return
	if _bubble.visible:
		_shown += delta
		if _shown >= SHOW_SECONDS:
			_bubble.hide()
			_shown = 0.0
			_next_prompt = _idle + REPEAT_DELAY
			return
	_probe_in -= delta
	if _probe_in > 0.0:
		return
	_probe_in = 0.18
	_set_hint(_choose_hint())

func _set_hint(hint: PackedStringArray) -> void:
	if hint.is_empty():
		_bubble.hide()
		return
	var device := int(_controller.device_id)
	var profile := "keyboard" if device < 0 else str(_controller.pad_profile)
	var binding: String
	if hint[0] == "contest":
		binding = "争持"
	elif hint[0] == "look":
		binding = "鼠标" if device < 0 else "右摇杆"
		if profile == "joycon":
			binding = "摇杆" if _controller.joycon_looking else Bindings.display_binding(profile, "camera_mode", device)
	elif device >= 0 and hint[0].begins_with("move_"):
		var direction := str(Bindings.ACTIONS[hint[0]])
		binding = Bindings.display_binding(profile, "camera_mode", device) if _controller.joycon_looking else ("摇杆" if profile == "joycon" else "左摇杆") + direction
	else:
		binding = Bindings.display_binding(profile, hint[0], device)
	if binding == "未绑定":
		_bubble.hide()
		return
	if _key.text != binding or _verb.text != hint[1]:
		_key.text = binding
		_verb.text = hint[1]
		_bubble.reset_size()
	_bubble.show()

func _can_lunge() -> bool:
	return not _actor._both_hands_occupied() and _actor._lunge_cooldown_remaining <= 0.0 and (_actor.is_on_floor() or not _actor._air_lunge_used)

func _sprint_hint() -> PackedStringArray:
	if _game.match_controller.match_mode == "crown" and _game.king_head.state != HeadSystem.State.WORN:
		var grip := _grab_hint(_game.king_head)
		if not grip.is_empty():
			return grip
	return ["lunge", "飞扑"] if _can_lunge() else []

func _grab_hint(target: RigidBody3D) -> PackedStringArray:
	if _actor.global_position.distance_squared_to(target.global_position) < 12.0:
		for hand: HandGrabber in _controller._hands:
			if hand.held_body == null and hand.hooked_surface == null and not hand._blocked_until_release and hand._is_valid_candidate(target):
				return ["grab_" + hand.side, "抓取"]
	return []

func _head_point(target: CharacterActor, camera: Camera3D) -> Vector2:
	if camera == null:
		return Vector2.INF
	var anchor: Vector3 = target.get_node("PhysicalRig").get_crown_position()
	var head: MeshInstance3D = target.get_node("CatVisual").get_head_mesh()
	if head != null and head.is_visible_in_tree():
		var bounds: AABB = head.global_transform * head.get_aabb()
		anchor = Vector3(bounds.get_center().x, bounds.end.y, bounds.get_center().z)
	if not camera.is_position_in_frustum(anchor):
		return Vector2.INF
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, anchor, 1, [target.get_rid()])
	var blocked := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not blocked.is_empty():
		return Vector2.INF
	return camera.unproject_position(anchor) * size / _view.get_visible_rect().size

func _update_tags(camera: Camera3D) -> void:
	var had_tags := not _tags.is_empty()
	_tags.clear()
	for other: CharacterActor in _game.actors:
		var grabbing: bool = other.abilities.state.active_species == "crab" and other.abilities.ram_crab._lift_remaining > 0.0
		if not grabbing and not other.has_meta(&"held_by_crab"):
			continue
		var point := _head_point(other, camera)
		if point.is_finite():
			_tags.append({"point":point, "actor":other, "grabbing":grabbing})
	if had_tags or not _tags.is_empty():
		queue_redraw()

func _draw() -> void:
	var s := TV.scale_for(size)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * s)
	for tag: Dictionary in _tags:
		var other := tag.actor as CharacterActor
		if not is_instance_valid(other):
			continue
		var width := 91.0 if tag.grabbing else 33.0
		var point: Vector2 = tag.point / s - Vector2(0, 4)
		var box := Rect2((point - Vector2(width / 2, 32)).round(), Vector2(width, 27))
		draw_rect(box, TV.INK)
		var seat := Rect2(box.position, Vector2(33, 27))
		draw_rect(seat, TV.TEAL if other.team_id == "teal" else TV.CORAL)
		TV.text(self, seat, "P%d" % TV.seat_number(_game, other), 21, TV.INK, HORIZONTAL_ALIGNMENT_CENTER, true)
		if tag.grabbing:
			TV.text(self, Rect2(box.position + Vector2(33, 0), Vector2(width - 33, 27)), "抓投中", 14, TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		draw_colored_polygon(PackedVector2Array([point, point + Vector2(-5, -6), point + Vector2(5, -6)]), TV.INK)

func _choose_hint() -> PackedStringArray:
	var mode: String = _game.match_controller.match_mode
	var target: Node3D
	var approach := "靠近王冠"
	var can_hit := false
	var worn: String = _actor.get_node("Loadout").get_part("head")
	if mode == "crown":
		var crown: HeadSystem = _game.king_head
		if crown.state == HeadSystem.State.WORN:
			var carrier := crown.carrier_node as CharacterActor
			if carrier == null or carrier == _actor or (carrier.team_id != "" and carrier.team_id == _actor.team_id):
				return []
			target = carrier
			can_hit = true
			approach = "追上戴冠者"
		else:
			target = crown
	elif mode == "bowling":
		var bowling: RoyalBowling = _game.get_node("RoyalBowling")
		for ball in bowling.get_heads():
			if not bowling.is_ball_held(ball) and (target == null or _actor.global_position.distance_squared_to(ball.global_position) < _actor.global_position.distance_squared_to(target.global_position)):
				target = ball
		can_hit = true
		approach = "靠近头球"
	else:
		var objective: Node3D = _game.round_objective
		var wanted := str(objective.requested_species) if mode == "delivery" else ""
		if worn != "" and mode == "photo":
			return []
		if worn != "" and worn == wanted:
			return _movement_hint(objective.global_position, "前往黄圈")
		target = objective.spawner.nearest_loose_head(_actor.global_position, wanted)
		approach = "靠近动物头"
	if target == null:
		return []
	var offset := target.global_position - _actor.global_position
	if can_hit and offset.length() <= 5.0 and absf(offset.y) < 2.0:
		var forward := -_actor.global_basis.z
		if forward.dot(offset.slide(Vector3.UP).normalized()) > 0.6 and _can_lunge():
			return ["lunge", "飞扑"]
		return ["look", "瞄准"] if forward.dot(offset.slide(Vector3.UP).normalized()) <= 0.6 else []
	if not can_hit and target is RigidBody3D:
		var grip := _grab_hint(target)
		if not grip.is_empty():
			return grip
	return _movement_hint(target.global_position, approach)

func _movement_hint(destination: Vector3, verb: String) -> PackedStringArray:
	var offset := _actor.global_basis.inverse() * (destination - _actor.global_position).slide(Vector3.UP)
	if offset.length_squared() < 0.36:
		return []
	var action := "move_right" if offset.x > 0.0 else "move_left"
	if absf(offset.z) >= absf(offset.x):
		action = "move_back" if offset.z > 0.0 else "move_forward"
	return [action, verb]
