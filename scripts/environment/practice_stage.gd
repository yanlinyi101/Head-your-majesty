extends Node3D

const TV := preload("res://scripts/ui/tv_graphics.gd")

func _ready() -> void:
	# The rehearsal deck extends further east and west than the match arena.
	$ParisVista/Districts/WestQuarter.position.x -= 18.0
	$ParisVista/Districts/EastQuarter.position.x += 18.0
	_hang_pennants()
	for label: Label3D in $Labels/ZoneLabels.get_children():
		label.font = TV.font()
		label.modulate = Color("#fff2cc")
		label.outline_modulate = Color("#2a1f35")
		label.outline_size = 14

func _hang_pennants() -> void:
	# Keep the whole garland in one surface, outside the open floor edges.
	var corners := [Vector3(-48.1, 5.7, -36.1), Vector3(48.1, 5.7, -36.1),
			Vector3(48.1, 5.7, 36.1), Vector3(-48.1, 5.7, 36.1)]
	var paper := [Color("#355178"), Color("#fff0cb"), Color("#b64536")]
	var cord := Color("#634132")
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		var spans := 6 if side % 2 == 0 else 4
		var step: Vector3 = (corners[(side + 1) % 4] - corners[side]) / spans
		for span in spans:
			var start: Vector3 = corners[side] + step * span
			var cap := start + Vector3.UP * 0.35
			for face in 4:
				var a := cap + Vector3.RIGHT.rotated(Vector3.UP, face * PI / 2) * 0.18
				var b := cap + Vector3.RIGHT.rotated(Vector3.UP, (face + 1) * PI / 2) * 0.18
				mesh.set_color(cord.darkened(0.26 * (face % 2)))
				_strip(mesh, a, b, -7.0)
				mesh.set_color(Color("#f6b941"))
				mesh.add_vertex(a)
				mesh.add_vertex(b)
				mesh.add_vertex(cap + Vector3.UP * 0.32)
			var previous := start
			for i in 9:
				var t := (i + 1.0) / 9.0
				var next := start + step * t - Vector3.UP * (6.7 * t * (1.0 - t))
				mesh.set_color(cord)
				_strip(mesh, previous, next, 0.09)
				mesh.set_color(paper[i % 3])
				mesh.add_vertex(previous.lerp(next, 0.14))
				mesh.add_vertex(previous.lerp(next, 0.86))
				mesh.add_vertex(previous.lerp(next, 0.5) + Vector3(0.14, -1.4, 0.21))
				previous = next
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The camera can swing past the edge. Clear the full length of its boom.
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 6.5
	material.distance_fade_max_distance = 9.0
	var garland := MeshInstance3D.new()
	garland.name = "Pennants"
	garland.mesh = mesh.commit()
	garland.material_override = material
	garland.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(garland)

func _strip(mesh: SurfaceTool, a: Vector3, b: Vector3, height: float) -> void:
	var offset := Vector3.UP * height
	for point: Vector3 in [a, b, a + offset, b, b + offset, a + offset]:
		mesh.add_vertex(point)
