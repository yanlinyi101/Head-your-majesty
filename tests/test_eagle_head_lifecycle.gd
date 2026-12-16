extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := TeamScene.instantiate()
	root.add_child(game)
	await process_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var actor := game.get_node("Player") as CharacterActor
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	var rig := actor.get_node("PhysicalRig") as PhysicalRig
	var hand := rig.get_node("LeftHandGrabber") as HandGrabber
	var controller := game.get_node("PlayerController")
	controller._yaw = PI / 2.0
	loadout.set_part("head", "eagle")
	loadout.set_part("fore_right", "eagle")
	await process_frame
	for _frame in 90:
		await physics_frame
	var source := actor.get_node("CatVisual").get_head_mesh() as MeshInstance3D
	var source_mesh := source.mesh
	var source_basis := source.global_basis
	var bounds := source_mesh.get_aabb()
	game._wear_head(actor)
	await process_frame
	var heads := get_nodes_in_group("animal_heads")
	if heads.size() != 1 or heads[0].species != "eagle":
		_fail("Wearing crown must drop exactly one physical eagle head")
		return
	var dropped := heads[0] as RigidBody3D
	var visual := dropped.get_node("Visual") as MeshInstance3D
	var center := bounds.get_center()
	if visual.mesh != source_mesh or visual.global_transform.origin.distance_to(dropped.global_position - visual.global_basis * center) > 0.01:
		_fail("Dropped eagle head must use the real centered mesh")
		return
	if not visual.global_basis.is_equal_approx(source_basis) or not dropped.get_node("CollisionShape3D").shape is ConvexPolygonShape3D:
		_fail("Dropped eagle head must preserve facing and fitted convex collision")
		return
	var clearance: Vector3 = dropped.global_position - rig.get_crown_position()
	if clearance.dot(actor.global_basis.x) < 1.1 or loadout.get_part("head") != "":
		_fail("Rotated eagle head drop did not clear the actor or leave headless")
		return
	game._drop_head(actor, Vector3.ZERO)
	game.king_head.global_position = Vector3(7, 2, 7)
	if loadout.get_part("head") != "":
		_fail("Losing crown restored eagle head without pickup")
		return
	dropped.global_position = rig.get_hand_position("left")
	if not hand.grab(dropped):
		_fail("Dropped eagle head could not be held")
		return
	var initial_y := dropped.global_position.y
	var maximum_lift := 0.0
	Input.action_press("lift_arms")
	for _frame in 600:
		await physics_frame
		if not is_instance_valid(dropped) or dropped.is_queued_for_deletion():
			break
		maximum_lift = maxf(maximum_lift, dropped.global_position.y - initial_y)
	Input.action_release("lift_arms")
	await process_frame
	if loadout.get_part("head") != "eagle" or maximum_lift < 0.25 or hand.held_body != null:
		_fail("Real hand lift did not re-equip eagle head and clear its joint")
		return
	if get_nodes_in_group("animal_heads").size() != 0 or loadout.get_part("fore_right") != "eagle" or game.match_controller.current_carrier_id != "":
		_fail("Eagle re-equip duplicated heads, changed limbs, or granted crown score")
		return
	print("EAGLE HEAD LIFECYCLE TESTS PASSED")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
