extends CanvasLayer

signal chosen(actor_id: String, index: int)

const TV := preload("res://scripts/ui/tv_graphics.gd")
const TVPlayer := preload("res://scripts/ui/tv_player_overlay.gd")
const ScoreStrip := preload("res://scripts/ui/tv_score_strip.gd")
const PORTRAITS := {
	"cat": preload("res://assets/ui/paper-theater/cat.png"),
	"eagle": preload("res://assets/ui/paper-theater/eagle.png"),
	"ram": preload("res://assets/ui/paper-theater/ram.svg"),
	"crab": preload("res://assets/ui/paper-theater/crab.svg"),
	"frog": preload("res://assets/ui/paper-theater/frog.svg"),
}
const PAIRS := {
	"cat": {"fore": "猫前爪", "hind": "猫后腿"}, "eagle": {"fore": "鹰双翼", "hind": "鹰后爪"},
	"ram": {"fore": "羊前蹄", "hind": "羊后蹄"}, "crab": {"fore": "蟹双钳", "hind": "蟹步足"},
	"frog": {"fore": "蛙前掌", "hind": "蛙后腿"},
}
const ABILITIES := {
	"cat": {"fore": "钩挂加速", "hind": "蹬跳"}, "eagle": {"fore": "滑翔", "hind": "抓头着陆"},
	"ram": {"fore": "扇形横扫", "hind": "向后蹬踢"}, "crab": {"fore": "单侧格挡", "hind": "快速横移"},
	"frog": {"fore": "落地卸力", "hind": "低空跨跳"},
}
const KEY_CHOICES := [KEY_1, KEY_2, KEY_3]
const PAD_CHOICES := [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT]
const JOYCON_CHOICES := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X]
const INK := Color("20334a")
const CREAM := Color("fff3d7")

var _entries: Array = []
var _root := Control.new()
var _joycon_modifier := {}

func _ready() -> void:
	layer = 30
	_root.name = "PartPickRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "SimHei"])
	font.font_weight = 700
	_root.theme = Theme.new()
	_root.theme.default_font = font
	add_child(_root)
	_root.resized.connect(_layout_offers)

func present(entries: Array) -> void:
	_entries = entries.duplicate(true)
	for device in _joycon_modifier.keys():
		if not _entries.any(func(entry): return entry.device_id == device and entry.profile == "joycon"):
			_joycon_modifier.erase(device)
	for child in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	for entry: Dictionary in _entries:
		_add_offer(entry)
	_layout_offers()

func _layout_offers() -> void:
	var strip_height := ScoreStrip.HEIGHT * TV.scale_for(_root.size)
	for index in _entries.size():
		var entry: Dictionary = _entries[index]
		var panel: Control = _root.get_child(index)
		panel.size = Vector2(412, 70)
		if entry.total_players == 1:
			panel.position = Vector2((_root.size.x - panel.size.x) / 2, _root.size.y - 130 - panel.size.y)
			continue
		# Keep the slot badge and the personal Ultra visible on either side.
		var seat := int(entry.player_number) - 1
		var cell := Vector2(_root.size.x / 2, (_root.size.y - strip_height) / (2 if entry.total_players > 2 else 1))
		var scale := TV.scale_for(cell)
		var left := 165 * scale
		var available := cell.x - left - (TVPlayer.PERSONAL_SIZE.x + 56) * scale
		panel.scale = Vector2.ONE * clampf(available / panel.size.x, 0.50, 1.15)
		var x := cell.x * (seat % 2) + left + (available - panel.size.x * panel.scale.x) * 0.5
		var bottom := strip_height + cell.y * (1 if seat < 2 else 2)
		panel.position = Vector2(x, bottom - 26 * scale - panel.size.y * panel.scale.y).round()

func _add_offer(entry: Dictionary) -> void:
	var panel := PanelContainer.new()
	var team := Color("ff937b") if entry.team_id == "coral" else Color("78d9c7")
	var paper := _style(INK, 7, 4)
	paper.border_color = team
	paper.border_width_top = 3
	panel.add_theme_stylebox_override("panel", paper)
	_root.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	panel.add_child(stack)
	var keys := ["1", "2", "3"]
	var heading := "选择肢体"
	if entry.profile == "pad":
		keys = ["←", "↑", "→"]
	elif entry.profile == "joycon":
		keys = ["↓", "→", "←"]
		heading += " · 按住 − / +"
	if entry.remaining > 1:
		heading += " ×%d" % entry.remaining
	stack.add_child(_label(heading, 14, team))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	stack.add_child(row)
	var cards: Array = entry.get("cards", [])
	for i in cards.size():
		_add_card(row, cards[i], keys[i])
	# All elements pass pointer events through to the match HUD.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in panel.find_children("*", "Control", true, false):
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _add_card(row: HBoxContainer, card: Dictionary, key: String) -> void:
	var card_panel := PanelContainer.new()
	card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_panel.add_theme_stylebox_override("panel", _style(CREAM, 5, 2))
	row.add_child(card_panel)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	card_panel.add_child(line)
	var portrait := TextureRect.new()
	portrait.texture = PORTRAITS[card.species]
	portrait.custom_minimum_size = Vector2(24, 24)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	line.add_child(portrait)
	var labels := VBoxContainer.new()
	labels.add_theme_constant_override("separation", -3)
	line.add_child(labels)
	var title: String = PAIRS[card.species][card.limbs]
	var effect: String = ABILITIES[card.species][card.limbs]
	if card.get("current", false):
		effect += " · 已装"
	labels.add_child(_label("%s　%s" % [key, title], 15, INK))
	labels.add_child(_label(effect, 13, Color("47596b")))

func _style(color: Color, horizontal: int, vertical: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(5)
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	return style

func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and not event.pressed and event.button_index in [JOY_BUTTON_START, JOY_BUTTON_BACK]:
		_joycon_modifier.erase(event.device)
	if not visible or get_tree().paused:
		return
	for entry: Dictionary in _entries:
		var index := -1
		if entry.device_id < 0 and event is InputEventKey and event.pressed and not event.echo:
			index = KEY_CHOICES.find(event.physical_keycode if event.physical_keycode != 0 else event.keycode)
		elif entry.device_id == event.device and event is InputEventJoypadButton:
			if entry.profile == "joycon":
				if event.button_index in [JOY_BUTTON_START, JOY_BUTTON_BACK]:
					_joycon_modifier[event.device] = event.pressed
					return
				if event.pressed and _joycon_modifier.get(event.device, false):
					index = JOYCON_CHOICES.find(event.button_index)
			elif event.pressed:
				index = PAD_CHOICES.find(event.button_index)
		if index >= 0 and index < entry.cards.size():
			get_viewport().set_input_as_handled()
			chosen.emit(entry.actor_id, index)
			return

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_PAUSED]:
		_joycon_modifier.clear()
