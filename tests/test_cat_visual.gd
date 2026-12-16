extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const PARTS := ["Cat_Head", "Cat_Front_L", "Cat_Front_R", "CatPawL", "CatPawR"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	for actor_name in ["Player", "Bot"]:
		var actor := main.get_node(actor_name) as CharacterActor
		var visual := actor.get_node_or_null("CatVisual")
		if visual == null:
			push_error("%s does not have the cat visual." % actor_name)
			quit(1)
			return
		for replaced in ["Cat_Torso_Tail", "Cat_Hind_L", "Cat_Hind_R"]:
			var original := visual.find_child(replaced, true, false) as MeshInstance3D
			if original.is_visible_in_tree():
				push_error("%s still renders the old lower mesh %s." % [actor_name, replaced])
				quit(1)
				return
		for name in ["JesterTunic", "JesterNeckJoint", "CatLowerBody"]:
			var garment_part := visual.find_child(name, true, false) as MeshInstance3D
			if garment_part == null or garment_part.mesh == null or not garment_part.is_visible_in_tree():
				push_error("%s is missing the fitted torso visual %s." % [actor_name, name])
				quit(1)
				return
		for part_name in PARTS:
			var part := visual.find_child(part_name, true, false) as MeshInstance3D
			if part == null or part.mesh == null or part.skin == null or not part.is_visible_in_tree():
				push_error("%s is missing the visible cat part %s." % [actor_name, part_name])
				quit(1)
				return
	var player := main.get_node("Player") as CharacterActor
	var bot := main.get_node("Bot") as CharacterActor
	main.get_node("BotBrain").set_physics_process(false)
	var player_head := player.get_node("CatVisual").find_child("Cat_Head", true, false) as MeshInstance3D
	var bot_head := bot.get_node("CatVisual").find_child("Cat_Head", true, false) as MeshInstance3D
	var king_mesh := main.get_node("KingHead/HeadMesh") as Node3D
	var king_surface := king_mesh.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var king_width := king_surface.get_aabb().size.x * king_surface.global_basis.x.length()
	var cat_width := player_head.get_aabb().size.x * player_head.global_basis.x.length()
	if king_width < 0.90 * cat_width or king_width > 1.05 * cat_width:
		push_error("The fitted king head must have a comparable width to the cat head.")
		quit(1)
		return
	for actor in [player, bot]:
		main.call("_wear_head", actor)
		await process_frame
		await process_frame
		var neck := actor.get_node("CatVisual/CrownVisualMount") as Node3D
		for _frame in 8:
			if king_mesh.global_position.distance_to(neck.global_position) < 0.015:
				break
			await process_frame
		var head_at_neck := king_mesh.global_position.distance_to(neck.global_position) < 0.015
		var player_should_show: bool = player.get_node("Loadout").get_part("head") == "cat"
		var bot_should_show: bool = bot.get_node("Loadout").get_part("head") == "cat"
		if player_head.visible != player_should_show or bot_head.visible != bot_should_show or not head_at_neck:
			push_error("The cat head did not switch at %s's neck." % actor.name)
			quit(1)
			return
		main.call("_drop_head", actor, Vector3.ZERO)
		await process_frame
		await process_frame
		if player_head.visible != player_should_show or bot_head.visible != bot_should_show:
			push_error("An animal head returned automatically after dropping the king head.")
			quit(1)
			return
	print("CAT PLAYTEST VISUAL TESTS PASSED")
	quit()
