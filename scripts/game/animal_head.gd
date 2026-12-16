class_name AnimalHead
extends RigidBody3D

@export var species := "cat"
var drop_origin := Vector3.ZERO

func _ready() -> void:
	drop_origin = global_position

func is_claimed(except_actor: CharacterActor = null) -> bool:
	if has_meta("held_by_crab") or has_meta("talon_holder"):
		return true
	for hand: HandGrabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if hand.is_holding(self) and (except_actor == null or not except_actor.is_ancestor_of(hand)):
			return true
	return false

func set_visual(source: MeshInstance3D) -> void:
	var visual := get_node("Visual") as MeshInstance3D
	var collision := get_node("CollisionShape3D") as CollisionShape3D
	var bounds := source.mesh.get_aabb()
	var center := bounds.position + bounds.size * 0.5
	global_transform = source.global_transform * Transform3D(Basis.IDENTITY, center)
	visual.position = -center
	visual.mesh = source.mesh
	visual.scale = Vector3.ONE
	visual.material_override = source.material_override
	for surface in source.mesh.get_surface_count():
		visual.set_surface_override_material(surface, source.get_surface_override_material(surface))
	# Delivery can spawn another copy of a high-detail head every few seconds.
	# The mesh's local convex hull is identical for every copy.
	var convex: ConvexPolygonShape3D
	if source.mesh.has_meta("animal_head_hull"):
		convex = source.mesh.get_meta("animal_head_hull")
	else:
		convex = source.mesh.create_convex_shape(true, true)
		if convex != null:
			source.mesh.set_meta("animal_head_hull", convex)
	if convex != null:
		collision.shape = convex
		collision.position = -center
	else:
		var sphere := SphereShape3D.new()
		sphere.radius = bounds.size.length() * 0.5
		collision.shape = sphere
		collision.position = Vector3.ZERO
	drop_origin = global_position

func place_beside_wearer(actor: CharacterActor, side_offset: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var excluded: Array[RID] = [get_rid(), actor.get_rid(), actor.get_node("PhysicalRig").get_upper_body().get_rid()]
	var collision := $CollisionShape3D as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision.shape
	query.collision_mask = collision_mask
	query.exclude = excluded
	var forward := -actor.global_basis.z.normalized() * side_offset.length()
	var above := Vector3.UP * side_offset.length()
	for offset: Vector3 in [side_offset, -side_offset, -side_offset + above, above, forward, -forward]:
		var ray := PhysicsRayQueryParameters3D.create(global_position, global_position + offset, collision_mask, excluded)
		query.transform = collision.global_transform.translated(offset)
		if space.intersect_ray(ray).is_empty() and space.intersect_shape(query, 1).is_empty():
			global_position += offset
			return

func recover_from_out_of_bounds() -> void:
	for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber.has_method("is_holding") and grabber.is_holding(self):
			grabber.release()
	global_position = drop_origin
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
