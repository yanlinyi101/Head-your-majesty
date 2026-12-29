extends Node

signal activated(actor: CharacterActor, mode: String)

const Bowling := preload("res://scripts/game/bowling_roll_reward.gd")
const Delivery := preload("res://scripts/game/delivery_throw_reward.gd")
const Photo := preload("res://scripts/game/photo_freeze_reward.gd")
const Bindings := preload("res://scripts/util/control_bindings.gd")
const CHARGE_SECONDS := 30.0
const TITLES := {"bowling": "滚瓶飞扑", "delivery": "快递投头", "photo": "全场定格·共享"}
const EFFECTS := {
	"bowling": "每人可预备一次飞扑，命中后让对手翻滚",
	"delivery": "每人可投出戴着的动物头，击倒对手",
	"photo": "除发动者外，全场定格 1 秒，含队友",
}
const READY_HINTS := {"bowling": "预备后飞扑", "delivery": "投出动物头", "photo": "定格也冻住队友"}
const PAD_CHORD := {"bowling": "A", "delivery": "B", "photo": "X"}

var game: Node
var winners: Dictionary
var _ready_at: Dictionary = {}
var _armed: Dictionary = {}

func setup(main: Node, results: Dictionary) -> void:
	game = main
	winners = results.duplicate()
	for actor: CharacterActor in game.actors:
		for mode: String in winners:
			if actor.team_id == winners[mode]:
				_start_charge(actor, mode)

func has_rewards(actor: CharacterActor) -> bool:
	return actor != null and winners.values().has(actor.team_id)

func _key(actor: CharacterActor, mode: String) -> String:
	return mode + "/" + (actor.team_id if mode == "photo" else actor.participant_id)

func _start_charge(actor: CharacterActor, mode: String) -> void:
	_ready_at[_key(actor, mode)] = game.match_controller.match_time_remaining - CHARGE_SECONDS

func remaining(actor: CharacterActor, mode: String) -> float:
	return maxf(0.0, game.match_controller.match_time_remaining - float(_ready_at[_key(actor, mode)]))

func activate(actor: CharacterActor, mode: String) -> bool:
	if actor == null or not winners.has(mode) or winners[mode] != actor.team_id:
		return false
	if game.match_controller._finished or get_tree().paused or not actor.can_act():
		return false
	if remaining(actor, mode) > 0.0001:
		return false
	match mode:
		"bowling":
			if _armed.has(actor):
				return false
			_armed[actor] = true
			activated.emit(actor, mode)
			return true
		"delivery":
			if actor.is_carrier or not Delivery.launch(game, actor):
				if not actor.is_bot:
					game._set_member_feedback(actor, "戴上动物头后才能投出")
				return false
		"photo":
			if not Photo.start(game, actor):
				return false
			for other: CharacterActor in game.actors:
				var message := "快门定格 · 自由行动" if other == actor else "快门定格 · 1 秒"
				if other == game.player:
					game.hud.set_context_feedback(message)
				if not other.is_bot:
					game._set_member_feedback(other, message)
	_start_charge(actor, mode)
	activated.emit(actor, mode)
	return true

func consume_roll(attacker: CharacterActor, target: CharacterActor) -> bool:
	if not _armed.has(attacker) or attacker.team_id == target.team_id or not Bowling.start(game, attacker, target):
		return false
	_armed.erase(attacker)
	_start_charge(attacker, "bowling")
	return true

func status_for(actor: CharacterActor, profile: String) -> String:
	if not has_rewards(actor) or game.match_controller._finished:
		return ""
	var rows := PackedStringArray()
	for mode: String in TITLES:
		if winners.get(mode, "") != actor.team_id:
			continue
		var key: String
		if profile == "keyboard":
			key = Bindings.display_binding(profile, "reward_" + mode)
		else:
			var modifier := "摇杆" if Bindings.pad_code(profile, "camera_mode") == JOY_BUTTON_LEFT_STICK else Bindings.display_binding(profile, "camera_mode")
			key = modifier + "+" + str(PAD_CHORD[mode])
		var seconds := ceili(remaining(actor, mode))
		var state := "%ds" % seconds if seconds > 0 else "就绪"
		if mode == "bowling" and _armed.has(actor):
			state = "下次飞扑"
		elif seconds == 0 and game.match_controller.match_time_remaining > Tuning.MATCH_SECONDS - CHARGE_SECONDS - 3.0:
			rows.append("%s 就绪 · %s" % [key, READY_HINTS[mode]])
			continue
		rows.append("%s %s %s" % [key, TITLES[mode], state])
	return "\n".join(rows)

func _physics_process(_delta: float) -> void:
	if game == null or game.match_controller._finished:
		return
	for actor: CharacterActor in game.actors:
		if not actor.is_bot or not has_rewards(actor) or not actor.can_act():
			continue
		for opponent: CharacterActor in game.actors:
			if opponent.team_id == actor.team_id:
				continue
			var offset := opponent.global_position - actor.global_position
			if offset.length_squared() < 25.0:
				activate(actor, "bowling")
				# A human teammate has first and exclusive control of the shared charge.
				if winners.get("photo") == actor.team_id and not _team_has_human(actor.team_id):
					activate(actor, "photo")
			if offset.length_squared() < 100.0 and (-actor.global_basis.z).dot(offset.normalized()) > 0.75:
				if actor._get_loadout_part("head") != "":
					activate(actor, "delivery")

func _team_has_human(team: String) -> bool:
	for actor: CharacterActor in game.actors:
		if actor.team_id == team and not actor.is_bot:
			return true
	return false
