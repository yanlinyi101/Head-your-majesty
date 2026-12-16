extends Node

const PickPanel := preload("res://scripts/ui/part_pick_panel.gd")

var pending: Dictionary = {}
var offers: Dictionary = {}
var panel := PickPanel.new()
@onready var main := get_parent()
var _joining_at_opening := true

func _ready() -> void:
	panel.name = "PickPanel"
	add_child(panel)
	panel.chosen.connect(_on_chosen)
	main.ready.connect(_start, CONNECT_ONE_SHOT)

func _start() -> void:
	if main.online != null:
		_joining_at_opening = false
		if not main.online.hosting:
			main.local_players.members_changed.connect(_present)
			main.match_controller.match_finished.connect(_finish)
			return
	main.local_players.members_changed.connect(_sync_seats)
	main.match_controller.part_pick_due.connect(_on_minute_pick)
	main.match_controller.match_finished.connect(_finish)
	for actor: CharacterActor in main.actors:
		actor.get_node("Loadout").slot_changed.connect(_refresh_equipped.bind(actor), CONNECT_DEFERRED)
	_grant(1)
	if main.online != null:
		return
	# Start can claim a BOT's opening choices while players join the split screen.
	get_tree().create_timer(3.0, false).timeout.connect(_close_opening_join_window)

func _close_opening_join_window() -> void:
	_joining_at_opening = false
	if not pending.is_empty():
		_sync_seats()

func _on_minute_pick(count: int) -> void:
	_joining_at_opening = false
	_grant(count)

func _grant(count: int) -> void:
	for actor: CharacterActor in main.actors:
		var id := actor.participant_id
		pending[id] = int(pending.get(id, 0)) + count
		main.event_log.record("part_pick_granted", {"participant": id, "count": count})
	_sync_seats()

func _sync_seats() -> void:
	for actor: CharacterActor in main.actors:
		var id := actor.participant_id
		while pending.has(id):
			if not offers.has(id):
				offers[id] = _cards_for(actor)
			if not actor.is_bot or _joining_at_opening:
				break
			_equip(actor, offers[id].pick_random())
	_present()

func _cards_for(actor: CharacterActor) -> Array:
	var pool := []
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	for limbs: String in ["fore", "hind"]:
		for species: String in CharacterLoadout.SPECIES:
			var card := {"limbs": limbs, "species": species}
			card.current = _is_equipped(loadout, card)
			pool.append(card)
	pool.shuffle()
	return pool.slice(0, 3)

func _is_equipped(loadout: CharacterLoadout, card: Dictionary) -> bool:
	return loadout.get_part(card.limbs + "_left") == card.species and loadout.get_part(card.limbs + "_right") == card.species

func _refresh_equipped(_slot: String, _old: String, _new: String, actor: CharacterActor) -> void:
	if not offers.has(actor.participant_id) or actor.is_bot:
		return
	var changed := false
	for card: Dictionary in offers[actor.participant_id]:
		var current := _is_equipped(actor.get_node("Loadout"), card)
		if card.current != current:
			card.current = current
			changed = true
	if changed:
		_present()

func _on_chosen(id: String, index: int) -> void:
	if not offers.has(id) or index < 0 or index >= offers[id].size() or get_tree().paused:
		return
	if main.online != null and not main.online.hosting:
		main.online.choose(index)
		return
	var actor: CharacterActor = main._actor_by_id(id)
	if actor.is_bot:
		return
	_equip(actor, offers[id][index])
	_sync_seats()

func _equip(actor: CharacterActor, card: Dictionary) -> void:
	var id := actor.participant_id
	offers.erase(id)
	pending[id] -= 1
	if pending[id] == 0:
		pending.erase(id)
	actor.get_node("Loadout").equip_limb_pair(card.limbs, card.species)
	main.event_log.record("part_picked", {"participant": id, "limbs": card.limbs, "species": card.species})

func receive_offer(cards: Array, count: int) -> void:
	pending.clear()
	offers.clear()
	if count > 0:
		var id: String = main.player.participant_id
		pending[id] = count
		offers[id] = cards
	_present()

func _present() -> void:
	if main.online != null and main.online.hosting:
		main.online.sync_cards()
	var entries: Array = []
	var members: Array = main.local_players.members
	for i in members.size():
		var member: Dictionary = members[i]
		var actor: CharacterActor = member.actor
		var id := actor.participant_id
		if offers.has(id):
			entries.append({"actor_id": id, "player_number": i + 1, "device_id": member.device_id,
				"profile": "keyboard" if member.device_id < 0 else member.controller.pad_profile,
				"team_id": actor.team_id, "total_players": members.size(), "remaining": pending[id], "cards": offers[id]})
	panel.present(entries)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		panel.visible = false
	elif what == NOTIFICATION_UNPAUSED:
		panel.visible = true

func _finish(_result: Dictionary) -> void:
	pending.clear()
	offers.clear()
	panel.present([])
