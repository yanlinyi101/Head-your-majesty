extends Node3D

const DELIVERY_HEIGHT := 1.7
const SUPPLY_MIN_SEPARATION := 3.2
@onready var game := get_parent()
@onready var spawner := $"../AnimalHeadSpawner"
@onready var rules: MatchController = $"../MatchController"
@onready var socket: MeshInstance3D = $InstalledHead
@onready var socket_origin := socket.position
@onready var ring := $DeliveryMark.mesh as TorusMesh
var requested_species: String = CharacterLoadout.SPECIES[0]
var delivered_count := 0
var _restock_cooldown := 0.0
var _recent_supply_spots: Array[Vector2] = []
var _last_team := ""
var _feedback_remaining := 0.0

func _ready() -> void:
	$Request.text = "点单 · %s头" % CharacterLoadout.NAMES[requested_species]
	$Status.text = ""

func _physics_process(delta: float) -> void:
	if rules._finished:
		return
	_feedback_remaining = maxf(0.0, _feedback_remaining - delta)
	_restock_cooldown = maxf(0.0, _restock_cooldown - delta)
	if _feedback_remaining == 0.0:
		$Status.text = ""
	var nearest := INF
	var tied: Array[CharacterActor] = []
	for actor: CharacterActor in game.actors:
		if not _can_deliver(actor):
			continue
		var offset := actor.global_position - global_position
		var distance := Vector2(offset.x, offset.z).length_squared()
		if distance < nearest:
			nearest = distance
			tied.clear()
		if distance == nearest:
			tied.append(actor)
	if tied.size() > 1:
		tied.sort_custom(func(a, b): return a.participant_id < b.participant_id)
		try_deliver(tied.pick_random())
	elif tied.size() == 1:
		try_deliver(tied[0])
	_restock()

func _can_deliver(actor: CharacterActor) -> bool:
	# Delivery is deliberately based only on the worn loadout. A remote or
	# hand-held head must never satisfy the order.
	return not rules._finished and not actor.is_carrier and _at_counter(actor) and actor.get_node("Loadout").get_part("head") == requested_species

func try_deliver(actor: CharacterActor) -> bool:
	if not _can_deliver(actor):
		return false
	actor.get_node("Loadout").set_part("head", "")
	_install_head(requested_species)
	delivered_count += 1
	_last_team = "珊瑚队" if actor.team_id == "coral" else "青绿队"
	_feedback_remaining = 1.4
	$Status.text = "%s  +1" % _last_team
	$Status.modulate = Color("ff997e") if actor.team_id == "coral" else Color("72e5d9")
	_set_requested_species(CharacterLoadout.SPECIES[delivered_count % CharacterLoadout.SPECIES.size()])
	rules.award_objective_points(actor.team_id, 1, {actor.participant_id: 1})
	return true

func _at_counter(actor: CharacterActor) -> bool:
	var offset := actor.global_position - global_position
	var capsule := actor.get_node("CollisionShape3D").shape as CapsuleShape3D
	return absf(offset.y) <= DELIVERY_HEIGHT and Vector2(offset.x, offset.z).length() <= ring.outer_radius + capsule.radius

func _install_head(species: String) -> void:
	var source: MeshInstance3D = game.get_node("Player/CatVisual").get_head_mesh_for_species(species)
	socket.mesh = source.mesh
	socket.material_override = source.material_override
	for index in source.mesh.get_surface_count():
		socket.set_surface_override_material(index, source.get_surface_override_material(index))
	var bounds := source.mesh.get_aabb()
	socket.scale = Vector3.ONE * (1.2 / bounds.size.y)
	socket.position = socket_origin - (bounds.get_center() - Vector3.UP * bounds.size.y * 0.5) * socket.scale
	socket.show()

func _restock() -> void:
	if _restock_cooldown > 0.0:
		return
	var inventory: Array[String] = []
	var matching_loose: Array[AnimalHead] = []
	var other_loose: Array[AnimalHead] = []
	for actor: CharacterActor in game.actors:
		var worn: String = actor.get_node("Loadout").get_part("head")
		if worn != "":
			inventory.append(worn)
	for head: AnimalHead in get_tree().get_nodes_in_group("animal_heads"):
		if head.is_queued_for_deletion() or not game.is_ancestor_of(head):
			continue
		inventory.append(head.species)
		if not head.is_claimed():
			if head.species == requested_species:
				matching_loose.append(head)
			else:
				other_loose.append(head)

	while inventory.size() > spawner.MAX_HEADS:
		if other_loose.is_empty() and matching_loose.is_empty():
			return
		var excess: AnimalHead = matching_loose.pop_back() if other_loose.is_empty() else other_loose.pop_back()
		inventory.erase(excess.species)
		excess.free()

	if inventory.size() == spawner.MAX_HEADS and matching_loose.is_empty() and other_loose.is_empty():
		# Every parcel belongs to a player. Keep a valid order, even after a loadout swap.
		if not inventory.has(requested_species):
			_set_requested_species(inventory[0])
		return
	while inventory.size() < spawner.MAX_HEADS or matching_loose.is_empty():
		var spot := _sample_supply_spot()
		if not spot.is_finite():
			_restock_cooldown = 0.25
			return
		if inventory.size() == spawner.MAX_HEADS:
			var spare: AnimalHead = other_loose.pop_back()
			inventory.erase(spare.species)
			spare.free()
		var species: String = requested_species if matching_loose.is_empty() else CharacterLoadout.SPECIES.pick_random()
		var parcel: AnimalHead = spawner.spawn_at(species, spot)
		inventory.append(species)
		if species == requested_species:
			matching_loose.append(parcel)
		_recent_supply_spots.append(Vector2(spot.x, spot.z))
		if _recent_supply_spots.size() > 12:
			_recent_supply_spots.pop_front()

func _set_requested_species(species: String) -> void:
	requested_species = species
	$Request.text = "点单 · %s头" % CharacterLoadout.NAMES[requested_species]

func _sample_supply_spot() -> Vector3:
	var occupied := _recent_supply_spots.duplicate()
	for head: AnimalHead in get_tree().get_nodes_in_group("animal_heads"):
		if game.is_ancestor_of(head) and not head.is_queued_for_deletion():
			occupied.append(Vector2(head.global_position.x, head.global_position.z))
	for _attempt in 24:
		var candidate: Vector3 = spawner._find_drop_location()
		if not candidate.is_finite():
			continue
		var landing := Vector2(candidate.x, candidate.z)
		if landing.distance_to(Vector2(global_position.x, global_position.z)) < 4.0:
			continue
		var crowded := false
		for previous in occupied:
			if landing.distance_to(previous) < SUPPLY_MIN_SEPARATION:
				crowded = true
				break
		if not crowded:
			return candidate
	return Vector3.INF

func get_status_text() -> String:
	var request := "雕像点单 · %s头" % CharacterLoadout.NAMES[requested_species]
	if _feedback_remaining > 0.0:
		return "%s交单 +1　　%s" % [_last_team, request]
	return "%s　　戴上后进黄圈自动交单" % request

func process_bot(brain, _delta: float) -> void:
	var actor: CharacterActor = brain.actor
	if not actor.can_act():
		return
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	if actor.get_node("Loadout").get_part("head") == requested_species:
		var at_statue := _at_counter(actor)
		if at_statue:
			actor.set_move_direction(Vector3.ZERO)
		else:
			var side := (actor.global_position - global_position).slide(Vector3.UP).normalized()
			brain._move_toward(global_position + side * 1.3)
		return
	rig.set_raised(false)
	var head: AnimalHead = spawner.nearest_loose_head(actor.global_position, requested_species)
	if head == null:
		actor.set_move_direction(Vector3.ZERO)
		return
	brain._move_toward(head.global_position)
	for hand: HandGrabber in [rig.get_node("LeftHandGrabber"), rig.get_node("RightHandGrabber")]:
		if hand.held_body == null and hand._is_valid_candidate(head):
			game._equip_animal_head(actor, head)
			return
