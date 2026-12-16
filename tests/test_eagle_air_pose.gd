extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const KingScene := preload("res://scenes/KingHead.tscn")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for mode in ["glide", "single_wing", "ultra"]:
		await _test_horizontal(mode)
	for hinds in [0, 1, 2]:
		await _test_landing(hinds)
	await _test_landing(1, true)
	await _test_flight_endings()
	await _test_changes_and_interrupts()
	await _test_ground_queries()
	await _test_flight_grab()
	await _test_king_head_carry()
	if failures.is_empty():
		print("PASS test_eagle_air_pose (%d checks)" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _make_world(height: float, hinds: int = 2) -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	world.add_child(ground)
	var actor := CharacterScene.instantiate() as CharacterActor
	actor.name = "Actor"
	actor.position.y = height
	world.add_child(actor)
	var loadout := actor.get_node("Loadout")
	for slot in ["head", "fore_left", "fore_right", "hind_left", "hind_right"]:
		loadout.set_part(slot, "eagle")
	if hinds < 2:
		loadout.set_part("hind_right", "cat")
	if hinds == 0:
		loadout.set_part("hind_left", "cat")
	for frame in 4:
		await physics_frame
	return world

func _test_horizontal(mode: String) -> void:
	var world := await _make_world(50.0)
	var actor := world.get_node("Actor") as CharacterActor
	var rig := actor.get_node("PhysicalRig") as PhysicalRig
	if mode == "single_wing":
		actor.get_node("Loadout").set_part("fore_right", "cat")
	if mode == "ultra":
		actor.add_rune_energy(100.0)
		_check(actor.request_ultra(), "Eagle Ultra starts with a full eagle loadout.")
		actor.set_flight_direction(Vector3(0.0, 0.2, -1.0))
	else:
		actor.set_jump_held(true)
		actor.set_move_direction(Vector3.FORWARD)
	var max_root_error := 0.0
	var max_torso_error := 0.0
	var max_anchor_error := 0.0
	var max_leg_stagger := 0.0
	for frame in 66:
		# The controller supplies yaw every frame, even during horizontal flight.
		actor.set_facing_yaw(0.2)
		await physics_frame
		max_anchor_error = maxf(max_anchor_error, _anchor_error(rig))
		if frame >= 48:
			max_root_error = maxf(max_root_error, _horizontal_error(actor))
			max_torso_error = maxf(max_torso_error, _horizontal_error(rig.get_upper_body()))
			var left := rig.get_node("LeftLeg") as RigidBody3D
			var right := rig.get_node("RightLeg") as RigidBody3D
			var left_tip := left.global_position - left.global_basis.y * 0.4
			var right_tip := right.global_position - right.global_basis.y * 0.4
			max_leg_stagger = maxf(max_leg_stagger, absf((left_tip - right_tip).dot(actor.global_basis.z)))
	print("EAGLE AIR mode=%s root_error=%.2f torso_error=%.2f joint_error=%.3f" % [mode, max_root_error, max_torso_error, max_anchor_error])
	_check(max_root_error <= 15.0, "%s root remains horizontal, error %.2f deg." % [mode, max_root_error])
	_check(max_torso_error <= 15.0, "%s real upper body remains horizontal, error %.2f deg." % [mode, max_torso_error])
	_check(max_anchor_error <= 0.35, "%s joints remain attached, error %.3f m." % [mode, max_anchor_error])
	_check(max_leg_stagger < 0.15, "%s airborne legs do not alternate ground steps (%.3f m stagger)." % [mode, max_leg_stagger])
	_check((-rig.get_upper_body().global_basis.z).dot(Vector3.DOWN) > 0.9, "%s torso belly faces down." % mode)
	_check(actor.action_state == CharacterActor.ActionState.STANDING, "%s deliberate pitch does not cause a severe fall." % mode)
	world.free()
	await process_frame

func _test_landing(hinds: int, right_only: bool = false) -> void:
	var world := await _make_world(16.0, hinds)
	var actor := world.get_node("Actor") as CharacterActor
	var rig := actor.get_node("PhysicalRig") as PhysicalRig
	if right_only:
		actor.get_node("Loadout").set_part("hind_left", "cat")
		actor.get_node("Loadout").set_part("hind_right", "eagle")
	for body in [rig.get_upper_body(), rig.get_hand_body("left"), rig.get_hand_body("right")]:
		body.contact_monitor = true
		body.max_contacts_reported = 8
	actor.abilities.state.stored_species = "eagle"
	_check(actor.request_ultra(), "Stored eagle flight releases with each hind combination.")
	actor.set_flight_direction(Vector3.DOWN)
	var saw_horizontal := false
	var recovery_frames := 0
	var previous_tilt := 0.0
	var max_pitch_step := 0.0
	var previous_position := actor.global_position
	var max_displacement := 0.0
	var upper_contact := false
	var max_anchor_error := 0.0
	for frame in 240:
		await physics_frame
		max_anchor_error = maxf(max_anchor_error, _anchor_error(rig))
		for body in [rig.get_upper_body(), rig.get_hand_body("left"), rig.get_hand_body("right")]:
			upper_contact = upper_contact or body.get_contact_count() > 0
		var tilt := _upright_error(actor)
		max_pitch_step = maxf(max_pitch_step, absf(tilt - previous_tilt))
		max_displacement = maxf(max_displacement, actor.global_position.distance_to(previous_position))
		if not actor.is_on_floor():
			saw_horizontal = saw_horizontal or tilt > 75.0
			if saw_horizontal and tilt < previous_tilt - 0.05:
				recovery_frames += 1
		previous_tilt = tilt
		previous_position = actor.global_position
		if actor.is_on_floor():
			break
	_check(actor.is_on_floor(), "Dive with %d eagle hinds reaches a physical floor." % hinds)
	if hinds > 0:
		_check(saw_horizontal and recovery_frames >= 5, "%d eagle hinds recover gradually before contact (%d frames)." % [hinds, recovery_frames])
		_check(_upright_error(actor) <= 20.0 and _upright_error(rig.get_upper_body()) <= 20.0, "%d eagle hinds first contact upright (root=%.2f torso=%.2f)." % [hinds, _upright_error(actor), _upright_error(rig.get_upper_body())])
		for side in ["LeftLeg", "RightLeg"]:
			var limb := rig.get_node(side) as RigidBody3D
			var tip := limb.global_position - limb.global_basis.y * 0.4
			_check(tip.y < actor.global_position.y - 0.55, "%s lands below the torso with %d eagle hinds." % [side, hinds])
			_check(absf(tip.y) < 0.15, "%s support tip stays within the existing 0.15 m floor proxy." % side)
		_check(actor.action_state == CharacterActor.ActionState.STANDING, "Eagle hind landing stands.")
		_check(not upper_contact, "Eagle hind landing does not first collide with torso or arms.")
		_check(max_pitch_step <= 10.0, "Eagle recovery has no contact snap (max %.2f deg/frame)." % max_pitch_step)
	else:
		_check(actor.action_state == CharacterActor.ActionState.FALLEN, "No eagle hinds lands in FALLEN.")
		_check(recovery_frames == 0, "No eagle hinds does not use talon recovery.")
	_check(max_displacement < 0.7, "Landing uses continuous physical travel (max %.3f m/frame)." % max_displacement)
	_check(max_anchor_error < 0.35, "Landing joints remain attached (%.3f m)." % max_anchor_error)
	print("EAGLE LAND hinds=%d recovery_frames=%d root=%.2f torso=%.2f max_step=%.2f state=%d" % [hinds, recovery_frames, _upright_error(actor), _upright_error(rig.get_upper_body()), max_pitch_step, actor.action_state])
	world.free()
	await process_frame

func _test_flight_endings() -> void:
	for mode in ["release", "single_expiry", "ultra_expiry", "no_hind_glide", "no_hind_ultra"]:
		var world := await _make_world(18.0, 0 if mode.begins_with("no_hind") else 2)
		var actor := world.get_node("Actor") as CharacterActor
		if mode.ends_with("ultra") or mode == "ultra_expiry":
			# Store eagle first, then test that current hinds determine the landing.
			actor.get_node("Loadout").set_part("hind_left", "eagle")
			actor.get_node("Loadout").set_part("hind_right", "eagle")
			actor.add_rune_energy(100.0)
			actor.request_ultra()
			if mode.begins_with("no_hind"):
				actor.get_node("Loadout").set_part("hind_left", "cat")
				actor.get_node("Loadout").set_part("hind_right", "cat")
			actor.set_flight_direction(Vector3.FORWARD)
		else:
			if mode == "single_expiry":
				actor.get_node("Loadout").set_part("fore_right", "cat")
			actor.set_jump_held(true)
		for frame in 65:
			await physics_frame
		if mode == "release" or mode == "no_hind_glide":
			actor.set_jump_held(false)
		for frame in 750:
			await physics_frame
			if actor.is_on_floor():
				break
		_check(actor.is_on_floor(), "%s reaches the floor after its flight source ends." % mode)
		var expected := CharacterActor.ActionState.FALLEN if mode.begins_with("no_hind") else CharacterActor.ActionState.STANDING
		_check(actor.action_state == expected, "%s resolves its landing using current eagle hinds." % mode)
		_check(not actor.is_eagle_air_pose_active() and not actor.get_node("PhysicalRig").gliding, "%s clears its completed air session." % mode)
		world.free()
		await process_frame

func _test_flight_grab() -> void:
	var world := await _make_world(50.0)
	var actor := world.get_node("Actor") as CharacterActor
	var rig := actor.get_node("PhysicalRig") as PhysicalRig
	var hand := rig.get_node("LeftHandGrabber") as HandGrabber
	var block := RigidBody3D.new()
	block.mass = 0.3
	block.add_to_group("grabbable")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 0.2
	shape.shape = box
	block.add_child(shape)
	world.add_child(block)
	block.global_position = rig.get_hand_position("left")
	_check(hand.grab(block), "Airborne grab fixture establishes a real pin joint.")
	actor.set_jump_held(true)
	actor.set_move_direction(Vector3.FORWARD)
	for frame in 70:
		await physics_frame
	_check(hand.held_body == block and rig.left_hand_reaching, "Flight wing pose retains the held object and reach priority.")
	_check(_horizontal_error(rig.get_upper_body()) < 15.0, "A held object does not prevent horizontal flight.")
	var left_tip_local := rig.get_upper_body().to_local(rig.get_hand_position("left"))
	var right_tip_local := rig.get_upper_body().to_local(rig.get_hand_position("right"))
	_check(left_tip_local.z < right_tip_local.z - 0.15, "The occupied wing reaches toward its object while the free wing spreads.")
	hand.release()
	world.free()
	await process_frame

func _test_king_head_carry() -> void:
	for mode in ["talon", "hand", "talon_transfer", "talon_slot"]:
		var world := await _make_world(30.0)
		var actor := world.get_node("Actor") as CharacterActor
		var rig := actor.get_node("PhysicalRig") as PhysicalRig
		var helper: HeadAbilities = actor.abilities.head_abilities
		var hand := rig.get_node("LeftHandGrabber") as HandGrabber
		var head := KingScene.instantiate() as HeadSystem
		world.add_child(head)
		head.name = "KingHead"
		head.state = HeadSystem.State.LOOSE
		if mode.begins_with("talon"):
			var foot := rig.get_node("LeftLeg") as RigidBody3D
			head.global_position = foot.global_transform * Vector3(0.0, -0.4, 0.0) + Vector3.DOWN * 0.7
		else:
			head.global_position = rig.get_hand_position("left") + Vector3.FORWARD * 0.6
		PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
		head.linear_velocity = actor.velocity
		_check(actor.request_head_grab() if mode.begins_with("talon") else hand.grab(head), "%s establishes actual KingHead carry." % mode)
		actor.set_jump_held(true)
		actor.set_move_direction(Vector3.FORWARD)
		var false_landing_frames := 0
		var max_torso_error := 0.0
		var max_anchor_error := 0.0
		for frame in 180:
			await physics_frame
			if actor._eagle_landing:
				false_landing_frames += 1
			max_anchor_error = maxf(max_anchor_error, _anchor_error(rig))
			if frame >= 90:
				max_torso_error = maxf(max_torso_error, _horizontal_error(rig.get_upper_body()))
		_check(false_landing_frames == 0, "%s carried KingHead never becomes its own landing floor (%d false frames)." % [mode, false_landing_frames])
		_check(max_torso_error < 15.0, "%s carries the real KingHead horizontally (%.2f deg)." % [mode, max_torso_error])
		_check(helper.is_carrying(head) if mode.begins_with("talon") else hand.is_holding(head), "%s maintains real KingHead carry during flight." % mode)
		_check(max_anchor_error < 0.35, "%s KingHead flight keeps joint anchors attached (%.3f m)." % [mode, max_anchor_error])
		print("EAGLE KING_CARRY %s false_land=%d torso_error=%.2f joint=%.3f" % [mode, false_landing_frames, max_torso_error, max_anchor_error])
		if mode.begins_with("talon"):
			if mode == "talon_transfer":
				_check(helper._transfer_to_hand(head, hand), "Existing talon-to-hand transfer releases old ownership.")
				_check(hand.is_holding(head) and head.get_collision_exceptions().has(actor), "Talon-to-hand transfer preserves the hand's root collision exception.")
			elif mode == "talon_slot":
				actor.get_node("Loadout").set_part("hind_left", "cat")
				await physics_frame
				await physics_frame
			else:
				actor.set_jump_held(false)
				actor.set_move_direction(Vector3.ZERO)
				for frame in 240:
					await physics_frame
					if actor.is_on_floor():
						break
				_check(actor.is_on_floor() and actor.action_state == CharacterActor.ActionState.STANDING, "Carrying a talon-held head still lands standing on eagle hinds.")
			_check(not helper.is_carrying(head) and not head.has_meta("talon_holder"), "%s clears talon ownership on release." % mode)
			for side in ["LeftLeg", "RightLeg"]:
				_check(not head.get_collision_exceptions().has(rig.get_node(side)), "%s restores %s collision after talon release." % [mode, side])
			hand.release()
			_check(not head.get_collision_exceptions().has(actor) and not head.get_collision_exceptions().has(rig.get_upper_body()), "%s clears root/torso exceptions once all holds end." % mode)
		world.free()
		await process_frame

func _test_changes_and_interrupts() -> void:
	for change in ["remove_hind", "add_hind", "head", "crown", "reset", "freeze", "impact", "ordinary_lunge"]:
		var world := await _make_world(20.0, 0 if change == "add_hind" else 2)
		var actor := world.get_node("Actor") as CharacterActor
		actor.set_jump_held(true)
		for frame in 60:
			actor.set_facing_yaw(0.7)
			await physics_frame
		var expected_direction := Basis(Vector3.UP, 0.7) * Vector3.FORWARD
		var before_change_basis := actor.basis
		match change:
			"remove_hind":
				actor.get_node("Loadout").set_part("hind_left", "cat")
				actor.get_node("Loadout").set_part("hind_right", "cat")
				actor.set_jump_held(false)
			"add_hind":
				actor.get_node("Loadout").set_part("hind_right", "eagle")
				actor.set_jump_held(false)
			"head":
				actor.get_node("Loadout").set_part("head", "cat")
			"crown": actor.set_carrier_enabled(true)
			"reset": actor.reset_from_out_of_bounds(Vector3(0.0, 3.0, 0.0))
			"freeze": actor.disable_actions()
			"impact": actor.receive_lunge(actor, 20.0)
			"ordinary_lunge": actor.request_lunge()
		await physics_frame
		await physics_frame
		if change == "remove_hind" or change == "add_hind":
			for frame in 240:
				await physics_frame
				if actor.is_on_floor():
					break
			var expected := CharacterActor.ActionState.FALLEN if change == "remove_hind" else CharacterActor.ActionState.STANDING
			_check(actor.is_on_floor() and actor.action_state == expected, "%s is respected at physical landing." % change)
		elif change == "head":
			_check(actor.is_eagle_air_pose_active(), "Swapping the head preserves the equipped wings' glide.")
		elif change.ends_with("lunge"):
			_check(actor._locked_lunge_direction.dot(expected_direction) > 0.99, "%s launched from horizontal body retains yaw direction." % change)
		else:
			_check(not actor.is_eagle_air_pose_active() and not actor._eagle_landing, "%s clears air pose and landing flags." % change)
			if change == "impact":
				_check(actor.action_state == CharacterActor.ActionState.FALLEN, "Strong impact interrupts flight with FALLEN.")
			elif change == "freeze":
				_check(actor.basis.is_equal_approx(before_change_basis), "Match freeze preserves the visible pose.")
			elif change != "freeze":
				_check(_upright_error(actor) < 1.0, "%s clears horizontal root pose." % change)
		world.free()
		await process_frame

func _test_ground_queries() -> void:
	for scenario in ["wall", "ledge", "short_platform", "slope"]:
		var world := await _make_world(12.0)
		var actor := world.get_node("Actor") as CharacterActor
		var ground := world.get_child(0) as StaticBody3D
		if scenario == "slope":
			ground.rotation.x = deg_to_rad(15.0)
		else:
			ground.position.y = -80.5
			var obstacle := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.3, 35.0, 15.0) if scenario == "wall" else Vector3(5.0, 0.5, 3.0)
			shape.shape = box
			obstacle.add_child(shape)
			world.add_child(obstacle)
			obstacle.position = Vector3(0.7, 9.0, -5.0) if scenario == "wall" else Vector3(0.0, 8.5, 1.5 if scenario == "ledge" else -2.5)
		actor.abilities.state.stored_species = "eagle"
		actor.request_ultra()
		actor.set_flight_direction(Vector3(0, -1, -1))
		var premature := false
		var max_step := 0.0
		var previous_tilt := _upright_error(actor)
		for frame in (300 if scenario in ["short_platform", "slope"] else 120):
			await physics_frame
			max_step = maxf(max_step, absf(_upright_error(actor) - previous_tilt))
			previous_tilt = _upright_error(actor)
			if scenario != "slope" and actor._eagle_landing:
				premature = true
			if actor.is_on_floor():
				break
		if scenario == "slope" or scenario == "short_platform":
			_check(actor.is_on_floor() and actor.action_state == CharacterActor.ActionState.STANDING, "%s permits eagle hind landing." % scenario)
			_check(_upright_error(actor.get_node("PhysicalRig").get_upper_body()) <= 20.0, "Actual torso recovers before %s contact." % scenario)
			_check(max_step < 10.0, "%s landing does not snap (%.2f deg/frame)." % [scenario, max_step])
			print("EAGLE TERRAIN %s root=%.2f torso=%.2f max_step=%.2f" % [scenario, _upright_error(actor), _upright_error(actor.get_node("PhysicalRig").get_upper_body()), max_step])
		else:
			print("EAGLE TERRAIN %s early=%s floor=%s pos=%s" % [scenario, premature, actor.is_on_floor(), actor.global_position])
			_check(not premature and not actor.is_on_floor(), "%s does not trigger a false early landing." % scenario)
		world.free()
		await process_frame

func _horizontal_error(body: Node3D) -> float:
	return rad_to_deg(asin(clampf(absf(body.global_basis.y.normalized().dot(Vector3.UP)), 0.0, 1.0)))

func _upright_error(body: Node3D) -> float:
	return rad_to_deg(acos(clampf(body.global_basis.y.normalized().dot(Vector3.UP), -1.0, 1.0)))

func _anchor_error(rig: PhysicalRig) -> float:
	var largest := 0.0
	for joint in rig.get_children():
		if not joint is PinJoint3D:
			continue
		var body_a := joint.get_node(joint.node_a) as PhysicsBody3D
		var body_b := joint.get_node(joint.node_b) as PhysicsBody3D
		var anchor_a: Vector3 = body_a.global_transform * PhysicsServer3D.pin_joint_get_local_a(joint.get_rid())
		var anchor_b: Vector3 = body_b.global_transform * PhysicsServer3D.pin_joint_get_local_b(joint.get_rid())
		largest = maxf(largest, anchor_a.distance_to(anchor_b))
	return largest

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
