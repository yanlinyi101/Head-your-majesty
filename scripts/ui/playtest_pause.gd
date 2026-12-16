extends CanvasLayer

const Flow := preload("res://scripts/game/playtest_flow.gd")
const Bindings := preload("res://scripts/util/control_bindings.gd")
var _resume: Button
var _settings: CanvasLayer
var _mouse_mode: Input.MouseMode
var _skip: Button

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings = get_parent().get_node("ControlSettings")
	_settings.layer = layer + 1
	var veil := ColorRect.new()
	veil.color = Color("121c29e8")
	veil.theme = preload("res://assets/ui/playtest_theme.tres")
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	veil.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	center.add_child(list)
	var title := Label.new()
	title.text = "比赛暂停" if get_parent().team_mode else "练习暂停"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	list.add_child(title)
	_resume = _button(list, "继续", _close)
	if get_parent().practice_mode:
		var coach := get_parent().get_node("HUD/Root/ActionCoach")
		_skip = _button(list, "跳过教学", coach.skip_lesson)
		_skip.name = "SkipLesson"
		_skip.pressed.connect(_close)
		visibility_changed.connect(func(): _skip.visible = coach.lesson_active())
	_button(list, "按键设置", _settings.open_panel.bind(true))
	_button(list, "返回主菜单", _return_home)
	hide()

func _button(list: VBoxContainer, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(260, 42)
	button.pressed.connect(action)
	list.add_child(button)
	return button

func _input(event: InputEvent) -> void:
	if _settings.is_open():
		return
	if event is InputEventKey and event.keycode >= KEY_F2 and event.keycode <= KEY_F8:
		get_viewport().set_input_as_handled()
		return
	if visible and event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
		return
	var pause: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		var local: Node = get_parent().local_players
		pause = Bindings.profile_for(event.device) == "pad" and (local == null or local.controllers_by_device.has(event.device))
	if not pause or get_parent().match_controller._finished:
		return
	if visible:
		_close()
	elif not get_tree().paused:
		_mouse_mode = Input.mouse_mode
		get_tree().paused = true
		Bindings.release_keyboard()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		show()
		_resume.grab_focus()
	get_viewport().set_input_as_handled()

func _close() -> void:
	hide()
	get_tree().paused = false
	Bindings.release_keyboard()
	Input.mouse_mode = _mouse_mode

func _return_home() -> void:
	get_parent()._request_play_mode(Flow.MENU)
