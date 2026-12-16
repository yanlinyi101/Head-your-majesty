extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const ControlBindings := preload("res://scripts/util/control_bindings.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("External head pointer capture requires a graphical Godot display.")
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var main := TeamScene.instantiate()
	root.add_child(main)
	await process_frame
	var local_players := main.get_node("LocalPlayers")
	var head := main.get_node("KingHead")
	head.mark_landed()
	head.global_position = Vector3(-800.0, 1.0, 0.0)
	for _frame in range(8):
		await process_frame
	if local_players.get("_single_pointer") == null or not local_players.get("_single_pointer").visible:
		push_error("Single local view did not show an off-screen head pointer.")
		quit(1)
		return
	var single_image: Image = root.get_viewport().get_texture().get_image()
	single_image.save_png(ProjectSettings.globalize_path("res://artifacts/external-combat/team-single-head-offscreen-1280x720.png"))
	for device in [0, 1, 2]:
		if not local_players.join_device(device):
			push_error("Could not establish real local-player member %d." % device)
			quit(1)
			return
	await process_frame
	# Project temporary bindings into the real labels without writing the
	# player's user:// preferences while capturing screenshots.
	var saved_bindings := ControlBindings._overrides
	ControlBindings._overrides = ConfigFile.new()
	ControlBindings._overrides.set_value("keyboard", "lift_arms", KEY_T)
	ControlBindings._overrides.set_value("pad", "lift_arms", JOY_BUTTON_RIGHT_SHOULDER)
	ControlBindings._apply_keyboard()
	local_players.call("_update_member_labels")
	await process_frame
	var keyboard_label := local_players.members[0].get("label") as Label
	var pad_label := local_players.members[1].get("label") as Label
	print("REBIND keyboard=", keyboard_label.text if keyboard_label != null else "<null>", " pad=", pad_label.text if pad_label != null else "<null>")
	if keyboard_label == null or not keyboard_label.text.contains("T举头"):
		push_error("Keyboard rebind was not reflected in the P1 view label.")
		quit(1)
		return
	if pad_label == null or not pad_label.text.contains("RB举头"):
		push_error("Pad rebind was not reflected in the P2 view label.")
		quit(1)
		return
	ControlBindings._overrides = saved_bindings
	ControlBindings._apply_keyboard()
	var p2 := local_players.members[1].get("actor") as CharacterActor
	var p2_rig := p2.get_node("PhysicalRig") as PhysicalRig
	var left := p2_rig.get_node("LeftHandGrabber") as HandGrabber
	var right := p2_rig.get_node("RightHandGrabber") as HandGrabber
	var block_a := main.get_node("CarryBlockA") as RigidBody3D
	var block_b := main.get_node("CarryBlockB") as RigidBody3D
	block_a.global_position = p2_rig.get_hand_position("left")
	block_b.global_position = p2_rig.get_hand_position("right")
	await physics_frame
	if not left.grab(block_a) or not right.grab(block_b):
		push_error("P2 could not establish two real occupied hand holds.")
		quit(1)
		return
	p2.request_lunge()
	await physics_frame
	var p2_feedback: Dictionary = local_players.get("_feedback_by_actor").get(p2.get_instance_id(), {})
	if p2.action_state != CharacterActor.ActionState.STANDING or not str(p2_feedback.get("text", "")).contains("双手占用"):
		push_error("P2 real two-hand hold did not produce the blocked-lunge feedback.")
		quit(1)
		return
	print("P2_REAL_GRAB_BLOCKED feedback=", p2_feedback.get("text", ""), " left=", left.held_body != null, " right=", right.held_body != null)
	left.release()
	right.release()
	for _frame in range(3):
		await physics_frame
	p2_feedback = local_players.get("_feedback_by_actor").get(p2.get_instance_id(), {})
	if not str(p2_feedback.get("text", "")).contains("松开"):
		push_error("P2 releasing a real hold did not produce hand-release feedback.")
		quit(1)
		return
	head.mark_landed()
	head.global_position = Vector3(-800.0, 1.0, 0.0)
	for _frame in range(8):
		await process_frame
	var pointers := []
	for member in local_players.members:
		var pointer := member.get("head_pointer") as Label
		var view := member.get("view_camera") as Camera3D
		print("POINTER device=", member.get("device_id"), " visible=", pointer.visible if pointer != null else false, " view=", is_instance_valid(view), " source=", is_instance_valid(member.get("source_camera")), " target=", head.global_position, " projected=", view.unproject_position(head.global_position) if view != null else Vector2.ZERO)
		if pointer == null or not pointer.visible or not pointer.text.contains("国王头"):
			push_error("Local view %s did not show an off-screen head pointer." % member.get("device_id"))
		else:
			pointers.append(pointer.text)
	var output := ProjectSettings.globalize_path("res://artifacts/external-combat")
	DirAccess.make_dir_recursive_absolute(output)
	var image: Image = root.get_viewport().get_texture().get_image()
	image.save_png(output.path_join("team-3pad-head-offscreen-1280x720.png"))
	print("EXTERNAL_HEAD_POINTERS members=%d visible=%d labels=%s" % [local_players.members.size(), pointers.size(), pointers])
	var member_count: int = local_players.members.size()
	main.queue_free()
	await process_frame
	quit(0 if member_count == 4 and pointers.size() == 4 else 1)
