extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const AnimalHeadScene := preload("res://scenes/AnimalHead.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main.get_node("BotBrain").set_physics_process(false)
	var player := main.get_node("Player") as CharacterActor
	var bot := main.get_node("Bot") as CharacterActor
	var loadout := player.get_node_or_null("Loadout")
	if loadout == null:
		_fail("Character has no loadout component")
		return
	for slot in ["head", "fore_left", "fore_right", "hind_left", "hind_right"]:
		if loadout.get_part(slot) != "cat":
			_fail("Initial cat loadout missing %s" % slot)
			return
	if not loadout.set_part("fore_left", "eagle") or loadout.get_part("fore_left") != "eagle":
		_fail("Independent slot identity did not accept eagle")
		return
	if loadout.set_part("fore_left", "ostrich"):
		_fail("Invalid species was accepted")
		return
	if not loadout.set_part("fore_left", "") or loadout.get_part("fore_left") != "":
		_fail("Empty limb slot was not accepted")
		return
	if not loadout.set_part("fore_left", "eagle"):
		_fail("Empty limb slot could not be re-equipped")
		return
	var cat_mesh := player.get_node("CatVisual").find_child("Cat_Head", true, false) as MeshInstance3D
	main.call("_wear_head", player)
	await process_frame
	var animal_head := _find_animal_head(main)
	if animal_head == null or animal_head.species != "cat":
		_fail("Wearing king head did not drop a physical cat head")
		return
	var cat_bounds := cat_mesh.mesh.get_aabb()
	var cat_center := cat_bounds.position + cat_bounds.size * 0.5
	var dropped_visual := animal_head.get_node("Visual") as MeshInstance3D
	var visual_center := dropped_visual.global_transform * cat_center
	var collision := animal_head.get_node("CollisionShape3D") as CollisionShape3D
	var collision_center := collision.global_transform * cat_center
	if animal_head.global_position.distance_to(visual_center) > 0.001 or animal_head.global_position.distance_to(collision_center) > 0.001 or dropped_visual.mesh != cat_mesh.mesh:
		_fail("Physical head was not centered on the source mesh bounds")
		return
	if not animal_head.get_node("CollisionShape3D").shape is ConvexPolygonShape3D:
		_fail("Physical animal head has no mesh-fitted convex collision")
		return
	var hull_points := (collision.shape as ConvexPolygonShape3D).points
	var hull_min := hull_points[0]
	var hull_max := hull_points[0]
	for point in hull_points:
		hull_min = hull_min.min(point)
		hull_max = hull_max.max(point)
	if hull_min.x < cat_bounds.position.x - 0.02 or hull_min.y < cat_bounds.position.y - 0.02 or hull_min.z < cat_bounds.position.z - 0.02 or hull_max.x > cat_bounds.end.x + 0.02 or hull_max.y > cat_bounds.end.y + 0.02 or hull_max.z > cat_bounds.end.z + 0.02:
		_fail("Animal head convex collision does not fit the source mesh bounds")
		return
	if loadout.get_part("head") != "" or cat_mesh.is_visible_in_tree():
		_fail("Wearing king head did not leave the actor headless")
		return
	main.call("_drop_head", player, Vector3.ZERO)
	await process_frame
	if loadout.get_part("head") != "" or cat_mesh.is_visible_in_tree():
		_fail("Dropping king head restored an animal head")
		return
	var bot_rig := bot.get_node("PhysicalRig")
	var bot_hand := bot_rig.get_node("LeftHandGrabber")
	bot_hand.release()
	animal_head.global_position = bot_rig.get_hand_position("left")
	if not bot_hand.grab(animal_head):
		_fail("Animal head could not be grabbed by the other actor")
		return
	main.call("_equip_animal_head", player, animal_head)
	await process_frame
	if bot_hand.held_body != null or bot_hand.get("_joint") != null or loadout.get_part("head") != "cat":
		_fail("Equipping a held animal head left another actor's grab joint attached")
		return
	if _count_animal_heads(main) != 0:
		_fail("Equipped animal head remained in the world")
		return
	if main.get_node("MatchController").current_carrier_id != "":
		_fail("Equipping an animal head incorrectly granted king-head scoring")
		return
	var rig := player.get_node("PhysicalRig")
	var hand := rig.get_node("LeftHandGrabber")
	var replacement := AnimalHeadScene.instantiate() as RigidBody3D
	replacement.set("species", "cat")
	main.add_child(replacement)
	replacement.set_visual(cat_mesh)
	replacement.global_position = rig.get_hand_position("left")
	if not hand.grab(replacement):
		_fail("Replacement animal head could not be held")
		return
	replacement.global_position = rig.get_crown_position()
	await physics_frame
	await process_frame
	if loadout.get_part("head") != "cat" or _count_animal_heads(main) != 1:
		_fail("Swapping animal heads did not drop the previous physical head")
		return
	animal_head = _find_animal_head(main) as RigidBody3D
	var animal_origin: Vector3 = animal_head.get("drop_origin")
	animal_head.global_position.y = -9.0
	main.call("_recover_out_of_bounds")
	if animal_head.global_position.distance_to(animal_origin) > 0.001 or not animal_head.is_in_group("grabbable"):
		_fail("Out-of-bounds animal head was not restored as a grabbable world object")
		return
	player.reset_from_out_of_bounds(main.spawn_positions[player])
	rig.reset_pose()
	for _frame in range(30):
		await physics_frame
	animal_head.global_position = rig.get_hand_position("left")
	if not hand.grab(animal_head):
		_fail("Recovered animal head could not be held")
		return
	var recovered_head_vertical_gap: float = rig.get_crown_position().y - animal_head.global_position.y
	if not player.can_interact() or rig.raised or recovered_head_vertical_gap < 0.25:
		_fail("Recovered head lift fixture was not standing with lowered hands: interact=%s raised=%s crown_gap=%.3f" % [player.can_interact(), rig.raised, recovered_head_vertical_gap])
		return
	var lift_start_y: float = animal_head.global_position.y
	var max_lift := 0.0
	var equipped := false
	Input.action_press("lift_arms")
	for _frame in 600:
		await physics_frame
		if not is_instance_valid(animal_head) or animal_head.is_queued_for_deletion():
			equipped = loadout.get_part("head") == "cat"
			break
		max_lift = maxf(max_lift, animal_head.global_position.y - lift_start_y)
	Input.action_release("lift_arms")
	if not equipped or max_lift < 0.25 or _count_animal_heads(main) != 1:
		var head_valid: bool = is_instance_valid(animal_head)
		var held: bool = hand.is_holding(animal_head) if head_valid else false
		var crown_distance: float = animal_head.global_position.distance_to(rig.get_crown_position()) if head_valid else -1.0
		_fail("Recovered animal head could not be re-equipped: equipped=%s max_lift=%.3f actor_state=%d can_interact=%s held=%s head_valid=%s crown_distance=%.3f loose_heads=%d" % [equipped, max_lift, player.action_state, player.can_interact(), held, head_valid, crown_distance, _count_animal_heads(main)])
		return
	main.call("_wear_head", player)
	await process_frame
	var blocked_head := AnimalHeadScene.instantiate() as RigidBody3D
	main.add_child(blocked_head)
	main.call("_equip_animal_head", player, blocked_head)
	if loadout.get_part("head") != "" or not is_instance_valid(blocked_head):
		_fail("Remote unheld animal head was equipped while the king head was worn")
		return
	blocked_head.queue_free()
	player.global_position.y = -100.0
	main.call("_recover_out_of_bounds")
	await process_frame
	if _count_animal_heads(main) != 2 or loadout.get_part("head") != "":
		_fail("Out-of-bounds recovery changed loose heads or restored a lost animal head")
		return
	if loadout.get_part("fore_left") != "eagle":
		_fail("Out-of-bounds recovery erased an independent limb slot")
		return
	var bot_brain := main.get_node("BotBrain")
	var king_head := main.get_node("KingHead") as HeadSystem
	bot.reset_from_out_of_bounds(bot.global_position)
	king_head.global_position = bot.global_position
	king_head.mark_landed()
	bot_brain.call("_seek_head")
	await process_frame
	if not bot.is_carrier or bot.get_node("Loadout").get_part("head") != "" or _count_animal_heads(main) != 3:
		_fail("Real BOT pickup path did not drop its original cat head")
		return
	main.call("_drop_head", bot, Vector3.ZERO)
	if bot.get_node("Loadout").get_part("head") != "" or bot.is_carrier:
		_fail("BOT losing the king head restored its animal head")
		return
	print("SLOTS AND HEAD LIFECYCLE TESTS PASSED")
	quit(0)

func _find_animal_head(main: Node) -> Node:
	for child in main.get_children():
		if child.is_in_group("animal_heads"):
			return child
	return null

func _count_animal_heads(main: Node) -> int:
	var count := 0
	for child in main.get_children():
		if child.is_in_group("animal_heads"):
			count += 1
	return count

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
