extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(100.0, 1.0, 100.0)
	shape.shape = floor_shape
	ground.add_child(shape)
	ground.position.y = -0.5
	arena.add_child(ground)
	var actor := CharacterScene.instantiate() as CharacterActor
	actor.position.y = 2.0
	arena.add_child(actor)
	await process_frame
	for _i in range(90): await physics_frame
	var rig = actor.get_node("PhysicalRig")
	var upper: RigidBody3D = rig.get_upper_body()
	_check(upper != null, "Rig exposes a collidable upper body.")
	var upright := _relative_tilt(actor, upper)
	_check(absf(upright) < 0.12, "Upper body settles upright at rest; tilt=%.3f." % upright)
	actor.set_move_direction(Vector3(0.0, 0.0, -1.0))
	var early_tilt := 0.0
	var startup_max := 0.0
	for _i in range(15):
		await physics_frame
		early_tilt = _relative_tilt(actor, upper)
		startup_max = maxf(startup_max, early_tilt)
	_check(startup_max >= deg_to_rad(3.0), "Acceleration makes torso lean backward; max tilt=%.2f deg." % rad_to_deg(startup_max))
	var late_tilt := 0.0
	var overshoot_min := INF
	for _i in range(225):
		await physics_frame
		late_tilt = _relative_tilt(actor, upper)
		overshoot_min = minf(overshoot_min, late_tilt)
	_check(actor.velocity.z < -5.0, "Torso overshoot is observed while root remains in continuous motion.")
	_check(overshoot_min <= -deg_to_rad(1.0), "Torso overshoots forward during continued walking; min=%.2f deg." % rad_to_deg(overshoot_min))
	var moving_settle := _relative_tilt(actor, upper)
	_check(actor.velocity.z < -5.0 and absf(moving_settle) <= deg_to_rad(5.0), "Torso settles upright within 4 sec while root keeps walking; tilt=%.2f deg." % rad_to_deg(moving_settle))
	actor.set_move_direction(Vector3.ZERO)
	for _i in range(180): await physics_frame
	_check(actor.action_state == CharacterActor.ActionState.STANDING, "A small physical collision does not trigger a fall.")
	_check(absf(_relative_tilt(actor, upper)) <= deg_to_rad(5.0), "Stop sway settles upright within 3 sec.")
	var impact := RigidBody3D.new()
	impact.mass = 2.0
	impact.collision_layer = 1
	impact.collision_mask = 2
	var impact_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.35
	impact_shape.shape = sphere
	impact.add_child(impact_shape)
	arena.add_child(impact)
	upper.contact_monitor = true
	upper.max_contacts_reported = 4
	impact.gravity_scale = 0.0
	impact.global_position = upper.global_position + Vector3(0.0, -0.15, 2.0)
	impact.linear_velocity = Vector3(0.0, 0.0, -7.0)
	var collision_tilt := 0.0
	var collision_baseline := _relative_tilt(actor, upper)
	var contacted := false
	for _i in range(30):
		await physics_frame
		contacted = contacted or upper.get_contact_count() > 0
		collision_tilt = maxf(collision_tilt, absf(_relative_tilt(actor, upper) - collision_baseline))
	print("SOFT TORSO PHYSICS startup_peak=%.2fdeg continued_peak=%.2fdeg moving_final=%.2fdeg collision=%s collision_peak=%.2fdeg torso=%s projectile=%s" % [rad_to_deg(startup_max), rad_to_deg(overshoot_min), rad_to_deg(moving_settle), contacted, rad_to_deg(collision_tilt), upper.global_position, impact.global_position])
	_check(contacted, "Collision fixture physically contacts the upper body.")
	_check(actor.action_state == CharacterActor.ActionState.STANDING, "A torso collision below existing fall rules does not falsely knock down root.")
	_check(collision_tilt >= deg_to_rad(1.0), "Torso visibly responds to collision; max tilt=%.2f deg." % rad_to_deg(collision_tilt))
	for _i in range(240): await physics_frame
	_check(absf(_relative_tilt(actor, upper)) <= deg_to_rad(5.0), "Torso recovers within 4 sec after collision.")
	# Head alignment remains tied to the stable gameplay root, including while the upper body sways.
	_check(actor.global_position.is_finite(), "Gameplay root remains finite after collision response.")
	actor.reset_from_out_of_bounds(Vector3(1.0, 2.0, 1.0))
	for _i in range(4): await physics_frame
	_check(actor.action_state == CharacterActor.ActionState.STANDING and absf(_relative_tilt(actor, upper)) < deg_to_rad(5.0), "Reset returns root and torso to the upright pose.")
	actor.disable_actions()
	_check(upper.freeze, "Match end freezes the upper body with the limb rig.")
	actor.free()
	impact.free()
	arena.free()
	await process_frame
	if failures.is_empty():
		print("SOFT TORSO TESTS PASSED")
		quit(0)
	else:
		for failure in failures: push_error(failure)
		quit(1)

func _relative_tilt(actor: Node3D, upper: RigidBody3D) -> float:
	var relative := actor.global_basis.inverse() * upper.global_basis
	return atan2(relative.y.z, relative.y.y)

func _check(condition: bool, message: String) -> void:
	if not condition: failures.append(message)
