extends SceneTree

const PhotoZone := preload("res://scripts/game/photo_zone.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	await _run()


func _run() -> void:
	await _test_exact_edge_and_empty_corner()
	await _test_airborne_geometry_ignores_height()
	await _test_baked_skin_pose_updates_broadphase()
	if _failures.is_empty():
		print("PASS test_photo_zone")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)


func _test_exact_edge_and_empty_corner() -> void:
	var mesh := _make_triangle_mesh(Vector3(0, 0, 0), Vector3(2, 0, 0), Vector3(0, 0, 2))
	var part := _make_part(mesh)
	await process_frame
	if not PhotoZone.overlaps({part: "torso"}, Vector3(-0.5, 0, 0.5), Vector2(0.5, 0.5)):
		_failures.append("The triangle just touches the vertical yellow edge.")
	if not PhotoZone.overlaps({part: "torso"}, Vector3(1.5, 0, 1.5), Vector2(0.5, 0.5)):
		_failures.append("A sloping edge touching a single rectangle corner should qualify.")
	if not PhotoZone.overlaps({part: "torso"}, Vector3(0.5, 0, 0.5), Vector2(0.1, 0.1)):
		_failures.append("A triangle surrounding the zone should qualify without any vertex inside.")
	if PhotoZone.overlaps({part: "Torso"}, Vector3(2, 0, 2), Vector2(0.5, 0.5)):
		_failures.append("AABB-only empty-corner contact should not count as overlap.")
	part.queue_free()
	await process_frame


func _test_airborne_geometry_ignores_height() -> void:
	var mesh := _make_triangle_mesh(Vector3(-0.4, 25, -0.4), Vector3(0.4, 25, -0.4), Vector3(-0.4, 25, 0.4))
	var part := _make_part(mesh)
	await process_frame
	if not PhotoZone.overlaps({part: "Torso"}, Vector3(0, 0, 0), Vector2(0.5, 0.5)):
		_failures.append("Airborne geometry should still count when its XZ footprint overlaps.")
	part.queue_free()
	await process_frame


func _test_baked_skin_pose_updates_broadphase() -> void:
	var skeleton := Skeleton3D.new()
	root.add_child(skeleton)
	skeleton.add_bone("Root")
	skeleton.set_bone_rest(0, Transform3D.IDENTITY)
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(10, 0, 0),
		Vector3(12, 0, 0),
		Vector3(10, 0, 2),
	])
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var skin := skeleton.create_skin_from_rest_transforms()
	var part := MeshInstance3D.new()
	part.mesh = mesh
	skeleton.add_child(part)
	part.skeleton = NodePath("..")
	part.skin = skin
	skeleton.set_bone_pose_position(0, Vector3(-10, 0, 0))
	await process_frame
	if not PhotoZone.overlaps({part: "head"}, Vector3(0.5, 0, 0.5), Vector2(0.1, 0.1)):
		_failures.append("Baked posed skin moved from outside rest AABB into the photo zone but was not detected.")
	skeleton.set_bone_pose_position(0, Vector3(10, 0, 0))
	await process_frame
	if not PhotoZone.overlaps({part: "head"}, Vector3(20.5, 0, 0.5), Vector2(0.1, 0.1)):
		_failures.append("Opposite-direction posed skin moved outside its bind bounds but was not detected.")
	part.queue_free()
	skeleton.queue_free()
	await process_frame


func _make_part(mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	root.add_child(part)
	return part


func _make_triangle_mesh(a: Vector3, b: Vector3, c: Vector3) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([a, b, c])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
