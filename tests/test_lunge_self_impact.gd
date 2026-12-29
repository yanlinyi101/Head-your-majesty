extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const Tuning := preload("res://scripts/util/tuning.gd")

var main: Node
var player: CharacterActor
var opponent: CharacterActor
var started := 0
var impact := 0.0
var self_impact := 0.0
var contacts := 0
var failures: Array[String] = []
var audio_cues: Array[StringName] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	main = TeamScene.instantiate()
	root.add_child(main)
	# Count only the heads created by each measured impact.
	main.get_node("AnimalHeadSpawner").set_physics_process(false)
	await process_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	main.get_node("PlayerController").set_physics_process(false)
	var match_audio := main.get_node("MatchAudio")
	match_audio.cue_played.connect(func(cue): audio_cues.append(cue))
	player = main.get_node("Player")
	opponent = main.get_node("Bot")
	player.lunge_started.connect(func(_actor): started += 1)
	opponent.lunge_hit.connect(_record_contact)
	await _frames(30)
	if "--capture" in OS.get_cmdline_user_args():
		await _check_special_cases()
		_finish()
		return
	var attempts := 0
	var hits := 0
	var drops := 0
	for motion: String in ["still", "approach", "across", "away"]:
		for distance: float in [1.7, 2.45]:
			for degrees: int in [-55, -40, -27, -16, -8, 0, 8, 16, 27, 40, 55]:
				var species := "cat" if attempts % 2 == 0 else "eagle"
				var bearing := float(attempts % 4) * PI / 2.0
				var forward := Vector3.FORWARD.rotated(Vector3.UP, bearing)
				var movement := Vector3.ZERO
				match motion:
					"approach": movement = -forward
					"across": movement = forward.rotated(Vector3.UP, PI / 2.0)
					"away": movement = forward
				await _place_pair(forward, movement, distance, species)
				player.set_facing_yaw(bearing + deg_to_rad(degrees))
				var before := get_nodes_in_group("animal_heads").size()
				_clear_sample()
				_press_dive()
				await _frames(23)
				var dropped: bool = player.get_node("Loadout").get_part("head") == ""
				if started != 1 or contacts > 1:
					failures.append("Unexpected starts or repeat contacts at attempt %d." % (attempts + 1))
				if dropped != (contacts == 1 and self_impact >= Tuning.ANIMAL_HEAD_LUNGE_IMPACT_THRESHOLD):
					failures.append("Loose head disagreed with measured impact at attempt %d." % (attempts + 1))
				var loose := get_nodes_in_group("animal_heads")
				if loose.size() != before + int(dropped) or (dropped and loose.back().species != species):
					failures.append("Loose physical head missing or duplicated at attempt %d." % (attempts + 1))
				attempts += started
				hits += int(contacts > 0)
				drops += int(dropped)
				print("GRID motion=%s range=%.2f aim=%d bearing=%d head=%s starts=%d hits=%d impact=%.4f self_impact=%.4f drop=%d" % [motion, distance, degrees, roundi(rad_to_deg(bearing)), species, started, contacts, impact, self_impact, int(dropped)])
				for item in loose:
					item.queue_free()
	if attempts != 88 or hits <= drops or drops < 1 or hits >= attempts:
		failures.append("Grid did not cover both misses and different contact strengths.")
	elif float(drops) / attempts < 0.15 or float(drops) / attempts > 0.25:
		failures.append("The fixed angle grid drifted outside the 15–25% tuning range.")
	print("GRID_TOTAL attempts=%d hits=%d drops=%d threshold=%.2f" % [attempts, hits, drops, Tuning.ANIMAL_HEAD_LUNGE_IMPACT_THRESHOLD])
	if audio_cues.has(&"cheer"):
		failures.append("Impact samples against a headless defender must not cheer for a lone animal head.")
	await _check_special_cases()
	_finish()

func _finish() -> void:
	main.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("PASS test_lunge_self_impact")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _place_pair(forward: Vector3, movement: Vector3, distance: float, species: String) -> void:
	opponent.reset_from_out_of_bounds(Vector3(0, 1.27, 27))
	opponent.set_move_direction(movement)
	player.reset_from_out_of_bounds(Vector3(-6, 1.27, 27))
	player.get_node("Loadout").set_part("head", species)
	await _frames(20)
	# The target keeps walking while the attacker settles at the launch mark.
	var mark := opponent.global_position + opponent.velocity * (3.0 / 60.0) - forward * distance
	mark.y = 1.254
	player.reset_from_out_of_bounds(mark)
	await _frames(3)
	if not player.is_on_floor():
		failures.append("Ground launch mark failed to settle.")

func _check_special_cases() -> void:
	await _place_pair(Vector3.FORWARD, Vector3.ZERO, 1.95, "cat")
	player.set_facing_yaw(0.0)
	main._wear_head(opponent)
	_clear_sample()
	audio_cues.clear()
	await _capture("before")
	_press_dive()
	await _frames(22)
	await _capture("after")
	if contacts != 1 or opponent.is_carrier or main.king_head.carrier_node != null or player.get_node("Loadout").get_part("head") != "":
		failures.append("A square frontal hit on the crowned opponent should dislodge both heads.")
	if audio_cues.count(&"cheer") != 1:
		failures.append("A same-lunge double head drop should play exactly one vocal cheer.")
	if audio_cues.has(&"gasp"):
		failures.append("A double drop must not stack the crowd gasp over its cheer.")
	print("DOUBLE_DROP animal_and_crown cheers=", audio_cues.count(&"cheer"))
	main.king_head.reset_to_drop()
	for animal in get_nodes_in_group("animal_heads"):
		animal.queue_free()
	await _place_pair(Vector3.FORWARD, Vector3.ZERO, 4.8, "cat")
	player.set_facing_yaw(PI)
	player.request_jump()
	await _frames(6)
	_clear_sample()
	if player.is_on_floor():
		failures.append("Air miss fixture failed to jump.")
	_press_dive()
	for _frame in 300:
		await physics_frame
		if player.is_on_floor() and player.can_act():
			break
	if started != 1 or contacts != 0 or player.get_node("Loadout").get_part("head") != "cat" or not player.is_on_floor() or not player.can_act():
		failures.append("Air miss: started=%d contacts=%d head=%s floor=%s state=%s pos=%s" % [started, contacts, player.get_node("Loadout").get_part("head"), player.is_on_floor(), player.action_state, player.global_position])
	main._wear_head(player)
	if not player.is_carrier:
		failures.append("Crowned miss fixture failed to equip the king head.")
	_clear_sample()
	audio_cues.clear()
	_press_dive()
	await _frames(2)
	if started != 1 or contacts != 0 or player.is_carrier or main.king_head.carrier_node != null or main.match_controller.current_carrier_id != "":
		failures.append("Crowned miss should drop the king head and stop worn scoring on launch.")
	if audio_cues.count(&"cheer") != 0:
		failures.append("A single crown drop must not play a cheer.")
	print("SINGLE_DROP crown_only cheers=", audio_cues.count(&"cheer"))
	main.king_head.reset_to_drop()
	for animal in get_nodes_in_group("animal_heads"):
		animal.queue_free()
	await _place_pair(Vector3.FORWARD, Vector3.ZERO, 2.0, "eagle")
	player.set_facing_yaw(0.0)
	player.request_jump()
	await _frames(6)
	_clear_sample()
	_press_dive()
	if player.is_eagle_air_pose_active():
		failures.append("Retired ordinary Eagle-head dive is still active.")
	for _frame in 180:
		await physics_frame
		if player.is_on_floor() and player.can_act():
			break
	var should_drop := contacts > 0 and self_impact >= Tuning.ANIMAL_HEAD_LUNGE_IMPACT_THRESHOLD
	if (player.get_node("Loadout").get_part("head") == "") != should_drop:
		failures.append("Eagle ordinary air lunge should use the same impact threshold as the cat.")

func _record_contact(attacker: CharacterActor, target: CharacterActor, measured: float) -> void:
	if attacker == player:
		contacts += 1
		impact = measured
		var normal := target.global_position - attacker.global_position
		normal.y = 0.0
		self_impact = minf(measured, attacker.pre_move_velocity().dot(normal.normalized()))

func _clear_sample() -> void:
	started = 0
	impact = 0.0
	self_impact = 0.0
	contacts = 0

func _press_dive() -> void:
	var event := InputEventAction.new()
	event.action = "lunge"
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame

func _capture(label: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		var controller := main.get_node("PlayerController")
		controller._yaw = PI / 3.0
		controller._update_camera(1.0 / 60.0)
		await _frames(2)
		await RenderingServer.frame_post_draw
		var screenshot := root.get_texture().get_image()
		if screenshot.save_png("res://artifacts/lunge-impact-2026-11-26/%s.png" % label) != OK:
			failures.append("Could not save %s screenshot." % label)
