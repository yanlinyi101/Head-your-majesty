extends RefCounted

## Exact XZ footprint against the yellow rectangle, including contact on its edge.
static func overlaps(parts: Dictionary, center: Vector3, half_size: Vector2) -> bool:
	var zone := Rect2(Vector2(center.x, center.z) - half_size, 2.0 * half_size).grow(0.000001)
	var candidates := {}
	for part: MeshInstance3D in parts:
		if not part.is_visible_in_tree() or part.mesh == null or part.mesh.get_surface_count() == 0:
			continue
		var poses := _world_poses(part)
		var rest := part.mesh.get_aabb()
		var bounds: AABB = poses[0] * rest
		for i in range(1, poses.size()):
			bounds = bounds.merge(poses[i] * rest)
		var footprint := Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
		if zone.encloses(footprint):
			return true
		if zone.intersects(footprint, true):
			candidates[part] = poses

	# Test ambiguous silhouettes only after all the cheap inclusion checks.
	for part: MeshInstance3D in candidates:
		if _geometry_touches(part.mesh, candidates[part], zone):
			return true
	return false

static func _world_poses(part: MeshInstance3D) -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	var skin := part.skin
	if skin != null and not part.skeleton.is_empty():
		var skeleton := part.get_node(part.skeleton) as Skeleton3D
		for i in skin.get_bind_count():
			var name := skin.get_bind_name(i)
			var bone := skeleton.find_bone(name) if name != &"" else skin.get_bind_bone(i)
			var pose := skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(i)
			poses.append(part.global_transform * pose)
	if poses.is_empty():
		poses.append(part.global_transform)
	return poses

static func _geometry_touches(mesh: Mesh, poses: Array[Transform3D], zone: Rect2) -> bool:
	# The arrays contain shared rest data only. Every shot uses fresh bone poses.
	if not mesh.has_meta(&"_photo_surfaces"):
		var surfaces: Array = []
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			surfaces.append([arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX],
				arrays[Mesh.ARRAY_BONES], arrays[Mesh.ARRAY_WEIGHTS]])
		mesh.set_meta(&"_photo_surfaces", surfaces)
	for surface: Array in mesh.get_meta(&"_photo_surfaces"):
		if _surface_touches(surface, poses, zone):
			return true
	return false

static func _surface_touches(surface: Array, poses: Array[Transform3D], zone: Rect2) -> bool:
	var vertices: PackedVector3Array = surface[0]
	var indices: PackedInt32Array = surface[1] if surface[1] != null else PackedInt32Array()
	var bones: PackedInt32Array = surface[2] if surface[2] != null else PackedInt32Array()
	var weights: PackedFloat32Array = surface[3] if surface[3] != null else PackedFloat32Array()
	@warning_ignore("integer_division")
	var stride := weights.size() / vertices.size()
	var points := PackedVector2Array()
	points.resize(vertices.size())
	var sides := PackedByteArray()
	sides.resize(vertices.size())
	var common_side := 15
	var start := zone.position
	var end := zone.end
	for i in vertices.size():
		var vertex := vertices[i]
		var world: Vector3
		if stride == 0 or poses.size() == 1:
			world = poses[0] * vertex
		else:
			var first := i * stride
			world = poses[bones[first]] * vertex
			if weights[first] < 1.0:
				world *= weights[first]
				for j in range(first + 1, first + stride):
					if weights[j] > 0.0:
						world += (poses[bones[j]] * vertex) * weights[j]
		var side := int(world.x < start.x) | (int(world.x > end.x) << 1)
		side |= (int(world.z < start.y) << 2) | (int(world.z > end.y) << 3)
		if side == 0 and (indices.is_empty() or indices.has(i)):
			return true
		points[i] = Vector2(world.x, world.z)
		sides[i] = side
		common_side &= side
	if common_side != 0:
		return false

	# A triangle can cross a corner or surround the rectangle without any
	# vertex inside it. Reject faces entirely on one side before testing edges.
	var indexed := not indices.is_empty()
	for i in range(0, indices.size() if indexed else points.size(), 3):
		var a := indices[i] if indexed else i
		var b := indices[i + 1] if indexed else i + 1
		var c := indices[i + 2] if indexed else i + 2
		if (sides[a] & sides[b] & sides[c]) != 0:
			continue
		if _crosses(zone, points[a], points[b], points[c]):
			return true
	return false

static func _crosses(zone: Rect2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var center := zone.get_center()
	var half_size := zone.size * 0.5
	for edge: Vector2 in [b - a, c - b, a - c]:
		var axis := edge.orthogonal()
		var origin := center.dot(axis)
		var radius := half_size.dot(axis.abs())
		var x := a.dot(axis)
		var y := b.dot(axis)
		var z := c.dot(axis)
		if maxf(x, maxf(y, z)) < origin - radius or minf(x, minf(y, z)) > origin + radius:
			return false
	return true
