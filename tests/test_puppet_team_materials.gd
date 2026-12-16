extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var coral := _spawn(arena, "coral")
	var teal := _spawn(arena, "teal")
	await process_frame
	var coral_material := _tunic_material(coral)
	var teal_material := _tunic_material(teal)
	if coral_material == null or teal_material == null:
		_fail("Team tunics did not receive shader material instances")
		return
	for material in [coral_material, teal_material]:
		if material.shader == null or material.get_shader_parameter("base_texture") == null or material.get_shader_parameter("normal_texture") == null or material.get_shader_parameter("roughness_texture") == null:
			_fail("Team tunic material lost the original JesterTunic texture set")
			return
	if coral_material.get_shader_parameter("primary_color") == teal_material.get_shader_parameter("primary_color"):
		_fail("Coral and teal tunic material instances share a primary color")
		return
	var source := (coral.get_node("CatVisual").find_child("JesterTunic", true, false) as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	if source == null or source.albedo_texture == null:
		_fail("JesterTunic source material no longer exposes its texture partition")
		return
	print("JESTER TUNIC MATERIAL: normal=%s roughness_texture=%s roughness=%.3f" % [source.normal_texture != null, source.roughness_texture != null, source.roughness])
	print("PUPPET TEAM MATERIAL TESTS PASSED")
	quit(0)

func _spawn(arena: Node3D, team: String) -> CharacterActor:
	var actor := CharacterScene.instantiate() as CharacterActor
	actor.team_id = team
	arena.add_child(actor)
	return actor

func _tunic_material(actor: CharacterActor) -> ShaderMaterial:
	return (actor.get_node("CatVisual").find_child("JesterTunic", true, false) as MeshInstance3D).material_override as ShaderMaterial

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
