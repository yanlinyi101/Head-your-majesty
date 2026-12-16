extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const HeadScene := preload("res://scenes/AnimalHead.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := TeamScene.instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.get_node("AnimalHeadSpawner").set_physics_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var actor: CharacterActor = game.player
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var loadout: CharacterLoadout = actor.get_node("Loadout")
	for side: String in ["left", "right"]:
		var hand: HandGrabber = rig.get_node(side.capitalize() + "HandGrabber")
		for species: String in CharacterLoadout.SPECIES:
			loadout.set_part("head", "")
			actor.reset_from_out_of_bounds(Vector3(-7, 2.5, 4))
			for frame in 45:
				await physics_frame
			var head := _spawn_head(game, actor, species)
			head.global_position = rig.get_hand_position(side) - actor.global_basis.z * 0.15
			_mouse_grip(side, true)
			var grabbed := false
			for frame in 25:
				await physics_frame
				if hand.is_holding(head):
					grabbed = true
					break
			_tap_raise()
			for frame in 150:
				await physics_frame
				if loadout.get_part("head") == species:
					break
			var worn := loadout.get_part("head") == species
			for frame in 15:
				await physics_frame
			if not grabbed or not worn or hand.held_body != null:
				failures.append("%s %s: grabbed=%s worn=%s hand_clear=%s" % [side, species, grabbed, worn, hand.held_body == null])
			_mouse_grip(side, false)
			await physics_frame
			if is_instance_valid(head):
				hand.release()
				head.queue_free()
	_check_reach_limits(game, actor, rig)
	game.queue_free()
	await game.tree_exited
	for reason in failures:
		push_error(reason)
	if failures.is_empty():
		print("ANIMAL HEAD GRIP PASSED: both hands grabbed and wore all five heads; reach and obstruction checks passed")
	quit(0 if failures.is_empty() else 1)

func _mouse_grip(side: String, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT if side == "left" else MOUSE_BUTTON_RIGHT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap_raise() -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_R
		key.keycode = KEY_R
		key.pressed = pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()

func _spawn_head(game: Node, actor: CharacterActor, species: String) -> AnimalHead:
	var head: AnimalHead = HeadScene.instantiate()
	head.species = species
	game.add_child(head)
	head.set_visual(actor.get_node("CatVisual").get_head_mesh_for_species(species))
	return head

func _check_reach_limits(game: Node, actor: CharacterActor, rig: PhysicalRig) -> void:
	var hand: HandGrabber = rig.get_node("LeftHandGrabber")
	var head := _spawn_head(game, actor, "cat")
	head.freeze = true
	var palm := rig.get_hand_position("left")
	head.global_transform = Transform3D(Basis.IDENTITY, palm + Vector3.LEFT * 2.0)
	head.force_update_transform()
	if hand.grab(head):
		failures.append("A distant cat head could be grabbed")
		hand.release()
	head.global_position = palm + Vector3.LEFT * 0.88
	head.force_update_transform()
	if not hand._is_valid_candidate(head):
		failures.append("The reachable cat head shell was rejected")
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.03, 0.5, 0.5)
	collider.shape = box
	wall.add_child(collider)
	game.add_child(wall)
	wall.global_position = palm + Vector3.LEFT * 0.08
	wall.force_update_transform()
	if hand.grab(head):
		failures.append("A cat head could be grabbed through a wall")
		hand.release()
	wall.free()
	head.free()
