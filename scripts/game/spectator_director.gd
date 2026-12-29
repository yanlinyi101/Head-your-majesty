class_name SpectatorDirector
extends Node3D

signal reaction_started(kind: String)

const MatchController := preload("res://scripts/game/match_controller.gd")
const EVENT_COOLDOWN_SECONDS := 0.8
const FINISH_DURATION_SECONDS := 1.25
const REVERSAL_DURATION_SECONDS := 0.9
const DROP_DURATION_SECONDS := 0.5
const FIRST_CROWN_DURATION_SECONDS := 0.55
const MATCH_POINT_FRACTION := 0.8
const MATCH_POINT_REMAINING_SECONDS := 15.0
const MATCH_POINT_MAX_GAP := 5

const EVENT_PRIORITY := {
	"first_crown": 50,
	"drop": 60,
	"reversal": 70,
	"finish": 100
}

var _main_game: Node = null
var _head_system: Node = null
var _match_controller: Node = null
var _pivots: Array[Node3D] = []
var _base_positions: Array[Vector3] = []
var _base_rotations: Array[Vector3] = []
var _base_scales: Array[Vector3] = []
var _pending_event_name := ""
var _pending_event_payload: Dictionary = {}
var _reaction_kind := ""
var _reaction_elapsed := 0.0
var _reaction_duration := 0.0
var _reaction_cooldown := 0.0
var _finished_once := false
var _first_crown_seen := false
var _strict_leader := ""
var _contest_active := false
var _match_point_active := false
var _last_event_kind := ""
var _continuous_lean := 0.0
var _last_delta := 1.0 / 60.0
var _idle_elapsed := 0.0
var _target_valid := false
var _terminal_pose_locked := false

func _ready() -> void:
	call_deferred("_bind_team_match")

func _bind_team_match() -> void:
	_main_game = get_parent()
	if _main_game == null or not bool(_main_game.get("team_mode")):
		set_process(false)
		return
	_head_system = _main_game.get_node_or_null("KingHead")
	_match_controller = _main_game.get_node_or_null("MatchController")
	_find_and_prepare_puppets()
	if _head_system != null:
		if not _head_system.worn.is_connected(_on_head_worn):
			_head_system.worn.connect(_on_head_worn)
		if not _head_system.loosened.is_connected(_on_head_loosened):
			_head_system.loosened.connect(_on_head_loosened)
	if _match_controller != null:
		if not _match_controller.team_score_changed.is_connected(_on_team_score_changed):
			# A single shutter can award both teams in succession.
			var flags := CONNECT_DEFERRED if _match_controller.match_mode == "photo" else 0
			_match_controller.team_score_changed.connect(_on_team_score_changed, flags)
		if not _match_controller.match_finished.is_connected(_on_match_finished):
			_match_controller.match_finished.connect(_on_match_finished)

func _find_and_prepare_puppets() -> void:
	var visual := _main_game.get_node_or_null("Arena/RevolutionSquareArt/Visual")
	if visual == null:
		return
	var candidates: Array[Node3D] = []
	for node_name in ["TRIPO_spectator-puppet_left", "TRIPO_spectator-puppet_right"]:
		var puppet := visual.get_node_or_null(node_name) as Node3D
		if puppet != null:
			candidates.append(puppet)
	for index in range(mini(2, candidates.size())):
		var puppet := candidates[index]
		var parent := puppet.get_parent()
		if parent == null:
			continue
		var pivot := Node3D.new()
		pivot.name = "SpectatorFootPivot_%d" % index
		parent.add_child(pivot)
		pivot.global_transform = puppet.global_transform
		puppet.reparent(pivot, true)
		_pivots.append(pivot)
		_base_positions.append(pivot.global_position)
		_base_rotations.append(pivot.global_rotation)
		_base_scales.append(pivot.global_transform.basis.get_scale())

func _process(delta: float) -> void:
	_last_delta = delta
	_idle_elapsed += delta
	_reaction_cooldown = maxf(0.0, _reaction_cooldown - delta)
	_update_continuous_states()
	_resolve_pending_event()
	if _reaction_kind != "":
		_reaction_elapsed += delta
		_apply_pose(_reaction_elapsed, true)
		if _reaction_elapsed >= _reaction_duration:
			var terminal_reaction := _reaction_kind == "finish" or _reaction_kind == "finish_tie"
			_reaction_kind = ""
			_reaction_elapsed = 0.0
			_reaction_duration = 0.0
			_terminal_pose_locked = terminal_reaction
	elif not _terminal_pose_locked:
		_apply_pose(0.0, false)

func _update_continuous_states() -> void:
	if _finished_once:
		_contest_active = false
		_match_point_active = false
		_continuous_lean = lerpf(_continuous_lean, 0.0, minf(1.0, _last_delta * 8.0))
		return
	if _match_controller == null or _head_system == null:
		return
	var held: Array = _match_controller.get("_held_participants") if _match_controller.get("_held_participants") != null else []
	_contest_active = _head_system.get("state") == 1 and held.size() >= 2
	var team_scores: Dictionary = _match_controller.get("team_scores")
	var target := float(MatchController.TEAM_TARGET_SCORE)
	var point_now := false
	var values: Array[int] = []
	for score in team_scores.values():
		values.append(int(score))
		if float(score) >= target * MATCH_POINT_FRACTION:
			point_now = true
	if values.size() >= 2:
		values.sort()
		point_now = point_now or (float(_match_controller.get("match_time_remaining")) <= MATCH_POINT_REMAINING_SECONDS and values[-1] - values[-2] <= MATCH_POINT_MAX_GAP)
	_match_point_active = point_now
	var continuous_target := 0.16 if _contest_active else (0.08 if _match_point_active else 0.0)
	_continuous_lean = lerpf(_continuous_lean, continuous_target, minf(1.0, _last_delta * 8.0))

func _queue_event(event_name: String, payload: Dictionary = {}) -> void:
	var normalized := event_name.to_lower()
	var priority := 100 if normalized == "finish" else int(EVENT_PRIORITY.get(normalized, -1))
	if priority < 0:
		return
	var current_priority := 100 if _pending_event_name == "finish" else int(EVENT_PRIORITY.get(_pending_event_name, -1))
	if _pending_event_name == "" or priority > current_priority:
		_pending_event_name = normalized
		_pending_event_payload = payload

func _resolve_pending_event() -> void:
	if _pending_event_name == "":
		return
	var event_name := _pending_event_name
	var payload := _pending_event_payload
	_pending_event_name = ""
	_pending_event_payload = {}
	trigger_event(event_name, payload)

func trigger_event(event_name: String, payload: Dictionary = {}) -> bool:
	if _finished_once:
		return false
	var normalized := event_name.to_lower()
	if normalized == "finish":
		_finished_once = true
		var is_tie := bool(payload.get("is_tie", false))
		return _start_reaction("finish_tie" if is_tie else "finish", 100, FINISH_DURATION_SECONDS, true)
	if not EVENT_PRIORITY.has(normalized):
		return false
	var priority: int = int(EVENT_PRIORITY[normalized])
	var current_priority := _reaction_priority()
	if _reaction_kind != "" and priority < current_priority:
		return false
	if _reaction_cooldown > 0.0 and (_reaction_kind == "" or priority <= current_priority):
		return false
	var duration := 0.5
	if normalized == "drop":
		duration = DROP_DURATION_SECONDS
	elif normalized == "first_crown":
		duration = FIRST_CROWN_DURATION_SECONDS
	elif normalized == "reversal":
		duration = REVERSAL_DURATION_SECONDS
	return _start_reaction(normalized, priority, duration, false)

func _start_reaction(kind: String, _priority: int, duration: float, terminal: bool) -> bool:
	_reaction_kind = kind
	_reaction_elapsed = 0.0
	_reaction_duration = duration
	_reaction_cooldown = 0.0 if terminal else EVENT_COOLDOWN_SECONDS
	_last_event_kind = kind
	reaction_started.emit(kind)
	return true

func _reaction_priority() -> int:
	if _reaction_kind == "finish" or _reaction_kind == "finish_tie":
		return 100
	return int(EVENT_PRIORITY.get(_reaction_kind, 0))

func current_reaction() -> String:
	return _reaction_kind

func is_contested() -> bool:
	return _contest_active

func is_match_point() -> bool:
	return _match_point_active

func last_event_kind() -> String:
	return _last_event_kind

func _on_head_worn(_carrier_id: String) -> void:
	if _finished_once:
		return
	if not _first_crown_seen:
		_first_crown_seen = true
		_queue_event("first_crown")

func _on_head_loosened(previous_carrier_id: String) -> void:
	if previous_carrier_id != "" and not _finished_once:
		_queue_event("drop")

func _on_team_score_changed(_team_id: String, _score: int) -> void:
	if _finished_once or _match_controller == null:
		return
	var leader := _strict_leading_team()
	if leader != "":
		if _strict_leader != "" and leader != _strict_leader:
			_queue_event("reversal")
		_strict_leader = leader

func _strict_leading_team() -> String:
	var team_scores: Dictionary = _match_controller.get("team_scores")
	var best := -1
	var leader := ""
	for team_id in team_scores:
		var score := int(team_scores[team_id])
		if score > best:
			best = score
			leader = String(team_id)
		elif score == best:
			leader = ""
	return leader

func _on_match_finished(result: Dictionary) -> void:
	_queue_event("finish", result)

func _target_position() -> Vector3:
	_target_valid = false
	if _head_system == null or not is_instance_valid(_head_system):
		return Vector3.ZERO
	var state = _head_system.get("state")
	if state == 2 and _head_system.get("carrier_node") != null:
		var carrier: Node3D = _head_system.get("carrier_node")
		if is_instance_valid(carrier):
			_target_valid = true
			return carrier.global_position + Vector3.UP * 1.2
	_target_valid = true
	return _head_system.global_position

func _apply_pose(reaction_time: float, reacting: bool) -> void:
	if _pivots.is_empty():
		return
	var target := _target_position()
	for index in _pivots.size():
		var pivot := _pivots[index]
		if not is_instance_valid(pivot):
			continue
		pivot.global_position = _base_positions[index]
		var to_target := target - pivot.global_position
		var desired_yaw := atan2(to_target.x, to_target.z) if _target_valid and to_target.length_squared() > 0.01 else _base_rotations[index].y
		var look_yaw := clampf(angle_difference(_base_rotations[index].y, desired_yaw), -0.65, 0.65)
		var lean := _continuous_lean
		var roll := 0.0
		var stretch := 1.0
		var wave := 0.0
		if reacting:
			var stagger_seconds := 0.15 if index == 1 and ["first_crown", "reversal", "finish"].has(_reaction_kind) else 0.0
			var travel_time := _reaction_duration - stagger_seconds
			wave = sin(clampf((reaction_time - stagger_seconds) / travel_time, 0.0, 1.0) * PI)
			if _reaction_kind == "drop":
				lean = -0.22 * wave
			elif _reaction_kind == "first_crown":
				lean = 0.14 * wave
			elif _reaction_kind == "reversal":
				lean = 0.16 * wave
				roll = (0.08 if index == 0 else -0.08) * wave
			elif _reaction_kind == "finish_tie":
				lean = -0.18 * wave
			else:
				lean = 0.12 * wave
				stretch = 1.0 + 0.08 * wave
		elif not _contest_active and not _match_point_active:
			lean += sin(_idle_elapsed * 1.35 + float(index) * 0.8) * 0.025
		var jump := 0.0
		if reacting and ["first_crown", "reversal", "finish"].has(_reaction_kind):
			jump = 0.35 * wave
		pivot.global_position = _base_positions[index] + Vector3.UP * jump
		var smoothed_yaw := lerp_angle(pivot.global_rotation.y, _base_rotations[index].y + look_yaw, minf(1.0, _last_delta * 8.0))
		pivot.global_rotation = Vector3(_base_rotations[index].x + lean, smoothed_yaw, _base_rotations[index].z + roll)
		pivot.scale = _base_scales[index] * Vector3(1.0, stretch, 1.0)
