extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const PracticeScene := preload("res://scenes/AbilityPlaytest.tscn")
const START := Vector3(80, 10, 80)
var game: Node
var player: CharacterActor
var enemy: CharacterActor
var ally: CharacterActor
var king: HeadSystem
var camera: Camera3D
var left: HandGrabber
var right: HandGrabber
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	game = TeamScene.instantiate()
	root.add_child(game)
	await process_frame
	player = game.player
	king = game.king_head
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	for controller in get_nodes_in_group("player_controller"):
		controller.set_physics_process(false)
	game.get_node("AnimalHeadSpawner").set_physics_process(false)
	for candidate: CharacterActor in game.actors:
		if candidate == player:
			continue
		if candidate.team_id == player.team_id:
			ally = candidate
		else:
			enemy = candidate
		candidate.reset_from_out_of_bounds(START + Vector3.RIGHT * 12)
	left = player.get_node("PhysicalRig/LeftHandGrabber")
	right = player.get_node("PhysicalRig/RightHandGrabber")
	camera = player.get_node("CameraPivot/CameraSpringArm/Camera3D")
	_box(START + Vector3.DOWN * 1.5, Vector3(45, 1, 45))
	_parts("frog")
	player.reset_from_out_of_bounds(START)
	await _frames(10)
	_check(is_equal_approx(player.abilities.frog.tongue_range(), 13.5), "Team arena range")
	var settled := player.position
	player.request_jump()
	var peak := settled.y
	for frame in 45:
		await physics_frame
		peak = maxf(peak, player.position.y)
	_check(peak > settled.y + 0.45 and peak < settled.y + 1.5 and player.position.z < settled.z - 2.5, "Low forward jump trajectory")
	var normal := await _landing(false)
	var braced := await _landing(true)
	_check(normal < 160 and braced > 0 and normal - braced >= 25, "Brace did not shorten real heavy landing. Normal=%d braced=%d" % [normal, braced])
	print("Landing to recovery with/without brace: ", braced, "/", normal, " frames")
	await _worn_targets()
	await _held_and_protected_targets()
	await _range_and_wall()
	game.free()
	var practice := PracticeScene.instantiate()
	root.add_child(practice)
	await process_frame
	_check(is_equal_approx(practice.get_node("Player").abilities.frog.tongue_range(), 24.0), "Practice arena range")
	practice.free()
	if failures.is_empty():
		print("PASS test_frog_team_integration (%d real-scene checks)" % checks)
	else:
		for message in failures:
			push_error(message)
	quit(0 if failures.is_empty() else 1)

func _landing(brace: bool) -> int:
	player.reset_from_out_of_bounds(START + Vector3.UP * 4.0)
	await _frames(3)
	player.velocity = Vector3.DOWN * 15.0
	var cast := false
	var landed := -1
	for frame in 175:
		if brace and not cast and not player.is_on_floor() and player.position.y < START.y + 1.8:
			cast = player.abilities.request_fore_skill("left")
		await physics_frame
		if player.is_on_floor() and landed < 0:
			landed = frame
			_check(player.action_state == CharacterActor.ActionState.FALLEN, "Impact did not create a heavy landing")
		if landed >= 0 and player.action_state == CharacterActor.ActionState.GETTING_UP:
			if brace:
				_check(cast, "Brace input was ignored before touchdown")
			return frame - landed
	return 175

func _arrange() -> void:
	player.reset_from_out_of_bounds(START)
	player.set_facing_yaw(0)
	enemy.reset_from_out_of_bounds(START + Vector3.FORWARD * 7)
	ally.reset_from_out_of_bounds(START + Vector3.RIGHT * 10)
	king.reset_to_drop()
	for head in get_nodes_in_group("animal_heads"):
		head.queue_free()
	await _frames(8)
	camera.global_position = _mouth() + Vector3(0, 1.2, 3)

func _parts(hind: String) -> void:
	var parts: CharacterLoadout = player.get_node("Loadout")
	parts.set_part("head", "frog")
	parts.equip_limb_pair("fore", "frog")
	parts.equip_limb_pair("hind", hind)

func _mouth() -> Vector3:
	return player.get_node("PhysicalRig").get_crown_position() - Vector3.UP * 0.2

func _activate() -> void:
	player.abilities.state.stored_species = "frog"
	_check(player.request_ultra(), "Real stored frog Ultra did not release")

func _worn_targets() -> void:
	await _arrange()
	_parts("frog")
	king.mark_landed()
	game._wear_head(enemy)
	_check(enemy.is_carrier and game.match_controller.current_carrier_id == enemy.participant_id, "Enemy is not the registered crown wearer")
	_activate()
	camera.look_at(enemy.get_node("PhysicalRig").get_crown_position())
	_check(player.request_head_grab() and left.held_body == king and not enemy.is_carrier and game.match_controller.current_carrier_id == "", "Worn crown was not detached, scoring cleared and pinned to the free hand")
	var score: int = game.match_controller.team_scores[enemy.team_id]
	game.match_controller.advance_match_time(1.2)
	_check(game.match_controller.team_scores[enemy.team_id] == score, "Former wearer continued scoring")
	enemy.get_node("Loadout").set_part("head", "frog")
	camera.look_at(enemy.get_node("PhysicalRig").get_crown_position())
	_check(player.request_head_grab() and enemy.get_node("Loadout").get_part("head") == "" and right.held_body is AnimalHead and right.held_body.species == "frog", "Worn frog head was not taken into the second hand")
	_check(not player.request_head_grab() and player.abilities.frog.tongue_uses_remaining == 0, "Two-attempt limit")

func _held_and_protected_targets() -> void:
	await _arrange()
	_parts("ram")
	var hand: HandGrabber = enemy.get_node("PhysicalRig/LeftHandGrabber")
	var head := _loose_at(enemy.get_node("PhysicalRig").get_hand_position("left"), "eagle")
	_check(hand.grab(head), "Opponent did not actually hold target")
	_activate()
	camera.look_at(head.global_position)
	_check(player.request_head_grab() and not hand.is_holding(head) and left.held_body == null and right.held_body == null and head.global_position.distance_to(player.global_position) < 1.5, "Mixed tongue did not free the handheld target in front")
	head.queue_free()
	await _frames(2)
	ally.reset_from_out_of_bounds(START + Vector3.FORWARD * 6)
	enemy.reset_from_out_of_bounds(START + Vector3.RIGHT * 9)
	await _frames(5)
	ally.get_node("Loadout").set_part("head", "crab")
	camera.look_at(ally.get_node("PhysicalRig").get_crown_position())
	_check(player.request_head_grab() and ally.get_node("Loadout").get_part("head") == "crab" and player.abilities.frog.tongue_uses_remaining == 0, "Teammate protection or miss consumption")
	await _arrange()
	_parts("frog")
	var a := _loose_at(player.get_node("PhysicalRig").get_hand_position("left"), "ram")
	var b := _loose_at(player.get_node("PhysicalRig").get_hand_position("right"), "crab")
	_check(left.grab(a) and right.grab(b), "Could not occupy both hands")
	_activate()
	_check(not player.request_head_grab() and player.abilities.frog.tongue_uses_remaining == 2 and left.held_body == a and right.held_body == b, "Full hands spent a tongue or discarded their contents")

func _range_and_wall() -> void:
	await _arrange()
	_parts("frog")
	enemy.get_node("Loadout").set_part("head", "")
	ally.get_node("Loadout").set_part("head", "")
	var target := _loose_at(_mouth() + Vector3(0, 6, -3), "ram")
	camera.look_at(target.global_position)
	_activate()
	_check(player.request_head_grab() and left.held_body == target, "Camera elevation did not acquire high target")
	var far := _loose_at(_mouth() + Vector3.FORWARD * 14.4, "crab")
	camera.look_at(far.global_position)
	_check(player.request_head_grab() and not right.is_holding(far) and player.abilities.frog.tongue_uses_remaining == 0, "Out-of-range attempt")
	await _arrange()
	target = _loose_at(_mouth() + Vector3.FORWARD * 5, "cat")
	var barrier := _box(_mouth() + Vector3.FORWARD * 2.5, Vector3(3, 5, 0.4))
	await _frames(2)
	camera.look_at(target.global_position)
	_activate()
	_check(player.request_head_grab() and not left.is_holding(target), "Tongue passed through a static wall")
	barrier.free()
	await _frames(2)
	target.set_meta("talon_holder", enemy.abilities.head_abilities)
	_check(player.request_head_grab() and not left.is_holding(target), "Tongue stole talon-held head")

func _loose_at(where: Vector3, species: String) -> AnimalHead:
	var head := preload("res://scenes/AnimalHead.tscn").instantiate() as AnimalHead
	head.species = species
	game.add_child(head)
	head.set_visual(player.get_node("CatVisual").get_head_mesh_for_species(species))
	head.global_position = where
	PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
	return head

func _box(where: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	game.add_child(body)
	body.global_position = where
	return body

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
