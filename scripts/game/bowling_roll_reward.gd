class_name BowlingRollReward
extends RefCounted

const ROLL_DISTANCE := 6.0

static func start(game: Node, attacker: CharacterActor, target: CharacterActor) -> bool:
	if not is_instance_valid(game) or not is_instance_valid(attacker) or not is_instance_valid(target) or attacker == target:
		return false
	var direction := target.global_position - attacker.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		direction = -attacker.global_basis.z
	return target.begin_bowling_roll(game, direction, ROLL_DISTANCE)
