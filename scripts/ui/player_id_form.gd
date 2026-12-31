extends CanvasLayer

signal confirmed(ids: Array[String])
signal cancelled

const Flow := preload("res://scripts/game/playtest_flow.gd")
const TV := preload("res://scripts/ui/tv_graphics.gd")
var fields: Array[LineEdit] = []
var _confirm: Button
var _hint: Label

func setup(first_seat: int, count: int, action: String) -> void:
	name = "PlayerIdForm"
	layer = 75
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color("0b1321d4")
	shade.theme = preload("res://assets/ui/playtest_theme.tres")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("182334")
	style.set_content_margin_all(28)
	style.border_width_top = 5
	style.border_color = Color("f7c772")
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	panel.add_child(list)
	var title := Label.new()
	title.text = "玩家 ID"
	title.add_theme_font_override("font", TV.font())
	title.add_theme_font_size_override("font_size", 34)
	list.add_child(title)
	_hint = Label.new()
	list.add_child(_hint)
	for index in count:
		var seat := first_seat + index
		var row := HBoxContainer.new()
		list.add_child(row)
		var tag := Label.new()
		tag.text = "P%d" % seat
		tag.add_theme_font_override("font", TV.font(true))
		tag.add_theme_font_size_override("font_size", 25)
		tag.add_theme_color_override("font_color", style.border_color)
		tag.custom_minimum_size.x = 50
		row.add_child(tag)
		var field := LineEdit.new()
		field.custom_minimum_size = Vector2(285, 46)
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.max_length = Flow.ID_LIMIT
		field.text = "玩家%d" % seat
		field.clear_button_enabled = true
		field.select_all_on_focus = true
		field.add_theme_font_size_override("font_size", 21)
		field.add_theme_stylebox_override("focus", shade.get_theme_stylebox("focus", "Button"))
		row.add_child(field)
		fields.append(field)
		field.text_changed.connect(_validate.unbind(1))
		field.text_submitted.connect(_next.bind(index).unbind(1))
	var buttons := HBoxContainer.new()
	list.add_child(buttons)
	_confirm = Button.new()
	_confirm.text = action
	_confirm.custom_minimum_size = Vector2(228, 44)
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm.pressed.connect(_submit)
	buttons.add_child(_confirm)
	var back := Button.new()
	back.text = "返回"
	back.pressed.connect(cancelled.emit)
	buttons.add_child(back)
	_validate()
	fields[0].grab_focus()
	fields[0].edit()
	fields[0].select_all()

func _validate() -> void:
	_confirm.disabled = fields.any(func(field): return Flow.clean_id(field.text).is_empty())
	_hint.text = "每位玩家都需要填写 ID" if _confirm.disabled else "1–%d 个字符，获选 MVP 时展示" % Flow.ID_LIMIT
	_hint.add_theme_color_override("font_color", TV.CORAL if _confirm.disabled else Color("d4dbeb"))

func _next(index: int) -> void:
	if index + 1 < fields.size():
		fields[index + 1].grab_focus()
		fields[index + 1].edit()
	else:
		_submit()

func _submit() -> void:
	var ids: Array[String] = []
	for field in fields:
		var value := Flow.clean_id(field.text)
		if value.is_empty():
			_validate()
			field.grab_focus()
			return
		ids.append(value)
	confirmed.emit(ids)

func _input(event: InputEvent) -> void:
	if is_queued_for_deletion():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
	elif event is InputEventJoypadButton and event.is_action_pressed("ui_accept") and get_viewport().gui_get_focus_owner() is LineEdit:
		get_viewport().set_input_as_handled()
		_submit()
