extends Node3D

const HeadScene := preload("res://scenes/AnimalHead.tscn")
const MAX_HEADS := 8
const DROP_HEIGHT := 4.0
const EDGE_MARGIN := 1.5
@export var random_drops := true

var _next_drop_at := 5.0
var _random := RandomNumberGenerator.new()
@onready var _match: MatchController = $"../MatchController"
@onready var _platforms: Array[CollisionShape3D] = [
	$"../Arena/CentralPlatform/CollisionShape3D", $"../Arena/LowerPlatform/CollisionShape3D",
]

func _ready() -> void:
	set_physics_process(random_drops)

func nearest_loose_head(from: Vector3, species := "") -> AnimalHead:
	var best: AnimalHead
	var distance := INF
	for head: AnimalHead in get_tree().get_nodes_in_group("animal_heads"):
		if head.is_queued_for_deletion() or not get_parent().is_ancestor_of(head) or (species != "" and head.species != species) or head.is_claimed():
			continue
		var offset := head.global_position.distance_squared_to(from)
		if offset < distance:
			best = head
			distance = offset
	return best

func spawn_at(species: String, location: Vector3) -> AnimalHead:
	var source: MeshInstance3D = $"../Player/CatVisual".get_head_mesh_for_species(species)
	var animal := HeadScene.instantiate() as AnimalHead
	animal.species = species
	add_child(animal)
	animal.set_visual(source)
	animal.global_position = location
	animal.drop_origin = location
	return animal

func count_animal_heads() -> int:
	var count := 0
	for actor: CharacterActor in get_parent().actors:
		if actor.get_node("Loadout").get_part("head") != "":
			count += 1
	for head in get_tree().get_nodes_in_group("animal_heads"):
		if not head.is_queued_for_deletion() and get_parent().is_ancestor_of(head):
			count += 1
	return count

func _physics_process(_delta: float) -> void:
	if _match._finished:
		set_physics_process(false)
		return
	var elapsed := float(MatchController.Tuning.MATCH_SECONDS) - _match.match_time_remaining
	if elapsed + 0.000001 < _next_drop_at:
		return
	if count_animal_heads() < MAX_HEADS:
		var location := _find_drop_location()
		if not location.is_finite():
			return
		var species: String = CharacterLoadout.SPECIES[_random.randi_range(0, CharacterLoadout.SPECIES.size() - 1)]
		spawn_at(species, location)
	_next_drop_at = elapsed + _random.randf_range(3.0, 6.0)

func _find_drop_location() -> Vector3:
	var space := get_world_3d().direct_space_state
	# Cover the full width of either tumbling head, from the platform to the release point.
	var clearance := CylinderShape3D.new()
	clearance.radius = 1.2
	clearance.height = DROP_HEIGHT + clearance.radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	for attempt in 16:
		var floor_shape := _platforms[_random.randi_range(0, _platforms.size() - 1)]
		var half_size := (floor_shape.shape as BoxShape3D).size * 0.5
		var x := _random.randf_range(-half_size.x + EDGE_MARGIN, half_size.x - EDGE_MARGIN)
		var z := _random.randf_range(-half_size.z + EDGE_MARGIN, half_size.z - EDGE_MARGIN)
		var floor_point := floor_shape.to_global(Vector3(x, half_size.y, z))
		query.transform.origin = floor_point + Vector3.UP * (clearance.height * 0.5 + 0.05)
		if space.intersect_shape(query, 1).is_empty():
			return floor_point + Vector3.UP * DROP_HEIGHT
	return Vector3.INF
