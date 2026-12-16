extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const AnimalHeadScene := preload("res://scenes/AnimalHead.tscn")
const OUTPUT_PATH := "res://artifacts/five-animal-roster/five-animal-studio.png"
const SPECIES := ["cat", "eagle", "ram", "crab", "frog"]

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var studio := Node3D.new()
	root.add_child(studio)
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#182633")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#dbe7ef")
	environment.ambient_light_energy = 1.15
	environment_node.environment = environment
	studio.add_child(environment_node)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-28.0, -12.0, 0.0)
	light.light_energy = 1.7
	studio.add_child(light)
	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(10.0, 6.0)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#314957")
	floor_material.roughness = 0.9
	floor.material_override = floor_material
	floor.position.y = -1.0
	studio.add_child(floor)
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(10.0, 0.2, 6.0)
	ground_shape.shape = ground_box
	ground.position.y = -1.1
	ground.add_child(ground_shape)
	studio.add_child(ground)
	var actors: Array[CharacterActor] = []
	for i in SPECIES.size():
		var actor := CharacterScene.instantiate() as CharacterActor
		actor.team_id = "coral" if i % 2 == 0 else "teal"
		actor.position = Vector3((i - 2) * 1.55, 1.9, 0.0)
		actor.participant_id = "%s-studio" % SPECIES[i]
		studio.add_child(actor)
		actors.append(actor)
	await process_frame
	for i in actors.size():
		_set_species(actors[i], SPECIES[i])
	for _frame in range(90):
		await physics_frame
	for actor in actors:
		actor.set_physics_process(false)
		actor.get_node("PhysicalRig").set_physics_process(false)
		var selected: String = actor.get_node("Loadout").get_part("head")
		var cat_lower := actor.get_node("CatVisual").find_child("CatLowerBody", true, false) as MeshInstance3D
		if selected in ["ram", "crab", "frog"] and cat_lower != null and cat_lower.is_visible_in_tree():
			push_error("Non-cat roster actor kept CatLowerBody visible: %s" % selected)
	var loose := AnimalHeadScene.instantiate() as AnimalHead
	loose.species = "frog"
	studio.add_child(loose)
	loose.set_visual(actors[4].get_node("CatVisual").call("get_head_mesh_for_species", "frog"))
	# Keep the dropped head at the side so it does not hide the ram's lower body.
	loose.global_position = Vector3(3.35, 0.05, -0.55)
	var camera := Camera3D.new()
	camera.fov = 38.0
	camera.position = Vector3(0.0, 1.0, -10.5)
	camera.current = true
	studio.add_child(camera)
	camera.look_at(Vector3(0.0, 0.55, 0.0), Vector3.UP)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var output_dir := ProjectSettings.globalize_path("res://artifacts/five-animal-roster")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var error := camera.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	if error != OK:
		push_error("Could not save five-animal studio capture: %s" % error_string(error))
		quit(1)
		return
	print("FIVE-ANIMAL STUDIO CAPTURED: %s" % ProjectSettings.globalize_path(OUTPUT_PATH))
	quit(0)

func _set_species(actor: CharacterActor, species: String) -> void:
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	for slot in CharacterLoadout.SLOTS:
		loadout._parts[slot] = species
