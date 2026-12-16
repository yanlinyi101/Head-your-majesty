extends Node

enum State { SEEK_HEAD, CHASE_CARRIER, ESCAPE_WITH_HEAD, RECOVER, ESCORT_CARRIER }

const Tuning := preload("res://scripts/util/tuning.gd")

@export var actor_path: NodePath
@export var player_path: NodePath
@export var head_path: NodePath
@export var main_game_path := NodePath("..")

@onready var actor: CharacterActor = get_node(actor_path)
@onready var player: CharacterActor = get_node(player_path)
@onready var head: HeadSystem = get_node(head_path)
@onready var main_game: Node = get_node_or_null(main_game_path)

var state := State.SEEK_HEAD
var _lunge_timer := 0.0
var _recover_timer := 0.0
var _ultra_timer := 0.0
var _opening_head_grace := 0.0
var _ramps: Array[CollisionShape3D] = []
@onready var _bowling_node := get_node_or_null("../RoyalBowling")
@onready var _round_objective := get_node_or_null("../RoundObjective")
var _bowling_aim_timer := 0.0

func _ready() -> void:
	add_to_group("bot_brains")
	if _is_team_mode():
		_opening_head_grace = Tuning.BOT_OPENING_HEAD_GRACE_SECONDS
	for ramp_name in ["RampA", "RampCenter", "RampB"]:
		var ramp := get_node_or_null("../Arena/%s/CollisionShape3D" % ramp_name) as CollisionShape3D
		if ramp != null:
			_ramps.append(ramp)

func _physics_process(delta: float) -> void:
	if _round_objective != null:
		_round_objective.process_bot(self, delta)
		return
	if _bowling_node != null:
		_process_bowling(delta)
		return
	_lunge_timer = maxf(0.0, _lunge_timer - delta)
	_ultra_timer = maxf(0.0, _ultra_timer - delta)
	_opening_head_grace = maxf(0.0, _opening_head_grace - delta)
	_update_state()
	match state:
		State.SEEK_HEAD:
			_seek_head()
		State.CHASE_CARRIER:
			_chase_carrier()
		State.ESCAPE_WITH_HEAD:
			_escape_enemy()
		State.ESCORT_CARRIER:
			_escort_carrier()
		State.RECOVER:
			_recover(delta)
	_update_state()
	_try_nearby_animal_head()
	actor.abilities.forward_held = actor.desired_direction.length_squared() > 0.01
	_try_team_ultra()

func _process_bowling(delta: float) -> void:
	_lunge_timer = maxf(0.0, _lunge_timer - delta)
	_bowling_aim_timer = maxf(0.0, _bowling_aim_timer - delta)
	if actor == null or not actor.is_bot:
		return
	if actor.global_position.y < -2.0:
		state = State.RECOVER
		_recover_timer = Tuning.BOT_RECOVER_SECONDS
	if state == State.RECOVER:
		_recover(delta)
		return
	if not actor.can_act():
		actor.set_move_direction(Vector3.ZERO)
		return
	var ball: AnimalHead
	var best_distance := INF
	for candidate: AnimalHead in _bowling_node.get_heads():
		if _bowling_node.is_ball_held(candidate):
			continue
		var intercept := _bowling_defensive_target(candidate)
		if intercept.is_finite():
			# A goal-side bot can run across the lane and clear on contact.
			var goal_side := signf(intercept.x - candidate.global_position.x)
			if (actor.global_position.x - candidate.global_position.x) * goal_side > 0.0 and actor.global_position.distance_to(intercept) < 12.0:
				var to_ball := candidate.global_position - actor.global_position
				if to_ball.slide(Vector3.UP).length() > 2.4:
					_move_toward(intercept)
				else:
					_drive_bowling_target(actor.global_position, to_ball)
				return
		var distance := actor.global_position.distance_squared_to(candidate.global_position)
		if distance < best_distance:
			ball = candidate
			best_distance = distance
	if ball == null:
		actor.set_move_direction(Vector3.ZERO)
		return
	var attack_target: Vector3 = _bowling_node.get_attack_target(actor.team_id, ball.global_position)
	if not attack_target.is_finite():
		actor.set_move_direction(Vector3.ZERO)
		return
	var aim := attack_target - ball.global_position
	aim.y = 0.0
	if aim.length_squared() < 0.04:
		aim = Vector3.RIGHT if actor.team_id == "coral" else Vector3.LEFT
	var attack_direction := aim.normalized()
	var behind := ball.global_position - attack_direction * 1.45
	behind.y = actor.global_position.y
	# The body capsule stops short of the ball's collision shape, so use a
	# generous arrival radius and let the physical lunge bridge the last gap.
	_drive_bowling_target(behind, attack_direction)

func _drive_bowling_target(target: Vector3, aim: Vector3) -> void:
	var to_target := target - actor.global_position
	to_target.y = 0.0
	if to_target.length_squared() > 1.8 * 1.8:
		_bowling_aim_timer = 0.12
		_move_toward(target)
		return
	# Turn for one short frame before lunging so CharacterActor locks the lane
	# using its ordinary physical lunge. The ball remains entirely physics-owned.
	aim.y = 0.0
	if aim.length_squared() < 0.04:
		aim = Vector3.LEFT if actor.team_id == "teal" else Vector3.RIGHT
	actor.set_move_direction(aim.normalized())
	if _bowling_aim_timer <= 0.0 and _lunge_timer <= 0.0:
		actor.request_lunge()
		_lunge_timer = Tuning.BOT_LUNGE_INTERVAL

func _bowling_defensive_target(ball: AnimalHead) -> Vector3:
	if _bowling_node == null:
		return Vector3.INF
	var velocity := ball.linear_velocity
	velocity.y = 0.0
	var toward_own_guards := -1.0 if actor.team_id == "coral" else 1.0
	if velocity.x * toward_own_guards < 0.5:
		return Vector3.INF
	var guard_x: float = _bowling_node.get_rack_tip_x(actor.team_id)
	var seconds: float = (guard_x - ball.global_position.x) / velocity.x
	if seconds <= 0.0 or seconds > 4.5:
		return Vector3.INF
	var intercept_x: float = guard_x - toward_own_guards * 2.2
	var intercept_seconds := (intercept_x - ball.global_position.x) / velocity.x
	if intercept_seconds <= 0.0:
		return Vector3.INF
	for pin: RigidBody3D in _bowling_node.get_pins():
		if pin.get_meta("team_id") != actor.team_id or pin.get_meta("knocked") or pin.collision_layer == 0:
			continue
		var time_to_pin := (pin.global_position.x - ball.global_position.x) / velocity.x
		var projected_z := ball.global_position.z + velocity.z * time_to_pin
		if absf(projected_z - pin.global_position.z) <= 0.85:
			return Vector3(intercept_x, actor.global_position.y, ball.global_position.z + velocity.z * intercept_seconds)
	return Vector3.INF

func _try_nearby_animal_head() -> void:
	if not _is_team_mode() or actor.is_carrier or not actor.can_interact() or actor.get_node("Loadout").get_part("head") != "":
		return
	for animal: AnimalHead in get_tree().get_nodes_in_group("animal_heads"):
		if animal.is_queued_for_deletion() or actor.global_position.distance_squared_to(animal.global_position) > 4.0:
			continue
		if animal.is_claimed():
			continue
		for side in ["LeftHandGrabber", "RightHandGrabber"]:
			var hand := actor.get_node("PhysicalRig").get_node(side) as HandGrabber
			if hand.held_body == null and hand._is_valid_candidate(animal):
				main_game._equip_animal_head(actor, animal)
				return

func _update_state() -> void:
	if state == State.RECOVER:
		return
	if actor.global_position.y < -2.0:
		state = State.RECOVER
		_recover_timer = Tuning.BOT_RECOVER_SECONDS
	elif actor.is_carrier:
		state = State.ESCAPE_WITH_HEAD
	else:
		var carrier := _enemy_carrier()
		if carrier != null:
			state = State.CHASE_CARRIER
		elif _friendly_carrier() != null:
			state = State.ESCORT_CARRIER
		else:
			state = State.SEEK_HEAD

func _seek_head() -> void:
	if _opening_head_grace > 0.0:
		actor.set_move_direction(Vector3.ZERO)
		return
	_move_toward(head.global_position)
	head.request_bot_pickup(actor)

func _chase_carrier() -> void:
	var target := _enemy_carrier()
	if target == null:
		return
	_move_toward(target.global_position)
	if actor.global_position.distance_to(target.global_position) <= Tuning.BOT_LUNGE_RANGE and _lunge_timer <= 0.0:
		actor.request_lunge()
		_lunge_timer = Tuning.BOT_LUNGE_INTERVAL

func _escape_enemy() -> void:
	var target := _nearest_enemy()
	if target == null:
		actor.set_move_direction(Vector3.ZERO)
		return
	var away := actor.global_position - target.global_position
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.RIGHT
	_move_toward(actor.global_position + away.normalized() * 4.0)

func _escort_carrier() -> void:
	var target := _nearest_enemy()
	if target == null:
		actor.set_move_direction(Vector3.ZERO)
		return
	_move_toward(target.global_position)
	if actor.global_position.distance_to(target.global_position) <= Tuning.BOT_LUNGE_RANGE and _lunge_timer <= 0.0:
		actor.request_lunge()
		_lunge_timer = Tuning.BOT_LUNGE_INTERVAL

func _recover(delta: float) -> void:
	_recover_timer -= delta
	actor.set_move_direction(Vector3.ZERO)
	if _recover_timer <= 0.0:
		state = State.SEEK_HEAD

func _move_toward(target: Vector3) -> void:
	target = _uphill_waypoint(target)
	var direction := target - actor.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.01:
		actor.set_move_direction(Vector3.ZERO)
		return
	var movement_target := _find_obstacle_detour(target, direction)
	var detour := movement_target - actor.global_position
	detour.y = 0.0
	actor.set_move_direction(detour.normalized())

func _uphill_waypoint(target: Vector3) -> Vector3:
	if _ramps.is_empty():
		return target
	var nearest := _ramps[0]
	for ramp in _ramps:
		if absf(ramp.global_position.x - actor.global_position.x) < absf(nearest.global_position.x - actor.global_position.x):
			nearest = ramp
	var half_size := (nearest.shape as BoxShape3D).size * 0.5
	var upper := nearest.to_global(Vector3(0.0, half_size.y, -half_size.z))
	if actor.global_position.z <= upper.z or target.z >= upper.z:
		return target
	var lower := nearest.to_global(Vector3(0.0, half_size.y, half_size.z))
	# Approach the foot before turning uphill. Otherwise a diagonal shortcut
	# leads into the vertical lip between two ramps.
	if actor.global_position.z > lower.z + 0.7 or absf(actor.global_position.x - lower.x) > half_size.x - 0.55:
		return lower + Vector3.BACK * 0.6
	return upper + Vector3.FORWARD * 0.6

func _find_obstacle_detour(target: Vector3, direction: Vector3) -> Vector3:
	var space := actor.get_world_3d().direct_space_state
	var origin := actor.global_position + (Vector3.DOWN * 0.2 if actor.is_on_wall() else Vector3.UP)
	# A distant prop behind the next turn should not make a pursuer walk
	# sideways along the entire arena. Steer around the immediate obstacle.
	var destination := origin + direction.limit_length(4.0)
	var direct := PhysicsRayQueryParameters3D.create(origin, destination)
	direct.collision_mask = 1
	direct.exclude = [actor.get_rid()]
	if space.intersect_ray(direct).is_empty():
		return target
	var forward := direction.normalized()
	for angle in [35.0, -35.0, 65.0, -65.0, 90.0, -90.0, 135.0, -135.0]:
		var step := forward.rotated(Vector3.UP, deg_to_rad(angle)) * 2.3
		direct.to = origin + step
		if space.intersect_ray(direct).is_empty():
			return actor.global_position + step
	return actor.global_position

func _enemy_carrier() -> CharacterActor:
	for candidate in _actors():
		if candidate == actor or not candidate.is_carrier or _are_allies(candidate):
			continue
		return candidate
	if not _is_team_mode() and player != actor and player.is_carrier:
		return player
	return null

func _friendly_carrier() -> CharacterActor:
	for candidate in _actors():
		if candidate != actor and candidate.is_carrier and _are_allies(candidate):
			return candidate
	return null

func _nearest_enemy() -> CharacterActor:
	var nearest: CharacterActor
	var best_distance := INF
	for candidate in _actors():
		if candidate == actor or _are_allies(candidate):
			continue
		var distance := actor.global_position.distance_squared_to(candidate.global_position)
		if distance < best_distance:
			best_distance = distance
			nearest = candidate
	if nearest == null and not _is_team_mode() and player != actor:
		nearest = player
	return nearest

func _actors() -> Array:
	if main_game != null:
		return main_game.get("actors")
	return [player, actor]

func _is_team_mode() -> bool:
	return main_game != null and main_game.get("team_mode") == true

func _are_allies(candidate: CharacterActor) -> bool:
	return _is_team_mode() and actor.team_id != "" and candidate.team_id == actor.team_id

func _try_team_ultra() -> void:
	if not _is_team_mode() or _opening_head_grace > 0.0 or state == State.RECOVER:
		return
	if actor.abilities.is_eagle_flight_active():
		var aim := head.global_position + Vector3.UP * 1.2 - actor.global_position
		actor.set_flight_direction(aim.normalized())
	if _ultra_timer > 0.0 or not actor.can_act():
		return
	_ultra_timer = 0.75
	var enemy := _nearest_enemy()
	var distance := actor.global_position.distance_to(enemy.global_position) if enemy != null else INF
	var ultra: UltraState = actor.abilities.state
	if not actor.is_carrier and state in [State.SEEK_HEAD, State.CHASE_CARRIER]:
		if ultra.stored_species != "crab" or distance < 3.0:
			actor.request_ultra()
		var to_head := head.global_position - actor.global_position
		if ultra.active_species == "frog" and to_head.length() <= actor.abilities.frog.tongue_range() and -actor.global_basis.z.dot(to_head.normalized()) > 0.8:
			actor.request_head_grab()
		elif ultra.active_species == "eagle" and to_head.length() < 2.5:
			actor.request_head_grab()
	if enemy == null:
		return
	var offset := actor.to_local(enemy.global_position)
	var side := "right" if offset.x > 0.0 else "left"
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	if distance < 3.0:
		match loadout.get_part("fore_left"):
			"ram": actor.abilities.request_fore_skill(side)
			"crab":
				if enemy.is_lunging():
					actor.abilities.request_fore_skill(side)
		match loadout.get_part("hind_left"):
			"ram":
				if offset.z > 0.0 and ultra.active_species != "frog":
					actor.abilities.ram_crab.hind_action()
			"crab":
				if enemy.is_lunging():
					actor.abilities.ram_crab.strafe("left" if side == "right" else "right")
	elif distance < 8.0 and state == State.CHASE_CARRIER and loadout.get_part("hind_left") == "frog" and actor.is_on_floor():
		actor.request_jump()
