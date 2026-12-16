extends CanvasLayer

@export var actor_path: NodePath

const TV := preload("res://scripts/ui/tv_graphics.gd")
const PickPanel := preload("res://scripts/ui/part_pick_panel.gd")
const ControlBindings := preload("res://scripts/util/control_bindings.gd")
var _part_options := [""] + CharacterLoadout.SPECIES

var _actor: CharacterActor
var _controller: Node
var _paused_by_panel := false
var _tree_was_paused := false
var _controller_was_active := false
var _previous_mouse_mode := Input.MOUSE_MODE_VISIBLE

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 45
	visible = false
	_apply_font()
	if not actor_path.is_empty():
		_actor = get_node_or_null(actor_path) as CharacterActor
	if _actor == null:
		_actor = get_parent().get_node_or_null("Player") as CharacterActor
	for option_node in find_children("*", "OptionButton", true, false):
		var option := option_node as OptionButton
		var slot: String = option.get_meta("slot")
		option.add_theme_font_size_override("font_size", 20)
		option.add_theme_constant_override("icon_max_width", 32)
		option.add_item("无头" if slot == "head" else "木偶")
		for species in CharacterLoadout.SPECIES:
			var icon: Texture2D = TV.PORTRAITS[species] if slot == "head" else PickPanel.pair_icon(species, slot)
			option.add_icon_item(icon, CharacterLoadout.NAMES[species])
			option.get_popup().set_item_icon_max_width(option.item_count - 1, 32)
		option.item_selected.connect(_on_part_selected.bind(slot, option))
	$Root/Panel/Content/CloseButton.pressed.connect(close_panel)
	for button: Button in $Root/Panel/Content/Presets.get_children():
		button.pressed.connect(_set_all_parts.bind(button.get_meta("species")))
	_refresh_options()

func _apply_font() -> void:
	var theme := Theme.new()
	theme.default_font = TV.font()
	theme.default_font_size = 18
	theme.set_color("font_color", "Label", TV.WHITE)
	$Root.theme = theme
	$Root/Panel/Content/Title.add_theme_color_override("font_color", TV.LIME)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = TV.INK
	panel_style.border_width_top = 5
	panel_style.border_color = TV.BLUE
	panel_style.set_content_margin_all(18)
	$Root/Panel.add_theme_stylebox_override("panel", panel_style)
	var dropdown := panel_style.duplicate() as StyleBoxFlat
	dropdown.set_border_width_all(2)
	dropdown.set_content_margin_all(5)
	theme.set_stylebox("panel", "PopupMenu", dropdown)
	var selected := StyleBoxFlat.new()
	selected.bg_color = TV.BLUE
	theme.set_stylebox("hover", "PopupMenu", selected)
	theme.set_color("font_color", "PopupMenu", TV.WHITE)
	var shade := $Root/Shade as ColorRect
	shade.color = Color(TV.INK, 0.56)
	for button_node in find_children("*", "Button", true, false):
		var button := button_node as Button
		if button is OptionButton:
			continue
		var normal := StyleBoxFlat.new()
		normal.bg_color = TV.BLUE if button.has_meta("species") else TV.LIME
		if button.has_meta("species"):
			button.icon = TV.PORTRAITS[button.get_meta("species")]
			button.add_theme_constant_override("icon_max_width", 36)
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		normal.set_content_margin_all(8)
		button.add_theme_stylebox_override("normal", normal)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = normal.bg_color.lightened(0.12)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_color_override("font_color", TV.WHITE if button.has_meta("species") else TV.INK)
		button.add_theme_color_override("font_hover_color", button.get_theme_color("font_color"))
	for option_node in find_children("*", "OptionButton", true, false):
		var option := option_node as OptionButton
		var normal := StyleBoxFlat.new()
		normal.bg_color = TV.WHITE
		normal.border_width_left = 5
		normal.border_color = {"head": TV.BLUE, "fore": TV.CORAL, "hind": TV.TEAL}[option.get_meta("slot")]
		normal.set_content_margin_all(6)
		normal.content_margin_left = 13
		option.add_theme_stylebox_override("normal", normal)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = TV.LIME
		option.add_theme_stylebox_override("hover", hover)
		option.add_theme_color_override("font_color", TV.INK)
		option.add_theme_color_override("font_hover_color", TV.INK)

func bind_actor(actor: CharacterActor) -> void:
	_actor = actor
	_refresh_options()

func open_panel() -> void:
	if visible:
		return
	if _actor == null:
		_actor = get_parent().get_node_or_null("Player") as CharacterActor
	if _actor == null:
		return
	if not bool(_actor.get("_gameplay_enabled")):
		return
	for candidate in get_tree().get_nodes_in_group("player_controller"):
		if candidate.get("actor") == _actor:
			_controller = candidate
			break
	_controller_was_active = _controller != null and bool(_controller.get("input_active"))
	_previous_mouse_mode = Input.mouse_mode
	if _controller != null and _controller.has_method("_deactivate_input"):
		_controller.call("_deactivate_input")
	else:
		for action in ["move_forward", "move_back", "move_left", "move_right", "grab_left", "grab_right", "lift_arms", "jump", "lunge"]:
			Input.action_release(action)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tree_was_paused = get_tree().paused
	if not _tree_was_paused:
		get_tree().paused = true
		_paused_by_panel = true
	visible = true
	_refresh_options()

func close_panel() -> void:
	if not visible:
		return
	visible = false
	if _paused_by_panel:
		get_tree().paused = _tree_was_paused
		_paused_by_panel = false
	if _controller != null and _controller_was_active:
		_controller.set("input_active", true)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = _previous_mouse_mode
	_controller = null

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		if visible:
			close_panel()
		else:
			open_panel()
		get_viewport().set_input_as_handled()

func _on_part_selected(index: int, slot: String, option: OptionButton) -> void:
	if _actor == null or option.is_item_disabled(index) or (slot == "head" and not _can_set_head(_part_options[index])):
		_refresh_options()
		return
	var loadout := _actor.get_node("Loadout") as CharacterLoadout
	if slot == "head":
		loadout.set_part(slot, _part_options[index])
	else:
		loadout.equip_limb_pair(slot, _part_options[index])
	_refresh_options()

func _can_set_head(species: String) -> bool:
	if _actor.is_carrier:
		return false
	if species == "" or _actor.get_node("Loadout").get_part("head") != "":
		return true
	var spawner := get_parent().get_node_or_null("AnimalHeadSpawner")
	return spawner == null or spawner.count_animal_heads() < spawner.MAX_HEADS

func _set_all_parts(species: String) -> void:
	if _actor == null:
		return
	var loadout := _actor.get_node("Loadout") as CharacterLoadout
	if _can_set_head(species):
		loadout.set_part("head", species)
	for pair in ["fore", "hind"]:
		loadout.equip_limb_pair(pair, species)
	_refresh_options()

func _refresh_options() -> void:
	if not is_node_ready() or _actor == null:
		return
	var loadout := _actor.get_node("Loadout") as CharacterLoadout
	for option_node in find_children("*", "OptionButton", true, false):
		var option := option_node as OptionButton
		var slot: String = option.get_meta("slot")
		option.disabled = slot == "head" and _actor.is_carrier
		var species := loadout.get_part(slot if slot == "head" else slot + "_left")
		if slot == "head":
			for index in _part_options.size():
				option.set_item_disabled(index, not _can_set_head(_part_options[index]))
			option.tooltip_text = "已佩戴国王头" if _actor.is_carrier else "场上已有 8 颗动物头，可捡起佩戴" if option.is_item_disabled(1) else ""
		option.select(_part_options.find(species))
	var front := ControlBindings.display_binding("keyboard", "fore_skill")
	var back := ControlBindings.display_binding("keyboard", "talon_grab")
	var jump := ControlBindings.display_binding("keyboard", "jump")
	var fore_hints := {"cat": "按住对应抓取键钩住地形", "eagle": "空中按住 %s 滑翔" % jump, "ram": "%s 向前横扫" % front, "crab": "%s 举左钳，按住向右移动时举右钳" % front, "frog": "落地前按 %s 撑地" % front}
	var hind_hints := {"cat": "%s 蹬地或蹬墙" % jump, "eagle": "飞行中按对应抓取键出爪", "ram": "%s 向后踹" % back, "crab": "点按左、右移动横移", "frog": "%s 向前跨跳" % jump}
	$Root/Panel/Content/SkillHint.text = "%s　·　%s" % [fore_hints.get(loadout.get_part("fore_left"), "木偶前肢可抓取"), hind_hints.get(loadout.get_part("hind_left"), "木偶后肢可跳跃")]
