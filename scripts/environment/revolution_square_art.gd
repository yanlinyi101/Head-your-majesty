extends Node3D

const PAVING := preload("res://assets/environment/revolution-square/square_paving.gdshader")
const INLAY := preload("res://assets/environment/revolution-square/court_inlay.svg")
const PARAPET := preload("res://assets/environment/revolution-square/parapet.gdshader")
const BOARDS := preload("res://assets/environment/revolution-square/stage_planks.gdshader")
const WATER := preload("res://assets/environment/revolution-square/fountain.gdshader")
const STREET := preload("res://assets/environment/revolution-square/festival_street.gdshader")

func _ready() -> void:
	var street := _material(STREET)
	$Dressing/PalaceStreet.material_override = street
	$Dressing/QuayStreet.material_override = street
	# Lay the stone and inlay directly on the collision planes. The raised tile
	# meshes can cover the feet of the props and the painted objective lines.
	var paving := _material(PAVING)
	paving.set_shader_parameter("inlay", INLAY)
	for slab in [$Visual/CentralPlatform, $Visual/LowerPlatform, $Visual/FrontApron]:
		slab.material_override = paving
	var wall := _material(PARAPET)
	for mesh in $Visual.get_children():
		if mesh.name.ends_with("Paving_LogicalMesh") or mesh.name.begins_with("Contest"):
			mesh.hide()
		elif "Wall_" in mesh.name or mesh.name == "RearLowPerimeterWall":
			mesh.material_override = wall
	_finish_boards($Visual, "Ramp_Plank_Ramp?", 1.56)
	_finish_boards($Visual, "Ramp_Plank_RampCenter", 1.76)
	_finish_boards(self, "StairTread", 1.335)
	_finish_boards(self, "DeckPlank", 2.0, true)
	# Riser tops were coplanar with the treads. Recess just the hidden overlap.
	for riser in find_children("StairRiser_*", "MeshInstance3D", true, false):
		riser.scale.y -= 0.045 / riser.get_aabb().size.y
		riser.position.y -= 0.0225
	for trim in find_children("TreadNosing*", "MeshInstance3D", true, false):
		trim.position.y += 0.008
	$Visual/PROP_Fountain/Fountain_WaterInset.material_override = _material(WATER)
	_seat_cart()
	for crate in $Visual/PROP_FlankProps.find_children("Flank_Crate*2*", "MeshInstance3D", false, false):
		crate.position.z -= 0.3
	for loaf in $Visual.find_children("Market_LoafOrBean*", "MeshInstance3D", true, false):
		loaf.hide()
	# The new continuous streets replace the old backdrop and its raised floor.
	$Visual/RearBackgroundFoundation.hide()
	for curtain: Node3D in $Visual.find_children("CurtainPanel_*", "Node3D", false, false):
		curtain.hide()
	# Clear the arched doors and seat the columns on the stone bases.
	for window: Node3D in $Visual.find_children("*ParisFacade_Window_*", "Node3D", false, false):
		window.position.y += 0.99 if "_Window_1_" in window.name else 0.5
	for pillar: Node3D in $Visual.find_children("*ParisFacade_Pillar_*", "Node3D", false, false):
		pillar.position.y -= 0.14
		pillar.scale.y *= 5.63 / 5.35

func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

func _seat_cart() -> void:
	# The original 62 cm wheels sit 68 cm above the paving, with tangential
	# spokes buried inside the solid wheels. Seat them radially on the faces.
	var cart := $Visual/PROP_Cart
	cart.position.y -= 0.06
	for spoke in cart.find_children("Cart_WheelSpoke*", "MeshInstance3D", false, false):
		spoke.position.x += signf(spoke.position.x) * 0.122
		spoke.rotate_x(PI / 2.0)
		spoke.scale.z *= 0.76
	for hub in cart.find_children("Cart_WheelHub*", "MeshInstance3D", false, false):
		hub.position.x += signf(hub.position.x) * 0.14

func _finish_boards(parent: Node, prefix: String, half_span: float, deck := false) -> void:
	var boards := _material(BOARDS)
	boards.set_shader_parameter("half_span", half_span)
	boards.set_shader_parameter("deck", deck)
	for board in parent.find_children(prefix + "_*", "MeshInstance3D", true, false):
		board.material_override = boards

func widen_bowling_streets() -> void:
	$Dressing/QuayStreet.hide()
	for side in ["Left", "Right"]:
		var street: MeshInstance3D = $Buildings.get_node(side + "ContinuousStreet")
		var direction := signf(street.position.x)
		street.position.x += direction * 15.0
		for row in ["Rear", "Front"]:
			$Buildings.get_node("Townhouse" + side + row).position.x += direction * 15.0

		# Fill the 15 m vacated under the gatehouse and corner block, up to the lane.
		var paving := street.duplicate() as MeshInstance3D
		paving.name = side + "LaneApproach"
		# Stop at z=25.85, just inside the back of the wooden rail (25.84–26.0).
		paving.position = Vector3(direction * 22.5, 0.7, 5.425)
		paving.scale = Vector3(15.0, 1.4, 40.85) / street.mesh.size
		$Buildings.add_child(paving)

		# Extend the river wall to the new street edge and clear the skyline behind it.
		var base := MeshInstance3D.new()
		base.name = side + "QuayExtension"
		base.mesh = $ParisVista/Quays/Stone.multimesh.mesh
		base.position = Vector3(direction * 44.0, -2.0, 14.5)
		base.scale = Vector3(15.2, 4.0, 59.0)
		$Buildings.add_child(base)
	$ParisVista/Districts/WestQuarter.position.x -= 12.0
	$ParisVista/Districts/EastQuarter.position.x += 12.0
