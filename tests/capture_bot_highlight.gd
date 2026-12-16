extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const BotBrainScript := preload("res://scripts/characters/bot_brain.gd")

var _game: Node
var _events: Array[String] = []
var _start_tick := 0
var _stage_combat := false
var _seed := 1
var _leader := ""
var _got_reversal := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_stage_combat = args.has("--staged")
	for arg in args:
		if arg.begins_with("--seed="):
			_seed = arg.trim_prefix("--seed=").to_int()
	seed(_seed)
	_start_tick = Engine.get_physics_frames()
	_game = TeamScene.instantiate()
	root.add_child(_game)
	await process_frame
	await physics_frame
	# Give the existing player the same real BotBrain decision loop as the other actors.
	var player := _game.get_node("Player")
	_game.get_node("PlayerController").set_physics_process(false)
	player.is_bot = true
	var brain := BotBrainScript.new()
	brain.name = "RecordedPlayerBrain"
	brain.actor_path = NodePath("../Player")
	brain.player_path = NodePath("../Player")
	brain.head_path = NodePath("../KingHead")
	_game.add_child(brain)
	if _stage_combat:
		_game.get_node("Player").global_position = Vector3(-1.2, 2.5, 0.0)
		_game.get_node("ally_1").global_position = Vector3(-1.2, 2.5, 1.0)
		_game.get_node("Bot").global_position = Vector3(1.2, 2.5, 0.0)
		_game.get_node("bot_2").global_position = Vector3(1.2, 2.5, 1.0)
		_game.get_node("KingHead").global_position = Vector3(0.0, 2.0, 0.0)
		_events.append("0.00 staged close formation; challengers additionally steer and request nearby lunges")
	_game.king_head.worn.connect(_on_worn)
	_game.king_head.loosened.connect(_on_loosened)
	_game.king_head.reset_to_center.connect(func(): _events.append("%s crown_reset" % _stamp()))
	for actor: CharacterActor in _game.actors:
		actor.lunge_hit.connect(func(source, target, impulse):
			_events.append("%s hit %s -> %s impact=%.2f" % [_stamp(), source.participant_id, target.participant_id, impulse]))
	_game.match_controller.team_score_changed.connect(_on_team_score)
	_game.match_controller.match_finished.connect(_on_finished)
	for tick in range(10860):
		await physics_frame
		var offset: Vector3 = _game.king_head.global_position - player.global_position
		var camera_controls := _game.get_node("PlayerController")
		if Vector2(offset.x, offset.z).length() > 1.0:
			camera_controls._yaw = lerp_angle(camera_controls._yaw, atan2(-offset.x, -offset.z), 0.09)
		camera_controls._update_camera(1.0 / Engine.physics_ticks_per_second)
		if _game.match_controller._finished or _got_reversal:
			break
	for tick in 90:
		await physics_frame
	_write_log("strict_reversal" if _got_reversal else "finish")
	quit(0)

func _process(_delta: float) -> bool:
	if not _stage_combat or _game == null or not is_instance_valid(_game):
		return false
	var controller := _game.get_node_or_null("MatchController")
	if controller == null or bool(controller.get("_finished")):
		return false
	var carrier_id := str(controller.current_carrier_id)
	if carrier_id == "":
		return false
	var carrier: CharacterBody3D = _game.call("_actor_by_id", carrier_id)
	if carrier == null:
		return false
	for id in ["player", "ally_1", "bot_1", "bot_2"]:
		var actor: CharacterBody3D = _game.call("_actor_by_id", id)
		if actor == null or actor == carrier or actor.team_id == carrier.team_id:
			continue
		var delta := carrier.global_position - actor.global_position
		delta.y = 0.0
		if delta.length_squared() > 0.04:
			actor.set_move_direction(delta.normalized())
		if delta.length() <= 2.4:
			actor.request_lunge()
	return false

func _stamp() -> String:
	return "%.2f" % (float(Engine.get_physics_frames() - _start_tick) / Engine.physics_ticks_per_second)

func _on_worn(id: String) -> void:
	_events.append("%s worn %s team=%s scores=%s" % [_stamp(), id, _team_for(id), str(_game.match_controller.team_scores)])

func _on_loosened(id: String) -> void:
	_events.append("%s loosened %s scores=%s" % [_stamp(), id, str(_game.match_controller.team_scores)])

func _on_team_score(id: String, score: int) -> void:
	_events.append("%s score team=%s value=%d totals=%s" % [_stamp(), id, score, str(_game.match_controller.team_scores)])
	var scores: Dictionary = _game.match_controller.team_scores
	if scores.coral != scores.teal:
		var lead := "coral" if scores.coral > scores.teal else "teal"
		if _leader != "" and _leader != lead:
			_got_reversal = true
			_events.append("%s strict_reversal %s" % [_stamp(), lead])
		_leader = lead

func _on_finished(result: Dictionary) -> void:
	_events.append("%s finished %s" % [_stamp(), str(result)])

func _team_for(id: String) -> String:
	var actor: Node = _game.call("_actor_by_id", id)
	return str(actor.team_id) if actor != null else "unknown"

func _write_log(reason: String) -> void:
	var output_dir := OS.get_temp_dir() if DisplayServer.get_name() == "headless" else ProjectSettings.globalize_path("res://artifacts/match-presentation")
	var path := output_dir.path_join("hym-%s-seed-%d.txt" % ["staged" if _stage_combat else "natural", _seed])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_line("reason=" + reason)
	file.store_line("TeamMain; four BotBrain participants; gameplay seconds; seed=%d staged=%s" % [_seed, _stage_combat])
	for event in _events:
		file.store_line(event)
	print("CAPTURE ", reason, " ", path)
