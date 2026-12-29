extends SceneTree

const BowlingRollReward := preload("res://scripts/game/bowling_roll_reward.gd")
const CharacterScene := preload("res://scenes/Character.tscn")
const TeamScene := preload("res://scenes/TeamMain.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	var game := Node3D.new()
	root.add_child(game)
	var attacker := CharacterScene.instantiate() as CharacterActor
	var target := CharacterScene.instantiate() as CharacterActor
	attacker.participant_id = "attacker"
	target.participant_id = "target"
	game.add_child(attacker)
	game.add_child(target)
	await physics_frame
	attacker.global_position = Vector3.ZERO
	target.global_position = Vector3(0.0, 1.0, -1.8)
	target.action_state = CharacterActor.ActionState.DIVING
	var started := BowlingRollReward.start(game, attacker, target)
	_check(started, "Bowling roll reward starts for a valid standing target")
	_check(target.is_bowling_roll_active(), "Target enters the dedicated bowling-roll state")
	_check(target.bowling_roll_direction().dot(Vector3(0, 0, -1)) > 0.99, "Roll follows the attacker-to-target direction")
	_check(target.action_state == CharacterActor.ActionState.FALLEN, "Target is visibly horizontal while rolling")
	var initial_roll_basis := target.global_basis
	for frame in 8:
		await physics_frame
	_check(target.global_basis.x.dot(initial_roll_basis.x) < 0.98, "Bowling roll continuously rotates the fallen body")
	_check(absf(target.global_basis.y.dot(Vector3.UP)) < 0.2, "Bowling roll remains shoulder-to-shoulder horizontal")
	for frame in 90:
		await physics_frame
	_check(not target.is_bowling_roll_active(), "Target leaves bowling-roll state after the fixed travel")
	_check(Vector2(target.global_position.x, target.global_position.z).distance_to(Vector2(0.0, -7.8)) < 0.8, "Target travels the first-version six metre roll distance")
	_check(target.action_state == CharacterActor.ActionState.GETTING_UP or target.action_state == CharacterActor.ActionState.STANDING, "Target recovers after rolling")
	game.free()
	await _verify_team_collision()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame

func _verify_team_collision() -> void:
	var game := TeamScene.instantiate()
	root.add_child(game)
	await physics_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	game.get_node("PlayerController").set_physics_process(false)
	var attacker: CharacterActor = game.player
	var roller: CharacterActor = game.bot
	var victim: CharacterActor = game.get_node("ally_1")
	game.get_node("bot_2").reset_from_out_of_bounds(Vector3(10.0, 2.5, 30.0))
	attacker.reset_from_out_of_bounds(Vector3(0.0, 2.5, 28.0))
	roller.reset_from_out_of_bounds(Vector3(0.0, 2.5, 30.0))
	victim.reset_from_out_of_bounds(Vector3(0.0, 2.5, 32.0))
	roller.get_node("Loadout").set_part("head", "cat")
	victim.get_node("Loadout").set_part("head", "frog")
	var started := BowlingRollReward.start(game, attacker, roller)
	_check(started, "TeamMain starts a real character roll")
	await _frames(30)
	_check(victim.action_state == CharacterActor.ActionState.FALLEN, "A real TeamMain body collision knocks down the victim")
	_check(victim.get_node("Loadout").get_part("head") == "", "A threshold collision drops the victim head")
	await _frames(60)
	_check(not roller.is_bowling_roll_active(), "The original roller eventually completes its fixed travel")
	_check(roller.get_node("Loadout").get_part("head") == "", "The original roller drops its head only after completing the roll")
	victim.reset_from_out_of_bounds(Vector3(8.0, 2.5, 30.0))
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(4.0, 2.0, 0.3)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = Vector3(0.0, 2.5, 31.1)
	game.add_child(wall)
	roller.reset_from_out_of_bounds(Vector3(0.0, 2.5, 30.0))
	roller.get_node("Loadout").set_part("head", "cat")
	roller._bowling_roll_speed = 8.0
	_check(BowlingRollReward.start(game, attacker, roller), "A wall fixture starts a real roll")
	await _frames(20)
	_check(not roller.is_bowling_roll_active(), "A wall ends the roll immediately")
	_check(roller.get_node("Loadout").get_part("head") == "", "A wall stop unloads the original head when rolling ends")
	wall.queue_free()
	roller.reset_from_out_of_bounds(Vector3(0.0, 2.5, 30.0))
	victim.reset_from_out_of_bounds(Vector3(0.0, 2.5, 31.0))
	roller.get_node("Loadout").set_part("head", "cat")
	victim.get_node("Loadout").set_part("head", "frog")
	roller._bowling_roll_speed = 2.0
	_check(BowlingRollReward.start(game, attacker, roller), "A second real roll starts for the light-contact case")
	await _frames(75)
	_check(victim.action_state != CharacterActor.ActionState.FALLEN, "A light rolling contact does not knock down the victim")
	_check(victim.get_node("Loadout").get_part("head") == "frog", "A light rolling contact does not drop the victim head")
	game.queue_free()
	await game.tree_exited
