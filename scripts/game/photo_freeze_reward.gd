class_name PhotoFreezeReward
extends Node

const DURATION_SECONDS := 1.0
const NODE_NAME := "PhotoFreezeReward"

var _remaining := DURATION_SECONDS
var _states: Array[Dictionary] = []
var _game: Node

static func start(game: Node, caster: CharacterActor) -> bool:
	if not is_instance_valid(game) or not is_instance_valid(caster):
		return false
	if game.get_node_or_null(NODE_NAME) != null:
		return false
	var actors_variant: Variant = game.get("actors")
	if not actors_variant is Array or not actors_variant.has(caster):
		return false
	var reward := new()
	reward.name = NODE_NAME
	game.add_child(reward)
	reward._begin(game, caster, actors_variant as Array)
	return true

func _ready() -> void:
	# Keep the reward on the normal pausable clock. A menu pause must pause the
	# one-second window as well as the match, without using SceneTree.paused.
	process_mode = Node.PROCESS_MODE_INHERIT

func _begin(game: Node, caster: CharacterActor, actors: Array) -> void:
	_game = game
	for candidate in actors:
		var actor := candidate as CharacterActor
		if actor == null or actor == caster or not is_instance_valid(actor):
			continue
		# A disabled actor is normally disabled by match end. Never revive it.
		if actor.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		_freeze_actor(game, actor)

func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining > 0.0:
		return
	_restore_all()
	queue_free()

func _freeze_actor(game: Node, actor: CharacterActor) -> void:
	var state: Dictionary = {
		"actor": actor,
		"root_physics": actor.is_physics_processing(),
		"velocity": actor.velocity,
		"rig": actor.get_node_or_null("PhysicalRig"),
		"rig_physics": false,
		"bodies": [],
		"brains": [],
		"grabbers": [],
	}
	var rig := state["rig"] as Node
	if rig != null:
		state["rig_physics"] = rig.is_physics_processing()
		rig.set_physics_process(false)
		for body in _rig_bodies(rig):
			state["bodies"].append({
				"body": body,
				"freeze": body.freeze,
				"sleeping": body.sleeping,
				"linear_velocity": body.linear_velocity,
				"angular_velocity": body.angular_velocity,
			})
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			body.freeze = true
			body.sleeping = true
	for node in game.get_tree().get_nodes_in_group("bot_brains"):
		if node.get("actor") != actor:
			continue
		state["brains"].append({"node": node, "mode": node.process_mode})
		node.process_mode = Node.PROCESS_MODE_DISABLED
	for node in game.get_tree().get_nodes_in_group("hand_grabbers"):
		var owner := node.get_parent().get_parent() if node.get_parent() != null else null
		if owner != actor:
			continue
		state["grabbers"].append({"node": node, "mode": node.process_mode})
		node.process_mode = Node.PROCESS_MODE_DISABLED
	actor.set_meta("photo_frozen", true)
	actor.velocity = Vector3.ZERO
	actor.desired_direction = Vector3.ZERO
	actor.wants_jump = false
	actor.wants_lunge = false
	actor.set_physics_process(false)
	_states.append(state)

func _restore_all() -> void:
	var match_finished := false
	if is_instance_valid(_game):
		var controller := _game.get_node_or_null("MatchController")
		match_finished = controller != null and bool(controller.get("_finished"))
	for state in _states:
		var actor := state["actor"] as CharacterActor
		if not is_instance_valid(actor):
			continue
		actor.remove_meta("photo_frozen")
		# Match-end cleanup intentionally disables actors, rigs, and input. Do not
		# revive any of that state if the match finished during the freeze window.
		if match_finished:
			continue
		# Contacts from the caster can impart new momentum while locomotion is stopped.
		if not actor.is_bowling_roll_active():
			actor.velocity += Vector3(state["velocity"])
		for body_state in state["bodies"]:
			var body := body_state["body"] as RigidBody3D
			if not is_instance_valid(body):
				continue
			body.freeze = body_state["freeze"]
			body.sleeping = body_state["sleeping"]
			body.linear_velocity = body_state["linear_velocity"]
			body.angular_velocity = body_state["angular_velocity"]
		var rig := state["rig"] as Node
		if rig != null and state["rig_physics"]:
			rig.set_physics_process(true)
		if state["root_physics"]:
			actor.set_physics_process(true)
		for saved in state["brains"]:
			var node := saved["node"] as Node
			if is_instance_valid(node):
				node.process_mode = saved["mode"]
		for saved in state["grabbers"]:
			var node := saved["node"] as Node
			if is_instance_valid(node):
				node.process_mode = saved["mode"]

func _rig_bodies(rig: Node) -> Array[RigidBody3D]:
	var bodies: Array[RigidBody3D] = []
	if rig.has_method("get_upper_body"):
		var upper := rig.get_upper_body() as RigidBody3D
		if upper != null:
			bodies.append(upper)
	for limb_name in ["LeftArm", "RightArm", "LeftLeg", "RightLeg"]:
		var limb := rig.get_node_or_null(limb_name) as RigidBody3D
		if limb != null:
			bodies.append(limb)
	return bodies
