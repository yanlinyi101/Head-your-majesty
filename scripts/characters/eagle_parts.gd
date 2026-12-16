class_name EagleParts
extends Node3D

const MODEL := preload("res://assets/characters/bald-eagle.glb")
const SLOT_NAMES := {
	"head": "Eagle_Head",
	"fore_left": "Eagle_Front_L",
	"fore_right": "Eagle_Front_R",
	"hind_left": "Eagle_Hind_L",
	"hind_right": "Eagle_Hind_R",
}

var _skeleton: Skeleton3D
var _lower_body: MeshInstance3D
var _parts: Dictionary = {}

func _ready() -> void:
	var model := MODEL.instantiate()
	add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_lower_body = model.find_child("EagleLowerBody", true, false) as MeshInstance3D
	for slot in SLOT_NAMES:
		_parts[slot] = model.find_child(SLOT_NAMES[slot], true, false) as MeshInstance3D

func set_slot_visibility(loadout: CharacterLoadout) -> bool:
	for slot in SLOT_NAMES:
		(_parts[slot] as MeshInstance3D).visible = loadout.get_part(slot) == "eagle"
	_lower_body.visible = loadout.get_part("hind_left") == "eagle" and loadout.get_part("hind_right") == "eagle"
	return _lower_body.visible

func sync_pose(source: Skeleton3D, keep_head_level: bool) -> void:
	var source_to_local := _skeleton.global_transform.affine_inverse() * source.global_transform
	for bone_name in [&"Torso", &"Head", &"Fore.L", &"Fore.R", &"Hind.L", &"Hind.R"]:
		var bone := _skeleton.find_bone(bone_name)
		var pose := source_to_local * source.get_bone_global_pose(source.find_bone(bone_name))
		if bone_name == &"Head" and keep_head_level:
			# Imported eagle faces -Z. Undo the actual torso pitch at the authored neck pivot.
			var right := source.global_basis.x.normalized()
			var level_up := Vector3.UP.slide(right).normalized()
			var pitch := source.global_basis.y.signed_angle_to(level_up, right)
			pose.basis = Basis((_skeleton.global_basis.inverse() * right).normalized(), pitch) * pose.basis
		_skeleton.set_bone_global_pose(bone, pose)

func get_head_mesh() -> MeshInstance3D:
	return _parts["head"] as MeshInstance3D
