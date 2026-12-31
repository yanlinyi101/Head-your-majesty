class_name MatchPresentation
extends CanvasLayer

const MatchController := preload("res://scripts/game/match_controller.gd")
const PlaytestFlow := preload("res://scripts/game/playtest_flow.gd")
const TV := preload("res://scripts/ui/tv_graphics.gd")
const ScoreStrip := preload("res://scripts/ui/tv_score_strip.gd")
const VictoryShow := preload("res://scripts/ui/victory_show.gd")

var current_cue := ""
var rematch_available := false
var _cue_label: Label
var _detail_label: Label
var _cue_remaining := 0.0
var _opening_done := false
var _last_contest := false
var _last_match_point := false
var _showing_distance := false
var _opening_skip_available := true
var _opening_elapsed := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 40
	_build_layer()
	call_deferred("_bind_match")

func _build_layer() -> void:
	var root := Control.new()
	root.name = "PresentationRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var card := PanelContainer.new()
	card.name = "CueCard"
	card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card.position = Vector2(-270.0, 94.0)
	card.size = Vector2(540.0, 86.0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = TV.INK
	style.border_color = TV.BLUE
	style.border_width_top = 4
	style.set_content_margin_all(10)
	card.add_theme_stylebox_override("panel", style)
	root.add_child(card)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(stack)
	_cue_label = Label.new()
	_cue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cue_label.add_theme_font_override("font", TV.font())
	_cue_label.add_theme_color_override("font_color", TV.LIME)
	_cue_label.add_theme_font_size_override("font_size", 26)
	_cue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_cue_label)
	_detail_label = Label.new()
	_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_label.add_theme_font_override("font", TV.font())
	_detail_label.add_theme_color_override("font_color", TV.WHITE)
	_detail_label.add_theme_font_size_override("font_size", 15)
	_detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_detail_label)
	_set_cue_visible(false)

func _bind_match() -> void:
	var game := get_parent()
	var mode := _match_mode()
	if game == null or (not bool(game.get("team_mode")) and mode == "crown"):
		return
	var match_controller := game.get_node_or_null("MatchController")
	var spectator := game.get_node_or_null("SpectatorDirector")
	if match_controller != null:
		match_controller.match_finished.connect(show_result)
		if mode == "bowling":
			match_controller.bowling_pin_scored.connect(_on_bowling_pin_scored)
		elif mode == "crown":
			match_controller.team_score_changed.connect(_update_distance.unbind(2))
	if spectator != null and spectator.has_signal("reaction_started"):
		spectator.reaction_started.connect(_on_spectator_reaction)
	if is_instance_valid(game.local_players):
		game.local_players.members_changed.connect(_position_cue)
		get_viewport().size_changed.connect(_position_cue)
		_position_cue()
	show_opening()

func _is_bowling() -> bool:
	return _match_mode() == "bowling"

func _match_mode() -> String:
	var game := get_parent()
	var controller := game.get_node_or_null("MatchController") if game != null else null
	if controller != null:
		var declared := str(controller.get("match_mode"))
		if declared in ["crown", "bowling", "photo", "delivery"]:
			return declared
	return "bowling" if game != null and game.get_node_or_null("RoyalBowling") != null else "crown"

func _position_cue() -> void:
	var split: bool = get_parent().local_players.members.size() > 1
	var card := $PresentationRoot/CueCard as PanelContainer
	card.set_anchors_preset(Control.PRESET_TOP_LEFT if split else Control.PRESET_CENTER_TOP)
	card.scale = Vector2.ONE * TV.scale_for(get_viewport().get_visible_rect().size) if split else Vector2.ONE
	var panel := card.get_theme_stylebox("panel") as StyleBoxFlat
	panel.set_content_margin_all(3 if split else 10)
	_cue_label.add_theme_font_size_override("font_size", 19 if split else 26)
	card.offset_left = 0.0 if split else -270.0
	card.offset_right = 510.0 if split else 270.0
	card.offset_top = 0.0 if split else 94.0
	card.offset_bottom = ScoreStrip.HEIGHT if split else 180.0

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _opening_skip_available and _opening_done and not rematch_available:
		_opening_elapsed += delta
		if _opening_elapsed >= 1.5:
			if _is_bowling():
				_show_cue("开球！", "每倒一名卫兵，对方球队得 1 分", 1.5)
			elif _match_mode() == "photo":
				_show_cue("准备入镜！", "身体压住黄框，戴着的头入镜 +5，每只入镜肢体 +1", 1.5)
			elif _match_mode() == "delivery":
				_show_cue("开始接单！", "戴上点名的动物头，走进黄圈得 1 分", 1.5)
			else:
				_show_cue("开抢！", "戴上王冠，为队伍得分", 1.5)
			_opening_skip_available = false
	_cue_remaining = maxf(0.0, _cue_remaining - delta)
	if _cue_remaining <= 0.0 and not rematch_available:
		_set_cue_visible(false)
	var game := get_parent()
	if game == null or (not bool(game.get("team_mode")) and _match_mode() == "crown"):
		return
	if _match_mode() != "crown":
		return
	var controller := game.get_node_or_null("MatchController")
	if controller == null or bool(controller.get("_finished")):
		return
	# A lost fraction of a second can put a tie or win out of reach without a score change.
	_update_distance()
	var spectator := game.get_node_or_null("SpectatorDirector")
	if spectator != null and spectator.has_method("is_contested") and spectator.has_method("is_match_point"):
		if spectator.current_reaction() != "":
			return
		var contest := bool(spectator.is_contested())
		if contest and not _last_contest:
			show_match_event("contest", {"team_scores": controller.team_scores})
		_last_contest = contest
		var match_point := bool(spectator.is_match_point()) and not contest
		if match_point and not _last_match_point:
			show_match_event("match_point", {"team_scores": controller.team_scores})
		_last_match_point = match_point

func show_opening() -> void:
	if _opening_done:
		return
	_opening_done = true
	_opening_elapsed = 0.0
	if _is_bowling():
		_show_cue("皇家保龄球", "让头球撞倒对面的卫兵", 2.6)
		return
	if _match_mode() == "photo":
		_show_cue("给陛下拍张照", "戴上动物头，闪光时站在亮框内", 2.6)
		return
	if _match_mode() == "delivery":
		_show_cue("断头快递", "戴上订单指定的头，进黄圈自动交单", 2.6)
		return
	_show_cue("珊瑚队 × 青绿队", "争抢场地中央的王冠，先到 %d 分获胜" % int(MatchController.TEAM_TARGET_SCORE), 2.6)

func show_match_event(kind: String, payload: Dictionary = {}) -> void:
	if rematch_available or _match_mode() != "crown":
		return
	_opening_skip_available = false
	_showing_distance = kind == "match_point"
	match kind:
		"first_crown": _show_cue("首冠！", _first_crown_text(payload), 1.6)
		"contest": _show_cue("争持！", _contest_text() + "，合法性暂停", 1.6)
		"match_point":
			_cue_remaining = 1.8
			_update_distance()
		"reversal":
			var scores: Dictionary = payload.team_scores
			_show_cue("珊瑚队反超！" if scores.coral > scores.teal else "青绿队反超！", "守住王冠，继续拉开分差", 1.25)
		"drop": _show_cue("掉冠！", "注意地上的国王头，马上反抢", 1.4)

func show_result(result: Dictionary) -> void:
	_opening_skip_available = false
	_set_cue_visible(false)
	var team_scores: Dictionary = result.get("team_scores", {})
	if _match_mode() != "crown":
		current_cue = get_parent().hud.preliminary_result_text(result)
	else:
		var title := "平局！"
		if not bool(result.get("is_tie", false)):
			var winner := str((result.get("winners", ["珊瑚队"]))[0])
			title = ("珊瑚队" if winner == "coral" else "青绿队") + " 获胜！"
		var reason := "达标" if result.get("finish_reason", "") == "score_target" else "时间到"
		var tally := "珊瑚 %d  ·  青绿 %d" % [int(team_scores.get("coral", 0)), int(team_scores.get("teal", 0))]
		current_cue = "%s\n%s · %s" % [title, tally, reason]
	var game := get_parent()
	if game != null and game.get("hud") != null:
		var shade: Control = game.hud.result_shade
		var board := preload("res://scripts/ui/tv_contributions.gd").new()
		board.name = "Contributions"
		shade.add_child(board)
		shade.move_child(board, 0)
		board.setup(game, result)
		shade.modulate.a = 0.0
		create_tween().tween_property(shade, "modulate:a", 1.0, 0.35).set_delay(1.15)
		if result.is_tie:
			_add_rematch_to_hud(game.hud, false)
		else:
			var show := VictoryShow.new()
			show.name = "VictoryShow"
			$PresentationRoot.add_child(show)
			show.finished.connect(_add_rematch_to_hud.bind(game.hud, true))
			show.setup(game, result)
	_play_result_pose(result)

func _add_rematch_to_hud(hud: CanvasLayer, after_show: bool) -> void:
	var shade := hud.get_node_or_null("Root/ResultShade")
	if shade == null:
		return
	if get_parent().has_node("OnlineMenu"):
		get_parent().get_node("OnlineMenu").result_actions(shade, after_show)
		return
	rematch_available = true
	if get_tree().has_meta(PlaytestFlow.ACTIVE):
		_add_public_result_actions(shade)
		return
	var button := shade.get_node_or_null("RematchButton") as Button
	if button == null:
		button = Button.new()
		button.name = "RematchButton"
		button.text = "进入抢头决赛 · Enter" if _match_mode() != "crown" else "再战一局 · Enter / F5"
		button.set_anchors_preset(Control.PRESET_CENTER)
		button.position = Vector2(-130.0, 116.0)
		button.size = Vector2(260.0, 38.0)
		button.pressed.connect(_request_rematch)
		shade.add_child(button)
	button.visible = true

func _add_public_result_actions(shade: Control) -> void:
	if shade.has_node("ResultActions"):
		return
	var row := HBoxContainer.new()
	row.name = "ResultActions"
	row.theme = preload("res://assets/ui/playtest_theme.tres")
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	shade.add_child(row)
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.offset_left = -245
	row.offset_right = 245
	row.offset_top = 116
	row.offset_bottom = 160
	var advance := Button.new()
	var mode := _match_mode()
	if mode == "crown":
		advance.text = "决赛再战"
	else:
		advance.text = "下一场 · " + PlaytestFlow.TITLES[PlaytestFlow.STAGES.find(PlaytestFlow.next_stage(mode))]
	advance.pressed.connect(_request_rematch)
	row.add_child(advance)
	if mode == "crown" and get_tree().get_meta(PlaytestFlow.ACTIVE) == PlaytestFlow.SCENES.photo:
		var tour := Button.new()
		tour.text = "再玩一轮"
		tour.pressed.connect(get_parent()._switch_team_mode.bind("photo"))
		row.add_child(tour)
	var home := Button.new()
	home.text = "返回主菜单"
	home.pressed.connect(get_parent()._request_play_mode.bind(PlaytestFlow.MENU))
	row.add_child(home)
	advance.grab_focus()

func _show_cue(title: String, detail: String, duration: float) -> void:
	current_cue = title + "\n" + detail
	_cue_label.text = title
	_detail_label.text = detail
	_cue_remaining = duration
	_set_cue_visible(true)

func _set_cue_visible(visible: bool) -> void:
	if is_instance_valid(_cue_label):
		_cue_label.get_parent().get_parent().visible = visible

func _on_spectator_reaction(kind: String) -> void:
	if kind == "finish" or kind == "finish_tie":
		return
	var game := get_parent()
	var controller := game.get_node_or_null("MatchController") if game != null else null
	var scores: Dictionary = controller.team_scores if controller != null else {}
	var payload := {"team_scores": scores}
	if kind == "first_crown" and controller != null:
		payload["carrier_id"] = str(controller.current_carrier_id)
	show_match_event(kind, payload)

func _on_bowling_pin_scored(team_id: String, own_goal: bool) -> void:
	if rematch_available or not _is_bowling():
		return
	var team_name := "珊瑚队" if team_id == "coral" else "青绿队"
	var guard_name := "青绿卫兵" if team_id == "coral" else "珊瑚卫兵"
	var strip: Control = get_parent().hud._strip
	var pins: int = strip.gains.x if team_id == "coral" else strip.gains.y
	_opening_skip_available = false
	var detail := guard_name + ("倒下" if pins == 1 else "连倒 %d 瓶" % pins)
	_show_cue("%s +%d" % [team_name, pins], detail + (" · 本球乌龙" if own_goal else ""), 1.2)

func _first_crown_text(payload: Dictionary) -> String:
	var carrier_id := str(payload.get("carrier_id", ""))
	var game := get_parent()
	var actor: Node = game.call("_actor_by_id", carrier_id) if game != null and game.has_method("_actor_by_id") else null
	var team := str(actor.get("team_id")) if actor != null else ""
	return ("珊瑚队" if team == "coral" else "青绿队" if team == "teal" else "持头队") + "开始涨分"

func _contest_text() -> String:
	var game := get_parent()
	var controller := game.get_node_or_null("MatchController") if game != null else null
	if controller == null:
		return "持头者同时被多人抓住"
	var holders: Array = controller.get("_held_participants")
	var teams: Array[String] = []
	for id in holders:
		var actor: Node = game.call("_actor_by_id", str(id))
		var team := str(actor.get("team_id")) if actor != null else ""
		if team != "" and not teams.has(team):
			teams.append(team)
	return "两队同时抓住" if teams.size() >= 2 else "队友同时抓住"

func _update_distance() -> void:
	if not _showing_distance or _cue_remaining <= 0:
		return
	var controller: MatchController = get_parent().match_controller
	var scores := controller.team_scores
	var best := maxi(scores.coral, scores.teal)
	if best >= MatchController.TEAM_TARGET_SCORE * SpectatorDirector.MATCH_POINT_FRACTION:
		var leader := "珊瑚队" if scores.coral > scores.teal else "青绿队"
		var who := "双方" if scores.coral == scores.teal else leader
		_show_cue("赛点！", "%s距达标还差 %d 合法性" % [who, int(MatchController.TEAM_TARGET_SCORE) - best], _cue_remaining)
		return
	var detail := "还剩 %d 秒" % ceili(controller.match_time_remaining)
	if scores.coral == scores.teal:
		detail = "双方战平"
	else:
		var chaser := "teal" if scores.coral > scores.teal else "coral"
		var possible := controller.max_crown_score(chaser)
		if possible >= best:
			var team_name := "青绿队" if chaser == "teal" else "珊瑚队"
			detail = team_name + ("戴冠最多追平" if possible == best else "戴冠有机会翻盘")
	_show_cue("终场倒计时", detail, _cue_remaining)

func _request_rematch() -> void:
	rematch_available = false
	if _match_mode() == "crown":
		get_parent()._request_quick_reset()
	elif get_tree().has_meta(PlaytestFlow.ACTIVE):
		get_parent()._switch_team_mode(PlaytestFlow.next_stage(_match_mode()))
	else:
		get_parent()._switch_team_mode(_match_mode())

func _play_result_pose(result: Dictionary) -> void:
	var game := get_parent()
	if game == null:
		return
	var winners: Array = result.get("winners", [])
	var tie := bool(result.get("is_tie", false))
	for actor in game.get("actors"):
		if actor == null or not is_instance_valid(actor):
			continue
		var visual := actor.get_node_or_null("CatVisual") as Node3D
		if visual == null:
			continue
		var win := not tie and winners.has(str(actor.get("team_id")))
		var tween := create_tween()
		tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var rest := visual.rotation_degrees
		if win:
			var laurel := Sprite3D.new()
			laurel.name = "VictoryCrown"
			laurel.texture = preload("res://assets/ui/paper-theater/crown.svg")
			laurel.pixel_size = 0.013
			laurel.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			laurel.position.y = 2.3
			actor.add_child(laurel)
			tween.tween_property(visual, "rotation_degrees:z", rest.z + 10.0, 0.22)
			tween.tween_property(visual, "rotation_degrees:z", rest.z - 9.0, 0.26)
			tween.tween_property(visual, "rotation_degrees:z", rest.z, 0.32)
		else:
			tween.tween_property(visual, "rotation_degrees:x", rest.x - (12.0 if tie else 22.0), 0.36)
			tween.tween_interval(0.3)
			tween.tween_property(visual, "rotation_degrees:x", rest.x, 0.48)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if rematch_available and event.is_action_pressed("ui_accept"):
		if get_tree().has_meta(PlaytestFlow.ACTIVE):
			var selected := get_viewport().gui_get_focus_owner() as Button
			if selected != null and selected.get_parent().name == &"ResultActions":
				get_viewport().set_input_as_handled()
				selected.pressed.emit()
				return
		get_viewport().set_input_as_handled()
		_request_rematch()
	elif _opening_skip_available and _opening_done and not rematch_available and event.is_action_pressed("ui_accept"):
		_opening_skip_available = false
		_cue_remaining = 0.0
		_set_cue_visible(false)
		get_viewport().set_input_as_handled()
