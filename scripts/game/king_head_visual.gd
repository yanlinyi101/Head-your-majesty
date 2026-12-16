extends Node3D

@onready var _head := get_parent() as HeadSystem
@onready var _loose_position := position

func _process(_delta: float) -> void:
	if _head.state == HeadSystem.State.WORN and is_instance_valid(_head.carrier_node):
		var mount := _head.carrier_node.get_node_or_null("CatVisual/CrownVisualMount") as Node3D
		if mount != null:
			global_position = mount.global_position
			return
	position = _loose_position
