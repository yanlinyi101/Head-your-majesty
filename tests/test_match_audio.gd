extends SceneTree

const Team := preload("res://scenes/TeamMain.tscn")
var failures: Array[String] = []
var cues: Array[StringName] = []

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, description: String) -> void:
	if not ok:
		failures.append(description)

func _frames(count: int) -> void:
	for n in count:
		await physics_frame

func _check_scoring() -> void:
	var game := Team.instantiate()
	root.add_child(game)
	var ctrl: MatchController = game.match_controller
	ctrl.set_process(false)
	var sound := game.get_node("MatchAudio")
	sound.cue_played.connect(func(cue): cues.append(cue))
	ctrl.set_carrier(game.bot.participant_id)
	ctrl.advance_match_time(1.0)
	_expect(cues.count(&"point") == 1, "A real team point must have a single confirmation")
	var bell: AudioStreamPlayer = sound._players[&"point"]
	var away_gain := bell.volume_db
	await _frames(5)
	ctrl.team_score_changed.emit("teal", 1)
	_expect(cues.count(&"point") == 1, "Repeated score snapshots must be silent")
	ctrl.set_carrier(game.player.participant_id)
	ctrl.advance_match_time(1.0)
	var first_pitch := bell.pitch_scale
	var home_gain := bell.volume_db
	_expect(home_gain > away_gain, "Opponent scoring should sit behind local scoring")
	game.local_players.join_device(0, game.bot)
	for i in 4:
		await _frames(5)
		ctrl.advance_match_time(1.0)
	_expect(cues.count(&"point") == 6 and bell.pitch_scale > first_pitch and bell.volume_db > home_gain,
		"Five real points should rise to an accent, once per point across all local seats")
	await _frames(5)
	ctrl.set_carrier(game.bot.participant_id)
	ctrl.advance_match_time(1.0)
	_expect(is_equal_approx(bell.volume_db, home_gain), "A second local team deserves the same mix")
	await _frames(5)
	ctrl.team_score_changed.emit("coral", 86)
	var close_gain := bell.volume_db
	_expect(close_gain > home_gain, "The last few points must stand out")
	await _frames(5)
	ctrl.match_time_remaining = 4.5
	ctrl.team_score_changed.emit("coral", 87)
	_expect(bell.volume_db < close_gain, "Score sounds must leave room for the final ticks")
	await _frames(5)
	var before_finish := cues.count(&"point")
	ctrl.team_score_changed.emit("coral", 90)
	_expect(cues.count(&"point") == before_finish, "The winning point should leave the curtain clear")
	game.free()
	await process_frame
	cues.clear()

func _check_photo() -> void:
	var game := preload("res://scenes/RoyalPhoto.tscn").instantiate()
	root.add_child(game)
	var ctrl: MatchController = game.match_controller
	game.get_node("MatchAudio").cue_played.connect(func(cue): cues.append(cue))
	ctrl.award_objective_points("coral", 5, {"ally_1": 5, "player": 0})
	await _frames(17)
	_expect(not cues.has(&"photo_score"), "A teammate alone in frame should not trigger a personal chime")
	game.local_players.join_device(0, game.bot)
	ctrl.award_objective_points("coral", 6, {"player": 6})
	ctrl.award_objective_points("teal", 7, {"bot_1": 7})
	await _frames(5)
	_expect(not cues.has(&"photo_score"), "The shutter should be audible before the print chime")
	await _frames(12)
	ctrl.score_changed.emit("player", 6)
	await _frames(17)
	_expect(cues.count(&"photo_score") == 1, "One print should chime once even with multiple local scorers")
	game.free()
	await process_frame
	cues.clear()

func _run() -> void:
	await _check_scoring()
	await _check_photo()
	var game := Team.instantiate()
	root.add_child(game)
	await process_frame
	var sound := game.get_node("MatchAudio")
	var head: HeadSystem = game.king_head
	var actor: CharacterActor = game.player
	var ctrl := game.get_node("MatchController") as MatchController
	ctrl.set_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	sound.cue_played.connect(func(cue): cues.append(cue))
	_expect(AudioServer.get_bus_effect_count(0) > 0 and AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter, "Peak protection must precede stream capture")
	var background: CharacterActor = game.get_node("ally_1")
	game.impact_confirmed.emit(background, game.bot, 12.0)
	var distant_db: float = sound._players[&"heavy_hit"].volume_db
	_expect(is_equal_approx(sound._music.volume_db, -16.0), "A distant bot hit must not pump the local mix")
	game.impact_confirmed.emit(actor, game.bot, 12.0)
	_expect(cues.count(&"heavy_hit") == 1 and sound._players[&"heavy_hit"].volume_db > distant_db, "A same-frame local hit must take priority")
	cues.clear()
	sound._director.reaction_started.emit("reversal")
	sound._director.reaction_started.emit("finish")
	_expect(not cues.has(&"cheer"), "Reversal and finish reactions must not play a cheer")
	for id in [0, 1, 2]:
		_expect(game.local_players.join_device(id), "Split-screen seat did not join")
	_expect(game.find_children("MatchAudio", "", true, false).size() == 1, "Split screens duplicated the sound director")
	var music := sound._music.stream as AudioStreamOggVorbis
	_expect(music != null and music.loop and sound.FOUNTAIN.loop, "The imported beds must loop")
	_expect(music != null and music.resource_path == "res://assets/audio/puppets-late-answer.ogg", "The match did not start the new main track")
	_expect(sound._music.playing and sound._ambience.playing, "Music or fountain was silent at match start")

	actor.reset_from_out_of_bounds(Vector3(-7, 3, 5))
	await _frames(70)
	_expect(cues.has(&"land"), "Real ground contact did not sound")
	var hand := actor.get_node("PhysicalRig/LeftHandGrabber") as HandGrabber
	head.reset_to_drop()
	head.mark_landed()
	head.global_position = actor.get_node("PhysicalRig").get_hand_position("left")
	_expect(hand.grab(head) and cues.has(&"grip"), "An actual hand-to-crown grab did not sound")
	hand.release()
	game._wear_head(actor)
	# Drop after the first-crown banner expires but during the TV cooldown.
	await _frames(39)
	_expect(cues.count(&"wear") == 1, "A crown wear must sound once in four screens")
	game._drop_head(actor, Vector3.BACK * 4)
	await _frames(15)
	_expect(cues.count(&"drop") == 1 and cues.count(&"gasp") == 1 and cues.count(&"cheer") == 0, "A single real drop did not give only one clack and one gasp")
	head.global_position = Vector3(-4, 2.18, 8)
	head.linear_velocity = Vector3.BACK * 5
	await _frames(35)
	_expect(cues.has(&"roll"), "A loose moving crown on paving did not roll audibly")
	actor.request_lunge()
	await _frames(45)
	_expect(cues.has(&"swish") and cues.has(&"miss"), "An unopposed ordinary lunge did not have a distinct miss")
	_expect(not cues.has(&"body_hit") and not cues.has(&"heavy_hit"), "A miss sounded like a hit")

	var defender: CharacterActor = game.bot
	cues.clear()
	actor.lunge_started.emit(actor)
	defender.abilities.ram_crab.contact_blocked.emit(actor, defender)
	await _frames(4)
	_expect(cues.count(&"block") == 1 and not cues.has(&"miss") and not cues.has(&"heavy_hit"), "A parry is neither a hit nor a miss")
	cues.clear()
	actor.lunge_started.emit(actor)
	defender.abilities.ram_crab.skill_hit.emit(defender, actor, 10.0)
	await _frames(4)
	_expect(cues.count(&"heavy_hit") == 1 and not cues.has(&"miss"), "A skill interrupt must cancel the target's pending miss")
	await _frames(50)
	cues.clear()
	# Exercise the real impact entry point, which emits lunge_hit on the defender.
	var normal_db: float = sound._music.volume_db
	defender.receive_lunge(actor, 4.0)
	_expect(is_equal_approx(sound._music.volume_db, normal_db), "A glancing hit ducked the music")
	defender.receive_lunge(actor, 12.0)
	_expect(sound._music.volume_db <= normal_db - 6.0, "A heavy impact was not given space in the mix")
	_expect(cues.has(&"body_hit") and cues.has(&"heavy_hit"), "Impact strengths did not select distinct recordings")
	game.impact_confirmed.emit(actor, defender, 12.0)
	_expect(cues.count(&"heavy_hit") == 1, "Simultaneous impacts must share the attack transient")
	var first_hit_db: float = sound._players[&"heavy_hit"].volume_db
	await _frames(8)
	game.impact_confirmed.emit(actor, defender, 17.0)
	_expect(sound._players[&"heavy_hit"].volume_db > first_hit_db, "A stronger hit must have more weight within the heavy tier")
	ctrl.team_scores["coral"] = 72
	ctrl.team_score_changed.emit("coral", 72)
	await _frames(80)
	_expect(is_equal_approx(sound._music.volume_db, normal_db), "Music did not recover from a heavy hit")
	_expect(sound._director.is_match_point(), "The test score did not reach match point")
	_expect(sound._music.playing and sound._music.stream == music, "Match point did not continue the main track")
	# Keep actual contest input stable for the mixer while the scene's world is frozen.
	game.set_physics_process(false)
	ctrl.set_held_participants(["player", "ally_1"])
	head.state = HeadSystem.State.LOOSE
	await _frames(70)
	_expect(sound._music.volume_db <= -22.9, "Contest did not clear room for foley")
	for seconds in [5, 4, 3, 2, 1]:
		ctrl.match_time_remaining = float(seconds)
		await _frames(5)
	_expect(cues.count(&"tick") == 5, "The final five seconds each tick once")
	ctrl.finish_match("time")
	game.impact_confirmed.emit(actor, defender, 17.0)
	defender.abilities.ram_crab.contact_blocked.emit(actor, defender)
	await _frames(5)
	_expect(cues.back() == &"curtain", "Late action cues must not play over the finish")
	_expect(cues.count(&"curtain") == 1 and not sound._music.playing and not sound._ambience.playing, "Finish did not play once and close the beds")
	var curtain: AudioStreamPlayer = sound._players[&"curtain"]
	if curtain.playing:
		await curtain.finished
	print("FOUR-SEAT AUDIO ", cues)
	for fail in failures:
		push_error(fail)
	game.queue_free()
	await game.tree_exited
	await process_frame
	if failures.is_empty():
		print("MATCH AUDIO TESTS PASSED")
	quit(0 if failures.is_empty() else 1)
