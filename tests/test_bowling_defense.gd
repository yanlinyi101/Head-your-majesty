extends SceneTree

const BowlingScene := preload("res://scenes/RoyalBowling.tscn")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# Replay one midfield roll and change only the moment the defender presses W.
	var early: Dictionary = await _defend(30)
	var late: Dictionary = await _defend(45)
	var game := current_scene
	game.queue_free()
	await game.tree_exited
	for frame in 20:
		await process_frame
		OS.delay_msec(12)
	print("EARLY ", early, "  LATE ", late)
	var saved: bool = early.contact_frame >= 0 and early.points == 0
	var near_miss: bool = late.contact_frame == -1 and late.points >= 1 and late.closest_centers_m < 1.5
	if not saved or not near_miss:
		push_error("The same roll should be saved early and narrowly score with a 0.25 s later start")
		quit(1)
		return
	print("BOWLING DEFENSE PASSED: keyboard lateral interception and narrow miss")
	quit()

func _defend(start_frame: int) -> Dictionary:
	change_scene_to_packed(BowlingScene)
	await scene_changed
	var game := current_scene
	var field: RoyalBowling = game.get_node("RoyalBowling")
	var center := field.LANE_ORIGIN
	var defender: CharacterActor = game.player
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
		brain.actor.reset_from_out_of_bounds(center + Vector3(8 + brain.get_index() * 0.5, 1.1, -6))
	defender.reset_from_out_of_bounds(center + Vector3(-18, 1.06, 5.5))
	game.get_node("PlayerController")._yaw = 0.0
	for frame in 60:
		await physics_frame
	var ball: AnimalHead = field.get_heads()[1]
	var radius: float = ball.get_node("CollisionShape3D").shape.radius
	ball.global_position = center + Vector3.UP * (radius + 0.006)
	ball.linear_velocity = Vector3.LEFT * 12.0
	ball.angular_velocity = Vector3.UP.cross(ball.linear_velocity) / radius
	ball.sleeping = false
	var contact_frame := -1
	var closest_centers := INF
	for frame in 230:
		if frame == start_frame:
			Input.action_press("move_forward")
		if defender.global_position.z <= center.z:
			Input.action_release("move_forward")
		await physics_frame
		var offset := ball.global_position - defender.global_position
		closest_centers = minf(closest_centers, Vector2(offset.x, offset.z).length())
		if contact_frame == -1:
			for body in ball.get_colliding_bodies():
				if body == defender or defender.is_ancestor_of(body):
					contact_frame = frame
					break
	Input.action_release("move_forward")
	return {"start_frame": start_frame, "contact_frame": contact_frame, "closest_centers_m": closest_centers,
		"points": game.match_controller.team_scores.teal}
