extends CanvasLayer

const Bindings := preload("res://scripts/util/control_bindings.gd")
const PROFILES := ["keyboard", "pad", "joycon"]
const PAD_NAMES := {
	JOY_BUTTON_A: "下方键", JOY_BUTTON_B: "右方键", JOY_BUTTON_X: "左方键", JOY_BUTTON_Y: "上方键",
	JOY_BUTTON_LEFT_STICK: "左摇杆按下", JOY_BUTTON_RIGHT_STICK: "右摇杆按下",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_PADDLE2: "L / R", JOY_BUTTON_PADDLE4: "ZL / ZR",
	Bindings.LEFT_TRIGGER: "LT", Bindings.RIGHT_TRIGGER: "RT",
}

var _overlay: ColorRect
var _rows: GridContainer
var _profiles: OptionButton
var _devices: Label
var _hint: Label
var _status: Label
var _profile := "keyboard"
var _capture := ""
var _mouse_mode: Input.MouseMode
var _was_paused := false
var _previous_focus: Control
var _active_controllers: Array[Node] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_overlay = ColorRect.new()
	_overlay.theme = preload("res://assets/ui/playtest_theme.tres")
	_overlay.name = "Overlay"
	_overlay.color = Color(0.04, 0.06, 0.09, 0.86)
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	_overlay.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	var center := HBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 520
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("162438")
	panel_style.border_color = Color("38536a")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var padding := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(padding)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	padding.add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	var title := Label.new()
	title.text = "键位设置"
	title.add_theme_font_size_override("font_size", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "返回"
	close.pressed.connect(close_panel)
	header.add_child(close)
	_profiles = OptionButton.new()
	for label in ["键盘与鼠标", "双摇杆手柄", "单只横握 Joy-Con"]:
		_profiles.add_item(label)
	_profiles.item_selected.connect(_select_profile)
	content.add_child(_profiles)
	_devices = Label.new()
	_devices.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_devices)
	_hint = Label.new()
	_hint.add_theme_color_override("font_color", Color("b8cadb"))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	_rows = GridContainer.new()
	_rows.columns = 2
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	var footer := HBoxContainer.new()
	content.add_child(footer)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color("6fdacc"))
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_status)
	var reset := Button.new()
	reset.text = "恢复默认"
	reset.pressed.connect(_restore)
	footer.add_child(reset)
	_overlay.hide()
	Input.joy_connection_changed.connect(_on_connection_changed)

func is_open() -> bool:
	return _overlay.visible

func open_panel(from_pause := false) -> void:
	if _overlay.visible or (get_tree().paused and not from_pause):
		return
	_was_paused = get_tree().paused
	_previous_focus = get_viewport().gui_get_focus_owner()
	_mouse_mode = Input.mouse_mode
	for controller in get_tree().get_nodes_in_group("player_controller"):
		if controller.input_active and controller.process_mode != Node.PROCESS_MODE_DISABLED:
			_active_controllers.append(controller)
			controller._deactivate_input()
	Bindings.release_keyboard()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_overlay.show()
	_status.text = ""
	_refresh()
	_profiles.grab_focus()

func close_panel() -> void:
	if not _overlay.visible:
		return
	_capture = ""
	_overlay.hide()
	Bindings.release_keyboard()
	get_tree().paused = _was_paused
	for controller in _active_controllers:
		if is_instance_valid(controller):
			controller.reactivate_input()
	_active_controllers.clear()
	Input.mouse_mode = _mouse_mode
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			if _overlay.visible:
				close_panel()
			else:
				open_panel()
			get_viewport().set_input_as_handled()
			return
		if _overlay.visible and event.keycode in [KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_ESCAPE]:
			if event.keycode == KEY_ESCAPE:
				if _capture.is_empty():
					close_panel()
				else:
					_capture = ""
					_status.text = "已取消"
			get_viewport().set_input_as_handled()
			return
	if not _overlay.visible:
		return
	var is_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if _capture.is_empty():
		if event.is_action_pressed("ui_cancel") and not _profiles.get_popup().visible:
			close_panel()
			get_viewport().set_input_as_handled()
		return
	if is_pad:
		get_viewport().set_input_as_handled()
	var code: Variant = null
	if _profile == "keyboard":
		if event is InputEventKey and event.pressed and not event.echo:
			code = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
			code = -event.button_index
	elif is_pad and Bindings.profile_for(event.device) == _profile:
		if event is InputEventJoypadButton and event.pressed and event.button_index not in [JOY_BUTTON_START, JOY_BUTTON_GUIDE]:
			code = Bindings.normalized_button(_profile, event.device, event.button_index)
		elif event is InputEventJoypadMotion and event.axis_value > 0.75:
			if event.axis == JOY_AXIS_TRIGGER_LEFT:
				code = Bindings.LEFT_TRIGGER
			elif event.axis == JOY_AXIS_TRIGGER_RIGHT:
				code = Bindings.RIGHT_TRIGGER
	if code == null or (code == 0 and _profile == "keyboard"):
		return
	get_viewport().set_input_as_handled()
	var error := Bindings.bind(_profile, _capture, code)
	_capture = ""
	_status.text = "已保存" if error == OK else "已应用 · 保存失败"
	_refresh()
	_profiles.grab_focus()

func _select_profile(index: int) -> void:
	_profiles.select(index)
	_profile = PROFILES[index]
	_capture = ""
	_status.text = ""
	_refresh()

func _restore() -> void:
	_capture = ""
	var error := Bindings.restore(_profile)
	_status.text = "已恢复默认" if error == OK else "已恢复 · 保存失败"
	_refresh()

func _on_connection_changed(_device: int, _connected: bool) -> void:
	if _overlay.visible:
		_update_devices()

func _update_devices() -> void:
	var names := PackedStringArray()
	for device in Input.get_connected_joypads():
		names.append("%s（%d）" % [Input.get_joy_name(device), device + 1])
	_devices.text = "已连接手柄  " + (" · ".join(names) if not names.is_empty() else "无")

func _refresh() -> void:
	_update_devices()
	match _profile:
		"keyboard": _hint.text = "鼠标控制视角。点击键位后输入新键，Esc 取消。"
		"pad": _hint.text = "左摇杆移动，右摇杆控制视角，Start 加入。键位适用于同类设备。"
		"joycon": _hint.text = "横握摇杆默认移动，按下摇杆切换视角，− / + 加入。键位适用于左右 Joy-Con。"
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for action in Bindings.actions_for(_profile):
		var label := Label.new()
		label.text = Bindings.ACTIONS[action]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rows.add_child(label)
		var button := Button.new()
		button.custom_minimum_size.x = 148
		button.text = _binding_text(action)
		button.pressed.connect(_start_capture.bind(action))
		_rows.add_child(button)

func _start_capture(action: String) -> void:
	_capture = action
	_status.text = "输入新键 · Esc 取消"

func _binding_text(action: String) -> String:
	if _profile == "keyboard":
		var code := Bindings.keyboard_code(action)
		match code:
			0: return "未设置"
			-MOUSE_BUTTON_LEFT: return "鼠标左键"
			-MOUSE_BUTTON_RIGHT: return "鼠标右键"
			-MOUSE_BUTTON_MIDDLE: return "鼠标中键"
		if code < 0:
			return "鼠标键 %d" % -code
		var binding := InputMap.action_get_events(action)[0] as InputEventKey
		if binding.physical_keycode != 0 and DisplayServer.get_name() != "headless":
			code = DisplayServer.keyboard_get_keycode_from_physical(code)
		return OS.get_keycode_string(code)
	var code := Bindings.pad_code(_profile, action)
	if _profile == "joycon":
		match code:
			JOY_BUTTON_LEFT_SHOULDER: return "SL"
			JOY_BUTTON_RIGHT_SHOULDER: return "SR"
			JOY_BUTTON_LEFT_STICK: return "摇杆按下"
	return PAD_NAMES.get(code, "按键 %d" % code)
