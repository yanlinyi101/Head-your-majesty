extends Node3D

const EventLog := preload("res://scripts/util/event_log.gd")
const MatchController := preload("res://scripts/game/match_controller.gd")
const AnimalHeadScene := preload("res://scenes/AnimalHead.tscn")
const CrownChipsScene := preload("res://scenes/feedback/CrownChips.tscn")
const ImpactBurstScene := preload("res://scenes/feedback/ImpactBurst.tscn")
const LocalPlayersScript := preload("res://scripts/game/local_players.gd")
const ControlBindings := preload("res://scripts/util/control_bindings.gd")
const ControlSettings := preload("res://scripts/ui/control_settings.gd")
const Tuning := preload("res://scripts/util/tuning.gd")
const MatchPresentationScript := preload("res://scripts/ui/match_presentation.gd")
const VictoryRewards := preload("res://scripts/game/victory_rewards.gd")
const UltraWheel := preload("res://scripts/ui/ultra_wheel.gd")
const PlaytestFlow := preload("res://scripts/game/playtest_flow.gd")
const STAGE_HANDOFF := PlaytestFlow.HANDOFF
const CROWNED_ANIMAL_SWAP_RADIUS := 0.95
const LUNGE_COVER_LAYER := 1 << 4
const TEAM_SCENES := PlaytestFlow.SCENES

signal lunge_double_head_drop(attacker: CharacterActor, target: CharacterActor)
signal lunge_resolved(attacker: CharacterActor, target: CharacterActor, impact: float, outcome: String)
signal impact_confirmed(attacker: CharacterActor, target: Node3D, speed: float)

@export var team_mode := false
@export var practice_mode := false
@export var local_multiplayer_enabled := false

var event_log: EventLog

@onready var match_controller: MatchController = $MatchController
@onready var player: CharacterActor = $Player
@onready var bot: CharacterActor = get_node_or_null("Bot")
@onready var king_head: HeadSystem = $KingHead
@onready var hud: CanvasLayer = $HUD
@onready var round_objective := get_node_or_null("RoundObjective")

var actors: Array[CharacterActor] = []
var team_size := PlaytestFlow.DEFAULT_TEAM_SIZE
var spawn_positions: Dictionary = {}
var _reset_requested := false
var local_players: Node
var online: Node
var _head_direction_marker: Label3D
var match_presentation: Node
var preliminary_winners: Dictionary = {}
var victory_rewards: Node
var _stage_result: Dictionary = {}

func _enter_tree() -> void:
	if team_mode:
		var session := get_node_or_null("/root/OnlineSession")
		if session != null and session.phase == session.Phase.LOADING:
			online = session
			team_size = online.team_size
		elif get_tree().has_meta(STAGE_HANDOFF):
			team_size = get_tree().get_meta(STAGE_HANDOFF).get("team_size", PlaytestFlow.DEFAULT_TEAM_SIZE)
		if team_size == 1:
			for path in ["AllyBrain", "SecondEnemyBrain", "ally_1", "bot_2"]:
				get_node(path).free()
			if $MatchController.match_mode == "bowling":
				$Player.position = Vector3(-11, 1.4, 34)
				$Bot.position = Vector3(11, 1.4, 34)
		elif team_size == 3:
			_add_third_member("ally_2", $Player, $ally_1)
			_add_third_member("bot_3", $Bot, $bot_2)
		for child in get_children():
			if child is CharacterActor:
				var loadout := child.get_node("Loadout") as CharacterLoadout
				for slot in CharacterLoadout.SLOTS:
					loadout.set_part(slot, "")

func _add_third_member(id: String, first: CharacterActor, second: CharacterActor) -> void:
	var actor: CharacterActor = preload("res://scenes/Character.tscn").instantiate()
	actor.name = id
	actor.participant_id = id
	actor.team_id = first.team_id
	actor.is_bot = true
	actor.transform = first.transform.interpolate_with(second.transform, 0.5)
	if $MatchController.match_mode == "delivery":
		actor.position.z += 2.5
	add_child(actor)
	var brain := $BotBrain.duplicate()
	brain.name = id + "Brain"
	brain.actor_path = NodePath("../" + id)
	add_child(brain)

func _ready() -> void:
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	event_log = EventLog.new()
	add_child(event_log)
	if team_mode:
		match_presentation = MatchPresentationScript.new()
		match_presentation.name = "MatchPresentation"
		add_child(match_presentation)
	match_controller.event_log = event_log
	impact_confirmed.connect(_show_impact)
	actors.clear()
	for child in get_children():
		if child is CharacterActor:
			actors.append(child)
	var track_heads: bool = team_mode and (online == null or online.hosting)
	for actor in actors:
		spawn_positions[actor] = actor.global_position
		actor.abilities.state.drawn.connect(_on_ultra_drawn.bind(actor))
		match_controller.add_participant(actor.participant_id, actor.team_id if team_mode else "",
			actor.get_node("Loadout") if track_heads else null)
		# Replicas replay this signal with the gameplay callback disconnected.
		actor.lunge_hit.connect(impact_confirmed.emit)
		actor.abilities.ram_crab.skill_hit.connect(impact_confirmed.emit)
		actor.abilities.ram_crab.contact_blocked.connect(_show_block)
		actor.lunge_hit.connect(_on_lunge_hit)
		actor.lunge_started.connect(_on_lunge_started)
		actor.lunge_blocked.connect(_on_lunge_blocked)
		actor.severe_fall.connect(_on_severe_fall)
		var rig := actor.get_node_or_null("PhysicalRig") as PhysicalRig
		if rig != null:
			for side in ["left", "right"]:
				var hand := rig.get_node_or_null("%sHandGrabber" % side.capitalize()) as HandGrabber
				if hand != null:
					hand.grip_secured.connect(_on_grip_secured.bind(hand))
					hand.grip_released.connect(_on_grip_released.bind(actor, side))
	king_head.worn.connect(_on_head_worn)
	king_head.loosened.connect(match_controller.on_head_became_loose)
	match_controller.score_changed.connect(_on_score_changed)
	match_controller.team_score_changed.connect(func(_id, _score): hud.set_team_scores(match_controller.team_scores, MatchController.TEAM_TARGET_SCORE))
	match_controller.carrier_changed.connect(hud.set_carrier)
	match_controller.match_finished.connect(_on_match_finished)
	var rune_spawner := get_node_or_null("RuneSpawner")
	if rune_spawner != null:
		rune_spawner.rune_collected.connect(_on_rune_collected)
	if practice_mode:
		match_controller.set_process(false)
		hud.set_practice_mode()
	elif team_mode:
		hud.configure_team_display({"coral": "珊瑚队", "teal": "青绿队"}, {"player": "你", "ally_1": "队友1" if team_size == 3 else "队友", "ally_2": "队友2", "bot_1": "敌方1", "bot_2": "敌方2", "bot_3": "敌方3"})
		if match_controller.match_mode == "bowling":
			hud.configure_bowling_display()
		elif round_objective != null:
			hud.configure_objective_display(match_controller.match_mode)
		if match_controller.match_mode != "crown":
			king_head.freeze = true
			king_head.remove_from_group("grabbable")
		hud.set_team_scores(match_controller.team_scores, MatchController.TEAM_TARGET_SCORE)
	else:
		hud.set_scores(match_controller.scores)
	hud.enable_telecast(self)
	hud.reset_requested.connect(_request_quick_reset)
	hud.mode_switch_requested.connect(_switch_play_mode)
	hud.bowling_switch_requested.connect(_switch_team_mode.bind("bowling"))
	hud.objective_switch_requested.connect(_switch_team_mode)
	if match_controller.match_mode == "crown":
		_add_head_direction_marker()
	_sync_held_head_participants()
	if local_multiplayer_enabled:
		local_players = LocalPlayersScript.new() if online == null else preload("res://scripts/network/online_players.gd").new()
		local_players.name = "LocalPlayers"
		add_child(local_players)
		if online != null:
			ControlBindings.load_settings()
			online.scene_ready(self)
			return
		local_players.setup(self)
	if team_mode and get_tree().has_meta(STAGE_HANDOFF):
		var handoff: Dictionary = get_tree().get_meta(STAGE_HANDOFF)
		get_tree().remove_meta(STAGE_HANDOFF)
		preliminary_winners = handoff.winners
		if local_players != null:
			local_players.player_ids = handoff.get("player_ids", {})
			for seat: Dictionary in handoff.seats:
				local_players.join_device(seat.device, get_node(seat.actor))
	if team_mode and match_controller.match_mode == "crown" and not preliminary_winners.is_empty():
		victory_rewards = VictoryRewards.new()
		victory_rewards.name = "VictoryRewards"
		add_child(victory_rewards)
		victory_rewards.setup(self, preliminary_winners)
	if local_multiplayer_enabled or practice_mode:
		ControlBindings.load_settings()
		var settings := ControlSettings.new()
		settings.name = "ControlSettings"
		add_child(settings)
		if get_tree().has_meta(PlaytestFlow.ACTIVE):
			var pause_menu := preload("res://scripts/ui/playtest_pause.gd").new()
			pause_menu.name = "PauseMenu"
			add_child(pause_menu)

func _on_score_changed(_participant_id: String, _score: int) -> void:
	if not team_mode:
		hud.set_scores(match_controller.scores)

func _switch_play_mode() -> void:
	var target_scene := "res://scenes/TeamMain.tscn" if practice_mode else "res://scenes/AbilityPlaytest.tscn"
	_request_play_mode(target_scene)

func _switch_team_mode(mode: String) -> void:
	if team_mode:
		_request_play_mode(TEAM_SCENES["crown" if mode == match_controller.match_mode else mode])

func _request_play_mode(target_scene: String) -> void:
	if _reset_requested or online != null:
		return
	_reset_requested = true
	get_tree().paused = false
	for action in ["move_forward", "move_back", "move_left", "move_right", "grab_left", "grab_right", "lift_arms", "jump", "lunge", "ultra", "talon_grab", "fore_skill"]:
		Input.action_release(action)
	call_deferred("_change_play_mode_scene", target_scene)

func _change_play_mode_scene(target_scene: String) -> void:
	if team_mode and target_scene in TEAM_SCENES.values():
		var winners := preliminary_winners.duplicate()
		var mode := match_controller.match_mode
		if mode == "crown":
			winners.clear()
		elif not _stage_result.is_empty():
			winners.erase(mode)
			if not _stage_result.is_tie and _stage_result.winners.size() == 1:
				winners[mode] = _stage_result.winners[0]
		_save_stage_handoff(winners)
	if get_tree().change_scene_to_file(target_scene) != OK:
		_discard_stage_handoff()

func _save_stage_handoff(winners: Dictionary) -> void:
	var seats: Array[Dictionary] = []
	if local_players != null:
		for member: Dictionary in local_players.members:
			if member.device_id >= 0:
				seats.append({"device": member.device_id, "actor": NodePath(member.actor.name)})
	get_tree().set_meta(STAGE_HANDOFF, {"winners": winners.duplicate(), "seats": seats, "team_size": team_size,
		"player_ids": local_players.player_ids.duplicate() if local_players != null else {}})

func _discard_stage_handoff() -> void:
	if get_tree().has_meta(STAGE_HANDOFF):
		get_tree().remove_meta(STAGE_HANDOFF)
	_reset_requested = false

func _on_ultra_drawn(arcs: Dictionary[String, Vector2], winner: String, stop_angle: float, actor: CharacterActor) -> void:
	if actor.is_bot or match_controller._finished:
		return
	if online != null and (actor != player or online.spectating):
		if online.hosting:
			online.send_spin(actor, arcs, winner, stop_angle)
		return
	var wheel := UltraWheel.new()
	wheel.name = "UltraWheel_" + actor.participant_id
	hud.get_node("Root").add_child(wheel)
	wheel.landed.connect(local_players.pulse_selection if is_instance_valid(local_players) else hud.pulse_selection)
	wheel.present(actor, arcs, winner, stop_angle, local_players)
	match_controller.match_finished.connect(wheel.dismiss, CONNECT_ONE_SHOT)

func _on_rune_collected(actor: CharacterActor, amount: float) -> void:
	if actor.has_meta(&"ultra_wheel_spinning"):
		return
	var message := "符文 +%d 能量" % roundi(amount)
	_set_member_feedback(actor, message)
	if actor == player:
		hud.set_context_feedback(message)

func _add_head_direction_marker() -> void:
	if _head_direction_marker != null or king_head == null:
		return
	_head_direction_marker = Label3D.new()
	_head_direction_marker.name = "HeadDirectionMarker"
	_head_direction_marker.text = "▼ 国王头"
	_head_direction_marker.position = Vector3(0.0, 1.15, 0.0)
	_head_direction_marker.modulate = Color("f4b63e")
	_head_direction_marker.outline_size = 8
	_head_direction_marker.outline_modulate = Color("18324b")
	_head_direction_marker.font_size = 42
	_head_direction_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_head_direction_marker.no_depth_test = true
	_head_direction_marker.visible = false
	king_head.add_child(_head_direction_marker)

func _request_quick_reset() -> void:
	if _reset_requested or online != null:
		return
	_reset_requested = true
	get_tree().paused = false
	for action in ["move_forward", "move_back", "move_left", "move_right", "grab_left", "grab_right", "lift_arms", "jump", "lunge", "ultra", "talon_grab", "fore_skill"]:
		Input.action_release(action)
	for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber != null and is_instance_valid(grabber) and grabber.has_method("release"):
			grabber.release()
	call_deferred("_reload_current_scene")

func _reload_current_scene() -> void:
	if team_mode:
		_save_stage_handoff(preliminary_winners)
	if get_tree().reload_current_scene() != OK:
		_discard_stage_handoff()

func _on_match_finished(result: Dictionary) -> void:
	_stage_result = result
	if is_instance_valid(local_players):
		local_players.finish_players()
	var rune_spawner := get_node_or_null("RuneSpawner")
	if rune_spawner != null:
		rune_spawner.stop_spawning()
	for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber != null and grabber.has_method("release"):
			grabber.release()
		if grabber != null:
			grabber.process_mode = Node.PROCESS_MODE_DISABLED
	for controller in get_tree().get_nodes_in_group("player_controller"):
		if controller.has_method("_deactivate_input"):
			controller._deactivate_input()
		controller.process_mode = Node.PROCESS_MODE_DISABLED
	for bot_brain in get_tree().get_nodes_in_group("bot_brains"):
		bot_brain.process_mode = Node.PROCESS_MODE_DISABLED
	for actor in actors:
		actor.disable_actions()
		actor.process_mode = Node.PROCESS_MODE_DISABLED
	hud.show_result(result)
	if team_mode and match_controller.match_mode != "crown":
		if result.is_tie:
			hud.result_label.text += "\n本场平局 · 双方均未获得新技能"
		else:
			var mode := match_controller.match_mode
			hud.result_label.text += "\n胜队决赛技能 · %s\n开赛 %d 秒后 · %s" % [
				VictoryRewards.TITLES[mode], VictoryRewards.CHARGE_SECONDS, VictoryRewards.EFFECTS[mode]]
	print("PHASE 1 MATCH SUMMARY: ", event_log.summary())

func _process(delta: float) -> void:
	if _head_direction_marker != null:
		_head_direction_marker.visible = not match_controller._finished
		_head_direction_marker.text = "▼ 戴冠者" if king_head.state == HeadSystem.State.WORN else "▼ 国王头"
	if practice_mode:
		hud.set_mode_label("练习场")
	else:
		hud.set_time(match_controller.match_time_remaining)
	if round_objective != null and not match_controller._finished:
		hud.set_objective_status(round_objective.get_status_text())
	var left_status := _hand_status("left")
	var right_status := _hand_status("right")
	hud.set_pickup_visible(left_status == "head" or right_status == "head")
	hud.set_hand_status(left_status, right_status, player.get_node_or_null("PhysicalRig") != null and player.get_node("PhysicalRig").raised)
	if hud.has_method("set_grab_restriction"):
		hud.set_grab_restriction(player._both_hands_occupied(), player.abilities.is_eagle_flight_active())
	if hud.has_method("set_action_status"):
		var state_names := ["standing", "diving", "fallen", "getting_up"]
		hud.set_action_status(state_names[player.action_state], player._lunge_cooldown_remaining / Tuning.LUNGE_COOLDOWN)

func _on_head_worn(participant_id: String) -> void:
	for candidate in actors:
		candidate.set_carrier_enabled(candidate.participant_id == participant_id)
		if candidate.participant_id == participant_id:
			_drop_equipped_animal_head(candidate)
			candidate.get_node("Loadout").set_part("head", "")
	match_controller.set_carrier(participant_id)
	if participant_id == player.participant_id:
		hud.set_context_feedback("抓举完成 · 正式对局中戴冠即可得分" if practice_mode else "戴冠成功 · 开始计分", "knockoff")
	else:
		var carrier := _actor_by_id(participant_id)
		var same_team := carrier != null and carrier.team_id != "" and carrier.team_id == player.team_id
		hud.set_context_feedback("队友戴头 · 跟上保护" if same_team else "敌方戴头 · 追上去", "knockoff")

func _physics_process(_delta: float) -> void:
	_recover_out_of_bounds()
	_sync_held_head_participants()
	if not match_controller._finished and match_controller.match_mode == "crown":
		for actor in actors:
			if actor.is_bot or actor.has_meta("photo_frozen") or not actor.can_interact():
				continue
			if _head_is_at_crown(actor) and _actor_holds_head(actor):
				_wear_head(actor)
	if not match_controller._finished:
		for actor in actors:
			if actor.has_meta("photo_frozen") or not actor.can_interact():
				continue
			var rig := actor.get_node_or_null("PhysicalRig") as PhysicalRig
			if rig == null:
				continue
			for hand_name in ["LeftHandGrabber", "RightHandGrabber"]:
				var hand := rig.get_node_or_null(hand_name)
				var held_animal: RigidBody3D = hand.held_body if hand != null and is_instance_valid(hand.held_body) else null
				if held_animal == null or not held_animal.is_in_group("animal_heads"):
					continue
				if round_objective != null and held_animal.is_claimed(actor):
					continue
				var crown := rig.get_crown_position()
				if (held_animal.global_position.distance_to(crown) <= 0.6
						or (not actor.is_carrier and hand.raised_animal_touches_crown(crown))
						or _is_crowned_animal_approach(actor, held_animal, rig)):
					_equip_animal_head(actor, held_animal)
					break
	_check_lunge_contacts()

func _recover_out_of_bounds() -> void:
	if match_controller._finished:
		return
	for actor in actors:
		if actor.global_position.y >= Tuning.ACTOR_OUT_OF_BOUNDS_Y:
			continue
		var was_carrier := actor.is_carrier
		actor.set_carrier_enabled(false)
		actor.reset_from_out_of_bounds(spawn_positions[actor])
		if was_carrier:
			for candidate in actors:
				candidate.set_carrier_enabled(false)
			match_controller.clear_carrier()
			match_controller.last_loose_from_id = ""
			king_head.reset_to_drop()
	for animal in get_tree().get_nodes_in_group("animal_heads"):
		if is_instance_valid(animal) and animal.global_position.y < Tuning.HEAD_OUT_OF_BOUNDS_Y:
			animal.call("recover_from_out_of_bounds")

func _wear_head(actor: CharacterActor) -> void:
	if match_controller.match_mode != "crown" or match_controller._finished or not actor.can_interact() or king_head.state == HeadSystem.State.WORN:
		return
	king_head.release_all_grabbers()
	for candidate in actors:
		candidate.set_carrier_enabled(candidate == actor)
	king_head.attach_to_carrier(actor.participant_id, actor)

func _drop_equipped_animal_head(actor: CharacterActor) -> AnimalHead:
	var loadout = actor.get_node("Loadout")
	var species: String = loadout.get_part("head")
	if species == "":
		return null
	var cat_visual := actor.get_node_or_null("CatVisual")
	var source: MeshInstance3D
	if cat_visual != null and cat_visual.has_method("get_head_mesh"):
		source = cat_visual.get_head_mesh()
	elif species == "cat" and cat_visual != null:
		source = cat_visual.find_child("Cat_Head", true, false) as MeshInstance3D
	if source == null or source.mesh == null:
		return null
	var animal := AnimalHeadScene.instantiate() as AnimalHead
	animal.set("species", species)
	add_child(animal)
	animal.set_visual(source)
	var clear_offset := actor.global_basis.x.normalized() * 1.4
	animal.place_beside_wearer(actor, clear_offset)
	animal.set("drop_origin", spawn_positions[actor] + clear_offset + Vector3.UP)
	loadout.set_part("head", "")
	return animal

func _equip_animal_head(actor: CharacterActor, animal: RigidBody3D) -> void:
	if match_controller._finished or animal.is_queued_for_deletion() or animal.has_meta("held_by_crab") or not actor.can_interact():
		return
	var loadout = actor.get_node("Loadout")
	var species := str(animal.get("species"))
	if not CharacterLoadout.SPECIES.has(species):
		return
	if actor.is_carrier:
		if king_head.state != HeadSystem.State.WORN or king_head.carrier_node != actor:
			return
		var rig := actor.get_node_or_null("PhysicalRig") as PhysicalRig
		var crown_offset := animal.global_position - _crown_position(actor)
		if crown_offset.length() > 0.6 and not _is_crowned_animal_approach(actor, animal, rig):
			return
		king_head.global_position = _crown_position(actor) + actor.global_basis.x.normalized() * 1.4
		_drop_head(actor, Vector3.ZERO)
	if loadout.get_part("head") != "":
		_drop_equipped_animal_head(actor)
		if loadout.get_part("head") != "":
			return
	for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber.has_method("is_holding") and grabber.is_holding(animal):
			grabber.release(true)
	loadout.set_part("head", species)
	animal.queue_free()

func _crown_position(actor: CharacterActor) -> Vector3:
	var rig := actor.get_node_or_null("PhysicalRig")
	return rig.get_crown_position() if rig != null and rig.has_method("get_crown_position") else actor.global_position + Vector3.UP * 1.25

func _is_crowned_animal_approach(actor: CharacterActor, animal: RigidBody3D, rig: PhysicalRig) -> bool:
	if not actor.is_carrier or king_head.state != HeadSystem.State.WORN or king_head.carrier_node != actor or rig == null or not rig.raised:
		return false
	var offset := animal.global_position - _crown_position(actor)
	var horizontal := Vector2(offset.x, offset.z).length()
	var low_approach := horizontal <= 0.6 and offset.y >= -CROWNED_ANIMAL_SWAP_RADIUS and offset.y <= 0.4
	var side_contact := horizontal <= CROWNED_ANIMAL_SWAP_RADIUS and absf(offset.y) <= 0.4
	if low_approach or side_contact:
		return true
	# A large incoming head can meet the crown shell before either centre gets close.
	if horizontal > king_head.shell_radius() + 0.5 or absf(offset.y) > 0.4:
		return false
	for side in ["left", "right"]:
		var hand := rig.get_node("%sHandGrabber" % side.capitalize()) as HandGrabber
		if hand.is_holding(animal) and absf(rig.get_hand_position(side).y - _crown_position(actor).y) <= 0.4:
			return true
	return false


func _actor_holds_head(actor: CharacterActor, side: String = "") -> bool:
	var rig: PhysicalRig = actor.get_node_or_null("PhysicalRig") as PhysicalRig if is_instance_valid(actor) else null
	if rig == null:
		return false
	var hands := [rig.get_node_or_null("LeftHandGrabber"), rig.get_node_or_null("RightHandGrabber")]
	if side == "right":
		hands = [hands[1]]
	elif side == "left":
		hands = [hands[0]]
	for hand in hands:
		if hand != null and hand.has_method("is_holding") and hand.is_holding(king_head):
			return true
	return false

func _hand_status(side: String) -> String:
	var rig := player.get_node_or_null("PhysicalRig")
	var hand := rig.get_node_or_null("%sHandGrabber" % side.capitalize()) if rig != null else null
	if hand == null or not is_instance_valid(hand) or hand.held_body == null:
		return "free"
	if hand.held_body == king_head or hand.held_body is AnimalHead:
		return "head"
	if hand.has_method("get_player_target_actor") and hand.get_player_target_actor() != null:
		return "player"
	return str(hand.held_body.name)

func _head_is_at_player_crown() -> bool:
	return _head_is_at_crown(player)

func _head_is_at_crown(actor: CharacterActor) -> bool:
	var rig: PhysicalRig = actor.get_node_or_null("PhysicalRig") as PhysicalRig if is_instance_valid(actor) else null
	var crown: Vector3 = rig.get_crown_position() if rig != null else actor.global_position + Vector3.UP * 1.25
	var offset := king_head.global_position - crown
	var horizontal := Vector2(offset.x, offset.z).length()
	return horizontal <= 0.6 and absf(offset.y) <= 0.4

func _drop_head(from_actor: CharacterActor, push_velocity: Vector3) -> void:
	if not from_actor.is_carrier:
		return
	from_actor.set_carrier_enabled(false)
	king_head.detach_from_carrier(push_velocity)

func _on_lunge_started(actor: CharacterActor) -> void:
	_spawn_lunge_direction_marker(actor)
	if actor == player:
		hud.set_context_feedback("飞扑起势 · 前方", "lunge")
	if match_controller._finished:
		return
	if actor.is_carrier and king_head.state == HeadSystem.State.WORN and king_head.carrier_node == actor:
		_drop_head(actor, actor.velocity)

func _spawn_lunge_direction_marker(actor: CharacterActor) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var direction := actor._locked_lunge_direction
	if direction.length_squared() < 0.01:
		direction = -actor.global_basis.z
	var marker := Label3D.new()
	marker.name = "LungeDirectionMarker"
	marker.text = "➤"
	marker.font_size = 56
	marker.modulate = Color("f4b63e") if actor.is_carrier else (Color("ff8066") if actor.team_id == "coral" else Color("55c6b2"))
	marker.outline_size = 8
	marker.outline_modulate = Color("18324b")
	marker.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	marker.no_depth_test = true
	marker.pixel_size = 0.014
	marker.top_level = true
	marker.process_mode = Node.PROCESS_MODE_PAUSABLE
	actor.add_child(marker)
	# The glyph points along its local +X. Lay it on the ground ahead of
	# the launch position, independent of the actor's rotation during impact.
	marker.global_position = actor.global_position + direction * 1.0 + Vector3.DOWN * 0.84
	marker.global_basis = Basis(Vector3.UP, atan2(-direction.z, direction.x)) * Basis(Vector3.RIGHT, -PI * 0.5)
	var fade := marker.create_tween()
	fade.tween_property(marker, "modulate:a", 0.0, 0.22).set_delay(0.16)
	fade.tween_callback(marker.queue_free)

func _check_lunge_contacts() -> void:
	if match_controller._finished:
		return
	for attacker in actors:
		if attacker.has_meta("photo_frozen") or not attacker.is_lunging():
			continue
		for target in actors:
			if target == attacker:
				continue
			if attacker.team_id != "" and attacker.team_id == target.team_id:
				continue
			if attacker.global_position.distance_to(target.global_position) > 1.2:
				continue
			if _lunge_path_blocked(attacker, target):
				continue
			var contact_direction := target.global_position - attacker.global_position
			contact_direction.y = 0.0
			if contact_direction.length_squared() < 0.0001:
				contact_direction = attacker._locked_lunge_direction
			contact_direction.y = 0.0
			if contact_direction.length_squared() < 0.0001:
				contact_direction = attacker.velocity
				contact_direction.y = 0.0
			if contact_direction.length_squared() < 0.0001:
				continue
			contact_direction = contact_direction.normalized()
			var attacker_motion := attacker.pre_move_velocity()
			var target_motion := target.pre_move_velocity()
			var closing_speed := maxf(0.0, (attacker_motion - target_motion).dot(contact_direction))
			if closing_speed <= 0.01 or not attacker.begin_lunge_contact(target):
				continue
			if target.abilities.ram_crab.block_contact(attacker):
				continue
			# Only the attacker's own forward momentum can dislodge its head.
			var self_impact := minf(closing_speed, attacker_motion.dot(contact_direction))
			var attacker_loadout := attacker.get_node("Loadout")
			var attacker_species_before := str(attacker_loadout.get_part("head"))
			if self_impact >= Tuning.ANIMAL_HEAD_LUNGE_IMPACT_THRESHOLD:
				_drop_equipped_animal_head(attacker)
			var attacker_lost_animal_head := attacker_species_before != "" and str(attacker_loadout.get_part("head")) == ""
			var target_was_carrier := target.is_carrier
			if victory_rewards != null and victory_rewards.consume_roll(attacker, target):
				impact_confirmed.emit(attacker, target, closing_speed)
				continue
			target.receive_lunge(attacker, closing_speed)
			if attacker_lost_animal_head and target_was_carrier and not target.is_carrier:
				lunge_double_head_drop.emit(attacker, target)

func _lunge_path_blocked(attacker: CharacterActor, target: CharacterActor) -> bool:
	var from := attacker.global_position + Vector3.UP * 0.1
	var to := target.global_position + Vector3.UP * 0.1
	var query := PhysicsRayQueryParameters3D.create(from, to, LUNGE_COVER_LAYER)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _sync_held_head_participants() -> void:
	if match_controller._finished or match_controller.match_mode != "crown":
		return
	for actor in actors:
		match_controller.set_score_blocked(actor.participant_id, actor.is_ultra_active())
	var holders: Array[String] = []
	if team_mode and king_head.state == HeadSystem.State.LOOSE:
		for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
			if grabber.get("held_body") != king_head:
				continue
			var rig := grabber.get_parent()
			var actor := rig.get_parent() as CharacterActor if rig != null else null
			if actor != null and actors.has(actor) and not holders.has(actor.participant_id):
				holders.append(actor.participant_id)
		if king_head.has_meta("talon_holder"):
			var talon_holder: Variant = king_head.get_meta("talon_holder")
			if is_instance_valid(talon_holder) and talon_holder.has_method("is_carrying") and talon_holder.is_carrying(king_head):
				var actor := talon_holder.get("actor") as CharacterActor
				if actor != null and actors.has(actor) and not holders.has(actor.participant_id):
					holders.append(actor.participant_id)
	match_controller.set_held_participants(holders)
	if team_mode and hud.has_method("set_scoring_status"):
		var status := ""
		if king_head.state == HeadSystem.State.WORN:
			var carrier := _actor_by_id(match_controller.current_carrier_id)
			status = "Ultra暂停计分" if carrier != null and carrier.is_ultra_active() else "佩戴计分中"
		if king_head.state == HeadSystem.State.LOOSE and holders.size() > 1:
			status = "争持中 · 合法性暂停"
		elif king_head.state == HeadSystem.State.LOOSE and holders.size() == 1:
			var holder := _actor_by_id(holders[0])
			if holder != null and holder.is_ultra_active():
				status = "Ultra暂停计分"
			else:
				status = "抓稳后计分" if match_controller._hold_stability_time < MatchController.HOLD_STABILITY_SECONDS else "半速计分"
		elif king_head.state == HeadSystem.State.LOOSE:
			status = "国王头待争夺"
		hud.set_scoring_status(status, holders[0] if holders.size() == 1 else "")

func _actor_by_id(participant_id: String) -> CharacterActor:
	for actor in actors:
		if actor.participant_id == participant_id:
			return actor
	return null

func _show_impact(attacker: CharacterActor, target: Node3D, speed: float) -> void:
	if target is CharacterActor and (online == null or online.hosting):
		match_controller.record_contact(attacker.participant_id, target.participant_id, false)
	_spawn_contact_effect(attacker, target, speed >= Tuning.KNOCKOFF_IMPACT_THRESHOLD, false)

func _show_block(attacker: CharacterActor, defender: CharacterActor) -> void:
	if online == null or online.hosting:
		match_controller.record_contact(attacker.participant_id, defender.participant_id, true)
	_spawn_contact_effect(attacker, defender, false, true)

func _spawn_contact_effect(attacker: CharacterActor, target: Node3D, heavy: bool, blocked: bool) -> void:
	if match_controller._finished:
		return
	var burst := ImpactBurstScene.instantiate() as MeshInstance3D
	if blocked:
		burst.name = "GuardFlash"
	add_child(burst)
	# Flash on the near side of the target, even for a long-range throw.
	var travel := target.global_position - attacker.global_position
	if target is CharacterActor:
		var body := target.get_node("CollisionShape3D").shape as CapsuleShape3D
		burst.global_position = target.global_position - (travel * 0.5).limit_length(body.radius) + Vector3.UP * 0.18
	else:
		burst.global_position = target.global_position - travel.limit_length(0.32)
	var material := burst.material_override as ShaderMaterial
	material.set_shader_parameter("heavy", heavy)
	material.set_shader_parameter("blocked", blocked)
	material.set_shader_parameter("travel", travel.normalized())
	material.set_shader_parameter("accent", Color("f97964") if attacker.team_id == "coral" else Color("67d3c7"))
	var tween := burst.create_tween()
	tween.tween_property(material, "shader_parameter/progress", 1.0, 0.25 if heavy or blocked else 0.17)
	tween.tween_callback(burst.queue_free)

func _on_lunge_hit(attacker: CharacterActor, target: CharacterActor, impact: float) -> void:
	var was_carrier := target.is_carrier
	var direct := impact >= Tuning.KNOCKOFF_IMPACT_THRESHOLD
	if was_carrier and direct:
		var push := (target.global_position - attacker.global_position).normalized() * impact
		_drop_head(target, push)
	elif was_carrier and target.falling_from_lunge:
		_drop_head(target, target.velocity)
	elif round_objective != null and direct:
		_drop_equipped_animal_head(target)
	var lost_crown := was_carrier and not target.is_carrier
	if lost_crown:
		var chips := CrownChipsScene.instantiate() as CPUParticles3D
		add_child(chips)
		chips.global_position = king_head.global_position
		chips.direction = (king_head.linear_velocity.normalized() + Vector3.UP).normalized()
		chips.finished.connect(chips.queue_free)
		chips.emitting = true
	var outcome := "retained" if was_carrier else "hit"
	if lost_crown:
		outcome = "direct_drop" if direct else "fall_drop"
	lunge_resolved.emit(attacker, target, impact, outcome)
	_show_lunge_feedback(attacker, target, outcome)

func _show_lunge_feedback(attacker: CharacterActor, target: CharacterActor, outcome: String) -> void:
	var lost_crown := outcome in ["direct_drop", "fall_drop"]
	var hit := "身体命中"
	var received := "受到撞击 · " + ("倒地" if target.action_state == CharacterActor.ActionState.FALLEN else "稳住")
	if lost_crown:
		var direct := outcome == "direct_drop"
		hit = "重击 · 直接掉冠" if direct else "命中 · 倒地掉冠"
		received = "被重击 · 掉冠" if direct else "受撞 · 倒地掉冠"
	elif outcome == "retained":
		hit = "身体命中 · 未掉冠"
	if not attacker.is_bot:
		_set_member_feedback(attacker, hit)
	if not target.is_bot:
		_set_member_feedback(target, received)
	if attacker == player or target == player:
		hud.set_context_feedback(hit if attacker == player else received, "knockoff" if lost_crown else "hit")

func _on_severe_fall(actor: CharacterActor) -> void:
	# A lunge resolves both the drop and its feedback once, after the fall.
	if actor.falling_from_lunge:
		return
	if actor == player:
		hud.set_context_feedback("倒地 · 等待起身", "hit")
	if actor.is_carrier:
		_drop_head(actor, actor.velocity)

func _on_lunge_blocked(actor: CharacterActor) -> void:
	_set_member_feedback(actor, "双手占用 · 飞扑受阻")
	if actor == player:
		hud.set_context_feedback("飞扑受阻 · 双手均已占用", "blocked")

func _on_grip_secured(hand: Node) -> void:
	if hand == null or not is_instance_valid(hand):
		return
	var actor := hand.get_parent().get_parent() as CharacterActor
	var hand_name := "左手" if str(hand.get("side")) == "left" else "右手"
	var held: Node = hand.get("held_body") as Node
	var secured := "%s抓稳%s" % [hand_name, "王冠" if held == king_head else "动物头" if held is AnimalHead else "物件"]
	_set_member_feedback(actor, secured)
	if actor == player:
		hud.set_context_feedback(secured, "grab")

func _set_member_feedback(actor: CharacterActor, text: String) -> void:
	if actor == null or not is_instance_valid(actor) or not is_instance_valid(local_players):
		return
	if local_players.has_method("set_member_feedback"):
		local_players.set_member_feedback(actor, text)

func _on_grip_released(actor: CharacterActor, side: String) -> void:
	if not is_instance_valid(hud) or not hud.is_inside_tree():
		return
	var message := "左手松开" if side == "left" else "右手松开"
	_set_member_feedback(actor, message)
	if actor == player:
		hud.set_context_feedback(message, "release")
