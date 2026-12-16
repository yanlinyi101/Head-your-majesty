extends SceneTree
## Local event sheet for an observed match. F9 marks a moment for the observer.

var game: Node
var file: FileAccess
var previous_leader := ""
var previous_holders: Array = []
var marked := false

func _initialize() -> void:
	scene_changed.connect(_on_scene_changed)
	change_scene_to_file.call_deferred("res://scenes/TeamMain.tscn")

func _on_scene_changed() -> void:
	if file:
		file.close()
		file = null
	game = current_scene
	if not game or game.scene_file_path != "res://scenes/TeamMain.tscn":
		return
	var folder := ProjectSettings.globalize_path("user://playtests")
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("match-%s-%d.jsonl" % [Time.get_datetime_string_from_system().replace(":", "-"), Time.get_ticks_msec()])
	file = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_error("Could not open local observation log at " + path)
		return
	previous_leader = ""
	previous_holders = []
	marked = false
	print("PLAYTEST OBSERVATION ", path)
	var head := game.get_node("KingHead") as HeadSystem
	head.worn.connect(func(id): _write("crown_worn", {"actor": id}))
	head.loosened.connect(func(id): _write("crown_lost", {"actor": id}))
	game.match_controller.team_score_changed.connect(_score_changed)
	game.match_controller.match_finished.connect(func(result): _write("finish", result))
	_write("start")

func _score_changed(_team: String, _score: int) -> void:
	var scores: Dictionary = game.match_controller.team_scores
	var margin := int(scores.get("coral", 0)) - int(scores.get("teal", 0))
	if margin == 0:
		return
	var leader := "coral" if margin > 0 else "teal"
	if leader != previous_leader:
		_write("first_lead" if previous_leader.is_empty() else "lead_change", {"team": leader})
	previous_leader = leader

func _process(_delta: float) -> bool:
	if file and is_instance_valid(game) and not game.match_controller._finished:
		var holders: Array = game.match_controller._held_participants.duplicate()
		holders.sort()
		if holders != previous_holders:
			previous_holders = holders
			_write("holders", {"ids": holders})
		var down := Input.is_physical_key_pressed(KEY_F9)
		if down and not marked:
			var positions := {}
			for actor: CharacterActor in game.actors:
				positions[actor.participant_id] = {
					"x": snappedf(actor.position.x, 0.1), "z": snappedf(actor.position.z, 0.1),
					"speed": snappedf(Vector2(actor.velocity.x, actor.velocity.z).length(), 0.1)}
			_write("observer_mark", {"carrier": game.match_controller.current_carrier_id, "actors": positions})
		marked = down
	return false

func _write(kind: String, data: Dictionary = {}) -> void:
	if not file or not is_instance_valid(game):
		return
	var entry := {"event": kind, "remaining_s": snappedf(game.match_controller.match_time_remaining, 0.01),
		"scores": game.match_controller.team_scores, "humans": game.local_players.members.size(),
		"payload": data}
	file.store_line(JSON.stringify(entry))
	file.flush()
