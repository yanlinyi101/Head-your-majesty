extends CanvasLayer

@export var actor_path: NodePath

const NAVY := Color("18324b")
const CREAM := Color("fff3d7")
const CORAL := Color("ff8066")
const TEAL := Color("55c6b2")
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
		option.add_item("无头" if slot == "head" else "木偶")
		for species in CharacterLoadout.SPECIES:
			option.add_item(CharacterLoadout.NAMES[species])
		option.item_selected.connect(_on_part_selected.bind(slot, option))
	$Root/Panel/Content/CloseButton.pressed.connect(close_panel)
	for button: Button in $Root/Panel/Content/Presets.get_children():
		button.pressed.connect(_set_all_parts.bind(button.get_meta("species")))
	_refresh_options()

func _apply_font() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	font.font_weight = 700
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 18
	theme.set_color("font_color", "Label", NAVY)
	theme.set_color("font_color", "Button", NAVY)
	theme.set_color("font_color", "OptionButton", NAVY)
	$Root.theme = theme
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = CREAM
	panel_style.set_corner_radius_all(18)
	panel_style.set_content_margin_all(18)
	$Root/Panel.add_theme_stylebox_override("panel", panel_style)
	var shade := $Root/Shade as ColorRect
	shade.color = Color(NAVY, 0.56)
	for button_node in find_children("*", "Button", true, false):
		var button := button_node as Button
		var background := CORAL if button.name == "CatPresetButton" else TEAL if button.name == "EaglePresetButton" else NAVY
		var normal := StyleBoxFlat.new()
		normal.bg_color = background
		normal.set_corner_radius_all(10)
		normal.set_content_margin_all(8)
		button.add_theme_stylebox_override("normal", normal)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = background.lightened(0.12)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_color_override("font_color", CREAM if background == NAVY else NAVY)
	for option_node in find_children("*", "OptionButton", true, false):
		var option := option_node as OptionButton
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color.WHITE
		normal.set_corner_radius_all(8)
		normal.set_content_margin_all(6)
		option.add_theme_stylebox_override("normal", normal)
		option.add_theme_color_override("font_color", NAVY)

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
