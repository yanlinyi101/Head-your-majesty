extends SceneTree

const PhotoScene := preload("res://scenes/RoyalPhoto.tscn")

var failures: Array[String] = []
var photo: Node
var objective: Node
var rules: MatchController
var actors: Array[CharacterActor] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("ROYAL PHOTO REGRESSION REQUIRES A GRAPHICAL GODOT DRIVER; rerun without --headless.")
		quit(1)
		return
	await _check_three_per_team()
	photo = PhotoScene.instantiate()
	root.add_child(photo)
	for _i in 20:
		await process_frame
	objective = photo.get_node("RoundObjective")
	rules = photo.get_node("MatchController") as MatchController
	rules.set_process(false)
	photo.get_node("PlayerController").set_physics_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for path in ["Player", "ally_1", "Bot", "bot_2"]:
		actors.append(photo.get_node(path) as CharacterActor)
		actors[-1].set_physics_process(false)

	_check(rules.match_mode == "photo", "Photo scene must use photo match mode.")
	_check(not photo.get_node("KingHead").visible, "KingHead must be hidden in photo mode.")
	_check(photo.get_node("RuneSpawner").process_mode == Node.PROCESS_MODE_DISABLED, "Runes must be disabled in photo mode.")
	_check(objective.has_method("_take_photo"), "Photo objective must expose its real shutter.")
	_check_stations()

	var station := _empty_station()
	_set_worn(actors[0], station)
	await _shot("full frame (head + four limbs = 9)", {"coral": 9, "teal": 0})
	var meter_marks := _meter_boxes()
	if meter_marks.size() != 5:
		push_error("The reference print must contain all five scoring parts.")
		quit(1)
		return

	station = _empty_station()
	_set_headless(actors[0], station + Vector3(-1.0, 0.0, 0.0))
	await _shot("no head", {"coral": 0, "teal": 0}, true, "先戴头")

	station = _empty_station()
	_set_worn(actors[0], station)
	var head_blocker := _add_meter_plate(meter_marks[0].grow(2), "HeadOccluder")
	await _shot("fully hidden worn head", {"coral": 0, "teal": 0}, true, "让头入镜")
	var remaining := _meter_boxes()
	_check(not remaining.has(0) and remaining.has(1) and remaining.has(2), "Both arms must still be visible behind the head blocker.")
	head_blocker.queue_free()
	await process_frame

	station = _empty_station()
	_set_worn(actors[0], station)
	var limb_blocker := _add_meter_plate(meter_marks[4].grow(2), "LimbOccluder")
	await _shot("fully occluded leg", {"coral": 8, "teal": 0})
	limb_blocker.queue_free()
	await process_frame

	station = _empty_station()
	_set_worn(actors[0], station)
	var half_leg: Rect2i = meter_marks[4]
	half_leg.size.y = floori(half_leg.size.y * 0.5)
	limb_blocker = _add_meter_plate(half_leg, "HalfLegOccluder")
	await _shot("partly visible leg", {"coral": 9, "teal": 0})
	limb_blocker.queue_free()
	await process_frame

	station = _empty_station()
	_set_worn(actors[0], station)
	var legs: Rect2i = meter_marks[3].merge(meter_marks[4])
	limb_blocker = _add_meter_plate(legs.grow(2), "BothLegs")
	await _shot("head and two arms", {"coral": 7, "teal": 0})
	limb_blocker.queue_free()
	await process_frame

	station = _empty_station()
	_set_worn(actors[0], station)
	var limbs: Rect2i = legs.merge(meter_marks[1]).merge(meter_marks[2])
	limb_blocker = _add_meter_plate(limbs.grow(2), "AllFourLimbs")
	await _shot("head alone", {"coral": 5, "teal": 0})
	limb_blocker.queue_free()
	await process_frame

	station = _empty_station()
	_set_worn(actors[0], station)
	objective.capture_viewport.get_camera_3d().rotate_object_local(Vector3.RIGHT, -0.46)
	await _shot("head above photo edge", {"coral": 0, "teal": 0}, true, "让头入镜")
	remaining = _meter_boxes()
	_check(not remaining.has(0) and remaining.has(3) and remaining.has(4), "The lowered camera should photograph both legs but miss the head.")

	station = _empty_station()
	_set_worn(actors[0], station + Vector3(-1.55, 0.0, 0.0))
	_set_worn(actors[1], station + Vector3(0.0, 0.0, 0.0))
	_set_worn(actors[2], station + Vector3(1.55, 0.0, 0.0))
	_set_worn(actors[3], station + Vector3(8.0, 0.0, 8.0))
	await _shot("team tally", {"coral": 18, "teal": 9})
	_check(rules.scores.ally_1 == 9 and rules.scores.bot_1 == 9 and rules.scores.bot_2 == 0, "Only the photographed players should receive their visible part values.")

	station = _empty_station()
	_set_worn(actors[0], station + Vector3(4.2, 0.0, 0.0))
	_set_worn(actors[1], station + Vector3(-4.2, 0.0, 0.0))
	_set_worn(actors[2], station + Vector3(0.0, 0.0, 3.8))
	_set_worn(actors[3], station + Vector3(0.0, 0.0, -3.8))
	await _shot("full XZ outside", {"coral": 0, "teal": 0}, true, "压住黄框")

	station = _empty_station()
	_set_worn(actors[0], station + Vector3(-1.2, 0.55, 1.5))
	_set_worn(actors[2], station + Vector3(1.2, 0.72, -1.5))
	await _shot("airborne overlapping", {"coral": 9, "teal": 9})

	station = _empty_station()
	_set_worn(actors[0], station + Vector3(0.0, 1.55, -3.8))
	var air_rig: PhysicalRig = actors[0].get_node("PhysicalRig")
	var air_leg: RigidBody3D = air_rig.get_node("LeftLeg")
	air_leg.global_position = station + Vector3(-0.7, 1.2, -2.48)
	await _shot("air-foot-line", {"coral": 9, "teal": 0})

	station = _empty_station()
	_set_worn(actors[1], station + Vector3(-0.8, 0.0, 0.0))
	var palm: Vector3 = actors[1].get_node("PhysicalRig").get_hand_position("left")
	await process_frame
	var held_head: AnimalHead = photo.get_node("AnimalHeadSpawner").spawn_at("eagle", palm - actors[1].global_basis.z * 0.16)
	held_head.force_update_transform()
	var grabber := actors[1].get_node("PhysicalRig/LeftHandGrabber") as HandGrabber
	_check(grabber.grab(held_head), "Extra-head case could not establish a real held head.")
	_check(grabber.held_body == held_head, "Extra-head case lost the held head before exposure.")
	# The held head is physically in front of one limb in this pose; the meter
	# therefore proves one subject (head + three visible limbs = 8), not a duplicate.
	await _shot("extra held head", {"coral": 8, "teal": 0}, false)
	_check(rules.scores.ally_1 == 17, "The subject retains credit when earlier actors are outside the frame.")

	var before_count: int = objective._photo_count
	var before_score: int = int(rules.team_scores.get("coral", 0))
	objective._take_photo()
	await process_frame
	_check(objective._photo_count == before_count, "Repeated shutter during frozen review must not create another photo.")
	_check(int(rules.team_scores.get("coral", 0)) == before_score, "Repeated shutter during frozen review must not change score.")
	var old_station: int = objective.station_index
	for _i in 180:
		await physics_frame
		if objective.station_index != old_station:
			break
	_check(objective.station_index != old_station, "Review must advance to the next photo station after the frozen frame.")
	_check(objective._photo_count == before_count, "Advancing station must not replay the frozen photo.")

	for i in range(1, 4):
		if not photo.local_players.join_device(i, actors[i]):
			push_error("P%d could not join the photo test. Keep the game window focused." % (i + 1))
			quit(1)
			return
	station = _empty_station()
	_set_worn(actors[0], station)
	_set_headless(actors[1], station + Vector3(-1.8, 0, 0))
	_set_worn(actors[2], station + Vector3(4.2, 0, 0))
	await _shot("split feedback", {"coral": 9, "teal": 0}, false)
	await process_frame
	var seats: Array = photo.local_players.members
	_check(seats[1].label.visible and seats[1].label.text.contains("先戴头"), "Only P2 needs to wear a head")
	_check(seats[2].label.visible and seats[2].label.text.contains("压住黄框"), "Only P3 needs to step onto the frame")
	_check(not seats[0].label.visible and not seats[3].label.visible, "Scoring P1 and distant P4 must not see correction hints")
	await _wait_for_review_end()
	_check(not seats[1].label.visible and not seats[2].label.visible, "Hints must expire before the next station")

	if failures.is_empty():
		print("ROYAL PHOTO GRAPHICAL REGRESSION PASSED")
	else:
		for failure in failures:
			push_error(failure)
	photo.queue_free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	quit(0 if failures.is_empty() else 1)

func _check_three_per_team() -> void:
	set_meta(preload("res://scripts/game/playtest_flow.gd").HANDOFF, {"team_size": 3, "seats": [], "winners": {}})
	photo = PhotoScene.instantiate()
	root.add_child(photo)
	objective = photo.get_node("RoundObjective")
	rules = photo.get_node("MatchController")
	_check(photo.actors.size() == 6 and objective.spawner.count_animal_heads() == 6, "3v3 needs six participants and six starting heads.")
	for brain in get_nodes_in_group("bot_brains"):
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for head in get_nodes_in_group("animal_heads"):
		head.free()
	for i in photo.actors.size():
		var actor: CharacterActor = photo.actors[i]
		actor.set_physics_process(false)
		# Raise the back row so the front heads do not hide any feet.
		var offset := Vector3((i % 3 - 1) * 2.0, 1.0 if i < 3 else 0.0, -1.7 if i < 3 else 1.7)
		_set_worn(actor, objective._station_position() + offset)
	await _shot("3v3 all six in frame", {"coral": 27, "teal": 27}, false)
	photo.queue_free()
	await process_frame

func _check_stations() -> void:
	var frame: MeshInstance3D = objective.get_node("Frame")
	var bounds := frame.get_aabb()
	var half_size := Vector2(bounds.size.x, bounds.size.z) * 0.5
	_check(half_size.is_equal_approx(objective.FRAME_HALF_SIZE + objective.LINE_HALF_WIDTH), "The carpet's outside edge must match the scoring zone.")
	var steps: CollisionShape3D = photo.get_node("Arena/RevolutionSquareArt/EaglePlatformB/WalkableStairs")
	var stairs := steps.global_transform * steps.shape.get_debug_mesh().get_aabb()
	for mark: Vector3 in objective.STATION_POSITIONS:
		_check(not stairs.intersects(AABB(bounds.position + mark, bounds.size)), "The yellow frame at %s runs under the stairs." % mark)

func _shot(label: String, expected: Dictionary, wait_review: bool = true, hint := "") -> void:
	var previous_count: int = objective._photo_count
	var previous_scores := rules.team_scores.duplicate()
	var previous_personal := rules.scores.duplicate()
	# Loadout changes and reset poses are rendered before the real shutter.
	await process_frame
	await process_frame
	objective._take_photo()
	# Check playback before the GPU readback can outlast the short shutter sound.
	await RenderingServer.frame_pre_draw
	_check(objective.get_node("Shutter").playing, "%s: The exposure must play the shutter" % label)
	for _i in 12:
		await process_frame
		if objective._photo_count > previous_count:
			break
	_check(objective._photo_count == previous_count + 1, "%s: real rendered shutter did not complete" % label)
	if not hint.is_empty():
		_check(photo.hud.prompt_label.is_visible_in_tree() and photo.hud.prompt_label.text.contains(hint), "%s: missing personal hint %s" % [label, hint])
	else:
		for correction in ["先戴头", "压住黄框", "让头入镜"]:
			_check(not photo.hud.prompt_label.text.contains(correction), "%s: unexpected personal hint %s" % [label, correction])
	for team in ["coral", "teal"]:
		var delta: int = int(rules.team_scores.get(team, 0)) - previous_scores[team]
		_check(delta == int(expected.get(team, 0)), "%s: %s delta=%d expected=%d" % [label, team, delta, int(expected.get(team, 0))])
		var credited := 0
		for id in rules.scores:
			if rules.participant_teams[id] == team:
				credited += rules.scores[id] - previous_personal[id]
		_check(credited == delta, "%s: each team's print must equal its subjects' contributions" % label)
	print("ROYAL PHOTO ", label, "  ", objective._last_tally)
	if wait_review:
		await _wait_for_review_end()

func _wait_for_review_end() -> void:
	for _i in 180:
		await physics_frame
		if not objective.get_node("PhotoOverlay/Review").visible and objective._review_remaining <= 0.0:
			return
	failures.append("Photo review did not finish before the next controlled case.")

func _empty_station() -> Vector3:
	var station: Vector3 = objective._station_position()
	for i in actors.size():
		_set_headless(actors[i], station + Vector3(8 + i * 2, 0, 8))
	return station

func _set_worn(actor: CharacterActor, position: Vector3) -> void:
	actor.set_facing_yaw(PI)
	actor.reset_from_out_of_bounds(position + Vector3.UP * 1.05)
	var loadout: CharacterLoadout = actor.get_node("Loadout")
	loadout.set_part("head", "cat")
	loadout.equip_limb_pair("fore", "")
	loadout.equip_limb_pair("hind", "")
	actor.velocity = Vector3.ZERO
	(actor.get_node("PhysicalRig") as PhysicalRig).freeze_limb_bodies()

func _set_headless(actor: CharacterActor, position: Vector3) -> void:
	actor.set_facing_yaw(PI)
	actor.reset_from_out_of_bounds(position + Vector3.UP * 1.05)
	actor.get_node("Loadout").set_part("head", "")
	actor.velocity = Vector3.ZERO
	(actor.get_node("PhysicalRig") as PhysicalRig).freeze_limb_bodies()

func _add_meter_plate(bounds: Rect2i, label: String) -> MeshInstance3D:
	var camera: Camera3D = objective.get_node("PhotoCapture/Camera3D")
	var a := camera.project_position(Vector2(bounds.position), 1.0)
	var b := camera.project_position(Vector2(bounds.end), 1.0)
	var quad := QuadMesh.new()
	var local := camera.global_basis.inverse() * (b - a)
	quad.size = Vector2(absf(local.x), absf(local.y))
	var plate := MeshInstance3D.new()
	plate.name = label
	plate.mesh = quad
	photo.add_child(plate)
	plate.global_transform = Transform3D(camera.global_basis, (a + b) * 0.5)
	return plate

func _meter_boxes() -> Dictionary:
	var image: Image = objective.get_node("PartMeter").get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var boxes: Dictionary = {}
	var width := image.get_width()
	var data := image.get_data().to_int32_array()
	for index in data.size():
		var value: int = data[index]
		if (value & 0xffff00) != 0xff0000:
			continue
		var slot := roundi(float((value & 255) - objective.meter.FIRST_INK) / objective.meter.INK_STEP)
		var point := Vector2i(index % width, index / width)
		var rect := Rect2i(point, Vector2i.ONE)
		boxes[slot] = boxes[slot].merge(rect) if boxes.has(slot) else rect
	return boxes

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
