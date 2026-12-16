extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const AssemblyPanelScene := preload("res://scenes/AssemblyPanel.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main.get_node("BotBrain").set_physics_process(false)
	var actor := main.get_node("Player") as CharacterActor
	var visual := actor.get_node("CatVisual") as Node3D
	var loadout := actor.get_node("Loadout")
	var eagle_head := visual.find_child("Eagle_Head", true, false) as MeshInstance3D
	var eagle_parts := visual.find_child("EagleParts", true, false)
	if eagle_parts == null or eagle_head == null:
		_fail("Eagle visual parts are missing")
		return
	loadout.set_part("head", "eagle")
	loadout.set_part("fore_left", "eagle")
	await physics_frame
	await process_frame
	var cat_head := visual.find_child("Cat_Head", true, false) as MeshInstance3D
	var cat_left := visual.find_child("Cat_Front_L", true, false) as MeshInstance3D
	var cat_right := visual.find_child("Cat_Front_R", true, false) as MeshInstance3D
	var eagle_left := eagle_parts.find_child("Eagle_Front_L", true, false) as MeshInstance3D
	var eagle_right := eagle_parts.find_child("Eagle_Front_R", true, false) as MeshInstance3D
	if cat_head.is_visible_in_tree() or not eagle_head.is_visible_in_tree():
		_fail("Eagle head did not replace only the cat head")
		return
	if cat_left.is_visible_in_tree() or not eagle_left.is_visible_in_tree() or not cat_right.is_visible_in_tree() or eagle_right.is_visible_in_tree():
		_fail("Left eagle wing did not map to its independent slot")
		return
	var detached := visual.call("get_head_mesh") as MeshInstance3D
	if detached != eagle_head or detached.mesh == null or detached.skin == null:
		_fail("Eagle detached head source is not the imported skinned mesh")
		return
	loadout.set_part("head", "")
	await physics_frame
	await process_frame
	if eagle_head.is_visible_in_tree() or cat_head.is_visible_in_tree() or visual.call("get_head_mesh") != null:
		_fail("Empty head slot did not hide both heads and clear detached source")
		return
	loadout.set_part("head", "cat")
	loadout.set_part("fore_left", "cat")
	await physics_frame
	await process_frame
	if not cat_head.is_visible_in_tree() or not cat_left.is_visible_in_tree() or eagle_left.is_visible_in_tree():
		_fail("Cat parts did not return after switching back")
		return
	var panel := AssemblyPanelScene.instantiate()
	root.add_child(panel)
	panel.bind_actor(actor)
	panel.open_panel()
	if not panel.visible or not paused:
		_fail("Assembly panel did not pause the game while open")
		return
	panel._set_all_parts("eagle")
	for slot in CharacterLoadout.SLOTS:
		if loadout.get_part(slot) != "eagle":
			_fail("Eagle preset did not select all parts")
			return
	panel.close_panel()
	if panel.visible or paused:
		_fail("Closing assembly panel did not restore the game state")
		return
	await process_frame
	var eagle_lower := visual.find_child("EagleLowerBody", true, false) as MeshInstance3D
	var cat_lower := visual.find_child("CatLowerBody", true, false) as MeshInstance3D
	if eagle_lower == null or eagle_lower.skin == null or not eagle_lower.is_visible_in_tree() or cat_lower.is_visible_in_tree():
		_fail("The eagle preset must show rigged wings and the eagle hips and tail")
		return
	for name in ["Eagle_Front_L", "Eagle_Front_R", "Eagle_Hind_L", "Eagle_Hind_R"]:
		var part := eagle_parts.find_child(name, true, false) as MeshInstance3D
		if part == null or part.skin == null or not part.is_visible_in_tree():
			_fail("The eagle preset must include the visible skinned part " + name)
			return
	var cat_rig := visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var eagle_rig := eagle_parts.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var upper := (actor.get_node("PhysicalRig") as PhysicalRig).get_upper_body()
	var upright := upper.global_transform
	upper.rotate_object_local(Vector3.BACK, deg_to_rad(20.0))
	visual.call("_process", 0.0)
	var tunic := visual.find_child("JesterTunic", true, false) as MeshInstance3D
	if not cat_lower.global_transform.is_equal_approx(tunic.global_transform):
		_fail("The cat hips and tail must lean with the tunic")
		return
	for skeleton: Skeleton3D in [cat_rig, eagle_rig]:
		for bone_name in ["Torso", "Hind.L", "Hind.R"]:
			var bone := skeleton.find_bone(bone_name)
			var origin := skeleton.get_bone_global_pose(bone).origin
			if origin.distance_to(skeleton.get_bone_global_rest(bone).origin) > 0.001:
				_fail("%s %s joint slipped away from the leaning torso" % [skeleton.get_path(), bone_name])
				return
	upper.global_transform = upright
	visual.call("_process", 0.0)
	Input.action_press("lift_arms")
	for _frame in 24:
		await physics_frame
	Input.action_release("lift_arms")
	var cat_wing := cat_rig.global_transform * cat_rig.get_bone_global_pose(cat_rig.find_bone("Fore.L"))
	var eagle_wing := eagle_rig.global_transform * eagle_rig.get_bone_global_pose(eagle_rig.find_bone("Fore.L"))
	if not cat_wing.is_equal_approx(eagle_wing):
		_fail("The skinned eagle wing must follow the physical arm pose")
		return
	loadout.set_part("hind_left", "cat")
	await process_frame
	await process_frame
	if eagle_lower.is_visible_in_tree() or not cat_lower.is_visible_in_tree():
		_fail("A mixed cat/eagle pair should retain its fitted cat hips and tail")
		return
	var paw_left := visual.find_child("CatPawL", true, false) as MeshInstance3D
	var paw_right := visual.find_child("CatPawR", true, false) as MeshInstance3D
	if not paw_left.is_visible_in_tree() or paw_right.is_visible_in_tree() or not is_zero_approx(paw_left.get_blend_shape_value(0)) or not is_equal_approx(paw_right.get_blend_shape_value(0), 1.0):
		_fail("Only the selected cat hind limb should remain visible")
		return
	actor.set_carrier_enabled(true)
	panel.open_panel()
	var head_option := panel.get_node("Root/Panel/Content/Rows/HeadRow/HeadOption") as OptionButton
	var left_option := panel.get_node("Root/Panel/Content/Rows/ForeRow/ForeOption") as OptionButton
	if not head_option.disabled or left_option.disabled:
		_fail("Carrier did not lock only the head selector")
		return
	panel.close_panel()
	actor.set_carrier_enabled(false)
	print("EAGLE VISUAL TESTS PASSED")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
