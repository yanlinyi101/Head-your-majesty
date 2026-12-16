@tool
extends Node3D

const STREET := -4.0
const WATER := -8.4
const BRIDGE_X := -36.0

var meshes := {}
var batches := {}

func _ready() -> void:
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://assets/environment/revolution-square/quay_masonry.gdshader")
	var water := ShaderMaterial.new()
	water.shader = preload("res://scripts/environment/paris_water.gdshader")
	var trunk := CylinderMesh.new()
	trunk.bottom_radius = 0.50
	trunk.top_radius = 0.40
	trunk.height = 1.0
	trunk.radial_segments = 9
	trunk.rings = 0
	var crown := SphereMesh.new()
	crown.radial_segments = 9
	crown.rings = 4
	var lantern := CylinderMesh.new()
	lantern.bottom_radius = 0.29
	lantern.top_radius = 0.48
	lantern.height = 1.0
	lantern.radial_segments = 4
	lantern.rings = 0
	var box := BoxMesh.new()
	_register("Stone", box, stone)
	_register("Coping", box, _paint("#d3bd98"))
	_register("Bark", trunk, _paint("#735438"))
	_register("Elm", crown, _paint("#789251"))
	_register("Linden", crown, _paint("#9ead60"))
	_register("LeafLight", crown, _paint("#abb96b"))
	_register("Iron", trunk, _paint("#414b49"))
	_register("Ironwork", box, _paint("#414b49"))
	_register("Lantern", lantern, _paint("#f4d190"))
	_register("Barge", trunk, _paint("#653e33"))
	_register("Oak", box, _paint("#ab7950"))
	_register("Cask", trunk, _paint("#a86c3e"))
	_register("Canvas", box, _paint("#bb9673"))
	_ground(stone, water)
	_embankments()
	_bridge(stone)
	_quay_trees_and_lamps()
	_barges()
	for key: String in batches:
		var transforms: Array = batches[key]
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.mesh = meshes[key]
		group.instance_count = transforms.size()
		for i in transforms.size():
			group.set_instance_transform(i, transforms[i])
		var visual := MultiMeshInstance3D.new()
		visual.name = key
		visual.multimesh = group
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(visual)
	meshes.clear()
	batches.clear()

func _paint(color: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = 0.95
	return mat

func _register(key: String, primitive: PrimitiveMesh, mat: Material) -> void:
	var mesh := primitive.duplicate() as PrimitiveMesh
	mesh.material = mat
	meshes[key] = mesh
	batches[key] = []

func _place(key: String, pos: Vector3, size: Vector3, rotation := Vector3.ZERO) -> void:
	batches[key].append(Transform3D(Basis.from_euler(rotation) * Basis.from_scale(size), pos))

func _bend(x: float) -> float:
	return 23.0 * signf(x) * smoothstep(135.0, 260.0, absf(x))

func _ground(stone: Material, water: Material) -> void:
	var land := SurfaceTool.new()
	var river := SurfaceTool.new()
	land.begin(Mesh.PRIMITIVE_TRIANGLES)
	river.begin(Mesh.PRIMITIVE_TRIANGLES)
	land.set_material(stone)
	river.set_material(water)
	# The banks, quay walls and water share the same bends into the countryside.
	for x in range(-440, 440, 10):
		var next := x + 10.0
		var a := 52.0 + _bend(x)
		var b := 52.0 + _bend(next)
		_quad(land, Vector3(x, STREET, -400), Vector3(x, STREET, a), Vector3(next, STREET, b), Vector3(next, STREET, -400), Vector3.UP)
		_quad(land, Vector3(x, STREET, a+28), Vector3(x, STREET, 400), Vector3(next, STREET, 400), Vector3(next, STREET, b+28), Vector3.UP)
		_quad(river, Vector3(x, WATER, a), Vector3(next, WATER, b), Vector3(next, WATER, b+28), Vector3(x, WATER, a+28), Vector3.UP)
		for edge in [0.0, 28.0]:
			var za: float = a + edge
			var zb: float = b + edge
			_quad(land, Vector3(x, STREET, za), Vector3(next, STREET, zb), Vector3(next, WATER-2, zb), Vector3(x, WATER-2, za), Vector3.BACK if edge == 0.0 else Vector3.FORWARD)
			_place("Coping", Vector3(x+5, STREET+0.05, (za+zb)/2), Vector3(Vector2(10, zb-za).length()+0.02, 0.22, 0.62), Vector3(0, -atan2(zb-za, 10), 0))
	for tool: SurfaceTool in [land, river]:
		var strip := MeshInstance3D.new()
		strip.name = "Banks" if tool == land else "Seine"
		strip.mesh = tool.commit()
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(strip)
	# Support the elevated square and its existing streets down to the lower town.
	_place("Stone", Vector3(0, -2.03, -0.1), Vector3(72.9, 4.0, 77.4))
	for x in [-25.8, 25.8]:
		_place("Stone", Vector3(x, -2.03, 41.2), Vector3(21.5, 4.0, 5.6))
	_place("Stone", Vector3(0, -2.45, 40.2), Vector3(11.8, 3.1, 3.2))

func _embankments() -> void:
	# Stone landings and flights of steps descend along the face to the barges.
	for x in [22.0, -88.0, 125.0]:
		for i in 18:
			var top := STREET - 0.23 * (i + 1)
			_place("Stone", Vector3(x + i * 0.49, (top + WATER) / 2.0, 79.2), Vector3(0.49, top - WATER, 1.65))
		_place("Stone", Vector3(x + 13.1, WATER + 0.10, 79.2), Vector3(9.5, 0.35, 1.65))
	for x in range(-240, 241, 12):
		_place("Iron", Vector3(x, -3.6, 51.35+_bend(x)), Vector3(0.31, 0.67, 0.31))
		_place("Iron", Vector3(x, -3.2, 51.35+_bend(x)), Vector3(0.45, 0.17, 0.45))

func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	var points := [a, c, b, a, d, c] if (b - a).cross(c - a).dot(normal) > 0.0 else [a, b, c, a, c, d]
	for point: Vector3 in points:
		tool.set_normal(normal)
		tool.add_vertex(point)

func _bridge(stone: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(stone)
	var top := -1.8
	var west := BRIDGE_X - 3.6
	var east := BRIDGE_X + 3.6
	for span in 3:
		var centre := 56.4 + span * 9.6
		for i in 12:
			var a := PI * i / 12.0
			var b := PI * (i + 1) / 12.0
			var za := centre - 4.05 * cos(a)
			var zb := centre - 4.05 * cos(b)
			var ya := -6.65 + 3.95 * sin(a)
			var yb := -6.65 + 3.95 * sin(b)
			for side: float in [west, east]:
				_quad(tool, Vector3(side, ya, za), Vector3(side, yb, zb), Vector3(side, top, zb), Vector3(side, top, za), Vector3.LEFT if side == west else Vector3.RIGHT)
			_quad(tool, Vector3(west, ya, za), Vector3(east, ya, za), Vector3(east, yb, zb), Vector3(west, yb, zb), Vector3(0, za - zb, yb - ya).normalized())
			var mid := (a + b) * 0.5
			for side: float in [west - 0.06, east + 0.06]:
				_place("Coping", Vector3(side, -6.65 + 4.12 * sin(mid), centre - 4.23 * cos(mid)), Vector3(0.17, 0.33, 1.05), Vector3(mid - PI / 2.0, 0, 0))
	for z in [51.6, 61.2, 70.8, 80.4]:
		_place("Stone", Vector3(BRIDGE_X, -5.27, z), Vector3(7.25, 6.95, 1.52))
		_place("Stone", Vector3(east, -6.6, z), Vector3(2.0, 3.2, 1.25), Vector3(0, PI / 4, 0))
	var arcade := MeshInstance3D.new()
	arcade.name = "BridgeVaults"
	arcade.mesh = tool.commit()
	arcade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arcade)
	_place("Stone", Vector3(BRIDGE_X, top + 0.06, 66), Vector3(7.4, 0.20, 30))
	for x: float in [west, east]:
		_place("Stone", Vector3(x, -1.21, 66), Vector3(0.39, 1.13, 30))
		_place("Coping", Vector3(x, -0.61, 66), Vector3(0.54, 0.16, 30))
	for end in [-1, 1]:
		var incline := Vector3(0.26 * end, 0, 0)
		_place("Stone", Vector3(BRIDGE_X, -3.13, 66 + end * 19.5), Vector3(7.4, 0.75, 9.55), incline)
		for x: float in [west, east]:
			_place("Coping", Vector3(x, -2.20, 66 + end * 19.5), Vector3(0.5, 1.18, 9.55), incline)

func _quay_trees_and_lamps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1791
	for i in range(-22, 23):
		var x := i * 11.0
		if absf(x - BRIDGE_X) < 5.0:
			continue
		var z := 85.3 + _bend(x) + rng.randf_range(-0.3, 0.3)
		var scale_factor := rng.randf_range(0.82, 1.16)
		_place("Bark", Vector3(x, STREET + 1.75, z), Vector3(0.47, 3.5, 0.47))
		var crown := Vector3(x, STREET + 5.0, z)
		_place("Elm", crown, Vector3(4.6, 5.8, 4.3) * scale_factor)
		_place("Linden", crown + Vector3(-0.86, 0.5, 0.35), Vector3(3.9, 4.7, 3.8) * scale_factor)
		_place("LeafLight", crown + Vector3(-0.32, 1.38, -0.35), Vector3(3.4, 3.0, 3.2) * scale_factor)
	# Poplar stands trace the two river bends where the stone quays give way to country.
	for side in [-1, 1]:
		for i in 72:
			var x: float = side * rng.randf_range(209, 302)
			var from_water := rng.randf_range(1.8, 11.0) + 4.0 * sin(x * 0.09)
			var z: float = (49.0 - from_water if i % 3 else 83.0 + from_water) + _bend(x)
			var height := rng.randf_range(5.4, 9.5)
			_place("Bark", Vector3(x, STREET+1.5, z), Vector3(0.43, 3.1, 0.43))
			_place("Elm" if i % 3 else "Linden", Vector3(x, STREET+1.8+height*0.5, z), Vector3(3.6, height, 3.8))
	for bank_z: float in [49.3, 82.2]:
		for x in range(-224, 225, 16):
			var z := bank_z + _bend(x)
			if absf(x - BRIDGE_X) < 6 or (z < 52 and abs(x) < 12):
				continue
			_place("Iron", Vector3(x, STREET + 0.25, z), Vector3(0.38, 0.5, 0.38))
			_place("Iron", Vector3(x, STREET + 1.71, z), Vector3(0.15, 3.0, 0.15))
			_place("Lantern", Vector3(x, STREET + 3.49, z), Vector3(0.66, 0.58, 0.66))
			_place("Ironwork", Vector3(x, STREET + 3.81, z), Vector3(0.53, 0.10, 0.53), Vector3(0, PI / 4, 0))
			_place("Iron", Vector3(x, STREET + 3.94, z), Vector3(0.09, 0.18, 0.09))

func _barges() -> void:
	for pos: Vector2 in [Vector2(17, 59), Vector2(34, 76), Vector2(-74, 74), Vector2(115, 62)]:
		var p := Vector3(pos.x, WATER, pos.y)
		_place("Barge", p + Vector3.UP * 0.28, Vector3(10.0, 1.08, 2.85))
		_place("Oak", p + Vector3.UP * 0.85, Vector3(6.5, 0.11, 1.84))
		_place("Canvas", p + Vector3(-1.42, 1.39, 0), Vector3(2.5, 1.06, 1.59))
		for x in [0.50, 1.45, 2.4]:
			_place("Cask", p + Vector3(x, 1.3, -0.16), Vector3(0.82, 0.85, 0.82))
