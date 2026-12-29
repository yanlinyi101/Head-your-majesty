extends RefCounted

# Each packet stands alone. The session filters stale packets and handles
# reliable flow events. Never run a second simulation on the receiving side.
const POSE_BYTES := 14 # xyz + quaternion, all half floats
const STEP := 1.0 / 20.0
const HANDS := ["LeftHandGrabber", "RightHandGrabber"]

var _animals := {}
var _targets: Dictionary[Node3D, Transform3D] = {}
var _remaining := 0.0
var _effects := []
var _effect_sequence := 0

func setup(game: Node) -> void:
	game.set_physics_process(false)
	game.match_controller.set_process(false)
	game.get_node("AnimalHeadSpawner").set_physics_process(false)
	game.get_node("RuneSpawner").stop_spawning()
	for brain in game.get_tree().get_nodes_in_group("bot_brains"):
		if game.is_ancestor_of(brain):
			brain.set_physics_process(false)
	for actor: CharacterActor in game.actors:
		actor.set_physics_process(false)
		var rig: PhysicalRig = actor.get_node("PhysicalRig")
		rig.set_physics_process(false)
		for side in HANDS:
			rig.get_node(side).set_physics_process(false)
		actor.lunge_started.disconnect(game._on_lunge_started)
		actor.lunge_started.connect(game._spawn_lunge_direction_marker)
		actor.lunge_hit.disconnect(game._on_lunge_hit)
	for body in _bodies(game):
		if body is RigidBody3D:
			body.freeze = true
	# Keep presentation and audio listeners. Gameplay callbacks would drop
	# equipment twice or restart scoring on receipt of a wear notification.
	game.king_head.set_physics_process(false)
	game.king_head.contact_monitor = false
	game.king_head.worn.disconnect(game._on_head_worn)
	game.king_head.loosened.disconnect(game.match_controller.on_head_became_loose)

func capture(game: Node) -> Array:
	var bodies := _bodies(game)
	var animals := {}
	for animal: AnimalHead in game.get_tree().get_nodes_in_group("animal_heads"):
		if game.is_ancestor_of(animal) and not animal.is_queued_for_deletion():
			animals[animal.get_instance_id()] = animal.species
			bodies.append(animal)
	var runes := PackedVector3Array()
	for rune: EnergyRune in game.get_node("RuneSpawner").get_active_runes():
		runes.append(rune.global_position)
	var actors := []
	var double_drop := _record_impact.bind(0.0, "double_drop")
	if not game.lunge_double_head_drop.is_connected(double_drop):
		game.lunge_double_head_drop.connect(double_drop)
	for actor: CharacterActor in game.actors:
		if not actor.lunge_hit.is_connected(_record_impact):
			actor.lunge_hit.connect(_record_impact)
			actor.abilities.ram_crab.skill_hit.connect(_record_impact.bind("skill"))
			actor.abilities.ram_crab.contact_blocked.connect(_record_impact.bind(0.0, "block"))
			actor.abilities.frog.tongue_shown.connect(_record_tongue.bind(actors.size()))
		actors.append(_actor_state(actor, bodies))
	var crab_holds := {}
	for index in bodies.size():
		if bodies[index].has_meta("held_by_crab"):
			crab_holds[index] = game.actors.find(bodies[index].get_meta("held_by_crab").actor)
	var clock: MatchController = game.match_controller
	return [clock.match_time_remaining, clock.scores.duplicate(), clock.team_scores.duplicate(),
		game.king_head.state, game.king_head.carrier_id, clock._hold_stability_time,
		actors, animals, runes, crab_holds, _encode_poses(bodies), _effects.duplicate()]

# Repeat brief effects across packets without replaying the underlying actions.
func _record_impact(attacker: CharacterActor, target: CharacterActor, speed: float, kind := "hit") -> void:
	var actors: Array = attacker.get_parent().actors
	_record_effect([kind, actors.find(attacker), actors.find(target), speed])

func _record_tongue(start: Vector3, end: Vector3, index: int) -> void:
	_record_effect(["tongue", index, start, end])

func _record_effect(effect: Array) -> void:
	_effect_sequence += 1
	_effects.append([_effect_sequence] + effect)
	if _effects.size() > 4:
		_effects.pop_front()

func apply(game: Node, state: Array) -> void:
	var bodies := _bodies(game)
	_sync_animals(game, bodies, state[7])
	_sync_runes(game.get_node("RuneSpawner"), state[8])
	_set_targets(bodies, state[10])
	for index in bodies.size():
		if state[9].has(index):
			bodies[index].set_meta("held_by_crab", game.actors[state[9][index]].abilities.ram_crab)
		elif bodies[index].has_meta("held_by_crab"):
			bodies[index].remove_meta("held_by_crab")
	var clock: MatchController = game.match_controller
	clock.match_time_remaining = state[0]
	var previous_personal := clock.scores
	clock.scores = state[1]
	var previous_scores := clock.team_scores
	clock.team_scores = state[2]
	var head: HeadSystem = game.king_head
	if head.has_meta("talon_holder"):
		head.remove_meta("talon_holder")
	for index in game.actors.size():
		var actor: CharacterActor = game.actors[index]
		actor.is_carrier = actor.participant_id == state[4]
		clock._point_accumulators[actor.participant_id] = state[6][index].get("fraction", 0.0)
		_apply_actor(actor, bodies, state[6][index])
	_apply_crown(game, state[3], state[4])
	game._sync_held_head_participants()
	clock._hold_stability_time = state[5]
	# Deliver score feedback only after both the roster and crown reflect this snapshot.
	for id in clock.scores:
		if previous_personal.get(id, 0) != clock.scores[id]:
			clock.score_changed.emit(id, clock.scores[id])
	for team in clock.team_scores:
		if previous_scores[team] != clock.team_scores[team]:
			clock.team_score_changed.emit(team, clock.team_scores[team])
	for event in state[11]:
		if event[0] <= _effect_sequence:
			continue
		_effect_sequence = event[0]
		var source: CharacterActor = game.actors[event[2]]
		if event[1] == "tongue":
			source.abilities.frog._show_tongue(event[3], event[4])
		elif event[1] == "hit":
			var target: CharacterActor = game.actors[event[3]]
			target.lunge_hit.emit(source, target, event[4])
			if game.player == source or game.player == target:
				game.hud.set_context_feedback("身体命中" if game.player == source else "受到撞击", "hit")
		elif event[1] == "skill":
			source.abilities.ram_crab.skill_hit.emit(source, game.actors[event[3]], event[4])
		elif event[1] == "block":
			var defender: CharacterActor = game.actors[event[3]]
			defender.abilities.ram_crab.contact_blocked.emit(source, defender)
		elif event[1] == "double_drop":
			game.lunge_double_head_drop.emit(source, game.actors[event[3]])

func _apply_crown(game: Node, status: int, carrier: String) -> void:
	var head: HeadSystem = game.king_head
	if head.state == status and head.carrier_id == carrier:
		return
	var old := head.carrier_id
	var landed := head.state == HeadSystem.State.DROPPING and status == HeadSystem.State.LOOSE
	head.state = status
	head.carrier_id = carrier
	head.carrier_node = game._actor_by_id(carrier)
	game.match_controller.current_carrier_id = carrier
	game.match_controller.carrier_changed.emit(carrier)
	if old != "":
		head.remove_from_group("worn")
		head.add_to_group("grabbable")
		if status != HeadSystem.State.DROPPING:
			head.loosened.emit(old)
	if status == HeadSystem.State.DROPPING:
		head.reset_to_center.emit()
	if carrier != "":
		head.remove_from_group("grabbable")
		head.add_to_group("worn")
		head.worn.emit(carrier)
	elif landed:
		head.landed.emit()

func _actor_state(actor: CharacterActor, bodies: Array[Node3D]) -> Dictionary:
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var loadout: CharacterLoadout = actor.get_node("Loadout")
	var slots := PackedByteArray()
	for slot in CharacterLoadout.SLOTS:
		slots.append(CharacterLoadout.SPECIES.find(loadout.get_part(slot)) + 1)
	var grips := []
	for side in HANDS:
		var hand: HandGrabber = rig.get_node(side)
		if hand.hooked_surface != null:
			grips.append(actor.get_parent().get_path_to(hand.hooked_surface))
		else:
			grips.append(bodies.find(hand.held_body))
	var ability: CharacterAbilities = actor.abilities
	var ultra := ability.state
	return {
		"fraction": actor.get_parent().match_controller._point_accumulators[actor.participant_id],
		"slots": slots, "bot": actor.is_bot, "action": actor.action_state, "velocity": actor.velocity,
		"lunge": [actor._lunge_time_remaining, actor._lunge_cooldown_remaining, actor._locked_lunge_direction, actor._air_lunge_used],
		"rig": [rig.raised, rig.gliding, rig.left_hand_reaching, rig.right_hand_reaching],
		"grips": grips,
		"ultra": [ultra.energy, ultra.stored_species, ultra.active_species, ultra.active_time_remaining],
		"eagle": [actor._eagle_air_active, ability._eagle_dive_active, ultra.eagle_grab_chance_used, ability.head_abilities.held_head != null],
		"lift": ability.ram_crab._lift_remaining, "stun": ability.ram_crab._stun_remaining,
		"tongue": ability.frog.tongue_uses_remaining,
	}

func _apply_actor(actor: CharacterActor, bodies: Array[Node3D], data: Dictionary) -> void:
	var loadout: CharacterLoadout = actor.get_node("Loadout")
	for index in CharacterLoadout.SLOTS.size():
		var species: int = data.slots[index]
		loadout.set_part(CharacterLoadout.SLOTS[index], "" if species == 0 else CharacterLoadout.SPECIES[species - 1])
	var was_lunging := actor.is_lunging()
	actor.is_bot = data.bot
	actor.action_state = data.action
	actor.velocity = data.velocity
	actor._lunge_time_remaining = data.lunge[0]
	actor._lunge_cooldown_remaining = data.lunge[1]
	actor._locked_lunge_direction = data.lunge[2]
	actor._air_lunge_used = data.lunge[3]
	actor._eagle_air_active = data.eagle[0]
	if not was_lunging and actor.is_lunging():
		actor.lunge_started.emit(actor)
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	rig.raised = data.rig[0]
	rig.gliding = data.rig[1]
	rig.left_hand_reaching = data.rig[2]
	rig.right_hand_reaching = data.rig[3]
	for index in HANDS.size():
		var hand: HandGrabber = rig.get_node(HANDS[index])
		var grip: Variant = data.grips[index]
		var held := bodies[grip] as RigidBody3D if grip is int and grip >= 0 else null
		var surface := actor.get_parent().get_node_or_null(grip) as StaticBody3D if grip is NodePath else null
		if hand.held_body != held or hand.hooked_surface != surface:
			hand.held_body = held
			hand.hooked_surface = surface
			hand._target_actor = hand._player_actor_for_body(held)
			if held != null or surface != null:
				hand.grip_secured.emit()
			else:
				hand.grip_released.emit()
	var ability: CharacterAbilities = actor.abilities
	var ultra := ability.state
	ultra.crowned = actor.is_carrier
	ultra.energy = data.ultra[0]
	ultra.stored_species = data.ultra[1]
	var started: bool = ultra.active_species == "" and data.ultra[2] != ""
	ultra.active_species = data.ultra[2]
	ultra.active_time_remaining = data.ultra[3]
	if started:
		ultra.released.emit()
	ultra.eagle_grab_chance_used = data.eagle[2]
	ability._eagle_dive_active = data.eagle[1]
	ability.ram_crab._lift_remaining = data.lift
	ability.ram_crab._stun_remaining = data.stun
	ability.ram_crab.ultra_species = ultra.active_species if ultra.active_species in ["ram", "crab"] else ""
	ability.frog.tongue_uses_remaining = data.tongue
	ability.head_abilities.held_head = bodies[0] if data.eagle[3] else null
	if data.eagle[3]:
		bodies[0].set_meta("talon_holder", ability.head_abilities)

func _sync_animals(game: Node, bodies: Array[Node3D], animals: Dictionary) -> void:
	for id in _animals.keys():
		if not animals.has(id):
			_animals[id].queue_free()
			_animals.erase(id)
	for id in animals:
		if not _animals.has(id):
			var animal: AnimalHead = game.get_node("AnimalHeadSpawner").spawn_at(animals[id], Vector3.ZERO)
			animal.freeze = true
			_animals[id] = animal
		bodies.append(_animals[id])

func _sync_runes(spawner: RuneSpawner, positions: PackedVector3Array) -> void:
	positions = positions.duplicate()
	for rune in spawner.get_active_runes():
		if rune.global_position not in positions:
			rune.queue_free()
		else:
			positions.remove_at(positions.find(rune.global_position))
	for position in positions:
		var rune := EnergyRune.new()
		spawner.add_child(rune)
		rune.global_position = position
		rune.monitoring = false
		rune.set_physics_process(false)
		spawner._active_runes.append(rune)

# TeamMain has fixed seats. Dynamic animal heads follow these static bodies
# in packet order, so hand references and poses share the same indexes.
func _bodies(game: Node) -> Array[Node3D]:
	var result: Array[Node3D] = [game.king_head, game.get_node("CarryBlockA"), game.get_node("CarryBlockB")]
	for actor: CharacterActor in game.actors:
		var rig: PhysicalRig = actor.get_node("PhysicalRig")
		result.append(actor)
		result.append(rig.get_upper_body())
		for limb in PhysicalRig.LIMB_NAMES:
			result.append(rig.get_node(limb))
	return result

func _encode_poses(bodies: Array[Node3D]) -> PackedByteArray:
	var buffer := PackedByteArray()
	buffer.resize(bodies.size() * POSE_BYTES)
	var offset := 0
	for body in bodies:
		var p := body.global_position
		var q := body.global_basis.get_rotation_quaternion()
		for value in [p.x, p.y, p.z, q.x, q.y, q.z, q.w]:
			buffer.encode_half(offset, value)
			offset += 2
	return buffer

func _set_targets(bodies: Array[Node3D], buffer: PackedByteArray) -> void:
	var previous := _targets
	_targets = {}
	var i := 0
	for body in bodies:
		var p := Vector3(buffer.decode_half(i), buffer.decode_half(i + 2), buffer.decode_half(i + 4))
		var q := Quaternion(buffer.decode_half(i + 6), buffer.decode_half(i + 8), buffer.decode_half(i + 10), buffer.decode_half(i + 12))
		i += POSE_BYTES
		_targets[body] = Transform3D(Basis(q.normalized()), p)
		if not previous.has(body) or body.global_position.distance_squared_to(p) > 16.0:
			body.global_transform = _targets[body]
	_remaining = STEP

func interpolate(delta: float) -> void:
	if _remaining <= 0.0:
		return
	var weight := minf(1.0, delta / _remaining)
	for body in _targets:
		if is_instance_valid(body):
			body.global_transform = body.global_transform.interpolate_with(_targets[body], weight)
	_remaining -= delta
