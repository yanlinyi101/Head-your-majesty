extends CanvasLayer

const ControlBindings := preload("res://scripts/util/control_bindings.gd")
const ActionCoach := preload("res://scripts/ui/action_coach.gd")
const UltraMeter := preload("res://scripts/ui/ultra_meter.gd")
const MatchController := preload("res://scripts/game/match_controller.gd")
const TV := preload("res://scripts/ui/tv_graphics.gd")
const ScoreStrip := preload("res://scripts/ui/tv_score_strip.gd")
const TVPlayer := preload("res://scripts/ui/tv_player_overlay.gd")

signal reset_requested
signal mode_switch_requested
signal bowling_switch_requested
signal objective_switch_requested(mode: String)

@onready var timer_label: Label = %TimerLabel
@onready var score_label: Label = %ScoreLabel
@onready var opponent_label: Label = %OpponentLabel
@onready var carrier_label: Label = %CarrierLabel
@onready var prompt_label: Label = %PromptLabel
@onready var result_label: Label = %ResultLabel
@onready var result_shade: ColorRect = %ResultShade
@onready var cooldown_bar: ProgressBar = %CooldownBar

const NAVY := Color("18324b")
const CREAM := Color("fff3d7")
const PAPER := Color("f4e4c0")
const CORAL := Color("ff8066")
const TEAL := Color("55c6b2")
const GOLD := Color("f4b63e")
const BADGE_SIZE := Vector2(80.0, 80.0)

var _pickup_hint := false
var _scores := {"player": 0, "bot_1": 0}
var _team_mode := false
var _bowling_mode := false
var _objective_mode := ""
var _objective_status := ""
var _team_names := {"coral": "珊瑚队", "teal": "青绿队"}
var _participant_names := {"player": "你", "bot_1": "对手"}
var _scoring_status := ""
var _local_player_count := 1
var _compact_layout := false
var _practice_mode := false
var ability_card: PanelContainer
var energy_bar: UltraMeter
var energy_value_label: Label
var ability_status_label: Label
var ability_feedback_label: Label
var _ability_portrait: TextureRect
var _left_hand := "空手"
var _right_hand := "空手"
var _raised := false
var _action_text := "站立"
var _both_hands_occupied := false
var _ultra_active := false
var _team_target_score := float(MatchController.TEAM_TARGET_SCORE)
var _team_progress_bars: Dictionary = {}
var _team_ultra_badges: Dictionary = {"coral": [], "teal": []}
var _carrier_id := ""
var _holder_id := ""
var _context_feedback := ""
var _context_feedback_remaining := 0.0
var _context_feedback_kind := ""
var _reward_status := ""
var _reward_card: PanelContainer
var _reward_card_label: Label
var _strip: ScoreStrip
var _personal: TVPlayer

func enable_telecast(game: Node) -> void:
	_strip = ScoreStrip.new()
	_strip.name = "BroadcastScore"
	_strip.stage = "练习场" if _practice_mode else "夺王头决赛"
	if _bowling_mode:
		_strip.stage = "皇家保龄球"
		_strip.bowling = true
	elif _objective_mode != "":
		_strip.stage = "皇家合照" if _objective_mode == "photo" else "断头快递"
	elif not _team_mode and not _practice_mode:
		_strip.stage = "个人抢头"
		_strip.left_name = "玩家"
		_strip.right_name = "对手"
	elif _team_mode:
		_strip.goal = int(_team_target_score)
		_strip.target = "先到 %d" % int(_team_target_score)
	_strip.practice = _practice_mode
	$Root.add_child(_strip)
	$Root.move_child(_strip, 0)
	$Root/TopBar.hide()
	$Root/CrownAccent.hide()
	ability_card.hide()
	var totals: Dictionary = game.match_controller.team_scores if _team_mode else game.match_controller.scores
	_strip.set_scores(totals.get("coral" if _team_mode else "player", 0), totals.get("teal" if _team_mode else "bot_1", 0))
	_strip.set_clock(timer_label.text)
	if _practice_mode:
		_strip.set_status(carrier_label.text)
	if not game.local_multiplayer_enabled:
		_personal = TVPlayer.new()
		_personal.name = "PlayerOverlay"
		$Root.add_child(_personal)
		$Root.move_child(_personal, 1)
		_personal.setup(game, game.get_node("PlayerController"))
	$Root/PromptCard.add_theme_stylebox_override("panel", _telecast_style())
	_reward_card.add_theme_stylebox_override("panel", _telecast_style())
	prompt_label.add_theme_font_override("font", TV.font())
	prompt_label.add_theme_color_override("font_color", TV.WHITE)
	get_viewport().size_changed.connect(_place_telecast_controls)
	_place_telecast_controls()

func _telecast_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = TV.INK
	style.border_color = TV.BLUE
	style.border_width_left = 4
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style

func _place_telecast_controls() -> void:
	var factor := TV.scale_for(get_viewport().get_visible_rect().size)
	var prompt: Control = $Root/PromptCard
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -230 * factor
	prompt.offset_right = 230 * factor
	prompt.offset_top = -79 * factor
	prompt.offset_bottom = -29 * factor
	prompt_label.add_theme_font_size_override("font_size", maxi(12, roundi(16 * factor)))
	# The developer reset control shares the top strip without covering an opponent portrait.
	%ResetButton.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	%ResetButton.offset_left = -110 * factor
	%ResetButton.offset_right = -12 * factor
	%ResetButton.offset_top = 14 * factor
	%ResetButton.offset_bottom = 49 * factor
	%ResetButton.custom_minimum_size = Vector2.ZERO
	%ResetButton.add_theme_stylebox_override("normal", _telecast_style())
	%ResetButton.add_theme_font_size_override("font_size", maxi(12, roundi(15 * factor)))

func pulse_selection(actor: CharacterActor) -> void:
	if is_instance_valid(_personal):
		_personal.pulse_selection()

func _process(delta: float) -> void:
	_sync_reward_status()
	if _context_feedback_remaining <= 0.0:
		return
	_context_feedback_remaining = maxf(0.0, _context_feedback_remaining - delta)
	if _context_feedback_remaining == 0.0:
		_context_feedback = ""
		_context_feedback_kind = ""
		_refresh_prompt()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_theme()
	_add_crown_accent()
	_build_ability_card()
	_build_team_progress_bars()
	_build_reward_card()
	%ResetButton.visible = not get_tree().has_meta(&"public_playtest")
	var game := get_parent()
	var controller := game.get_node_or_null("PlayerController")
	if controller != null and not game.local_multiplayer_enabled:
		var coach := ActionCoach.new()
		$Root.add_child(coach)
		coach.setup(game, controller)
	%ResetButton.pressed.connect(func(): reset_requested.emit())
	_refresh_prompt()

func _add_crown_accent() -> void:
	var crown := TextureRect.new()
	crown.name = "CrownAccent"
	crown.texture = load("res://assets/ui/paper-theater/crown.svg") as Texture2D
	crown.custom_minimum_size = Vector2(16.0, 10.0)
	crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crown.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center_card: Control = $Root
	crown.set_anchors_preset(Control.PRESET_CENTER_TOP)
	crown.offset_left = -8.0
	crown.offset_top = 1.0
	crown.offset_right = 8.0
	crown.offset_bottom = 13.0
	center_card.add_child(crown)

func _paper_style(path: String, fallback: Color, compact := false) -> StyleBox:
	var texture := load(path) as Texture2D
	if texture != null:
		var textured := StyleBoxTexture.new()
		textured.texture = texture
		var slice := 18.0 if compact else 24.0
		textured.texture_margin_left = slice
		textured.texture_margin_top = slice
		textured.texture_margin_right = slice
		textured.texture_margin_bottom = slice
		textured.content_margin_left = 12.0 if compact else 16.0
		textured.content_margin_top = 6.0 if compact else 10.0
		textured.content_margin_right = 12.0 if compact else 16.0
		textured.content_margin_bottom = 6.0 if compact else 10.0
		return textured
	var flat := StyleBoxFlat.new()
	flat.bg_color = fallback
	flat.border_color = PAPER
	flat.set_border_width_all(2)
	flat.set_corner_radius_all(12 if compact else 18)
	flat.set_content_margin_all(6 if compact else 10)
	return flat

func _apply_theme() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	font.font_weight = 700
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 18
	theme.set_color("font_color", "Label", CREAM)
	$Root.theme = theme
	$Root/TopBar.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	$Root/TopBar/Row/PlayerCard.add_theme_stylebox_override("panel", _paper_style("res://assets/ui/paper-theater/panel-coral.svg", CORAL, true))
	_set_center_card_style($Root/TopBar/Row/CenterCard, true)
	$Root/TopBar/Row/OpponentCard.add_theme_stylebox_override("panel", _paper_style("res://assets/ui/paper-theater/panel-teal.svg", TEAL, true))
	$Root/TopBar/Row/CoralBadgePanel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	$Root/TopBar/Row/TealBadgePanel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	$Root/PromptCard.add_theme_stylebox_override("panel", _paper_style("res://assets/ui/paper-theater/panel-navy.svg", NAVY, true))
	$Root/ResultShade/ResultCard.add_theme_stylebox_override("panel", _paper_style("res://assets/ui/paper-theater/panel-navy.svg", NAVY))
	for control in $Root.find_children("*", "Control", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%ResetButton.mouse_filter = Control.MOUSE_FILTER_STOP
	%ResetButton.add_theme_stylebox_override("normal", _button_style(NAVY))
	%ResetButton.add_theme_stylebox_override("hover", _button_style(Color("294e6b")))
	%ResetButton.add_theme_stylebox_override("pressed", _button_style(Color("102338")))
	%ResetButton.add_theme_color_override("font_color", CREAM)
	%ResetButton.add_theme_color_override("font_hover_color", CREAM)
	%ResetButton.add_theme_color_override("font_pressed_color", CREAM)
	$Root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%TimerLabel.add_theme_color_override("font_color", CREAM)
	%TimerLabel.add_theme_font_size_override("font_size", 30)
	%ScoreLabel.add_theme_color_override("font_color", CREAM)
	%ScoreLabel.add_theme_font_size_override("font_size", 18)
	%OpponentLabel.add_theme_color_override("font_color", CREAM)
	%OpponentLabel.add_theme_font_size_override("font_size", 18)
	%CarrierLabel.add_theme_color_override("font_color", PAPER)
	%CarrierLabel.add_theme_font_size_override("font_size", 12)
	%PromptLabel.add_theme_font_size_override("font_size", 16)
	%ResultLabel.add_theme_color_override("font_color", CREAM)
	%ResultLabel.add_theme_font_size_override("font_size", 30)
	%CooldownBar.modulate = CORAL

func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(6)
	return style

func _build_reward_card() -> void:
	_reward_card = PanelContainer.new()
	_reward_card.name = "RewardStatusCard"
	_reward_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_reward_card.anchor_left = 0.0
	_reward_card.anchor_top = 0.5
	_reward_card.anchor_right = 0.0
	_reward_card.anchor_bottom = 0.5
	_reward_card.offset_left = 18.0
	_reward_card.offset_top = 108.0
	_reward_card.offset_right = 250.0
	_reward_card.offset_bottom = 184.0
	_reward_card.add_theme_stylebox_override("panel", _button_style(NAVY))
	_reward_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reward_card.visible = false
	_reward_card_label = Label.new()
	_reward_card_label.name = "RewardStatus"
	_reward_card_label.add_theme_color_override("font_color", CREAM)
	_reward_card_label.add_theme_font_size_override("font_size", 15)
	_reward_card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_reward_card_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reward_card_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reward_card_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reward_card.add_child(_reward_card_label)
	$Root.add_child(_reward_card)

func _refresh_reward_card() -> void:
	if _reward_card == null or _reward_card_label == null:
		return
	_reward_card_label.text = _reward_status
	_reward_card.visible = _reward_status != "" and _local_player_count <= 1

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_F5 and event.pressed and not event.echo:
		reset_requested.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.keycode == KEY_F7 and event.pressed and not event.echo:
		mode_switch_requested.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.keycode == KEY_F4 and event.pressed and not event.echo:
		if not _team_mode or get_tree().paused:
			return
		bowling_switch_requested.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_F2 or event.keycode == KEY_F3):
		if not _team_mode or _practice_mode or get_tree().paused:
			return
		objective_switch_requested.emit("photo" if event.keycode == KEY_F2 else "delivery")
		get_viewport().set_input_as_handled()

func set_time(seconds: float) -> void:
	var whole := maxi(0, int(ceil(seconds)))
	timer_label.text = "%02d:%02d" % [whole / 60, whole % 60]
	if _strip != null:
		_strip.set_clock(timer_label.text)
	timer_label.add_theme_color_override("font_color", CORAL if whole <= 10 else CREAM)

func set_scores(scores: Dictionary) -> void:
	_team_mode = false
	_bowling_mode = false
	_objective_mode = ""
	_set_team_progress_visible(false)
	$Root/TopBar/Row/PlayerCard.visible = not _practice_mode
	$Root/TopBar/Row/OpponentCard.visible = not _practice_mode
	$Root/TopBar/Row/CoralBadgePanel.visible = false
	$Root/TopBar/Row/TealBadgePanel.visible = false
	_scores = {"player": int(scores.get("player", 0)), "bot_1": int(scores.get("bot_1", 0))}
	if _strip != null:
		_strip.set_scores(_scores.player, _scores.bot_1)
	score_label.text = "你\n合法性  %d" % _scores["player"]
	opponent_label.text = "对手\n合法性  %d" % _scores["bot_1"]

func configure_team_display(team_names: Dictionary, participant_names: Dictionary) -> void:
	_team_mode = true
	_bowling_mode = false
	_objective_mode = ""
	_practice_mode = false
	_team_names = team_names.duplicate(true)
	_participant_names = participant_names.duplicate(true)
	$Root/TopBar/Row/PlayerCard.visible = true
	$Root/TopBar/Row/OpponentCard.visible = true
	$Root/TopBar/Row/CoralBadgePanel.visible = true
	$Root/TopBar/Row/TealBadgePanel.visible = true
	_refresh_prompt()

func configure_bowling_display() -> void:
	_bowling_mode = true
	_objective_mode = ""
	_set_team_progress_visible(false)
	_refresh_carrier_label()
	_refresh_prompt()

func configure_objective_display(mode: String) -> void:
	if mode != "photo" and mode != "delivery":
		return
	_objective_mode = mode
	_bowling_mode = false
	_team_mode = true
	_practice_mode = false
	_set_team_progress_visible(false)
	$Root/TopBar/Row/PlayerCard.visible = true
	$Root/TopBar/Row/OpponentCard.visible = true
	_refresh_carrier_label()
	_refresh_prompt()

func set_objective_status(text: String) -> void:
	if _objective_status == text:
		return
	_objective_status = text
	_refresh_prompt()

func set_team_scores(scores: Dictionary, target_score: float = MatchController.TEAM_TARGET_SCORE) -> void:
	if _strip != null:
		_strip.set_scores(scores.get("coral", 0), scores.get("teal", 0))
	_team_mode = true
	_practice_mode = false
	_team_target_score = maxf(1.0, target_score)
	$Root/TopBar/Row/PlayerCard.visible = true
	$Root/TopBar/Row/OpponentCard.visible = true
	$Root/TopBar/Row/CoralBadgePanel.visible = true
	$Root/TopBar/Row/TealBadgePanel.visible = true
	_set_team_progress_visible(not _bowling_mode and _objective_mode.is_empty())
	if _bowling_mode:
		_update_bowling_score_labels(scores)
	elif _objective_mode != "":
		_update_objective_score_labels(scores)
	else:
		score_label.text = "%s\n合法性  %d/%d" % [str(_team_names.get("coral", "珊瑚队")), int(scores.get("coral", 0)), int(_team_target_score)]
		opponent_label.text = "%s\n合法性  %d/%d" % [str(_team_names.get("teal", "青绿队")), int(scores.get("teal", 0)), int(_team_target_score)]
	_update_team_progress("coral", float(scores.get("coral", 0)))
	_update_team_progress("teal", float(scores.get("teal", 0)))
	_refresh_prompt()

func set_practice_mode() -> void:
	_practice_mode = true
	_team_mode = false
	_bowling_mode = false
	$Root/TopBar/Row/PlayerCard.visible = false
	$Root/TopBar/Row/OpponentCard.visible = false
	$Root/TopBar/Row/CoralBadgePanel.visible = false
	$Root/TopBar/Row/TealBadgePanel.visible = false
	_clear_team_badges()
	timer_label.text = "练习场"
	_refresh_carrier_label()
	ability_card.visible = not _compact_layout
	_refresh_prompt()

func set_local_player_count(count: int) -> void:
	_local_player_count = maxi(1, count)
	_refresh_reward_card()
	var compact := _local_player_count > 1
	if _strip != null:
		_compact_layout = compact
		_refresh_public_score()
		_refresh_prompt()
		return
	if compact == _compact_layout:
		return
	_compact_layout = compact
	var top_bar: Control = $Root/TopBar
	var coral_badges: Control = $Root/TopBar/Row/CoralBadgePanel
	var teal_badges: Control = $Root/TopBar/Row/TealBadgePanel
	var player_card: Control = $Root/TopBar/Row/PlayerCard
	var center_card: Control = $Root/TopBar/Row/CenterCard
	var opponent_card: Control = $Root/TopBar/Row/OpponentCard
	var row: HBoxContainer = $Root/TopBar/Row
	var prompt_card: Control = $Root/PromptCard
	var reset_button: Button = %ResetButton
	if compact:
		top_bar.anchor_left = 0.5
		top_bar.anchor_right = 0.5
		top_bar.offset_left = -450.0
		top_bar.offset_top = 4.0
		top_bar.offset_right = 450.0
		top_bar.offset_bottom = 78.0
		_set_outer_style(top_bar)
		_set_card_style(player_card, CORAL, true)
		_set_center_card_style(center_card, true)
		_set_card_style(opponent_card, TEAL, true)
		_set_outer_style(coral_badges)
		_set_outer_style(teal_badges)
		coral_badges.custom_minimum_size = Vector2(166.0, 66.0)
		teal_badges.custom_minimum_size = Vector2(166.0, 66.0)
		player_card.custom_minimum_size = Vector2(160.0, 66.0)
		center_card.custom_minimum_size = Vector2(160.0, 66.0)
		opponent_card.custom_minimum_size = Vector2(160.0, 66.0)
		row.add_theme_constant_override("separation", 5)
		score_label.add_theme_font_size_override("font_size", 18)
		opponent_label.add_theme_font_size_override("font_size", 18)
		timer_label.add_theme_font_size_override("font_size", 30)
		carrier_label.add_theme_font_size_override("font_size", 11)
		prompt_card.anchor_top = 1.0
		prompt_card.anchor_bottom = 1.0
		prompt_card.anchor_left = 0.0
		prompt_card.offset_left = 8.0
		prompt_card.offset_top = -58.0
		prompt_card.offset_right = -112.0
		prompt_card.offset_bottom = -4.0
		_set_card_style(prompt_card, NAVY, true)
		prompt_label.add_theme_font_size_override("font_size", 11)
		cooldown_bar.hide()
		ability_card.hide()
		reset_button.anchor_top = 0.0
		reset_button.anchor_bottom = 0.0
		reset_button.offset_left = -108.0
		reset_button.offset_top = 12.0
		reset_button.offset_right = -8.0
		reset_button.offset_bottom = 40.0
		reset_button.text = "重新开始"
		reset_button.add_theme_font_size_override("font_size", 12)
		reset_button.custom_minimum_size = Vector2(92.0, 26.0)
	else:
		top_bar.anchor_left = 0.5
		top_bar.anchor_right = 0.5
		top_bar.offset_left = -450.0
		top_bar.offset_top = 8.0
		top_bar.offset_right = 450.0
		top_bar.offset_bottom = 84.0
		_set_outer_style(top_bar)
		_set_card_style(player_card, CORAL, true)
		_set_center_card_style(center_card, true)
		_set_card_style(opponent_card, TEAL, true)
		_set_outer_style(coral_badges)
		_set_outer_style(teal_badges)
		coral_badges.custom_minimum_size = Vector2(166.0, 70.0)
		teal_badges.custom_minimum_size = Vector2(166.0, 70.0)
		player_card.custom_minimum_size = Vector2(160.0, 70.0)
		center_card.custom_minimum_size = Vector2(160.0, 70.0)
		opponent_card.custom_minimum_size = Vector2(160.0, 70.0)
		row.add_theme_constant_override("separation", 8)
		score_label.add_theme_font_size_override("font_size", 18)
		opponent_label.add_theme_font_size_override("font_size", 18)
		timer_label.add_theme_font_size_override("font_size", 30)
		carrier_label.add_theme_font_size_override("font_size", 12)
		prompt_card.anchor_top = 1.0
		prompt_card.anchor_bottom = 1.0
		prompt_card.anchor_left = 1.0
		prompt_card.offset_left = -400.0
		prompt_card.offset_top = -80.0
		prompt_card.offset_right = -24.0
		prompt_card.offset_bottom = -28.0
		_set_card_style(prompt_card, NAVY, true)
		prompt_label.add_theme_font_size_override("font_size", 16)
		cooldown_bar.visible = cooldown_bar.value > 0.0
		ability_card.visible = true
		reset_button.anchor_top = 0.0
		reset_button.anchor_bottom = 0.0
		reset_button.offset_left = -108.0
		reset_button.offset_top = 122.0
		reset_button.offset_right = -8.0
		reset_button.offset_bottom = 154.0
		reset_button.text = "重新开始"
		reset_button.remove_theme_font_size_override("font_size")
		reset_button.custom_minimum_size = Vector2.ZERO
	_resize_existing_badges()
	_refresh_prompt()

func _resize_existing_badges() -> void:
	for entries in _team_ultra_badges.values():
		for badge in entries:
			var control: Control = badge.get("control")
			var portrait: TextureRect = badge.get("portrait")
			if not is_instance_valid(control):
				continue
			control.custom_minimum_size = Vector2(80.0, 80.0)
			if is_instance_valid(portrait):
				portrait.custom_minimum_size = Vector2(40.0, 40.0)

func _set_card_style(panel: PanelContainer, color: Color, compact := false) -> void:
	var path := "res://assets/ui/paper-theater/panel-navy.svg"
	if color == CORAL:
		path = "res://assets/ui/paper-theater/panel-coral.svg"
	elif color == TEAL:
		path = "res://assets/ui/paper-theater/panel-teal.svg"
	panel.add_theme_stylebox_override("panel", _paper_style(path, color, compact))

func _set_center_card_style(panel: PanelContainer, compact := false) -> void:
	var style := _paper_style("res://assets/ui/paper-theater/panel-navy.svg", NAVY, compact)
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", style)

func _set_outer_style(panel: PanelContainer) -> void:
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

func set_ability_status(actor: CharacterActor, feedback: String = "") -> void:
	if actor == null or actor.abilities == null or actor.abilities.state == null:
		return
	var state = actor.abilities.state
	ability_status_label.text = energy_bar.update_charge(actor, "keyboard")
	energy_value_label.text = "%d%%" % roundi(energy_bar.value)
	ability_feedback_label.text = feedback
	ability_feedback_label.visible = feedback != "" and not actor.has_meta(&"ultra_wheel_spinning")
	var species: String = state.active_species if state.active_species != "" else state.stored_species
	_ability_portrait.texture = _portrait_texture("" if actor.has_meta(&"ultra_wheel_spinning") else species)

func set_mode_label(label: String) -> void:
	timer_label.text = label

func _build_ability_card() -> void:
	ability_card = PanelContainer.new()
	ability_card.name = "AbilityCard"
	ability_card.unique_name_in_owner = true
	ability_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ability_card.offset_left = 24.0
	ability_card.offset_top = -98.0
	ability_card.offset_right = 358.0
	ability_card.offset_bottom = -24.0
	ability_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Root.add_child(ability_card)
	_set_card_style(ability_card, NAVY)
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_card.add_child(content)
	_ability_portrait = TextureRect.new()
	_ability_portrait.custom_minimum_size = Vector2(58.0, 58.0)
	_ability_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ability_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ability_portrait.texture = _portrait_texture("")
	_ability_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_ability_portrait)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 0)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(stack)
	var energy_row := HBoxContainer.new()
	energy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(energy_row)
	var title := _new_ability_label("Ultra", 16)
	title.text = "大招"
	title.custom_minimum_size.x = 54.0
	energy_row.add_child(title)
	energy_bar = UltraMeter.new()
	energy_bar.name = "EnergyBar"
	energy_bar.custom_minimum_size = Vector2(130.0, 12.0)
	energy_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	energy_bar.show_percentage = false
	energy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	energy_row.add_child(energy_bar)
	energy_value_label = _new_ability_label("EnergyValueLabel", 13)
	energy_value_label.custom_minimum_size.x = 54.0
	energy_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	energy_row.add_child(energy_value_label)
	ability_status_label = _new_ability_label("AbilityStatusLabel", 15)
	ability_feedback_label = _new_ability_label("AbilityFeedbackLabel", 12)
	stack.add_child(ability_status_label)
	stack.add_child(ability_feedback_label)
	ability_feedback_label.visible = false

func _new_ability_label(label_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _species_name(species: String) -> String:
	return CharacterLoadout.NAMES.get(species, "待抽取")

func _portrait_texture(species: String) -> Texture2D:
	var path := "res://assets/ui/paper-theater/neutral.svg"
	if species == "cat":
		path = "res://assets/ui/paper-theater/cat.png"
	elif species == "eagle":
		path = "res://assets/ui/paper-theater/eagle.png"
	elif species == "ram":
		path = "res://assets/ui/paper-theater/ram.svg"
	elif species == "crab":
		path = "res://assets/ui/paper-theater/crab.svg"
	elif species == "frog":
		path = "res://assets/ui/paper-theater/frog.svg"
	return load(path) as Texture2D

func set_scoring_status(status: String, holder_id := "") -> void:
	_scoring_status = status
	_holder_id = holder_id
	_refresh_carrier_label()
	_refresh_public_score()
	_refresh_prompt()

func _refresh_public_score() -> void:
	if _strip == null or _strip.target.is_empty():
		return
	var game := get_parent()
	var actor: CharacterActor = game._actor_by_id(_carrier_id if _carrier_id != "" else _holder_id)
	if actor == null:
		_strip.set_status("国王头待争夺" if _scoring_status.is_empty() else _scoring_status)
		return
	var seat := "%s P%d" % [_team_names[actor.team_id], TV.seat_number(game, actor)]
	if _carrier_id != "":
		_strip.set_status(seat + " 戴冠" + (" · 计分暂停" if actor.is_ultra_active() else ""))
	else:
		_strip.set_status(seat + " 独持 · " + _scoring_status)

func set_carrier(participant_id: String) -> void:
	_carrier_id = participant_id
	_holder_id = ""
	_scoring_status = ""
	_refresh_carrier_label()
	_refresh_public_score()

func _refresh_carrier_label() -> void:
	if _practice_mode:
		carrier_label.text = "抓举完成 · 正式对局中戴冠可得分" if _carrier_id == "player" else "试着戴上王冠"
		if _strip != null:
			_strip.set_status(carrier_label.text)
		return
	if _bowling_mode:
		carrier_label.text = "预赛击球"
		return
	if _objective_mode != "":
		carrier_label.text = "合照目标" if _objective_mode == "photo" else "快递目标"
		return
	var base := "戴头者：无" if _carrier_id == "" else "戴头者：%s" % _participant_name(_carrier_id)
	var short_status := _scoring_status
	if short_status.contains("稳定"):
		short_status = "抓稳后计分"
	elif short_status.contains("半速"):
		short_status = "半速计分"
	elif short_status.contains("争持") or short_status.contains("同时"):
		short_status = "争持暂停"
	elif short_status.contains("待争夺"):
		short_status = "待争夺"
	carrier_label.text = base if short_status == "" else "%s\n%s" % [base, short_status]

func set_pickup_visible(visible: bool) -> void:
	_pickup_hint = visible
	_refresh_prompt()

func set_hand_status(left_holding: String, right_holding: String, raised: bool) -> void:
	_left_hand = _object_name(left_holding)
	_right_hand = _object_name(right_holding)
	_raised = raised
	_refresh_prompt()

func set_grab_restriction(both_hands_occupied: bool, ultra_active: bool) -> void:
	_both_hands_occupied = both_hands_occupied
	_ultra_active = ultra_active
	_refresh_prompt()

func set_action_status(state: String, cooldown_ratio: float) -> void:
	var states := {"standing": "站立", "diving": "飞扑中", "fallen": "倒地", "getting_up": "起身中"}
	_action_text = states.get(state, "站立")
	cooldown_bar.value = clampf(cooldown_ratio, 0.0, 1.0) * 100.0
	cooldown_bar.visible = not _compact_layout and cooldown_ratio > 0.0
	cooldown_bar.modulate = CORAL
	_refresh_prompt()

func set_context_feedback(text: String, kind := "info") -> void:
	_context_feedback = text
	_context_feedback_kind = kind
	_context_feedback_remaining = 1.35 if kind == "hit" or kind == "knockoff" else 1.1
	_refresh_prompt()

func _refresh_prompt() -> void:
	var status := _objective_status if not _objective_mode.is_empty() else ""
	if _strip != null and not _objective_mode.is_empty():
		_strip.set_status(status if _compact_layout else "")
		if _compact_layout:
			status = ""
	if not _compact_layout:
		if _context_feedback != "":
			status = _context_feedback if status.is_empty() else status + "\n" + _context_feedback
		elif _action_text == "倒地" or _action_text == "起身中":
			status = _action_text
		elif _pickup_hint:
			status = "正在举头" if _raised else "已抓稳"
		elif _both_hands_occupied and not _ultra_active:
			status = "双手占用"
		elif _left_hand != "空手" or _right_hand != "空手":
			status = "左手 · " + _left_hand if _left_hand != "空手" else "右手 · " + _right_hand
		elif cooldown_bar.visible:
			status = "飞扑冷却"
	if result_shade.visible:
		status = ""
	prompt_label.text = status
	$Root/PromptCard.visible = status != ""

func _sync_reward_status() -> void:
	var game := get_parent()
	var rewards := game.get_node_or_null("VictoryRewards") if game != null else null
	var actor := game.get_node_or_null("Player") as CharacterActor if game != null else null
	var previous := _reward_status
	if rewards == null or actor == null or not rewards.has_method("status_for"):
		_reward_status = ""
	elif rewards.has_method("status_for"):
		_reward_status = str(rewards.status_for(actor, "keyboard"))
	if previous != _reward_status:
		_refresh_reward_card()
		_refresh_prompt()

func set_team_ultras(actors: Array) -> void:
	if not _team_mode or _practice_mode:
		return
	var grouped := {"coral": [], "teal": []}
	for actor in actors:
		if actor == null or not is_instance_valid(actor):
			continue
		var team := str(actor.get("team_id"))
		if grouped.has(team) and grouped[team].size() < 2:
			grouped[team].append(actor)
	for team_id in ["coral", "teal"]:
		var row: HBoxContainer = $Root/TopBar/Row/CoralBadgePanel/CoralBadgeRow if team_id == "coral" else $Root/TopBar/Row/TealBadgePanel/TealBadgeRow
		var badge_data: Array = _team_ultra_badges.get(team_id, [])
		while badge_data.size() < grouped[team_id].size():
			var badge := _create_badge(team_id, badge_data.size())
			row.add_child(badge.control)
			badge_data.append(badge)
		while badge_data.size() > grouped[team_id].size():
			var removed: Dictionary = badge_data.pop_back()
			if is_instance_valid(removed.get("control")):
				removed.control.queue_free()
		_team_ultra_badges[team_id] = badge_data
		for index in range(grouped[team_id].size()):
			_update_badge(badge_data[index], grouped[team_id][index])

func _create_badge(team_id: String, index: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "%sUltraBadge%d" % [team_id.capitalize(), index + 1]
	panel.custom_minimum_size = BADGE_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _badge_style(TEAL if team_id == "teal" else CORAL))
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var icon := TextureRect.new()
	icon.name = "Portrait"
	icon.custom_minimum_size = Vector2(40.0, 40.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.add_theme_constant_override("separation", 0)
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(labels)
	var member := Label.new()
	member.name = "MemberLabel"
	member.add_theme_font_size_override("font_size", 11)
	member.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	member.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(member)
	var status := Label.new()
	status.name = "StatusLabel"
	status.add_theme_font_size_override("font_size", 11)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(status)
	return {"control": panel, "portrait": icon, "member_label": member, "status_label": status, "species": "", "stored_species": "", "status": "charging", "participant_id": "", "member_name": "", "time_remaining": 0.0}

func _badge_style(color: Color) -> StyleBox:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, 0.82)
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(1)
	return style

func _update_badge(badge: Dictionary, actor: Node) -> void:
	var state = actor.abilities.state if actor.get("abilities") != null else null
	if state == null:
		return
	var active := str(state.active_species)
	var stored := str(state.stored_species)
	var status := "charging"
	var species := ""
	var status_text := "充能 %d%%" % int(round(float(state.energy) / maxf(1.0, float(state.energy_threshold)) * 100.0))
	if actor.has_meta(&"ultra_wheel_spinning"):
		status = "drawing"
		status_text = "抽取中"
		stored = ""
	elif active != "":
		status = "active"
		species = active
		status_text = "激活%s %.1fs" % [_species_name(active), actor.abilities.active_seconds_remaining()]
		if stored != "":
			status_text += "\n存%s" % _species_name(stored)
	elif stored != "":
		species = stored
		if bool(state.crowned):
			status = "crowned"
			status_text = "戴冠锁定\n存%s" % _species_name(stored)
		else:
			status = "stored"
			status_text = "就绪 · %s" % _species_name(stored)
	elif bool(state.crowned):
		status = "crowned"
		status_text = "戴冠锁定 · 暂停"
	elif not actor.abilities.can_charge_ultra():
		status = "headless"
		status_text = "无头 · 暂停"
	badge.species = species
	badge.stored_species = stored
	badge.status = status
	badge.participant_id = str(actor.get("participant_id"))
	badge.member_name = _participant_name(badge.participant_id)
	badge.time_remaining = actor.abilities.active_seconds_remaining()
	badge.portrait.texture = _portrait_texture(species)
	badge.member_label.text = badge.member_name
	badge.status_label.text = status_text
	badge.control.set_meta("species", species)
	badge.control.set_meta("stored_species", stored)
	badge.control.set_meta("status", status)
	badge.control.set_meta("participant_id", badge.participant_id)

func _clear_team_badges() -> void:
	for entries in _team_ultra_badges.values():
		for badge in entries:
			if is_instance_valid(badge.get("control")):
				badge.control.queue_free()
	_team_ultra_badges = {"coral": [], "teal": []}

func preliminary_result_text(result: Dictionary) -> String:
	var title := "皇家保龄球" if _bowling_mode else ("给陛下拍张照" if _objective_mode == "photo" else "断头快递")
	var unit := "击倒比分" if _bowling_mode else ("合照比分" if _objective_mode == "photo" else "交单比分")
	var round_scores: Dictionary = result.team_scores
	var outcome := "平局"
	if not result.is_tie:
		var winner: String = result.winners[0]
		outcome = "%s获胜" % _team_names.get(winner, winner)
	return "%s · %s\n%s  珊瑚 %d · 青绿 %d" % [title, outcome, unit, round_scores.coral, round_scores.teal]

func show_result(result: Dictionary) -> void:
	$Root/PromptCard.hide()
	ability_card.visible = false
	if is_instance_valid(_personal):
		_personal.hide()
	if _bowling_mode or _objective_mode != "":
		result_label.text = preliminary_result_text(result)
		result_shade.visible = true
		return
	if _team_mode and result.has("team_scores"):
		var team_scores: Dictionary = result.get("team_scores", {})
		var tally := "\n%s %d  ·  %s %d" % [str(_team_names.get("coral", "珊瑚队")), int(team_scores.get("coral", 0)), str(_team_names.get("teal", "青绿队")), int(team_scores.get("teal", 0))]
		var reason := "达标" if result.get("finish_reason", "") == "score_target" else "超时"
		if result.get("is_tie", false):
			result_label.text = "平局！" + reason + tally
		else:
			var team_winners: Array = result.get("winners", ["none"])
			result_label.text = "%s 获胜！%s%s" % [str(_team_names.get(str(team_winners[0]), str(team_winners[0]))), reason, tally]
		result_shade.visible = true
		return
	var scores: Dictionary = result.get("scores", _scores)
	var tally := "\n合法性  你 %d  ·  对手 %d" % [int(scores.get("player", 0)), int(scores.get("bot_1", 0))]
	var reason := "达标" if result.get("finish_reason", "") == "score_target" else "超时"
	if result.get("is_tie", false):
		result_label.text = "平局！" + reason + tally
	else:
		var winners: Array = result.get("winners", ["none"])
		result_label.text = "%s 获胜！%s%s" % [_participant_name(str(winners[0])), reason, tally]
	result_shade.visible = true

func _participant_name(participant_id: String) -> String:
	if _participant_names.has(participant_id):
		return str(_participant_names[participant_id])
	match participant_id:
		"player": return "你"
		"bot_1": return "对手"
		"": return "无"
		_: return participant_id

func _object_name(value: String) -> String:
	match value:
		"", "free", "none": return "空手"
		"head": return "头"
		"player": return "玩家"
		_: return "物件"

func _build_team_progress_bars() -> void:
	var bars := {"coral": $Root/TopBar/Row/PlayerCard/PlayerScoreStack/CoralTargetProgress, "teal": $Root/TopBar/Row/OpponentCard/OpponentScoreStack/TealTargetProgress}
	for team_id in bars:
		var bar: ProgressBar = bars[team_id]
		bar.max_value = _team_target_score
		bar.value = 0.0
		bar.visible = false
		_team_progress_bars[team_id] = bar

func _set_team_progress_visible(visible: bool) -> void:
	for bar in _team_progress_bars.values():
		if is_instance_valid(bar):
			bar.visible = visible

func _update_team_progress(team_id: String, value: float) -> void:
	var bar: ProgressBar = _team_progress_bars.get(team_id)
	if bar == null:
		return
	bar.max_value = _team_target_score
	bar.value = clampf(value, 0.0, _team_target_score)

func _update_bowling_score_labels(scores: Dictionary = {}) -> void:
	var coral_legal := int(scores.get("coral", 0))
	var teal_legal := int(scores.get("teal", 0))
	score_label.text = "%s\n击倒 %d" % [str(_team_names.get("coral", "珊瑚队")), coral_legal]
	opponent_label.text = "%s\n击倒 %d" % [str(_team_names.get("teal", "青绿队")), teal_legal]

func _update_objective_score_labels(scores: Dictionary = {}) -> void:
	var unit := "合照分" if _objective_mode == "photo" else "交单"
	score_label.text = "%s\n%s %d" % [_team_names.get("coral", "珊瑚队"), unit, int(scores.get("coral", 0))]
	opponent_label.text = "%s\n%s %d" % [_team_names.get("teal", "青绿队"), unit, int(scores.get("teal", 0))]
