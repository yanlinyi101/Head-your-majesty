class_name MatchController
extends Node

signal score_changed(participant_id: String, score: int)
signal team_score_changed(team_id: String, score: int)
signal bowling_pin_scored(scoring_team: String, own_goal: bool)
signal carrier_changed(participant_id: String)
signal match_finished(result: Dictionary)
signal part_pick_due(pick_count: int)

const Tuning := preload("res://scripts/util/tuning.gd")
const HOLD_STABILITY_SECONDS := 0.25
const HOLD_SCORE_RATE := float(Tuning.SCORE_PER_SECOND) * 0.5
const TEAM_TARGET_SCORE := float(Tuning.MATCH_SECONDS) * float(Tuning.SCORE_PER_SECOND) * 0.5
const SCORE_EPSILON := 0.000000001
const PART_PICK_SECONDS := 60.0

@export_enum("crown", "bowling", "photo", "delivery") var match_mode := "crown"

var event_log: Node = null
var scores: Dictionary = {}
var team_scores: Dictionary = {}
var hits: Dictionary = {}
var blocks: Dictionary = {}
var participant_teams: Dictionary = {}
var team_mode := false
var current_carrier_id := ""
var last_loose_from_id := ""
var _loadouts: Dictionary[String, CharacterLoadout] = {}
var _head_seconds := {}
var match_time_remaining := Tuning.MATCH_SECONDS:
	set(value):
		# Count only elapsed match time, excluding pauses and time after the result.
		if not _finished and value < match_time_remaining:
			for id in _loadouts:
				var species := _loadouts[id].get_part("head")
				if species != "" and id != current_carrier_id:
					var times: Dictionary = _head_seconds[id]
					times[species] = times.get(species, 0.0) + (match_time_remaining - value)
		match_time_remaining = value
var _point_accumulators: Dictionary = {}
var _held_participants: Array[String] = []
var _hold_stability_time := 0.0
var _score_blocked: Dictionary = {}
var _finished := false
var _finish_reason := ""
var _part_pick_at_sixty := false

func add_participant(participant_id: String, team_id: String = "", loadout: CharacterLoadout = null) -> void:
	if _finished:
		return
	if not scores.has(participant_id):
		scores[participant_id] = 0
		_point_accumulators[participant_id] = 0.0
		_head_seconds[participant_id] = {}
	if loadout != null:
		_loadouts[participant_id] = loadout
	if team_id != "":
		team_mode = true
		participant_teams[participant_id] = team_id
		if not team_scores.has(team_id):
			team_scores[team_id] = 0
		_refresh_team_scores()

func set_carrier(participant_id: String) -> void:
	if _finished:
		return
	if participant_id != "" and not scores.has(participant_id):
		add_participant(participant_id)
	if last_loose_from_id != "" and participant_id != "" and participant_id != last_loose_from_id:
		_record("reversal", {
			"from": last_loose_from_id,
			"to": participant_id
		})
		last_loose_from_id = ""
	if current_carrier_id != participant_id:
		_hold_stability_time = 0.0
	current_carrier_id = participant_id
	carrier_changed.emit(participant_id)

func clear_carrier() -> void:
	if _finished:
		return
	if current_carrier_id != "":
		_hold_stability_time = 0.0
	current_carrier_id = ""
	carrier_changed.emit("")

func set_held_participants(ids: Array[String]) -> void:
	if _finished:
		return
	var deduplicated: Array[String] = []
	for participant_id in ids:
		if scores.has(participant_id) and not deduplicated.has(participant_id):
			deduplicated.append(participant_id)
	deduplicated.sort()
	if deduplicated != _held_participants:
		_held_participants = deduplicated
		_hold_stability_time = 0.0

func set_score_blocked(participant_id: String, blocked: bool) -> void:
	if _finished:
		return
	_score_blocked[participant_id] = blocked

func on_head_became_loose(previous_carrier_id: String) -> void:
	if _finished:
		return
	last_loose_from_id = previous_carrier_id
	_hold_stability_time = 0.0
	_held_participants.clear()
	clear_carrier()

func advance_match_time(delta: float) -> void:
	if _finished:
		return
	var requested_delta := minf(maxf(0.0, delta), maxf(0.0, match_time_remaining))
	if requested_delta <= 0.0:
		if team_mode and _target_team_id() != "":
			finish_match("score_target")
		elif match_time_remaining <= 0.0:
			finish_match("time")
		return
	if not _part_pick_at_sixty:
		var elapsed := float(Tuning.MATCH_SECONDS) - match_time_remaining
		var until_pick := maxf(0.0, PART_PICK_SECONDS - elapsed)
		if requested_delta + SCORE_EPSILON >= until_pick:
			var step := minf(requested_delta, until_pick)
			_advance_match_time_segment(step)
			if _finished:
				return
			requested_delta -= step
			_part_pick_at_sixty = true
			part_pick_due.emit(1)
			if _finished or (is_inside_tree() and get_tree().paused):
				return
	if requested_delta > 0.0:
		_advance_match_time_segment(requested_delta)

func _advance_match_time_segment(requested_delta: float) -> void:
	if team_mode:
		var already_targeted := _target_team_id()
		if already_targeted != "":
			finish_match("score_target")
			return
	var effective_delta := requested_delta
	var award_participant := ""
	var award_points := 0.0
	if requested_delta > 0.0 and match_mode == "crown":
		if current_carrier_id != "":
			award_participant = current_carrier_id
			if not bool(_score_blocked.get(award_participant, false)):
				var carrier_rate := float(Tuning.SCORE_PER_SECOND)
				if team_mode:
					var carrier_team := String(participant_teams.get(award_participant, ""))
					var carrier_remaining := TEAM_TARGET_SCORE - _raw_team_score(carrier_team)
					if carrier_team != "" and carrier_remaining <= SCORE_EPSILON:
						finish_match("score_target")
						return
					if carrier_team != "":
						effective_delta = minf(effective_delta, carrier_remaining / carrier_rate)
				award_points = effective_delta * carrier_rate
		elif _held_participants.size() == 1:
			var holder_id := _held_participants[0]
			var old_stability := _hold_stability_time
			var gate_remaining := maxf(0.0, HOLD_STABILITY_SECONDS - old_stability)
			var eligible_delta := maxf(0.0, old_stability + requested_delta - HOLD_STABILITY_SECONDS) - maxf(0.0, old_stability - HOLD_STABILITY_SECONDS)
			award_participant = holder_id
			if not bool(_score_blocked.get(holder_id, false)):
				var holder_rate := HOLD_SCORE_RATE
				if team_mode:
					var holder_team := String(participant_teams.get(holder_id, ""))
					var holder_remaining := TEAM_TARGET_SCORE - _raw_team_score(holder_team)
					if holder_team != "" and holder_remaining <= SCORE_EPSILON:
						finish_match("score_target")
						return
					if holder_team != "":
						var eligible_to_target := holder_remaining / holder_rate
						var awarded_eligible := minf(eligible_delta, eligible_to_target)
						effective_delta = minf(effective_delta, gate_remaining + awarded_eligible)
						eligible_delta = maxf(0.0, effective_delta - gate_remaining)
				award_points = eligible_delta * holder_rate
			_hold_stability_time = old_stability + effective_delta
		else:
			_hold_stability_time = 0.0
	match_time_remaining = maxf(0.0, match_time_remaining - effective_delta)
	if match_time_remaining < SCORE_EPSILON:
		match_time_remaining = 0.0
	if award_participant != "" and award_points > 0.0:
		_award_points(award_participant, award_points)
	if team_mode and _target_team_id() != "":
		finish_match("score_target")
	elif match_time_remaining <= 0.0:
		finish_match("time")

func finish_match(reason: String = "") -> Dictionary:
	if _finished:
		return _build_result()
	if reason == "":
		reason = "score_target" if _target_team_id() != "" else "time"
	_finish_reason = reason if ["score_target", "time"].has(reason) else "time"
	_finished = true
	var result := _build_result()
	_record("match_finished", result)
	match_finished.emit(result)
	return result

func _award_points(participant_id: String, points: float) -> void:
	if points <= 0.0:
		return
	_point_accumulators[participant_id] = float(_point_accumulators.get(participant_id, 0.0)) + points
	var total := float(_point_accumulators[participant_id])
	var whole_points := floori(total + SCORE_EPSILON)
	if whole_points > 0:
		_point_accumulators[participant_id] = maxf(0.0, total - float(whole_points))
		_credit_player(participant_id, whole_points)
	_refresh_team_scores()

func _credit_player(participant_id: String, points: int) -> void:
	scores[participant_id] = int(scores.get(participant_id, 0)) + points
	score_changed.emit(participant_id, scores[participant_id])

func record_contact(attacker: String, defender: String, blocked: bool) -> void:
	if _finished or not team_mode or participant_teams[attacker] == participant_teams[defender]:
		return
	if blocked:
		blocks[defender] = int(blocks.get(defender, 0)) + 1
	else:
		hits[attacker] = int(hits.get(attacker, 0)) + 1

func award_bowling_pin(defending_team: String, striker_id := "") -> void:
	if match_mode != "bowling" or _finished or not team_scores.has(defending_team):
		return
	var scoring_team := "teal" if defending_team == "coral" else "coral"
	var striker_team: String = participant_teams.get(striker_id, "")
	if striker_team == scoring_team:
		_credit_player(striker_id, 1)
	team_scores[scoring_team] += 1
	team_score_changed.emit(scoring_team, team_scores[scoring_team])
	bowling_pin_scored.emit(scoring_team, striker_team == defending_team)
	_record("bowling_pin", {"defending_team": defending_team, "scoring_team": scoring_team, "score": team_scores[scoring_team]})

func award_objective_points(team: String, points: int, contributions: Dictionary = {}) -> void:
	if match_mode not in ["photo", "delivery"] or _finished or points <= 0 or not team_scores.has(team):
		return
	for id: String in contributions:
		if contributions[id] > 0 and participant_teams.get(id) == team:
			_credit_player(id, contributions[id])
	team_scores[team] += points
	team_score_changed.emit(team, team_scores[team])
	_record(match_mode, {"team": team, "points": points, "score": team_scores[team]})

func _refresh_team_scores() -> void:
	if not team_mode or match_mode != "crown":
		return
	var totals: Dictionary = {}
	for participant_id in participant_teams:
		var team_id := String(participant_teams[participant_id])
		totals[team_id] = float(totals.get(team_id, 0.0)) + float(scores.get(participant_id, 0)) + float(_point_accumulators.get(participant_id, 0.0))
	for team_id in team_scores.keys():
		var new_score := floori(float(totals.get(team_id, 0.0)) + SCORE_EPSILON)
		if int(team_scores[team_id]) != new_score:
			team_scores[team_id] = new_score
			team_score_changed.emit(String(team_id), new_score)
	for team_id in totals:
		if not team_scores.has(team_id):
			team_scores[team_id] = floori(float(totals[team_id]) + SCORE_EPSILON)

func _raw_team_score(team_id: String) -> float:
	if team_id == "":
		return 0.0
	var total := 0.0
	for participant_id in participant_teams:
		if String(participant_teams[participant_id]) != team_id:
			continue
		total += float(scores.get(participant_id, 0)) + float(_point_accumulators.get(participant_id, 0.0))
	return total

func max_crown_score(team_id: String) -> int:
	var remaining := match_time_remaining * Tuning.SCORE_PER_SECOND
	return floori(minf(TEAM_TARGET_SCORE, _raw_team_score(team_id) + remaining) + SCORE_EPSILON)

func _target_team_id() -> String:
	if not team_mode or match_mode != "crown":
		return ""
	_refresh_team_scores()
	for team_id in team_scores:
		if _raw_team_score(String(team_id)) + SCORE_EPSILON >= TEAM_TARGET_SCORE:
			return String(team_id)
	return ""

func _build_result() -> Dictionary:
	_refresh_team_scores()
	var contributions := {}
	var favorite_heads := {}
	for id in scores:
		contributions[id] = float(scores[id]) + float(_point_accumulators[id])
		var times: Dictionary = _head_seconds[id]
		favorite_heads[id] = ""
		var longest := 0.0
		# Dictionary insertion order keeps the first worn head on equal totals.
		for species in times:
			if times[species] > longest + SCORE_EPSILON:
				favorite_heads[id] = species
				longest = times[species]
	var highest := -1
	var winners: Array[String] = []
	var result_scores := team_scores if team_mode else scores
	for result_id in result_scores:
		var score := int(result_scores[result_id])
		if score > highest:
			highest = score
			winners = [String(result_id)]
		elif score == highest:
			winners.append(String(result_id))
	return {
		"finish_reason": _finish_reason,
		"target_score": TEAM_TARGET_SCORE if match_mode == "crown" else 0.0,
		"time_remaining": match_time_remaining,
		"highest_score": highest,
		"winners": winners,
		"is_tie": winners.size() > 1,
		"scores": scores.duplicate(true),
		"contributions": contributions,
		"favorite_heads": favorite_heads,
		"hits": hits.duplicate(),
		"blocks": blocks.duplicate(),
		"team_scores": team_scores.duplicate(true)
	}

func _record(event_type: String, payload: Dictionary) -> void:
	if event_log != null and event_log.has_method("record"):
		event_log.record(event_type, payload)

func _process(delta: float) -> void:
	advance_match_time(delta)
