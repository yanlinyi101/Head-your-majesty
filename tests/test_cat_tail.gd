extends SceneTree

const MAIN := preload("res://scenes/Main.tscn")
var tip := Vector3.ZERO

func _initialize() -> void:
	call_deferred("_run")

func _sample_tip(rig: Skeleton3D, bone: int) -> void:
	# Skeleton3D exposes the final spring pose during skeleton_updated.
	tip = rig.get_bone_global_pose(bone) * Vector3(0, 0.23, 0)

func _run() -> void:
	var main := MAIN.instantiate()
	root.add_child(main)
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("PlayerController").set_physics_process(false)
	var actor := main.get_node("Player") as CharacterActor
	var hips := actor.find_child("CatLowerBody", true, false) as MeshInstance3D
	var rig := hips.get_node(hips.skeleton) as Skeleton3D
	var end := rig.find_bone("Tail5")
	rig.skeleton_updated.connect(_sample_tip.bind(rig, end))
	for frame in 120:
		await physics_frame
	var rest := tip
	var root_bone := rig.find_bone("Tail1")
	if absf(rig.get_bone_global_rest(root_bone).origin.x) > 0.001 or absf(rest.x) > 0.035:
		push_error("Resting cat tail must lie on the rear centreline")
		quit(1)
		return
	actor.set_facing_yaw(0.9)
	var sideways := 0.0
	for frame in 24:
		await physics_frame
		sideways = maxf(sideways, absf(tip.x - rest.x))
	actor.request_jump()
	await physics_frame
	actor.request_lunge()
	var dive_offset := 0.0
	for frame in 40:
		await physics_frame
		if actor.action_state == CharacterActor.ActionState.DIVING:
			dive_offset = maxf(dive_offset, tip.distance_to(rest))
	for frame in 240:
		await physics_frame
	var settled := tip.distance_to(rest)
	print("Tail local displacement in metres: turn=%.3f dive=%.3f settled=%.3f" % [sideways, dive_offset, settled])
	if sideways < 0.035 or dive_offset < 0.07 or settled > 0.045:
		push_error("Cat tail must lag during a turn and dive, then settle at rest")
		quit(1)
		return
	print("CAT TAIL PHYSICS PASSED")
	quit(0)
