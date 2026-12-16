extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const SPECIES := ["ram", "crab", "frog"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var actor := main.get_node("Player") as CharacterActor
	var visual := actor.get_node("CatVisual") as Node3D
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	for species in SPECIES:
		var head := visual.call("get_head_mesh_for_species", species) as MeshInstance3D
		if head == null or head.mesh == null or head.mesh.get_surface_count() < 2:
			_fail("%s head is not a complete merged multi-surface mesh" % species)
			return
		if head.mesh.get_aabb().size.length() < 0.5:
			_fail("%s head is too small to read" % species)
			return
		loadout._parts["head"] = species
		await process_frame
		if not head.is_visible_in_tree():
			_fail("%s head did not follow the neck mount" % species)
			return
		for slot in ["fore_left", "fore_right", "hind_left", "hind_right"]:
			loadout._parts[slot] = species
		await process_frame
		for slot in ["fore_left", "fore_right", "hind_left", "hind_right"]:
			var limb := visual.find_child("%s_%s" % [String(species).capitalize(), slot], true, false) as Node3D
			if limb == null or not limb.is_visible_in_tree():
				_fail("%s %s limb is not visible" % [species, slot])
				return
		var parts: Dictionary = visual._roster_parts[species]
		var pelvis: MeshInstance3D = parts.Pelvis
		var skeleton := pelvis.get_node(pelvis.skeleton) as Skeleton3D
		# Stress the bind weights with asymmetric legs. A static rest check alone
		# cannot catch cracks caused by incompatible weights across a shared rim.
		visual.set_process(false)
		for side in ["L", "R"]:
			var bone := skeleton.find_bone("Hind." + side)
			var pose := skeleton.get_bone_global_rest(bone)
			pose.basis = pose.basis.rotated(Vector3.RIGHT, 1.05 if side == "L" else -0.65).scaled(Vector3(1, 1.35, 1))
			skeleton.set_bone_global_pose(bone, pose)
		var hip_vertices := _skin_points(pelvis, skeleton)
		for side in ["left", "right"]:
			var limb_vertices := _skin_points(parts["hind_" + side], skeleton)
			var shared := 0
			var gap := 0.0
			for key in limb_vertices:
				if hip_vertices.has(key):
					shared += 1
					gap = maxf(gap, limb_vertices[key].distance_to(hip_vertices[key]))
			print("%s %s rim: %d matching positions, maximum posed gap %.7f" % [species, side, shared, gap])
			if shared < 12 or gap > 0.0001:
				_fail("%s %s hip seam split under asymmetric leg stretch" % [species, side])
				return
		visual.set_process(true)
		loadout.set_part("hind_right", "")
		await process_frame
		if not parts.solo_left.is_visible_in_tree() or pelvis.visible or parts.hind_left.visible or parts.solo_right.visible:
			_fail("%s single hind leg did not switch to the closed hip mesh" % species)
			return
	print("ROSTER VISUAL TESTS PASSED: imported heads, limbs, posed hip seams and single-leg swaps")
	quit(0)

func _skin_points(part: MeshInstance3D, skeleton: Skeleton3D) -> Dictionary:
	var transforms: Array[Transform3D] = []
	for bind in part.skin.get_bind_count():
		var bone := skeleton.find_bone(part.skin.get_bind_name(bind))
		transforms.append(skeleton.get_bone_global_pose(bone) * part.skin.get_bind_pose(bind))
	var result := {}
	for surface in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var influences := bones.size() / vertices.size()
		for i in vertices.size():
			var posed := Vector3.ZERO
			for j in influences:
				var slot := i * influences + j
				posed += (transforms[bones[slot]] * vertices[i]) * weights[slot]
			result[Vector3i((vertices[i] * 100000).round())] = posed
	return result

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
