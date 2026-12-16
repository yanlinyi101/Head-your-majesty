extends Control

const TV := preload("res://scripts/ui/tv_graphics.gd")
const WHEEL_VISIBLE := &"ultra_wheel_visible"
const MUTED := Color("c7cfe6")
const TRACK := Color("4a5063")
const PULSE_SECONDS := 0.36
const PERSONAL_SIZE := Vector2(365, 112)

var _game: Node
var _actor: CharacterActor
var _opponent: CharacterActor
var _pulse_left := 0.0

func setup(game: Node, actor: CharacterActor) -> void:
	_game = game
	_actor = actor
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	queue_redraw()

func pulse_selection() -> void:
	_pulse_left = PULSE_SECONDS
	queue_redraw()

func _process(delta: float) -> void:
	if not is_instance_valid(_actor):
		return
	_opponent = _choose_opponent()
	_pulse_left = maxf(0.0, _pulse_left - delta)
	queue_redraw()

func _enemy_priority(candidate: CharacterActor) -> int:
	var state: UltraState = candidate.abilities.state
	if state.active_species != "" and candidate.abilities.active_seconds_remaining() > 0.0:
		return 3
	if state.stored_species != "" and not candidate.has_meta(&"ultra_wheel_spinning"):
		return 1 if state.crowned else 2
	return 0

func _choose_opponent() -> CharacterActor:
	# Equal-priority opponents retain the same on-air slot until their state changes.
	var best: CharacterActor
	var best_priority := 0
	for candidate: CharacterActor in _game.actors:
		if not is_instance_valid(candidate) or candidate == _actor:
			continue
		if _game.team_mode and candidate.team_id == _actor.team_id:
			continue
		var priority := _enemy_priority(candidate)
		if priority > best_priority or (priority > 0 and priority == best_priority and candidate == _opponent):
			best = candidate
			best_priority = priority
	return best

func _personal_visible() -> bool:
	return not _actor.has_meta(WHEEL_VISIBLE)

func _remaining_fraction(actor: CharacterActor) -> float:
	var state: UltraState = actor.abilities.state
	var duration := 8.0
	match state.active_species:
		"crab":
			duration = RamCrabAbilities.CRAB_LIFT_SECONDS
		"cat":
			duration = state.cat_duration
		"eagle":
			duration = state.eagle_duration
	return clampf(actor.abilities.active_seconds_remaining() / maxf(duration, 0.001), 0.0, 1.0)

func _time_string(seconds: float) -> String:
	# A still-active 0.03 s grab should read 0.1 rather than falsely announcing 0.
	return "%.1f" % (ceilf(seconds * 10.0 - 0.00001) / 10.0)

func _draw() -> void:
	if not is_instance_valid(_actor) or not is_instance_valid(_game) or _actor.abilities == null:
		return
	var factor := TV.scale_for(size)
	var bounds := size / factor
	var split: bool = _game.local_players != null and _game.local_players.members.size() > 1
	if is_instance_valid(_opponent):
		draw_set_transform(Vector2(bounds.x - 339, 18 if split else 88) * factor, 0, Vector2.ONE * factor)
		_draw_opponent()
	draw_set_transform(Vector2(30, bounds.y - 70) * factor, 0, Vector2.ONE * factor)
	_draw_seat()
	if _personal_visible():
		var elapsed := 1.0 - _pulse_left / PULSE_SECONDS
		var flash := sin(PI * elapsed)
		var zoom := 1.0 + 0.035 * flash
		var corner := bounds - Vector2(30, 32)
		draw_set_transform((corner - PERSONAL_SIZE * zoom) * factor, 0, Vector2.ONE * factor * zoom)
		_draw_personal(flash)

func _team_color(actor: CharacterActor) -> Color:
	return TV.TEAL if actor.team_id == "teal" else TV.CORAL

func _draw_seat() -> void:
	var badge := "P%d" % TV.seat_number(_game, _actor)
	var team := "青绿队" if _actor.team_id == "teal" else "珊瑚队"
	if _actor.team_id.is_empty():
		team = "本机玩家"
	var width := 136 if _actor.team_id.is_empty() else 124
	draw_rect(Rect2(0, 0, width, 38), TV.INK)
	draw_rect(Rect2(0, 0, 47, 38), _team_color(_actor))
	TV.text(self, Rect2(0, 0, 47, 38), badge, 29, TV.INK, HORIZONTAL_ALIGNMENT_CENTER, true)
	TV.text(self, Rect2(47, 0, width - 47, 38), team, 17, TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_opponent() -> void:
	var state: UltraState = _opponent.abilities.state
	var active := _enemy_priority(_opponent) == 3
	var species := state.active_species if active else state.stored_species
	if not TV.PORTRAITS.has(species):
		return
	var accent := _team_color(_opponent)
	draw_rect(Rect2(0, 0, 310, 95), TV.INK)
	draw_rect(Rect2(0, 0, 310, 3), accent)
	var face_bg := Color("263a49")
	if active:
		face_bg = Color("205353") if _opponent.team_id == "teal" else Color("663c43")
	draw_rect(Rect2(0, 3, 75, 92), face_bg)
	draw_texture_rect(TV.PORTRAITS[species], Rect2(0, 11, 75, 75), false)
	draw_rect(Rect2(90, 13, 29, 21), accent)
	TV.text(self, Rect2(90, 13, 29, 21), "P%d" % TV.seat_number(_game, _opponent), 16, TV.INK, HORIZONTAL_ALIGNMENT_CENTER, true)
	TV.text(self, Rect2(127, 11, 170, 25), "对方 ULTRA", 15, MUTED)
	TV.text(self, Rect2(90, 39, 139, 38), TV.NAMES[species], 28, TV.WHITE)
	if active:
		var remaining: float = _opponent.abilities.active_seconds_remaining()
		TV.text(self, Rect2(208, 29, 69, 41), _time_string(remaining), 35, accent, HORIZONTAL_ALIGNMENT_RIGHT, true)
		TV.text(self, Rect2(279, 39, 18, 28), "秒", 14, accent, HORIZONTAL_ALIGNMENT_RIGHT)
		TV.text(self, Rect2(218, 68, 79, 18), "距抛出" if species == "crab" else "剩余时间", 12, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(Rect2(75, 91, 235, 4), TRACK)
		draw_rect(Rect2(75, 91, 235 * _remaining_fraction(_opponent), 4), accent)
	else:
		draw_rect(Rect2(230, 46, 66, 26), Color("697487"), false, 1)
		TV.text(self, Rect2(230, 46, 66, 26), "戴冠锁定" if state.crowned else "已就绪", 15, TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_personal(flash: float) -> void:
	var state: UltraState = _actor.abilities.state
	var active := state.active_species != ""
	var species := state.active_species if active else state.stored_species
	var fraction := clampf(state.energy / maxf(1.0, state.energy_threshold), 0.0, 1.0)
	var title := "移动充能"
	var caption := "我的 ULTRA"
	var value := "%d" % roundi(100.0 * fraction)
	var unit := "%"
	var value_size := 45
	var accent := TV.LIME
	if TV.NAMES.has(species):
		title = TV.NAMES[species]
		if active:
			value = _time_string(_actor.abilities.active_seconds_remaining())
			unit = "秒"
			value_size = 62
			fraction = _remaining_fraction(_actor)
			if state.stored_species != "" and not _actor.has_meta(&"ultra_wheel_spinning"):
				caption += " · 已存" + str(TV.NAMES[state.stored_species])
		else:
			value = "已就绪"
			unit = ""
			value_size = 24
			fraction = 1.0
	if state.crowned or (species == "" and not _actor.abilities.can_charge_ultra()):
		title = "戴冠锁定" if state.crowned else "无头暂停"
		if state.stored_species != "":
			caption = "已存 · " + str(TV.NAMES[state.stored_species])
		value = ""
		unit = ""
		accent = MUTED
	draw_rect(Rect2(Vector2.ZERO, PERSONAL_SIZE), TV.INK.lerp(TV.BLUE, 0.24 * flash))
	draw_rect(Rect2(0, 0, PERSONAL_SIZE.x, 4), TV.BLUE.lerp(TV.LIME, flash))
	if TV.PORTRAITS.has(species):
		draw_texture_rect(TV.PORTRAITS[species], Rect2(6, 15, 75, 75), false)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(48, 24), Vector2(26, 57), Vector2(42, 57),
			Vector2(36, 78), Vector2(62, 43), Vector2(47, 43)]), accent)
	TV.text(self, Rect2(92, 17, 243, 24), caption, 16, MUTED)
	TV.text(self, Rect2(92, 40, 163, 41), title, 30, TV.WHITE)
	var value_right := 349 if unit.is_empty() else 327
	TV.text(self, Rect2(211, 17, value_right - 211, 68), value, value_size, accent, HORIZONTAL_ALIGNMENT_RIGHT, not unit.is_empty())
	TV.text(self, Rect2(329, 44, 22, 29), unit, 18, accent, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(12, 98, 341, 5), TRACK)
	draw_rect(Rect2(12, 98, 341 * fraction, 5), accent)
	for tick in range(1, 8):
		draw_rect(Rect2(12 + 341.0 * tick / 8.0 - 1, 98, 2, 5), TV.INK)
