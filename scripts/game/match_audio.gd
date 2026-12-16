extends Node

signal cue_played(cue: StringName)

const CLIPS := {
	&"grip": preload("res://assets/audio/actions/grip.ogg"),
	&"wear": preload("res://assets/audio/actions/wear.ogg"),
	&"swish": preload("res://assets/audio/actions/swish.wav"),
	&"miss": preload("res://assets/audio/actions/miss.ogg"),
	&"body_hit": preload("res://assets/audio/actions/body-hit.ogg"),
	&"heavy_hit": preload("res://assets/audio/actions/heavy-hit.ogg"),
	&"drop": preload("res://assets/audio/actions/crown-drop.ogg"),
	&"land": preload("res://assets/audio/actions/land.ogg"),
	&"roll": preload("res://assets/audio/actions/roll-tock.ogg"),
	&"gasp": preload("res://assets/audio/crowd/gasp.wav"),
	&"cheer": preload("res://assets/audio/crowd/vocal-cheer.wav"),
	&"curtain": preload("res://assets/audio/actions/curtain.ogg"),
}
const LEVELS := {&"grip": -11., &"wear": -7., &"swish": -13., &"miss": -16.,
	&"body_hit": -10., &"heavy_hit": -5., &"drop": -7., &"land": -13.,
	&"roll": -21., &"gasp": -9., &"cheer": -6., &"curtain": -7.}
const MAIN_MUSIC := preload("res://assets/audio/puppets-late-answer.ogg")
const FOUNTAIN := preload("res://assets/audio/square.ogg")

@onready var _head: HeadSystem = $"../KingHead"
@onready var _director: SpectatorDirector = $"../SpectatorDirector"
var _actors: Array[CharacterActor] = []
var _players := {}
var _last_play_frame := {}
var _pending_miss := {}
var _was_grounded := {}
var _roll_phase := 0.0
var _ended := false
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer

func _ready() -> void:
	for cue: StringName in CLIPS:
		_players[cue] = _player(CLIPS[cue], LEVELS[cue])
	_music = _player(MAIN_MUSIC, -16.0)
	_ambience = _player(FOUNTAIN, -18.0)
	_music.play()
	_ambience.play()
	for child in get_parent().get_children():
		if child is CharacterActor:
			var actor := child as CharacterActor
			_actors.append(actor)
			_was_grounded[actor] = actor.is_on_floor()
			actor.lunge_started.connect(_on_lunge)
			for hand in actor.get_node("PhysicalRig").get_children():
				if hand is HandGrabber:
					hand.grip_secured.connect(_play.bind(&"grip"))
	_head.worn.connect(func(_id): _play(&"wear"))
	_head.loosened.connect(func(_id): _play(&"drop"))
	_head.landed.connect(_play.bind(&"land"))
	_director.reaction_started.connect(_on_reaction)
	var game := get_parent()
	game.impact_confirmed.connect(_on_impact)
	if game.has_signal("lunge_double_head_drop"):
		game.lunge_double_head_drop.connect(_on_lunge_double_head_drop)
	$"../MatchController".match_finished.connect(_on_finished)

func _player(stream: AudioStream, level: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = level
	add_child(player)
	return player

func _play(cue: StringName) -> void:
	if _ended and cue != &"curtain":
		return
	var frame := Engine.get_physics_frames()
	# A split-screen match has one audience. Let near-simultaneous contacts
	# share a transient rather than restarting the same sample mid-attack.
	if frame - int(_last_play_frame.get(cue, -1000)) <= 2:
		return
	_last_play_frame[cue] = frame
	(_players[cue] as AudioStreamPlayer).play()
	cue_played.emit(cue)

func _on_lunge(actor: CharacterActor) -> void:
	_pending_miss[actor] = true
	_play(&"swish")

func _on_impact(attacker: CharacterActor, _target: Node3D, impact: float) -> void:
	_pending_miss.erase(attacker)
	var heavy := impact >= Tuning.KNOCKOFF_IMPACT_THRESHOLD
	if heavy:
		# Give the transient priority. The normal mix ramps back in _physics_process.
		_music.volume_db = -25.0
	_play(&"heavy_hit" if heavy else &"body_hit")

func _on_lunge_double_head_drop(_attacker: CharacterActor, _target: CharacterActor) -> void:
	_play(&"cheer")

func _on_reaction(kind: String) -> void:
	if kind == "drop":
		_play(&"gasp")

func _on_finished(_result: Dictionary) -> void:
	if _ended:
		return
	_ended = true
	for player: AudioStreamPlayer in _players.values():
		player.stop()
	_music.stop()
	_ambience.stop()
	_play(&"curtain")

func _physics_process(delta: float) -> void:
	if _ended:
		return
	for actor in _actors:
		var grounded := actor.is_on_floor()
		if grounded and not _was_grounded[actor] and actor.pre_move_velocity().y < -2.5:
			_play(&"land")
		_was_grounded[actor] = grounded
		if _pending_miss.has(actor) and not actor.is_lunging():
			_pending_miss.erase(actor)
			_play(&"miss")
	_update_rolling(delta)
	var crowded := _director.is_contested()
	_music.volume_db = move_toward(_music.volume_db, -23.0 if crowded else -16.0, 26.0 * delta)

func _update_rolling(delta: float) -> void:
	var speed := Vector2(_head.linear_velocity.x, _head.linear_velocity.z).length()
	if _head.state == HeadSystem.State.LOOSE and speed > 0.65 and not _head.sleeping and not _head.is_grabbed():
		if _head.get_contact_count() > 0:
			var down := _head.global_position + Vector3.DOWN * (_head.shell_radius() + 0.16)
			var ray := PhysicsRayQueryParameters3D.create(_head.global_position, down, _head.collision_mask, [_head.get_rid()])
			var floor_hit := _head.get_world_3d().direct_space_state.intersect_ray(ray)
			if floor_hit.get("collider") is StaticBody3D and (floor_hit.normal as Vector3).y > 0.5:
				_roll_phase += speed * delta
				if _roll_phase >= 0.60:
					_roll_phase = fmod(_roll_phase, 0.60)
					(_players[&"roll"] as AudioStreamPlayer).pitch_scale = clampf(.70 + .055 * speed, .75, 1.35)
					_play(&"roll")
				return
	_roll_phase = 0.0
