extends CanvasLayer

const Flow := preload("res://scripts/game/playtest_flow.gd")
const FEEDBACK_DIR := "user://playtest-feedback"
var _note := TextEdit.new()
var _status := Label.new()

func _ready() -> void:
	var dialog := Window.new()
	dialog.title = "试玩反馈"
	dialog.size = Vector2i(490, 310)
	dialog.transient = true
	dialog.exclusive = true
	dialog.visible = false
	add_child(dialog)
	dialog.close_requested.connect(queue_free)
	dialog.window_input.connect(func(event: InputEvent):
		if event.is_action_pressed("ui_cancel"):
			dialog.set_input_as_handled()
			queue_free())
	var content := VBoxContainer.new()
	dialog.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 18
	content.offset_right = -18
	content.offset_top = 16
	content.offset_bottom = -16
	content.add_theme_constant_override("separation", 10)
	var prompt := Label.new()
	prompt.text = "哪一场最想再玩？在哪里卡住了？"
	content.add_child(prompt)
	_note.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_note.placeholder_text = "写下场景、使用的设备，以及发生了什么……"
	_note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_note)
	_status.text = "反馈保存在本机，可发给邀请你试玩的人。"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_status)
	var buttons := HBoxContainer.new()
	content.add_child(buttons)
	for caption in ["保存反馈", "打开文件夹", "返回"]:
		var button := Button.new()
		button.text = caption
		buttons.add_child(button)
		match caption:
			"保存反馈": button.pressed.connect(_save)
			"打开文件夹": button.pressed.connect(_open_folder)
			"返回": button.pressed.connect(queue_free)
	dialog.popup_centered()
	_note.grab_focus()

func _save() -> void:
	var message := _note.text.strip_edges()
	if message.is_empty():
		_status.text = "先写下一条体验，再保存。"
		return
	if DirAccess.make_dir_recursive_absolute(FEEDBACK_DIR) == OK:
		var path := FEEDBACK_DIR.path_join("feedback-%d-%d.txt" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()])
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_line("Heads Off Party · %s\n%s" % [Flow.build_id(), message])
			file.flush()
			if file.get_error() == OK:
				_note.clear()
				_status.text = "已保存。打开文件夹即可将反馈分享给主持人。"
				return
	_status.text = "保存失败，请复制文字发给主持人。"

func _open_folder() -> void:
	var folder := ProjectSettings.globalize_path(FEEDBACK_DIR)
	if DirAccess.make_dir_recursive_absolute(folder) != OK or OS.shell_open(folder) != OK:
		_status.text = folder
