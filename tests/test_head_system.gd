extends RefCounted

const HeadSystem := preload("res://scripts/game/head_system.gd")
const HeadScene := preload("res://scenes/KingHead.tscn")
const CharacterScene := preload("res://scenes/Character.tscn")

func run(tree: SceneTree) -> Array[String]:
	var failures: Array[String] = []
	_test_pickup_sets_carrier(tree, failures)
	_test_detach_returns_to_loose(tree, failures)
	await _test_reset_restores_drop_position(tree, failures)
	return failures

func _test_pickup_sets_carrier(tree: SceneTree, failures: Array[String]) -> void:
	var head := HeadSystem.new()
	var carrier := Node3D.new()
	tree.root.add_child(head)
	head.drop_origin = Vector3(0, 5, 0)
	head.mark_landed()
	head.attach_to_carrier("player", carrier)
	if head.state != HeadSystem.State.WORN:
		failures.append("Expected head to enter WORN state after attach.")
	if head.carrier_id != "player":
		failures.append("Expected carrier_id to be player after attach.")
	carrier.free()
	head.free()

func _test_detach_returns_to_loose(tree: SceneTree, failures: Array[String]) -> void:
	var head := HeadSystem.new()
	var carrier := Node3D.new()
	tree.root.add_child(head)
	head.mark_landed()
	head.attach_to_carrier("player", carrier)
	head.detach_from_carrier(Vector3.RIGHT)
	if head.state != HeadSystem.State.LOOSE:
		failures.append("Expected head to return to LOOSE state after detach.")
	if head.carrier_id != "":
		failures.append("Expected carrier_id to clear after detach.")
	carrier.free()
	head.free()

func _test_reset_restores_drop_position(tree: SceneTree, failures: Array[String]) -> void:
	var head := HeadSystem.new()
	tree.root.add_child(head)
	await tree.process_frame
	head.drop_origin = Vector3(1, 6, 2)
	head.position = Vector3(9, -12, 9)
	head.reset_to_drop()
	if head.position != head.drop_origin:
		failures.append("Expected reset_to_drop to move head to drop origin.")
	if head.state != HeadSystem.State.DROPPING:
		failures.append("Expected reset_to_drop to enter DROPPING state.")
	head.free()

func run_integration(tree: SceneTree) -> Array[String]:
	var failures: Array[String] = []
	var test_root := Node3D.new()
	tree.root.add_child(test_root)
	var floor := StaticBody3D.new()
	floor.position = Vector3(0, -0.25, 0)
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 0.5, 10)
	floor_shape.shape = box
	floor.add_child(floor_shape)
	test_root.add_child(floor)
	var head: HeadSystem = HeadScene.instantiate()
	head.drop_origin = Vector3(0, 4, 0)
	test_root.add_child(head)
	var actor: CharacterActor = CharacterScene.instantiate()
	actor.position = Vector3(0, 3.0, 0)
	actor.set_physics_process(false)
	test_root.add_child(actor)
	await tree.physics_frame
	if head.state != HeadSystem.State.DROPPING:
		failures.append("Expected head to remain DROPPING before physical contact.")
	if head.can_pick_up(actor):
		failures.append("Expected nearby actor to be unable to pick up airborne head.")
	# Keep the physical rig in sync with the fixture's teleported torso.
	actor.reset_from_out_of_bounds(Vector3(1.4, 0.9, 0))
	for _frame in range(120):
		await tree.physics_frame
	if head.state != HeadSystem.State.LOOSE:
		failures.append("Expected physical ground contact to transition head to LOOSE.")
	if not head.can_pick_up(actor):
		failures.append("Expected nearby actor to pick up head after physical landing.")
	head.reset_to_drop()
	if head.state != HeadSystem.State.DROPPING:
		failures.append("Expected reset to restore DROPPING state.")
	if head.global_position != head.drop_origin:
		failures.append("Expected reset to restore the configured drop position.")
	await tree.physics_frame
	if head.can_pick_up(actor):
		failures.append("Expected reset airborne head to be unpickable.")
	for _frame in range(120):
		await tree.physics_frame
	if head.state != HeadSystem.State.LOOSE:
		failures.append("Expected head to become LOOSE after second physical landing.")
	if not head.can_pick_up(actor):
		failures.append("Expected nearby actor to pick up head after second landing.")
	test_root.free()
	await tree.process_frame
	return failures
