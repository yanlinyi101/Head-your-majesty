extends CanvasLayer

signal chosen(actor_id: String, index: int)

const TV := preload("res://scripts/ui/tv_graphics.gd")
const TVPlayer := preload("res://scripts/ui/tv_player_overlay.gd")
const ScoreStrip := preload("res://scripts/ui/tv_score_strip.gd")
const LIMBS := preload("res://assets/ui/telecast/limb-pairs.svg")
const STRIP_SIZE := Vector2(522, 85)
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

var _entries: Array = []
var _root := Control.new()
var _joycon_modifier := {}

func _ready() -> void:
	layer = 30
	_root.name = "PartPickRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		panel.size = STRIP_SIZE
		panel.queue_redraw()
		if entry.total_players == 1:
			# Stay below the player and clear of the shared contextual prompt.
			var scale := TV.scale_for(_root.size)
			panel.scale = Vector2.ONE * minf(scale * 1.18, _root.size.x / panel.size.x)
			panel.position = Vector2((_root.size.x - panel.size.x * panel.scale.x) / 2,
				_root.size.y - 98 * scale - panel.size.y * panel.scale.y).round()
			continue
		# Keep the slot badge and the personal Ultra visible on either side.
		var seat := int(entry.player_number) - 1
		var cell := Vector2(_root.size.x / 2, (_root.size.y - strip_height) / (2 if entry.total_players > 2 else 1))
		var scale := TV.scale_for(cell)
		var left := (TVPlayer.TEAM_BADGE_WIDTH + 41) * scale
		var available := cell.x - left - (TVPlayer.PERSONAL_SIZE.x + 56) * scale
		if available < panel.size.x * 0.48:
			# Small split views have space beside the opposing Ultra at the top.
			var top := strip_height + cell.y * (0 if seat < 2 else 1)
			panel.position = (Vector2(cell.x * (seat % 2), top) + Vector2(18, 18) * scale).round()
			panel.scale = Vector2.ONE * clampf((cell.x - 375 * scale) / panel.size.x, 0.1, 0.58)
			continue
		panel.scale = Vector2.ONE * minf(available / panel.size.x, 1.15)
		var x := cell.x * (seat % 2) + left + (available - panel.size.x * panel.scale.x) * 0.5
		var bottom := strip_height + cell.y * (1 if seat < 2 else 2)
		panel.position = Vector2(x, bottom - 26 * scale - panel.size.y * panel.scale.y).round()

static func pair_icon(species: String, limbs: String) -> AtlasTexture:
	var icon := AtlasTexture.new()
	icon.atlas = LIMBS
	var cell := LIMBS.get_width() / CharacterLoadout.SPECIES.size()
	icon.region = Rect2(CharacterLoadout.SPECIES.find(species) * cell, 0 if limbs == "fore" else cell, cell, cell)
	return icon

func _add_offer(entry: Dictionary) -> void:
	var panel := Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.draw.connect(_draw_offer.bind(panel, entry))
	_root.add_child(panel)

func _draw_offer(panel: Control, entry: Dictionary) -> void:
	var team := TV.CORAL if entry.team_id == "coral" else TV.TEAL
	var keys := ["1", "2", "3"]
	var heading := "选择部件"
	if entry.profile == "pad":
		keys = ["←", "↑", "→"]
	elif entry.profile == "joycon":
		keys = ["↓", "→", "←"]
		heading += " · 按住 − / +"
	if entry.remaining > 1:
		heading += " ×%d" % entry.remaining
	# A short team pennant leaves the middle of the split view clear.
	var width := ceilf(TV.font().get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x) + 24
	panel.draw_colored_polygon([Vector2.ZERO, Vector2(width + 11, 0), Vector2(width, 23), Vector2(0, 23)], TV.INK)
	for i in 2:
		var x := width + 15 + i * 9
		panel.draw_colored_polygon([Vector2(x, 0), Vector2(x + 6, 0), Vector2(x - 5, 23), Vector2(x - 11, 23)], team)
	TV.text(panel, Rect2(10, 0, width, 23), heading, 17, TV.WHITE)
	panel.draw_rect(Rect2(0, 23, panel.size.x, 62), TV.INK)
	panel.draw_rect(Rect2(0, 23, panel.size.x, 3), team)
	for i in entry.cards.size():
		_draw_card(panel, Vector2(4 + i * 173, 28), entry.cards[i], keys[i])

func _draw_card(panel: Control, origin: Vector2, card: Dictionary, key: String) -> void:
	panel.draw_set_transform(origin)
	var equipped := bool(card.get("current", false))
	panel.draw_rect(Rect2(0, 0, 168, 53), TV.LIME if equipped else TV.WHITE)
	panel.draw_colored_polygon([Vector2(0, 0), Vector2(91, 0), Vector2(75, 53), Vector2(0, 53)], Color("c7d5fb"))
	panel.draw_rect(Rect2(0, 0, 32, 53), TV.BLUE)
	panel.draw_texture_rect(pair_icon(card.species, card.limbs), Rect2(31, 0, 53, 53), false)
	if equipped:
		panel.draw_rect(Rect2(0, 34, 32, 19), TV.INK)
	# Render glyphs at the final pixel size instead of stretching a small font.
	var s := panel.scale.x
	var pixels := Transform2D.IDENTITY.scaled(panel.scale)
	panel.draw_set_transform(origin, 0, Vector2.ONE / s)
	var keyboard := key.is_valid_int()
	TV.text(panel, pixels * Rect2(0, 0, 32, 34 if equipped else 53), key, roundi((29 if keyboard else 26) * s), TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER, keyboard)
	if equipped:
		TV.text(panel, pixels * Rect2(0, 34, 32, 19), "已装", roundi(14 * s), TV.LIME, HORIZONTAL_ALIGNMENT_CENTER)
	TV.text(panel, pixels * Rect2(87, 0, 80, 29), PAIRS[card.species][card.limbs], roundi(22 * s), TV.INK, HORIZONTAL_ALIGNMENT_CENTER)
	TV.text(panel, pixels * Rect2(87, 27, 80, 23), ABILITIES[card.species][card.limbs], roundi(17 * s), Color("393f5a"), HORIZONTAL_ALIGNMENT_CENTER)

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
