extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var actor := main.get_node("Player") as CharacterActor
	var visual := actor.get_node("CatVisual") as Node3D
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	for slot in CharacterLoadout.SLOTS:
		if not loadout.set_part(slot, ""):
			_fail("Empty slot was rejected: %s" % slot)
			return
	await process_frame
	for slot in CharacterLoadout.SLOTS:
		if loadout.get_part(slot) != "":
			_fail("Slot did not remain empty: %s" % slot)
			return
	for name in ["Cat_Head", "Cat_Front_L", "Cat_Front_R", "Cat_Hind_L", "Cat_Hind_R", "Eagle_Head", "Eagle_Front_L", "Eagle_Front_R", "Eagle_Hind_L", "Eagle_Hind_R", "CatLowerBody", "EagleLowerBody"]:
		var part := visual.find_child(name, true, false) as MeshInstance3D
		if part != null and part.is_visible_in_tree():
			_fail("Animal part remained visible in all-puppet state: %s" % name)
			return
	for name in ["WoodLimb_ForeLeft", "WoodLimb_ForeRight", "WoodLimb_HindLeft", "WoodLimb_HindRight"]:
		var wood := visual.find_child(name, true, false) as Node3D
		if wood == null or not wood.is_visible_in_tree():
			_fail("Missing visible wooden limb: %s" % name)
			return
	var cat_head := visual.call("get_head_mesh_for_species", "cat") as MeshInstance3D
	var eagle_head := visual.call("get_head_mesh_for_species", "eagle") as MeshInstance3D
	if cat_head == null or cat_head.mesh == null or eagle_head == null or eagle_head.mesh == null:
		_fail("Species head source did not return imported meshes")
		return
	if visual.call("get_head_mesh_for_species", "") != null or visual.call("get_head_mesh_for_species", "ostrich") != null:
		_fail("Invalid species returned a detached head source")
		return
	loadout.equip_limb_pair("fore", "eagle")
	loadout.set_part("hind_right", "cat")
	await process_frame
	for name in ["Eagle_Front_L", "Eagle_Front_R", "WoodLimb_HindLeft", "CatPawR"]:
		if not visual.find_child(name, true, false).is_visible_in_tree():
			_fail("Missing chosen limb in mixed wood/animal loadout: " + name)
			return
	for name in ["WoodLimb_ForeLeft", "WoodLimb_ForeRight", "WoodLimb_HindRight", "CatPawL"]:
		if visual.find_child(name, true, false).is_visible_in_tree():
			_fail("Overlapping or unselected limb in mixed loadout: " + name)
			return
	if not visual.find_child("CatLowerBody", true, false).is_visible_in_tree():
		_fail("A mixed loadout with one cat hind limb must retain the fitted cat hips and tail")
		return
	print("PUPPET LOADOUT VISUAL TESTS PASSED")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
