extends SceneTree

const PhotoFreezeReward := preload("res://scripts/game/photo_freeze_reward.gd")
const TeamScene := preload("res://scenes/TeamMain.tscn")
const AnimalHeadScene := preload("res://scenes/AnimalHead.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	set_meta("royal_stage_handoff", {"winners": {"photo": "coral"}, "seats": []})
	var game := TeamScene.instantiate()
	root.add_child(game)
	for _i in 8:
		await physics_frame

	var caster := game.get_node("Player") as CharacterActor
	var ally := game.get_node("ally_1") as CharacterActor
	var enemy := game.get_node("Bot") as CharacterActor
	var terminal := game.get_node("bot_2") as CharacterActor
	terminal.process_mode = Node.PROCESS_MODE_DISABLED
	var loose_body := RigidBody3D.new()
	game.add_child(loose_body)
	loose_body.freeze = false
	game.match_controller.advance_match_time(30.0)
	var before_clock := float(game.match_controller.match_time_remaining)
	ally.velocity = Vector3(3.0, 0.0, 0.0)
	enemy.velocity = Vector3(-2.0, 0.0, 0.0)
	var held_head := AnimalHeadScene.instantiate() as AnimalHead
	game.add_child(held_head)
	await physics_frame
	var ally_grabber := ally.get_node("PhysicalRig/LeftHandGrabber") as HandGrabber
	held_head.global_position = ally.get_node("PhysicalRig").get_hand_position("left")
	held_head.force_update_transform()
	_check(ally_grabber.grab(held_head), "Freeze fixture establishes a real held animal head")

	var shutter := InputEventKey.new()
	shutter.keycode = KEY_6
	shutter.physical_keycode = KEY_6
	shutter.pressed = true
	root.push_input(shutter, true)
	_check(game.has_node("PhotoFreezeReward"), "Keyboard 6 starts the winning team's real freeze")
	_check(not PhotoFreezeReward.start(game, caster), "A second freeze cannot overlap the active reward")
	_check(not caster.has_meta("photo_frozen"), "The caster remains unfrozen")
	_check(caster.is_physics_processing(), "The caster keeps root physics processing")
	_check((caster.get_node("PhysicalRig/LeftHandGrabber") as Node).process_mode != Node.PROCESS_MODE_DISABLED, "The caster keeps grab input")
	_check(ally.has_meta("photo_frozen") and enemy.has_meta("photo_frozen"), "All active non-casters are marked frozen")
	_check(not terminal.has_meta("photo_frozen"), "A terminally disabled actor is not revived or frozen")
	_check(not ally.is_physics_processing() and not enemy.is_physics_processing(), "Frozen roots stop physics processing")
	_check(not (ally.get_node("PhysicalRig") as PhysicalRig).is_physics_processing(), "Frozen rigs stop pose physics processing")
	_check((ally.get_node("PhysicalRig") as PhysicalRig).get_upper_body().freeze, "Frozen rig bodies are physically frozen")
	_check(ally_grabber.held_body == held_head, "Frozen actor retains its held object")
	_check(not loose_body.freeze, "Loose world bodies remain simulated")
	var caster_start := caster.global_position
	var ally_start := ally.global_position
	Input.action_press("move_forward")
	ally.velocity += Vector3(0.0, 0.0, 3.0)
	var observed_restore := false
	for _i in 75:
		await physics_frame
		if _i == 24:
			Input.action_release("move_forward")
			_check(caster.global_position.distance_to(caster_start) > 0.15 and ally.global_position.is_equal_approx(ally_start), "The caster can walk during the freeze while the ally stays in place")
		if not observed_restore and not ally.has_meta("photo_frozen"):
			observed_restore = true
			_check(ally.velocity.x > 0.5, "Saved root momentum is restored when the freeze ends")
			_check(ally.velocity.z > 0.5, "An incoming impulse during the freeze survives thawing")
	_check(float(game.match_controller.match_time_remaining) < before_clock, "Match clock advances while actors are frozen")
	_check(not ally.has_meta("photo_frozen") and not enemy.has_meta("photo_frozen"), "Actors unfreeze after one second")
	_check(ally.is_physics_processing() and enemy.is_physics_processing(), "Actor physics processing is restored")
	_check(observed_restore, "Freeze manager completes its timed restore")
	_check(ally_grabber.held_body == held_head, "Held object remains attached after freeze restoration")
	_check(terminal.process_mode == Node.PROCESS_MODE_DISABLED, "Terminal actor remains disabled after the reward")

	# A menu pause suspends the one-second reward window rather than letting the
	# manager run with PROCESS_MODE_ALWAYS.
	var pause_game := TeamScene.instantiate()
	root.add_child(pause_game)
	for _i in 6:
		await pause_game.get_tree().process_frame
	var pause_caster := pause_game.get_node("Player") as CharacterActor
	var pause_target := pause_game.get_node("Bot") as CharacterActor
	_check(PhotoFreezeReward.start(pause_game, pause_caster), "A second game can start an independent photo freeze")
	pause_game.get_tree().paused = true
	for _i in 90:
		await process_frame
	_check(pause_target.has_meta("photo_frozen"), "Menu pause does not expire the freeze window")
	pause_game.get_tree().paused = false
	for _i in 90:
		await pause_game.get_tree().physics_frame
		if not pause_target.has_meta("photo_frozen"):
			break
	_check(not pause_target.has_meta("photo_frozen"), "Freeze resumes and expires after unpausing")

	# Match-end cleanup wins over the temporary reward and must not be undone.
	var finish_game := TeamScene.instantiate()
	root.add_child(finish_game)
	for _i in 6:
		await finish_game.get_tree().process_frame
	var finish_caster := finish_game.get_node("Player") as CharacterActor
	var finish_target := finish_game.get_node("Bot") as CharacterActor
	_check(PhotoFreezeReward.start(finish_game, finish_caster), "Freeze starts before a match-end transition")
	finish_game.match_controller.finish_match("time")
	for _i in 90:
		await process_frame
	_check(finish_target.process_mode == Node.PROCESS_MODE_DISABLED, "Match-end disabled actors stay disabled after freeze cleanup")

	game.queue_free()
	pause_game.queue_free()
	finish_game.queue_free()
	await process_frame
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
