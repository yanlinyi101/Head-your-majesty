extends Node

signal cue_played(cue: StringName)

const CLIPS := {
	&"grip": preload("res://assets/audio/actions/grip.ogg"),
	&"wear": preload("res://assets/audio/actions/wear.ogg"),
	&"equip": preload("res://assets/audio/actions/head-snap.wav"),
	&"rune": preload("res://assets/audio/actions/wheel-land.wav"),
	&"ultra": preload("res://assets/audio/actions/ultra-release.wav"),
	&"shutter": preload("res://assets/audio/actions/shutter.wav"),
	&"tick": preload("res://assets/audio/actions/wheel-click.wav"),
	&"point": preload("res://assets/audio/actions/counter-bell.wav"),
	&"photo_score": preload("res://assets/audio/actions/wheel-land.wav"),
	&"swish": preload("res://assets/audio/actions/paper-rush.wav"),
	&"miss": preload("res://assets/audio/actions/paper-flop.wav"),
	&"body_hit": preload("res://assets/audio/actions/puppet-tap.wav"),
	&"heavy_hit": preload("res://assets/audio/actions/puppet-smash.wav"),
	&"block": preload("res://assets/audio/actions/claw-block.wav"),
	&"pins": preload("res://assets/audio/actions/pins.wav"),
	&"delivery": preload("res://assets/audio/actions/counter-bell.wav"),
	&"drop": preload("res://assets/audio/actions/crown-drop.ogg"),
	&"land": preload("res://assets/audio/actions/land.ogg"),
	&"roll": preload("res://assets/audio/actions/roll-tock.ogg"),
	&"gasp": preload("res://assets/audio/crowd/gasp.wav"),
	&"cheer": preload("res://assets/audio/crowd/balcony.wav"),
	&"curtain": preload("res://assets/audio/actions/curtain.ogg"),
}
const LEVELS := {&"grip": -12., &"wear": -10., &"equip": -13., &"rune": -13.,
	&"ultra": -10., &"shutter": -7., &"tick": -11., &"point": -17., &"photo_score": -12.,
	&"swish": -17., &"miss": -17., &"body_hit": -9., &"heavy_hit": -6., &"block": -8.,
	&"pins": -6., &"delivery": -9., &"drop": -9., &"land": -14.,
	&"roll": -22., &"gasp": -13., &"cheer": -11., &"curtain": -9.}
const GAP_FRAMES := {&"pins": 16, &"roll": 5, &"land": 6, &"swish": 5, &"grip": 5, &"cheer": 60, &"gasp": 48}
const MAIN_MUSIC := preload("res://assets/audio/puppets-late-answer.ogg")
const FOUNTAIN := preload("res://assets/audio/square.ogg")

@onready var _head: HeadSystem = $"../KingHead"
@onready var _director: SpectatorDirector = get_node_or_null("../SpectatorDirector")
@onready var _rules: MatchController = $"../MatchController"
var _actors: Array[CharacterActor] = []
var _players := {}
var _last_play_frame := {}
var _heard_scores := {}
var _photo_delay := 0.0
var _pending_miss := {}
var _was_grounded := {}
var _roll_phase := 0.0
var _duck_remaining := 0.0
var _gasp_remaining := 0.0
var _last_second := 0
var _pitch_rng := RandomNumberGenerator.new()
var _ended := false
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer

func _ready() -> void:
	for cue: StringName in CLIPS:
		_players[cue] = _player(CLIPS[cue], LEVELS[cue])
		_players[cue].max_polyphony = 2
	_music = _player(MAIN_MUSIC, -16.0)
	_ambience = _player(FOUNTAIN, -18.0)
	_music.play()
	_ambience.play()
	_head.worn.connect(func(_id): _play(&"wear"))
	_head.loosened.connect(_on_drop)
	_head.landed.connect(_play.bind(&"land"))
	var game := get_parent()
	game.impact_confirmed.connect(_on_impact)
	game.lunge_double_head_drop.connect(_on_lunge_double_head_drop)
	$"../RuneSpawner".rune_collected.connect(_on_rune)
	_rules.team_score_changed.connect(_on_team_score)
	if _rules.match_mode == "photo":
		_rules.score_changed.connect(_on_photo_score)
	_rules.match_finished.connect(_on_finished)
	game.ready.connect(_bind_roster, CONNECT_ONE_SHOT)

func _bind_roster() -> void:
	for actor: CharacterActor in get_parent().actors:
		_actors.append(actor)
		_was_grounded[actor] = actor.is_on_floor()
		actor.lunge_started.connect(_on_lunge)
		actor.abilities.state.released.connect(_on_ultra.bind(actor))
		actor.abilities.ram_crab.contact_blocked.connect(_on_block)
		actor.get_node("Loadout").slot_changed.connect(_on_slot_changed.bind(actor))
		for hand in actor.get_node("PhysicalRig").get_children():
			if hand is HandGrabber:
				hand.grip_secured.connect(_on_grip.bind(actor))
	var rewards: Node = get_parent().victory_rewards
	if rewards != null:
		rewards.activated.connect(_on_reward)

func _player(stream: AudioStream, level: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = level
	add_child(player)
	return player

func _play(cue: StringName, gain_db := 0.0, pitch := 1.0) -> void:
	if _ended and cue != &"curtain":
		return
	var frame := Engine.get_physics_frames()
	# A split-screen match has one audience. Let near-simultaneous contacts
	# share a transient rather than restarting the same sample mid-attack.
	var player: AudioStreamPlayer = _players[cue]
	var volume: float = LEVELS[cue] + gain_db
	if frame - int(_last_play_frame.get(cue, -1000)) < int(GAP_FRAMES.get(cue, 3)):
		# A background contact can arrive before a local one on the same tick.
		player.volume_db = maxf(player.volume_db, volume)
		return
	_last_play_frame[cue] = frame
	player.volume_db = volume
	player.pitch_scale = pitch
	player.play()
	cue_played.emit(cue)

func _local(actor: CharacterActor) -> bool:
	var game := get_parent()
	return actor == game.player if game.online != null else not actor.is_bot

func _on_grip(actor: CharacterActor) -> void:
	_play(&"grip", 0.0 if _local(actor) else -7.0, _pitch_rng.randf_range(0.94, 1.08))

func _on_slot_changed(slot: String, _old: String, species: String, actor: CharacterActor) -> void:
	if species != "" and _local(actor) and slot in ["head", "fore_left", "hind_left"]:
		_play(&"equip", 0.0 if slot == "head" else -3.0, 1.0 if slot == "head" else 1.22)

func _on_rune(actor: CharacterActor, _amount: float) -> void:
	if _local(actor) and not actor.has_meta(&"ultra_wheel_spinning"):
		_play(&"rune", 0.0, 1.32)

func _on_ultra(actor: CharacterActor) -> void:
	_play(&"ultra", 0.0 if _local(actor) else -7.0)

func _on_reward(actor: CharacterActor, mode: String) -> void:
	match mode:
		"photo": _play(&"shutter")
		"delivery": _play(&"swish", 0.0 if _local(actor) else -6.0, 1.25)
		"bowling":
			if _local(actor):
				_play(&"equip", 0.0, 0.82)

func _on_photo_score(id: String, score: int) -> void:
	if score <= int(_heard_scores.get(id, 0)):
		return
	_heard_scores[id] = score
	if _local(get_parent()._actor_by_id(id)):
		# Leave room for the shutter's two clicks, then confirm the print once.
		_photo_delay = 0.20

func _on_team_score(team: String, score: int) -> void:
	if score <= int(_heard_scores.get(team, 0)):
		return
	_heard_scores[team] = score
	match _rules.match_mode:
		"crown":
			var left := int(MatchController.TEAM_TARGET_SCORE) - score
			if left <= 0:
				return # The curtain owns the winning point.
			var local_team := _actors.any(func(actor): return actor.team_id == team and _local(actor))
			var pitch := 1.12 + 0.07 * ((score - 1) % 5)
			var gain := 0.0 if local_team else -7.0
			if left <= 5:
				pitch = 1.4 + 0.06 * (5 - left)
				gain += 3.0
			elif score % 5 == 0:
				gain += 4.0
			if _rules.match_time_remaining <= 5.0:
				gain -= 5.0
			_play(&"point", gain, pitch)
		"bowling":
			_play(&"pins", 0.0, _pitch_rng.randf_range(0.92, 1.08))
		"delivery":
			_play(&"delivery")

func _on_lunge(actor: CharacterActor) -> void:
	_pending_miss[actor] = true
	_play(&"swish", 0.0 if _local(actor) else -6.0, _pitch_rng.randf_range(0.94, 1.06))

func _on_block(attacker: CharacterActor, defender: CharacterActor) -> void:
	_pending_miss.erase(attacker)
	_play(&"block", 0.0 if _local(attacker) or _local(defender) else -5.0)

func _on_impact(attacker: CharacterActor, target: Node3D, impact: float) -> void:
	if _ended:
		return
	_pending_miss.erase(attacker)
	if target is CharacterActor and not target.is_lunging():
		_pending_miss.erase(target)
	var foreground := _local(attacker) or (target is CharacterActor and _local(target))
	var heavy := impact >= Tuning.KNOCKOFF_IMPACT_THRESHOLD
	if heavy and foreground:
		_duck_remaining = 0.09
		_music.volume_db = -25.0
	var strength := clampf(impact / 17.0, 0.0, 1.0)
	var gain := lerpf(-3.0, 1.5, strength) - (0.0 if foreground else 5.0)
	var pitch := lerpf(1.09, 0.94, strength) * _pitch_rng.randf_range(0.97, 1.03)
	_play(&"heavy_hit" if heavy else &"body_hit", gain, pitch)

func _on_lunge_double_head_drop(_attacker: CharacterActor, _target: CharacterActor) -> void:
	_gasp_remaining = 0.0
	(_players[&"gasp"] as AudioStreamPlayer).stop()
	_play(&"cheer")

func _on_drop(previous_carrier: String) -> void:
	_play(&"drop")
	if _director == null or previous_carrier == "":
		return
	# The TV banner can still be on cooldown when a real crown comes loose.
	# A crown update may arrive one snapshot ahead of a double-drop highlight.
	var since_cheer := Engine.get_physics_frames() - int(_last_play_frame.get(&"cheer", -1000))
	if since_cheer >= GAP_FRAMES[&"cheer"]:
		_gasp_remaining = 0.10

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
			_play(&"land", 0.0 if _local(actor) else -6.0, _pitch_rng.randf_range(0.93, 1.08))
		_was_grounded[actor] = grounded
		if _pending_miss.has(actor) and not actor.is_lunging():
			_pending_miss.erase(actor)
			_play(&"miss", 0.0 if _local(actor) else -8.0, _pitch_rng.randf_range(0.93, 1.07))
	_update_rolling(delta)
	if _photo_delay > 0.0:
		_photo_delay -= delta
		if _photo_delay <= 0.0:
			_play(&"photo_score", 0.0, 1.16)
	if _gasp_remaining > 0.0:
		_gasp_remaining -= delta
		if _gasp_remaining <= 0.0:
			_play(&"gasp")
	var seconds := ceili(_rules.match_time_remaining)
	if seconds != _last_second and seconds in [5, 4, 3, 2, 1] and _rules.match_mode != "photo":
		_play(&"tick", 0.0, 0.82 + 0.1 * (5 - seconds))
	_last_second = seconds
	if _duck_remaining > 0.0:
		_duck_remaining -= delta
		return
	var crowded := _director != null and _director.is_contested()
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
					_play(&"roll", 0.0, clampf(.70 + .055 * speed, .75, 1.35))
				return
	_roll_phase = 0.0
