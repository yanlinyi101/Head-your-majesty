extends SceneTree

const Scene := preload("res://scenes/AbilityPlaytest.tscn")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := Scene.instantiate()
	root.add_child(game)
	await process_frame
	var actor: CharacterActor = game.player
	var controller = game.get_node("PlayerController")
	controller.set_physics_process(false)
	var pillar := game.get_node("AbilityTestArena/HookPillar")
	if not pillar.get_node("CollisionShape3D").shape is CylinderShape3D:
		failures.append("Actual practice pillar does not have cylinder collision")
	actor.get_node("Loadout").set_part("fore_right", "eagle")
	actor.set_facing_yaw(0.0)
	actor.reset_from_out_of_bounds(Vector3(-6.6, 0.6, 2.5))
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var hand: HandGrabber = rig.get_node("LeftHandGrabber")
	for frame in range(30):
		await physics_frame
	Input.action_press("grab_left")
	for frame in range(15):
		await physics_frame
		if hand.hooked_surface != null:
			break
	if hand.hooked_surface != pillar:
		print("PILLAR acquire failure actor=", actor.global_position, " hand=", rig.get_hand_position("left"), " surface=", hand.hooked_surface)
		quit(1)
		return
	for frame in range(45):
		await physics_frame
	actor.get_node("Loadout").set_part("fore_left", "eagle")
	if hand.hooked_surface != null or hand._joint != null:
		failures.append("Slot replacement retained the cylinder hook")
	actor.get_node("Loadout").set_part("fore_left", "cat")
	Input.action_release("grab_left")
	await physics_frame
	Input.action_press("grab_left")
	for frame in range(45):
		await physics_frame
	if hand.hooked_surface != pillar:
		failures.append("Same-pose cylinder hook did not return after slot swap")
	var initial_error := rig.get_hand_position("left").distance_to(hand.hook_position)
	var anchor := hand.hook_position
	var offset := actor.global_position - anchor
	offset.y = 0.0
	var initial_radius := offset.length()
	var initial_angle := atan2(offset.x, offset.z)
	var tangent := Vector3(offset.z, 0.0, -offset.x).normalized()
	actor.set_move_direction(tangent)
	for frame in range(45):
		await physics_frame
	var final_offset := actor.global_position - anchor
	final_offset.y = 0.0
	var angle_change := absf(wrapf(atan2(final_offset.x, final_offset.z) - initial_angle, -PI, PI))
	var final_error := rig.get_hand_position("left").distance_to(anchor)
	var final_radius := final_offset.length()
	print("PILLAR metrics initial_tip_error=", initial_error, " final_tip_error=", final_error, " angle=", angle_change, " radius=", initial_radius, "->", final_radius)
	if hand.hooked_surface != pillar or initial_error > 0.25 or final_error > 0.25 or angle_change < 0.05 or final_radius > initial_radius + 0.5:
		failures.append("Real cylinder acquisition/orbit/pin bound failed")
	if DisplayServer.get_name() != "headless":
		game.process_mode = Node.PROCESS_MODE_DISABLED
		game.get_node("HUD").visible = false
		var camera := Camera3D.new()
		game.add_child(camera)
		camera.global_position = pillar.global_position + Vector3(4, 2, 5)
		camera.look_at(pillar.global_position, Vector3.UP)
		camera.make_current()
		await RenderingServer.frame_post_draw
		var output_dir := ProjectSettings.globalize_path("res://artifacts/animal-motion")
		DirAccess.make_dir_recursive_absolute(output_dir)
		root.get_texture().get_image().save_png(output_dir.path_join("cat-pillar-hook.png"))
		game.process_mode = Node.PROCESS_MODE_INHERIT
	actor.set_move_direction(Vector3.ZERO)
	Input.action_release("grab_left")
	for frame in range(2):
		await physics_frame
	if hand.hooked_surface != null or hand._joint != null:
		failures.append("Cylinder hook was not released")
	print("PRACTICE PILLAR TESTS PASSED" if failures.is_empty() else failures)
	game.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

