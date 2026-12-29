extends Node3D

const LIMBS := [
	["Fore.L", "LeftArm", 0.49],
	["Fore.R", "RightArm", 0.49],
	["Hind.L", "LeftLeg", 0.4],
	["Hind.R", "RightLeg", 0.4],
]
const PART_MESHES := {
	"head": "Cat_Head",
	"fore_left": "Cat_Front_L",
	"fore_right": "Cat_Front_R",
}
const WOOD_LIMB_SPECS := {
	"fore_left": ["LeftArm", 0.16, 0.98, "WoodLimb_ForeLeft"],
	"fore_right": ["RightArm", 0.16, 0.98, "WoodLimb_ForeRight"],
	"hind_left": ["LeftLeg", 0.19, 0.80, "WoodLimb_HindLeft"],
	"hind_right": ["RightLeg", 0.19, 0.80, "WoodLimb_HindRight"],
}
const ROSTER_MODELS := {
	"ram": preload("res://assets/characters/ram.glb"),
	"crab": preload("res://assets/characters/crab.glb"),
	"frog": preload("res://assets/characters/frog.glb"),
}
const EAGLE_PARTS := preload("res://scripts/characters/eagle_parts.gd")
const TEAM_TUNIC_SHADER := preload("res://shaders/team_jester_tunic.gdshader")

@onready var _actor := get_parent() as CharacterActor
@onready var _rig := _actor.get_node("PhysicalRig") as PhysicalRig
@onready var _skeleton := find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
@onready var _loadout = _actor.get_node("Loadout")
@onready var _cat_lower_body := find_child("CatLowerBody", true, false) as MeshInstance3D
@onready var _lower_rig := _cat_lower_body.get_node(_cat_lower_body.skeleton) as Skeleton3D
@onready var _paws: Array[MeshInstance3D] = [
	find_child("CatPawL", true, false), find_child("CatPawR", true, false)
]
@onready var _tail := SpringBoneSimulator3D.new()

var _torso_to_actor: Transform3D
var _bones: Array[int] = []
var _bodies: Array[RigidBody3D] = []
var _rest_poses: Array[Transform3D] = []
var _rest_lengths: Array[float] = []
var _rest_offsets: Array[Vector3] = []
var _reach_blend := Vector2.ZERO
var _eagle_parts: EagleParts
var _cat_head: MeshInstance3D
var _wood_limbs: Dictionary = {}
var _roster_parts: Dictionary = {}
var _sleeve_bones: Array[int] = []
var _grip_bones: Array[int] = []

func _ready() -> void:
	_torso_to_actor = _rig.get_upper_body().global_transform.affine_inverse() * _actor.global_transform
	global_transform = _actor.global_transform
	for replaced in ["Cat_Torso_Tail", "Cat_Hind_L", "Cat_Hind_R"]:
		(find_child(replaced, true, false) as MeshInstance3D).hide()
	_lower_rig.add_child(_tail)
	_lower_rig.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	_tail.setting_count = 1
	# Leave the embedded root fixed so the tail cannot pull the rump out of shape.
	_tail.set_root_bone_name(0, "Tail2")
	_tail.set_end_bone_name(0, "Tail5")
	_tail.set_extend_end_bone(0, true)
	_tail.set_end_bone_direction(0, SkeletonModifier3D.BONE_DIRECTION_PLUS_Y)
	_tail.set_end_bone_length(0, 0.23)
	_tail.set_center_from(0, SpringBoneSimulator3D.CENTER_FROM_WORLD_ORIGIN)
	_tail.influence = 0.52
	_tail.set_stiffness(0, 3.5)
	_tail.set_drag(0, 0.55)
	_tail.set_gravity(0, 0.25)
	_cat_head = find_child(PART_MESHES.head, true, false) as MeshInstance3D
	_eagle_parts = EAGLE_PARTS.new()
	_eagle_parts.name = "EagleParts"
	add_child(_eagle_parts)
	_build_wood_limb_visuals()
	_build_roster_visuals()
	_apply_team_uniform()
	for i in LIMBS.size():
		var limb: Array = LIMBS[i]
		var bone := _skeleton.find_bone(limb[0])
		var tip := find_child("Tip_" + String(limb[0]).replace(".", "_"), true, false) as Node3D
		var rest := _skeleton.get_bone_global_rest(bone)
		var rest_tip := _skeleton.to_local(tip.global_position)
		_bones.append(bone)
		_bodies.append(_rig.get_node(limb[1]) as RigidBody3D)
		_rest_poses.append(rest)
		_rest_lengths.append(rest.origin.distance_to(rest_tip))
		_rest_offsets.append(rest_tip - _skeleton.to_local(_physical_tip(i)))
	_process(0.0)

func _process(delta: float) -> void:
	if not _actor._gameplay_enabled:
		return
	var previous_position := global_position
	global_transform = _rig.get_upper_body().global_transform * _torso_to_actor
	for slot in PART_MESHES:
		var mesh := find_child(PART_MESHES[slot], true, false) as MeshInstance3D
		if mesh == null:
			continue
		var species: String = _loadout.get_part(slot)
		mesh.visible = species == "cat"
	_update_roster_visibility()
	var eagle_lower := _eagle_parts.set_slot_visibility(_loadout)
	# The imported cat rump must only accompany a complete cat hind pair; new
	# roster species provide their own hips and must not show cat fur.
	_cat_lower_body.visible = not eagle_lower and (_loadout.get_part("hind_left") == "cat" or _loadout.get_part("hind_right") == "cat")
	for side in _paws.size():
		var paw := _paws[side]
		var slot := "hind_left" if side == 0 else "hind_right"
		paw.visible = _loadout.get_part(slot) == "cat"
		paw.set_blend_shape_value(0, float(_loadout.get_part(slot) != "cat"))
	_update_wood_limb_visibility()
	if _tail.active != _cat_lower_body.visible or previous_position.distance_squared_to(global_position) > 4.0:
		_tail.active = _cat_lower_body.visible
		_tail.reset()
	var grip := Vector2(
		float(_rig.raised or _rig.left_hand_reaching),
		float(_rig.raised or _rig.right_hand_reaching)
	)
	_reach_blend.x = move_toward(_reach_blend.x, grip.x, 12.0 * delta)
	_reach_blend.y = move_toward(_reach_blend.y, grip.y, 12.0 * delta)
	for i in _bones.size():
		var rest := _rest_poses[i]
		var rest_offset := _rest_offsets[i]
		var idle_weight := 1.0 - _reach_blend[i] if i < 2 else 1.0
		var target := _skeleton.to_local(_physical_tip(i)) + rest_offset * idle_weight - rest.origin
		if target.length_squared() < 0.0001:
			continue
		# Preserve the authored stance and place reaching paws at the grab anchors.
		var reach := target.length() / _rest_lengths[i]
		var stretch := Basis.from_scale(Vector3(1.0, reach, 1.0))
		var swing := Basis(Quaternion(rest.basis.y.normalized(), target.normalized()))
		_skeleton.set_bone_global_pose(_bones[i], Transform3D(swing * rest.basis * stretch, rest.origin))
		if i < 2 and ROSTER_MODELS.has(_loadout.get_part("fore_left" if i == 0 else "fore_right")):
			_pose_roster_arm(i, rest.origin + target)
		if i >= 2:
			var leg := _lower_rig.find_bone(LIMBS[i][0])
			var world_pose := _skeleton.global_transform * _skeleton.get_bone_global_pose(_bones[i])
			_lower_rig.set_bone_global_pose(leg, _lower_rig.global_transform.affine_inverse() * world_pose)
	_eagle_parts.sync_pose(_skeleton, _actor.is_eagle_air_pose_active() and _loadout.get_part("head") == "eagle" and not _actor.is_carrier)

func get_head_mesh() -> MeshInstance3D:
	return get_head_mesh_for_species(_loadout.get_part("head"))

func get_head_mesh_for_species(species: String) -> MeshInstance3D:
	match species:
		"cat":
			return _cat_head
		"eagle":
			return _eagle_parts.get_head_mesh()
		"ram", "crab", "frog":
			return _roster_parts[species]["Head"] as MeshInstance3D
		_:
			return null

func get_photo_parts() -> Dictionary:
	var parts := {}
	_add_photo_mesh(parts, get_head_mesh(), "head")
	for mesh_name in ["JesterTunic", "JesterNeckJoint", "EagleLowerBody"]:
		_add_photo_mesh(parts, find_child(mesh_name, true, false) as MeshInstance3D, "torso")
	_add_photo_mesh(parts, _cat_lower_body, "torso")
	for species in _roster_parts:
		_add_photo_mesh(parts, _roster_parts[species].Pelvis, "torso")
	for slot: String in _wood_limbs:
		var species: String = _loadout.get_part(slot)
		match species:
			"":
				for piece: MeshInstance3D in _wood_limbs[slot].node.get_children():
					_add_photo_mesh(parts, piece, slot)
			"cat":
				if PART_MESHES.has(slot):
					_add_photo_mesh(parts, find_child(PART_MESHES[slot], true, false), slot)
				else:
					_add_photo_mesh(parts, _paws[0 if slot == "hind_left" else 1], slot)
			"eagle":
				_add_photo_mesh(parts, _eagle_parts.find_child(EagleParts.SLOT_NAMES[slot], true, false), slot)
			_:
				_add_photo_mesh(parts, _roster_parts[species][slot], slot)
				if slot.begins_with("hind_"):
					_add_photo_mesh(parts, _roster_parts[species][slot.replace("hind_", "solo_")], slot)
	return parts

func _add_photo_mesh(photo_parts: Dictionary, mesh: MeshInstance3D, photo_slot: String) -> void:
	if mesh != null and mesh.is_visible_in_tree():
		photo_parts[mesh] = photo_slot

func _build_roster_visuals() -> void:
	for species: String in ROSTER_MODELS:
		var model := (ROSTER_MODELS[species] as PackedScene).instantiate()
		if _sleeve_bones.is_empty():
			var template := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			for side in ["L", "R"]:
				_sleeve_bones.append(_copy_roster_bone(template, "Sleeve." + side))
				_grip_bones.append(_copy_roster_bone(template, "Grip." + side))
		var parts := {}
		# Each skin uses the cat rig's named binds and rest space. Drive all parts
		# from the actual physics skeleton, including mixed-species limbs.
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var key := String(part.name).trim_prefix(species.capitalize() + "_")
			part.owner = null
			part.get_parent().remove_child(part)
			_skeleton.add_child(part)
			part.skeleton = NodePath("..")
			part.hide()
			parts[key] = part
		_roster_parts[species] = parts
		model.free()

func _copy_roster_bone(template: Skeleton3D, bone_name: String) -> int:
	var bone := _skeleton.add_bone(bone_name)
	_skeleton.set_bone_parent(bone, _skeleton.find_bone("Torso"))
	_skeleton.set_bone_rest(bone, template.get_bone_rest(template.find_bone(bone_name)))
	_skeleton.reset_bone_pose(bone)
	return bone

func _pose_roster_arm(side: int, target: Vector3) -> void:
	var sleeve := _skeleton.get_bone_global_rest(_sleeve_bones[side])
	var grip := _skeleton.get_bone_global_rest(_grip_bones[side])
	var rest_axis := grip.origin - sleeve.origin
	var head := get_head_mesh()
	var grabber := _rig.get_node("LeftHandGrabber" if side == 0 else "RightHandGrabber") as HandGrabber
	var free_hand := not is_instance_valid(grabber.held_body) and not is_instance_valid(grabber.hooked_surface)
	if head != null and free_hand:
		var sign_x := -1.0 if side == 0 else 1.0
		var rise := smoothstep(sleeve.origin.y + 0.04, sleeve.origin.y + 0.45, target.y)
		var outside := head.mesh.get_aabb().size.x * 0.5 + 0.21
		target.x = sign_x * lerpf(target.x * sign_x, maxf(target.x * sign_x, outside), rise)
	var delta := target - sleeve.origin
	if free_hand:
		delta = delta.limit_length(rest_axis.length() * 1.28)
		target = sleeve.origin + delta
	if delta.length_squared() < 0.00001:
		return
	var swing := Basis(Quaternion(rest_axis.normalized(), delta.normalized()))
	# Stretch the soft arm along its length. The rigid hoof, hand or pincer rotates at the tip.
	var stretch := Basis.from_scale(Vector3(1.0, delta.length() / rest_axis.length(), 1.0))
	_skeleton.set_bone_global_pose(_sleeve_bones[side], Transform3D(swing * sleeve.basis * stretch, sleeve.origin))
	_skeleton.set_bone_global_pose(_grip_bones[side], Transform3D(swing * grip.basis, target))

func _update_roster_visibility() -> void:
	var left: String = _loadout.get_part("hind_left")
	var right: String = _loadout.get_part("hind_right")
	for species in _roster_parts:
		var parts: Dictionary = _roster_parts[species]
		var pair: bool = left == species and right == species
		parts.Head.visible = _loadout.get_part("head") == species
		parts.fore_left.visible = _loadout.get_part("fore_left") == species
		parts.fore_right.visible = _loadout.get_part("fore_right") == species
		parts.Pelvis.visible = pair
		parts.hind_left.visible = pair
		parts.hind_right.visible = pair
		parts.solo_left.visible = left == species and not pair
		parts.solo_right.visible = right == species and not pair

func _build_wood_limb_visuals() -> void:
	var wood := StandardMaterial3D.new()
	wood.resource_name = "Puppet limb beech"
	wood.albedo_color = Color("#b98758")
	wood.roughness = 0.82
	var dark_wood := StandardMaterial3D.new()
	dark_wood.resource_name = "Puppet joint walnut"
	dark_wood.albedo_color = Color("#6b3e27")
	dark_wood.roughness = 0.86
	for slot in WOOD_LIMB_SPECS:
		var spec: Array = WOOD_LIMB_SPECS[slot]
		var root := Node3D.new()
		root.name = spec[3]
		add_child(root)
		var capsule := MeshInstance3D.new()
		var capsule_mesh := CapsuleMesh.new()
		capsule_mesh.radial_segments = 20
		capsule_mesh.rings = 8
		capsule_mesh.radius = spec[1]
		capsule_mesh.height = spec[2]
		capsule.mesh = capsule_mesh
		capsule.material_override = wood
		root.add_child(capsule)
		var sphere := SphereMesh.new()
		sphere.radial_segments = 20
		sphere.rings = 8
		sphere.radius = spec[1] * 1.18
		sphere.height = spec[1] * 2.36
		for y in [spec[2] * 0.5 - spec[1], -spec[2] * 0.5 + spec[1]]:
			var joint := MeshInstance3D.new()
			joint.mesh = sphere
			joint.position.y = y
			joint.material_override = dark_wood
			root.add_child(joint)
		_wood_limbs[slot] = {"node": root, "body": _rig.get_node(spec[0])}

func _update_wood_limb_visibility() -> void:
	for slot in _wood_limbs:
		var entry: Dictionary = _wood_limbs[slot]
		var root := entry["node"] as Node3D
		root.visible = _loadout.get_part(slot) == ""
		if root.visible:
			root.global_transform = entry.body.global_transform

func _apply_team_uniform() -> void:
	var team := str(_actor.team_id)
	if team not in ["coral", "teal"]:
		return
	var tunic := find_child("JesterTunic", true, false) as MeshInstance3D
	if tunic == null or tunic.mesh == null or tunic.mesh.get_surface_count() == 0:
		return
	var source := tunic.mesh.surface_get_material(0) as StandardMaterial3D
	if source == null or source.albedo_texture == null:
		return
	var uniform := ShaderMaterial.new()
	uniform.shader = TEAM_TUNIC_SHADER
	uniform.set_shader_parameter("base_texture", source.albedo_texture)
	if source.normal_texture != null:
		uniform.set_shader_parameter("normal_texture", source.normal_texture)
	if source.roughness_texture != null:
		uniform.set_shader_parameter("roughness_texture", source.roughness_texture)
	uniform.set_shader_parameter("primary_color", Color("#ef746d") if team == "coral" else Color("#3cc6b6"))
	uniform.set_shader_parameter("secondary_color", Color("#a94656") if team == "coral" else Color("#167b7d"))
	tunic.material_override = uniform

func _physical_tip(index: int) -> Vector3:
	return _bodies[index].to_global(Vector3(0.0, -float(LIMBS[index][2]), 0.0))
