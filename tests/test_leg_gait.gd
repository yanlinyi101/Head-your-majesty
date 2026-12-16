extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	var actor := CharacterScene.instantiate()
	root.add_child(actor)
	await process_frame
	var rig = actor.get_node("PhysicalRig")
	rig._gait_time = PI / 14.0
	actor.velocity = Vector3(4.0, 0.0, 0.0)
	actor.global_rotation.y = PI * 0.5
	var left_local: Vector3 = actor.global_transform.affine_inverse() * rig.call("_leg_target", actor, "left")
	var right_local: Vector3 = actor.global_transform.affine_inverse() * rig.call("_leg_target", actor, "right")
	if absf(left_local.x + 0.24) > 0.001 or absf(right_local.x - 0.24) > 0.001:
		failures.append("Leg gait: hip spacing changed while walking.")
	if left_local.z * right_local.z >= 0.0 or absf(left_local.z) < 0.2 or absf(right_local.z) < 0.2:
		failures.append("Leg gait: walking stride did not alternate along local Z.")
	actor.velocity = Vector3.ZERO
	var idle_left: Vector3 = actor.global_transform.affine_inverse() * rig.call("_leg_target", actor, "left")
	if absf(idle_left.z - 0.02) > 0.001:
		failures.append("Leg gait: stationary actor lost the resting Z offset.")
	actor.velocity = Vector3(0.0, 5.0, 0.0)
	var vertical_left: Vector3 = actor.global_transform.affine_inverse() * rig.call("_leg_target", actor, "left")
	if absf(vertical_left.z - 0.02) > 0.001:
		failures.append("Leg gait: vertical velocity contributed to walking stride.")
	actor.set_physics_process(false)
	actor.velocity = Vector3(4.0, 0.0, 0.0)
	for facing in [0.0, PI * 0.5]:
		actor.global_rotation.y = facing
		await _sample_actual_gait(actor, rig, facing)
	actor.queue_free()
	await process_frame
	if failures.is_empty():
		print("LEG GAIT TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _sample_actual_gait(actor: Node3D, rig: Node, _facing: float) -> void:
	for _frame in range(60):
		await physics_frame
	var left_z: Array[float] = []
	var right_z: Array[float] = []
	var left_x: Array[float] = []
	var right_x: Array[float] = []
	for _frame in range(120):
		await physics_frame
		var actor_inverse := actor.global_transform.affine_inverse()
		var left_endpoint: Vector3 = actor_inverse * (rig.get_node("LeftLeg").global_transform * Vector3(0.0, -0.4, 0.0))
		var right_endpoint: Vector3 = actor_inverse * (rig.get_node("RightLeg").global_transform * Vector3(0.0, -0.4, 0.0))
		left_z.append(left_endpoint.z)
		right_z.append(right_endpoint.z)
		left_x.append(left_endpoint.x)
		right_x.append(right_endpoint.x)
	var z_amplitude := maxf(_range(left_z), _range(right_z))
	var x_amplitude := maxf(_range(left_x), _range(right_x))
	if z_amplitude <= x_amplitude * 1.5:
		failures.append("Leg gait: actual leg endpoints did not swing mainly along local Z.")
	var opposite := 0
	for index in left_z.size():
		if (left_z[index] - _average(left_z)) * (right_z[index] - _average(right_z)) < 0.0:
			opposite += 1
	if opposite < left_z.size() * 0.6:
		failures.append("Leg gait: actual left/right leg endpoints were not opposite-phase.")

func _average(values: Array[float]) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total / values.size()

func _range(values: Array[float]) -> float:
	var low := values[0]
	var high := values[0]
	for value in values:
		low = minf(low, value)
		high = maxf(high, value)
	return high - low
