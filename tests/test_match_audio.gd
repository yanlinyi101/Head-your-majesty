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

func _run() -> void:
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
	sound._on_reaction("reversal")
	sound._on_reaction("finish")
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
	await _frames(5)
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

	# Exercise the real impact entry point, which emits lunge_hit on the defender.
	var defender: CharacterActor = game.bot
	var normal_db: float = sound._music.volume_db
	defender.receive_lunge(actor, 4.0)
	_expect(is_equal_approx(sound._music.volume_db, normal_db), "A glancing hit ducked the music")
	defender.receive_lunge(actor, 12.0)
	_expect(sound._music.volume_db <= normal_db - 6.0, "A heavy impact was not given space in the mix")
	_expect(cues.has(&"body_hit") and cues.has(&"heavy_hit"), "Impact strengths did not select distinct recordings")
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
	ctrl.finish_match("time")
	await _frames(5)
	_expect(cues.count(&"curtain") == 1 and not sound._music.playing and not sound._ambience.playing, "Finish did not play once and close the beds")
	await create_timer(sound._players[&"curtain"].stream.get_length() + 0.1).timeout
	print("FOUR-SEAT AUDIO ", cues)
	for fail in failures:
		push_error(fail)
	game.free()
	await process_frame
	if failures.is_empty():
		print("MATCH AUDIO TESTS PASSED")
	quit(0 if failures.is_empty() else 1)
