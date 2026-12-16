extends Node3D

func _ready() -> void:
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

func widen_bowling_streets() -> void:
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
