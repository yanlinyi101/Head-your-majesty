extends Node3D

func configure(team: String) -> void:
	var uniform := StandardMaterial3D.new()
	uniform.albedo_color = Color("e35c55") if team == "coral" else Color("1eaaa6")
	for piece: MeshInstance3D in [$Tunic, $SleeveL, $SleeveR]:
		piece.material_override = uniform
