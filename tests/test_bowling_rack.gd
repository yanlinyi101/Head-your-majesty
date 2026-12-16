extends SceneTree

const BowlingScene := preload("res://scenes/RoyalBowling.tscn")
var directly_hit := {}
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_packed(BowlingScene)
	await scene_changed
	var game := current_scene
	var field: RoyalBowling = game.get_node("RoyalBowling")
	var pins := field.get_pins()
	_check(pins.size() == 20, "Two ten-pin racks")
	var tip: RigidBody3D
	for team in ["coral", "teal"]:
		for row in 4:
			for slot in row + 1:
				var depth: float = row * field.RACK_PIN_SPACING * sqrt(0.75)
				var x: float = (field.PIN_X + depth) * (-1 if team == "coral" else 1)
				var z: float = (slot - row * 0.5) * field.RACK_PIN_SPACING
				var expected := field.LANE_ORIGIN + Vector3(x, 0.92, z)
				var found := false
				for pin in pins:
					if pin.get_meta("team_id") == team and pin.global_position.distance_to(expected) < 0.001:
						found = true
						if team == "teal" and row == 0:
							tip = pin
				_check(found, "Missing %s pin on row %d at slot %d" % [team, row + 1, slot + 1])
	if tip == null:
		push_error("Missing teal front pin")
		quit(1)
		return
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	for frame in 60:
		await physics_frame
	var tip_home: Transform3D = tip.get_meta("standing_pose")
	var balls := field.get_heads()
	for ball in balls:
		ball.body_entered.connect(_record_contact)
	var last_score := -1
	var reset_frame := -1
	var peak_down := 0
	var previous_points := 0
	var previous_down := 0
	var player: CharacterActor = game.player
	for frame in 340:
		if frame == 0 or frame == 83:
			var right := frame == 0
			var ball := balls[0 if right else 2]
			var radius: float = ball.get_node("CollisionShape3D").shape.radius
			var direction := 1.0 if right else -1.0
			ball.global_position = field.LANE_ORIGIN + Vector3(direction * (field.PIN_X - 3.0), radius + 0.008, 0.15 * direction)
			ball.linear_velocity = Vector3.RIGHT * direction * 11.9
			ball.angular_velocity = Vector3.UP.cross(ball.linear_velocity) / radius
			ball.sleeping = false
		if frame == 190:
			# Stand over one fallen pin until the whole rack has returned.
			player.reset_from_out_of_bounds(tip_home.origin + Vector3.UP * 0.2)
		if frame == 300:
			player.reset_from_out_of_bounds(tip_home.origin + Vector3(0, 0.2, -5))
		await physics_frame
		var totals: Dictionary = game.match_controller.team_scores
		var points := int(totals.coral + totals.teal)
		var down := 0
		for pin in pins:
			down += int(pin.get_meta("knocked"))
		if points > previous_points:
			last_score = frame
		if down < previous_down and reset_frame == -1:
			reset_frame = frame
			_check(down == 0 and absi(frame - last_score - 120) <= 1, "Both racks reset two seconds after the last point")
			_check(tip.global_transform.is_equal_approx(tip_home) and tip.collision_layer == 0, "Occupied pin returns visually without trapping its occupant")
		peak_down = maxi(peak_down, down)
		previous_points = points
		previous_down = down
	_check(reset_frame >= 0 and last_score < reset_frame and previous_down == 0, "No points from re-racking")
	_check(tip.collision_layer != 0, "Occupied pin rearms after the player leaves")
	_check(peak_down == previous_points and peak_down > directly_hit.size(), "Physical pin-to-pin hits score exactly once")
	_check(game.match_controller.team_scores.coral > 0 and game.match_controller.team_scores.teal > 0, "Both ends contributed to the shared timer")
	print("TEN-PIN REPLAY points=", game.match_controller.team_scores, " ball-contacted pins=", directly_hit.size(), " peak knocked=", peak_down,
		" last point frame=", last_score, " reset frame=", reset_frame, " elapsed ticks=", reset_frame - last_score)
	game.queue_free()
	await game.tree_exited
	for frame in 20:
		await process_frame
		OS.delay_msec(12)
	for reason in failures:
		push_error(reason)
	if failures.is_empty():
		print("TEN-PIN RACK PASSED: mirrored equilateral geometry, chain scores, shared deadline, occupied spot and rearm")
	quit(0 if failures.is_empty() else 1)

func _record_contact(body: Node) -> void:
	if body.has_meta("standing_pose"):
		directly_hit[body.get_instance_id()] = true

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
