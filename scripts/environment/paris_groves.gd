@tool
extends Node3D

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 814273
	var transforms: Array[Transform3D] = []
	var tints: Array[float] = []
	# Each cluster follows the contour. Leave meadow between the larger woods.
	for grove in 52:
		var bearing := TAU * grove / 52.0 + rng.randf_range(-0.03, 0.03)
		var radial := Vector2.from_angle(bearing)
		var center := radial * rng.randf_range(315, 538)
		var grove_tint := rng.randf_range(0.12, 0.72)
		for clump in rng.randi_range(8, 18):
			var p := center + radial.orthogonal() * rng.randfn(0, 19) + radial * rng.randfn(0, 7)
			var size := Vector3(rng.randf_range(9, 17), rng.randf_range(4.0, 7.0), rng.randf_range(8, 14))
			transforms.append(Transform3D(Basis.from_scale(size), Vector3(p.x, 1.8, p.y)))
			tints.append(clampf(grove_tint + rng.randf_range(-0.12, 0.12), 0, 1))
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/environment/revolution-square/paris_woodland.gdshader")
	var canopy := SphereMesh.new()
	canopy.radial_segments = 7
	canopy.rings = 1
	canopy.material = material
	var woods := MultiMesh.new()
	woods.transform_format = MultiMesh.TRANSFORM_3D
	woods.use_custom_data = true
	woods.mesh = canopy
	woods.instance_count = transforms.size()
	for i in transforms.size():
		woods.set_instance_transform(i, transforms[i])
		woods.set_instance_custom_data(i, Color(tints[i], 0, 0))
	woods.custom_aabb = AABB(Vector3(-640, -14, -640), Vector3(1280, 190, 1280))
	var visual := MultiMeshInstance3D.new()
	visual.name = "WoodlandCanopies"
	visual.multimesh = woods
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
