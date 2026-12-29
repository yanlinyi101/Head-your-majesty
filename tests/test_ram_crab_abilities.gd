extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const START := Vector3(70, 9, 70)
var game: Node
var player: CharacterActor
var ally: CharacterActor
var enemies: Array[CharacterActor] = []
var skill_hits := []
var blocks := []
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	game = TeamScene.instantiate()
	root.add_child(game)
	await process_frame
	player = game.player
	player.abilities.ram_crab.skill_hit.connect(func(source, target, speed): skill_hits.append([source, target, speed]))
	player.abilities.ram_crab.contact_blocked.connect(func(source, target): blocks.append([source, target]))
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	for controller in get_nodes_in_group("player_controller"):
		controller.set_physics_process(false)
	for candidate: CharacterActor in game.actors:
		if candidate.team_id != player.team_id:
			enemies.append(candidate)
		elif candidate != player:
			ally = candidate
	_box(StaticBody3D.new(), START + Vector3.DOWN * 1.5, Vector3(40, 1, 40))
	await _ordinary()
	await _charge()
	await _throw()
	game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("PASS test_ram_crab_abilities (%d real-scene checks)" % checks)
	else:
		for message in failures:
			push_error(message)
	quit(0 if failures.is_empty() else 1)

func _arrange(left: Vector3, right: Vector3, friend: Vector3) -> void:
	for pair in [[player, Vector3.ZERO], [enemies[0], left], [enemies[1], right], [ally, friend]]:
		var actor: CharacterActor = pair[0]
		actor.reset_from_out_of_bounds(START + pair[1])
		actor.set_move_direction(Vector3.ZERO)
		actor.set_facing_yaw(0)
	await _frames(8)

func _ordinary() -> void:
	await _arrange(Vector3.FORWARD * 1.45, Vector3.BACK * 1.40, Vector3(0.9, 0, -1.3))
	var loadout: CharacterLoadout = player.get_node("Loadout")
	loadout.equip_limb_pair("fore", "")
	loadout.equip_limb_pair("hind", "")
	loadout.set_part("head", "ram")
	_check(not player.abilities.request_fore_skill("left") and not player.abilities.ram_crab.hind_action(), "Head alone granted ram skills")
	loadout.set_part("head", "")
	loadout.equip_limb_pair("fore", "ram")
	loadout.equip_limb_pair("hind", "ram")
	_check(player.abilities.request_fore_skill("left"), "Headless sweep did not activate")
	_check(enemies[0].velocity.z < -6.0 and enemies[0].action_state == CharacterActor.ActionState.FALLEN, "Front opponent not knocked forward")
	_check(enemies[1].action_state == CharacterActor.ActionState.STANDING and ally.action_state == CharacterActor.ActionState.STANDING, "Front sweep hit rear target or teammate")
	_check(player.request_head_grab() and enemies[1].velocity.z > 6.0 and not player.request_head_grab(), "Rear kick direction or cooldown")
	_check(skill_hits == [[player, enemies[0], 9.0], [player, enemies[1], 10.5]], "One impact per sweep and kick at the horizontal strike speed")
	loadout.equip_limb_pair("fore", "crab")
	player.abilities.request_fore_skill("left")
	enemies[0].global_position = player.global_position + Vector3.LEFT
	enemies[1].global_position = player.global_position + Vector3.RIGHT
	var crab: Node = player.abilities.ram_crab
	_check(not crab.block_contact(enemies[1]) and crab.block_contact(enemies[0]) and not crab.block_contact(enemies[0]), "Guard must block its own side once")
	_check(blocks == [[enemies[0], player]] and skill_hits.size() == 2, "Only successful blocks get feedback and do not count as hits")
	await _arrange(Vector3.FORWARD * 10, Vector3.BACK * 10, Vector3.RIGHT * 10)
	loadout.equip_limb_pair("hind", "crab")
	var initial_x := player.position.x
	_check(crab.strafe("left") and not crab.strafe("right"), "Side-step edge or cooldown")
	await _frames(22)
	_check(absf((initial_x - player.position.x) - 1.15) < 0.16, "Crab burst distance %.3f" % (initial_x - player.position.x))

func _charge() -> void:
	await _arrange(Vector3.LEFT * 10, Vector3.RIGHT * 10, Vector3.BACK * 10)
	player.abilities.forward_held = true
	_activate("ram")
	await _frames(5)
	player.set_facing_yaw(PI / 2)
	_check(player.velocity.z < -6 and absf(player.velocity.x) < 0.05, "Charge rotated with camera")
	player.abilities.forward_held = false
	var release_speed := absf(player.velocity.z)
	await _frames(30)
	_check(absf(absf(player.velocity.z) - release_speed * 0.5) < 0.5, "Partial-speed braking did not take one second")
	await _frames(32)
	_check(player.can_act() and absf(player.velocity.z) < 0.05, "Ram failed to regain control after braking")
	await _arrange(Vector3.LEFT * 10, Vector3.RIGHT * 10, Vector3.BACK * 10)
	var wall := _box(StaticBody3D.new(), START + Vector3(0, 0.5, -3.0), Vector3(5, 3, 0.3))
	await _frames(2)
	player.abilities.forward_held = true
	_activate("ram")
	for frame in 60:
		await physics_frame
		if not player.is_ultra_active():
			break
	_check(not player.is_ultra_active() and not player.can_act(), "Static wall did not end charge and stun")
	await _frames(26)
	_check(not player.can_act(), "Wall stun ended early")
	await _frames(6)
	_check(player.can_act(), "Wall stun outlasted half a second")
	wall.free()
	_check(skill_hits.size() == 2, "An empty charge and a wall stop must not score a character hit")
	await _arrange(Vector3.FORWARD * 3.0, Vector3.RIGHT * 10, Vector3.BACK * 10)
	player.abilities.forward_held = true
	_activate("ram")
	await _frames(22)
	_check(skill_hits.size() == 3 and skill_hits.back()[1] == enemies[0] and skill_hits.back()[2] > 9.0, "Charge reports one contact with its victim")

func _throw() -> void:
	skill_hits.clear()
	await _arrange(Vector3.LEFT * 1.65, Vector3.RIGHT * 1.65, Vector3.RIGHT * 2.3 + Vector3.BACK * 1.1)
	game.king_head.mark_landed()
	game._wear_head(enemies[0])
	enemies[1].get_node("Loadout").set_part("head", "ram")
	_check(enemies[0].is_carrier and game.king_head.state == HeadSystem.State.WORN, "Crown fixture failed")
	var start_height := enemies[0].global_position.y
	_activate("crab")
	_check(enemies[0].has_meta("held_by_crab") and enemies[1].has_meta("held_by_crab") and not ally.has_meta("held_by_crab"), "Did not reserve two enemy actors")
	await _frames(13)
	_check(enemies[0].global_position.y > start_height + 0.4 and not enemies[1].can_interact(), "Whole actors did not rise and stay held")
	_check(skill_hits.is_empty(), "Holding the victims does not count as a throw")
	await _frames(13)
	for victim in enemies:
		_check(skill_hits.count([player, victim, 13.0]) == 1, "Each thrown actor gets a single impact")
		_check(not victim.has_meta("held_by_crab") and victim.velocity.z < -7.0, "Throw did not launch full actor: %s %s" % [victim.name, victim.velocity])
	_check(not enemies[0].is_carrier and game.king_head.state == HeadSystem.State.LOOSE, "Thrown wearer retained the king head")
	_check(enemies[1].get_node("Loadout").get_part("head") == "" and get_nodes_in_group("animal_heads").any(func(h): return h.species == "ram"), "Thrown animal head did not become a loose rigid body")
	await _arrange(Vector3.LEFT * 10, Vector3.RIGHT * 10, Vector3.BACK * 10)
	var prop := _box(RigidBody3D.new(), player.global_position + Vector3.LEFT * 1.45, Vector3.ONE * 0.45) as RigidBody3D
	prop.add_to_group("grabbable")
	await _frames(3)
	_activate("crab")
	_check(prop.has_meta("held_by_crab"), "Single free prop not captured")
	await _frames(26)
	_check(not prop.freeze and prop.linear_velocity.z < -7, "Single free prop not thrown")
	prop.global_position = player.global_position + Vector3.LEFT * 1.45
	prop.linear_velocity = Vector3.ZERO
	await _frames(2)
	_activate("crab")
	player.reset_from_out_of_bounds(START)
	_check(not prop.has_meta("held_by_crab") and not prop.freeze, "Reset left a captured prop locked")
	prop.free()

func _activate(species: String) -> void:
	player.abilities.state.stored_species = species
	_check(player.request_ultra(), "Could not release stored %s" % species)

func _box(body: PhysicsBody3D, where: Vector3, size: Vector3) -> PhysicsBody3D:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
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
