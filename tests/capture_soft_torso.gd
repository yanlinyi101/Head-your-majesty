extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const OUTPUT_DIR := "res://artifacts/soft-torso"
var capture_errors: Array[String] = []

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Soft torso graphical capture requires a graphical renderer.")
		quit(1)
		return
	var arena := Node3D.new()
	root.add_child(arena)
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 3
	var ground_shape := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(100.0, 1.0, 100.0)
	ground_shape.shape = floor_shape
	ground.add_child(ground_shape)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100.0, 100.0)
	floor_mesh.mesh = plane
	floor_mesh.position.y = 0.5
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#68727d")
	floor_mesh.material_override = floor_material
	ground.add_child(floor_mesh)
	ground.position.y = -0.5
	arena.add_child(ground)
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#aebdca")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#ffffff")
	environment.ambient_light_energy = 0.8
	environment_node.environment = environment
	arena.add_child(environment_node)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
	light.light_energy = 1.4
	arena.add_child(light)
	var actor := CharacterScene.instantiate() as CharacterActor
	actor.position = Vector3(0.0, 2.0, 0.0)
	arena.add_child(actor)
	var rig = actor.get_node("PhysicalRig")
	var camera := Camera3D.new()
	camera.current = true
	camera.fov = 38.0
	arena.add_child(camera)
	await process_frame
	for _i in range(90): await physics_frame
	var output_path := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_path)
	var torso: RigidBody3D = rig.get_upper_body()
	await _save_phase(camera, actor, torso, "standing", output_path)
	actor.set_move_direction(Vector3(0.0, 0.0, -1.0))
	var moving_frames := 0
	for _i in range(15):
		await physics_frame
		moving_frames += 1
	await _save_phase(camera, actor, torso, "acceleration", output_path)
	var overshoot_captured := false
	while moving_frames < 240:
		await physics_frame
		moving_frames += 1
		if not overshoot_captured and _relative_pitch(actor, torso) <= -deg_to_rad(8.0):
			await _save_phase(camera, actor, torso, "walking_overshoot", output_path)
			overshoot_captured = true
	if not overshoot_captured:
		capture_errors.append("Continuous walking did not reach the required 8-degree forward-overshoot capture frame.")
	await _save_phase(camera, actor, torso, "walking_settled", output_path)
	actor.set_move_direction(Vector3.ZERO)
	for _i in range(60): await physics_frame
	await _save_phase(camera, actor, torso, "stopping", output_path)
	var impact := RigidBody3D.new()
	impact.name = "SoftTorsoCaptureImpact"
	impact.mass = 1.0
	impact.collision_layer = 1
	impact.collision_mask = 2
	var impact_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.35
	impact_shape.shape = sphere
	impact.add_child(impact_shape)
	var impact_mesh := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = sphere.radius
	sphere_mesh.height = sphere.radius * 2.0
	impact_mesh.mesh = sphere_mesh
	impact.add_child(impact_mesh)
	arena.add_child(impact)
	impact.gravity_scale = 0.0
	impact.global_position = torso.global_position + Vector3(0.0, -0.15, 2.0)
	impact.linear_velocity = Vector3(0.0, 0.0, -5.0)
	for _i in range(24): await physics_frame
	await _save_phase(camera, actor, torso, "small_collision", output_path)
	if not capture_errors.is_empty():
		for error in capture_errors: push_error(error)
	arena.free()
	await process_frame
	if capture_errors.is_empty():
		print("SOFT TORSO CAPTURE COMPLETE output=%s" % output_path)
		quit(0)
	else:
		quit(1)

func _save_phase(camera: Camera3D, actor: CharacterActor, torso: RigidBody3D, phase: String, output_path: String) -> void:
	camera.global_position = actor.global_position + Vector3(3.8, 1.8, -4.4)
	camera.look_at(actor.global_position + Vector3(0.0, 0.35, 0.0), Vector3.UP)
	await RenderingServer.frame_post_draw
	var image := camera.get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [output_path, phase]
	var error := image.save_png(path)
	if error != OK:
		capture_errors.append("Could not save %s: %s" % [path, error_string(error)])
	if image.is_empty() or image.get_width() < 640 or image.get_height() < 360:
		capture_errors.append("Capture %s produced an empty or undersized viewport image." % phase)
	print("SOFT TORSO CAPTURE phase=%s tilt=%.2fdeg file=%s" % [phase, rad_to_deg(_relative_pitch(actor, torso)), path])

func _relative_pitch(actor: Node3D, torso: RigidBody3D) -> float:
	var relative := actor.global_basis.inverse() * torso.global_basis
	return atan2(relative.y.z, relative.y.y)
