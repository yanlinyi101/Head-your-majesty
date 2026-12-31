extends CanvasLayer

const Bindings := preload("res://scripts/util/control_bindings.gd")
var _session: Node
var _title := Label.new()
var _resume: Button

func setup(session: Node) -> void:
	_session = session
	if session.stream_guest > 0:
		set_process_input(false)
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS
	var veil := ColorRect.new()
	veil.color = Color("121c29df")
	veil.theme = preload("res://assets/ui/playtest_theme.tres")
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	veil.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	center.add_child(stack)
	stack.add_theme_constant_override("separation", 12)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 23)
	stack.add_child(_title)
	_resume = _button(stack, "继续比赛", _close)
	_button(stack, "解散房间并退出" if session.hosting else "离开房间", session.leave)
	session.changed.connect(_update)
	_update()

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(170, 44)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _update() -> void:
	if _session.phase == _session.Phase.LOADING:
		_title.text = "正在等待其他玩家加载…"
		_resume.hide()
		get_parent().local_players.set_input_blocked(true)
	elif _session.phase == _session.Phase.RESULT:
		hide()
	elif _session.phase == _session.Phase.PLAYING and not _resume.visible:
		_resume.show()
		_close()

func _input(event: InputEvent) -> void:
	if _session.phase != _session.Phase.PLAYING:
		return
	if _session.spectating and not visible and event is InputEventKey and event.pressed and event.keycode >= KEY_1 and event.keycode <= KEY_4:
		get_parent().local_players.watch(event.keycode - KEY_1)
		get_viewport().set_input_as_handled()
		return
	var toggle: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		toggle = _session.device == event.device and Bindings.profile_for(event.device) == "pad"
	if toggle or (visible and event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		if visible:
			_close()
		else:
			_title.text = "联机比赛仍在进行"
			get_parent().local_players.set_input_blocked(true)
			get_parent().get_node("PartPicks/PickPanel").hide()
			show()
			_resume.grab_focus()

func _close() -> void:
	hide()
	get_parent().local_players.set_input_blocked(false)
	get_parent().get_node("PartPicks/PickPanel").show()

func result_actions(shade: Control, after_show: bool) -> void:
	var row := HBoxContainer.new()
	row.name = "ResultActions"
	row.theme = preload("res://assets/ui/playtest_theme.tres")
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	shade.add_child(row)
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.offset_left = -285
	row.offset_right = 285
	row.offset_top = 112
	row.offset_bottom = 160
	if _session.hosting:
		_button(row, "同房再战", _session.start_round)
		_button(row, "返回房间", _session.return_to_room)
		_button(row, "解散房间", _session.leave)
	else:
		var wait_label := Label.new()
		wait_label.text = "等待房主再战或返回房间"
		row.add_child(wait_label)
		if _session.stream_guest == 0:
			_button(row, "离开房间", _session.leave)
		else:
			return
	if after_show:
		_enable_result_actions(row)
		return
	# On a draw the buttons are created before the result has faded in.
	for button: Button in row.find_children("*", "Button", false, false):
		button.disabled = true
	row.create_tween().tween_callback(_enable_result_actions.bind(row)).set_delay(1.5)

func _enable_result_actions(row: HBoxContainer) -> void:
	for button: Button in row.find_children("*", "Button", false, false):
		button.disabled = false
	row.get_child(0 if _session.hosting else 1).grab_focus()
