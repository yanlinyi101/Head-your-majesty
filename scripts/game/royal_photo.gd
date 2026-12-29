extends Node3D

const SETUP_SECONDS := 7.0
const REVIEW_SECONDS := 1.65
const FRAME_HALF_SIZE := Vector2(3.1, 2.25)
const LINE_HALF_WIDTH := Vector2(0.07, 0.07)
const HINT_MARGIN := 1.5
const PhotoZone := preload("res://scripts/game/photo_zone.gd")
const TV := preload("res://scripts/ui/tv_graphics.gd")
const ScoreStrip := preload("res://scripts/ui/tv_score_strip.gd")
const STATION_POSITIONS := [Vector3(-3.3, 0.25, 32), Vector3(0, 0.25, 29.8),
	Vector3(3.3, 0.25, 31.7), Vector3(-0.72, 0.25, 34.3)]
const SUPPLIES := [Vector3(-4.1, 1.2, 30.6), Vector3(4.1, 1.2, 30.6),
	Vector3(-4.1, 1.2, 34.1), Vector3(4.1, 1.2, 34.1),
	Vector3(-4.1, 1.2, 32.35), Vector3(4.1, 1.2, 32.35)]
@onready var game := get_parent()
@onready var rules: MatchController = $"../MatchController"
@onready var spawner := $"../AnimalHeadSpawner"
@onready var capture_viewport: SubViewport = $PhotoCapture
@onready var meter := $PartMeter
@onready var review: PanelContainer = $PhotoOverlay/Review
var station_index := 0
var _countdown := SETUP_SECONDS
var _review_remaining := 0.0
var _supply_index := 0
var _photo_count := 0
var _last_tally := ""
var _shutter_pending := false

func _ready() -> void:
	# Capture after the pose scripts and before the renderer flushes this frame.
	process_priority = 100
	set_process(false)
	capture_viewport.world_3d = get_viewport().find_world_3d()
	if DisplayServer.get_name() != "headless":
		meter.configure(capture_viewport)
		$PhotoOverlay/Review/Print/Photo.texture = capture_viewport.get_texture()
	_move_frame_to_station()
	for i in game.team_size * 2:
		_supply(SUPPLIES[i])
	rules.match_finished.connect(_on_finished)
	game.ready.connect(_bind_review_layout, CONNECT_ONE_SHOT)

func _bind_review_layout() -> void:
	game.local_players.members_changed.connect(_fit_review)
	get_viewport().size_changed.connect(_fit_review)
	_fit_review()

func _fit_review() -> void:
	var bounds := get_viewport().get_visible_rect().size
	if game.local_players.members.size() == 1:
		review.scale = Vector2.ONE
		review.position = Vector2(bounds.x - review.size.x - 24, (bounds.y - review.size.y) / 2)
		return
	# Keep the print on the central seam, below both top-row threat cards.
	var factor := TV.scale_for(bounds)
	review.scale = Vector2.ONE * 0.68 * factor
	review.position = Vector2((bounds.x - review.size.x * review.scale.x) / 2, (ScoreStrip.HEIGHT + 78) * factor).round()

func _physics_process(delta: float) -> void:
	if _shutter_pending:
		return
	if _review_remaining > 0.0:
		_review_remaining = maxf(0.0, _review_remaining - delta)
		if _review_remaining == 0.0:
			review.hide()
			station_index = (station_index + 1) % STATION_POSITIONS.size()
			_move_frame_to_station()
			_countdown = SETUP_SECONDS
			if spawner.count_animal_heads() < spawner.MAX_HEADS and spawner.nearest_loose_head(_station_position()) == null:
				_supply(SUPPLIES[_supply_index % (game.team_size * 2)])
		return
	var previous := ceili(_countdown)
	_countdown = maxf(0.0, _countdown - delta)
	var seconds := ceili(_countdown)
	if seconds != previous and seconds in [3, 2, 1]:
		$Countdown.pitch_scale = 1.0 + 0.14 * (3 - seconds)
		$Countdown.play()
	if seconds == 0:
		_take_photo()

func _supply(location: Vector3) -> void:
	spawner.spawn_at(CharacterLoadout.SPECIES[_supply_index % CharacterLoadout.SPECIES.size()], location)
	_supply_index += 1

func _station_position() -> Vector3:
	return STATION_POSITIONS[station_index]

func _move_frame_to_station() -> void:
	var mark := _station_position()
	$Frame.position = mark
	$RoyalCamera.position = mark + Vector3(0, 0, 5.7)
	var camera: Camera3D = $PhotoCapture/Camera3D
	camera.global_position = mark + Vector3(0, 4.3, 5.4)
	camera.look_at(mark + Vector3.UP * 1.05)

func _take_photo() -> void:
	if _shutter_pending or _review_remaining > 0.0 or rules._finished:
		return
	if DisplayServer.get_name() == "headless":
		# The dummy renderer cannot expose a photograph.
		_last_tally = "图形模式可拍摄计分"
		_review_remaining = REVIEW_SECONDS
		return
	_shutter_pending = true
	set_process(true)

func _process(_delta: float) -> void:
	set_process(false)
	if not _shutter_pending:
		return
	# Visual rigs have finished posing for this draw. Both viewports expose
	# this frame, regardless of how many physics ticks precede the next one.
	var participants: Array[String] = []
	var subjects: Array[Dictionary] = []
	var hints := {}
	var mark := _station_position()
	for actor: CharacterActor in game.actors:
		var offset := actor.global_position - mark
		var nearby := not actor.is_bot and absf(offset.x) <= FRAME_HALF_SIZE.x + HINT_MARGIN and absf(offset.z) <= FRAME_HALF_SIZE.y + HINT_MARGIN
		if actor.is_carrier or actor.get_node("Loadout").get_part("head") == "":
			if nearby:
				hints[actor] = "先戴头"
			continue
		var parts: Dictionary = actor.get_node("CatVisual").get_photo_parts()
		var in_zone := PhotoZone.overlaps(parts, mark, FRAME_HALF_SIZE + LINE_HALF_WIDTH)
		if in_zone:
			participants.append(actor.participant_id)
			subjects.append(parts)
		if nearby:
			hints[actor] = "让头入镜" if in_zone else "压住黄框"
	capture_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not subjects.is_empty():
		meter.expose(capture_viewport.get_camera_3d(), subjects)
	RenderingServer.frame_post_draw.connect(_develop_photo.bind(participants, hints), CONNECT_ONE_SHOT)
	$Shutter.play()

func _develop_photo(participants: Array[String], hints: Dictionary) -> void:
	if not _shutter_pending or not is_inside_tree():
		return
	var tally := {"coral": 0, "teal": 0}
	var contributions := {"coral": {}, "teal": {}}
	if not participants.is_empty():
		var points: PackedInt32Array = meter.read_points(participants.size())
		for i in participants.size():
			var id := participants[i]
			var team: String = rules.participant_teams[id]
			contributions[team][id] = points[i]
			tally[team] += points[i]
	for team: String in tally:
		rules.award_objective_points(team, tally[team], contributions[team])
	for actor: CharacterActor in hints:
		if contributions[actor.team_id].get(actor.participant_id, 0) == 0:
			if game.local_players.members.size() == 1:
				game.hud.set_context_feedback(hints[actor])
			else:
				game._set_member_feedback(actor, hints[actor])
	_shutter_pending = false
	_photo_count += 1
	_last_tally = "珊瑚 +%d　 青绿 +%d" % [tally.coral, tally.teal]
	$PhotoOverlay/Review/Print/Caption.text = "合照 %02d　　 %s" % [_photo_count, _last_tally]
	_review_remaining = REVIEW_SECONDS
	review.show()
	$PhotoOverlay/Flash.color.a = 0.48
	create_tween().tween_property($PhotoOverlay/Flash, "color:a", 0.0, 0.16)

func get_status_text() -> String:
	if _review_remaining > 0.0:
		return "本张得分　%s" % _last_tally
	var seconds := ceili(_countdown)
	return "机位 %d　·　%s" % [station_index + 1, "快门倒数 %d" % seconds if seconds <= 3 else "压黄框 · 头入镜 +5 · 每肢 +1"]

func process_bot(brain, _delta: float) -> void:
	var actor: CharacterActor = brain.actor
	if not actor.can_act():
		return
	if actor.get_node("Loadout").get_part("head") == "":
		brain._try_nearby_animal_head()
		if actor.get_node("Loadout").get_part("head") == "":
			var head: AnimalHead = spawner.nearest_loose_head(actor.global_position)
			if head != null:
				brain._move_toward(head.global_position)
			else:
				actor.set_move_direction(Vector3.ZERO)
			return
	# On alternate shots one teammate contests a currently occupied spot.
	if _photo_count % 2 == 1 and _countdown < 1.65 and _countdown > 1.25 and actor.participant_id in ["ally_1", "bot_1"]:
		for other: CharacterActor in game.actors:
			var offset := other.global_position - _station_position()
			var near_mark := absf(offset.x) <= FRAME_HALF_SIZE.x and absf(offset.z) <= FRAME_HALF_SIZE.y
			if near_mark and other.team_id != actor.team_id and other.get_node("Loadout").get_part("head") != "" \
					and actor.global_position.distance_to(other.global_position) < 3.15:
				var direction := (other.global_position - actor.global_position).slide(Vector3.UP).normalized()
				actor.set_facing_yaw(atan2(-direction.x, -direction.z))
				actor.set_move_direction(direction)
				actor.request_lunge()
				return
	var slot := Vector3(-1.25, 0, 0.65) if actor.team_id == "coral" else Vector3(0.15, 0, -0.8)
	if actor.participant_id == "bot_2":
		slot = Vector3(1.65, 0, 0.65)
	elif actor.participant_id in ["ally_2", "bot_3"]:
		slot = Vector3(-2.0 if actor.team_id == "coral" else 2.0, 0, -1.2)
	var destination := _station_position() + slot
	if (destination - actor.global_position).slide(Vector3.UP).length_squared() < 0.32:
		actor.set_move_direction(Vector3.ZERO)
		actor.set_facing_yaw(PI)
	else:
		brain._move_toward(destination)

func _on_finished(_result: Dictionary) -> void:
	_shutter_pending = false
	meter.clear_exposure()
	set_physics_process(false)
	review.hide()
	$PhotoOverlay/Flash.hide()
	$Countdown.stop()
	$Shutter.stop()
