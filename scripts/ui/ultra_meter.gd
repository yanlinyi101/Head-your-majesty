extends ProgressBar

const Bindings := preload("res://scripts/util/control_bindings.gd")
const CHARGING := Color("56d2c3")
const READY := Color("ffd472")
const LOCKED := Color("91a1ac")
const ACTIVE := Color("ff967d")
var _fill := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_percentage = false
	custom_minimum_size = Vector2(108, 12)
	var track := StyleBoxFlat.new()
	track.bg_color = Color("122535")
	track.border_color = Color("82949c")
	track.set_border_width_all(1)
	track.set_corner_radius_all(5)
	_fill.set_corner_radius_all(5)
	add_theme_stylebox_override("background", track)
	add_theme_stylebox_override("fill", _fill)

func update_charge(actor: CharacterActor, profile: String, device := -1) -> String:
	var state: UltraState = actor.abilities.state
	value = 100.0 * state.energy / maxf(1.0, state.energy_threshold)
	_fill.bg_color = CHARGING
	if actor.has_meta(&"ultra_wheel_spinning"):
		_fill.bg_color = READY
		return "正在抽取大招"
	if state.crowned:
		_fill.bg_color = LOCKED
		return "戴冠中 · 大招锁定"
	if state.active_species != "":
		_fill.bg_color = ACTIVE
		return "%s大招 · 剩余 %.1f 秒" % [CharacterLoadout.NAMES[state.active_species], actor.abilities.active_seconds_remaining()]
	if state.stored_species != "":
		_fill.bg_color = READY
		return "%s 释放%s大招" % [Bindings.display_binding(profile, "ultra", device), CharacterLoadout.NAMES[state.stored_species]]
	if not actor.abilities.can_charge_ultra():
		_fill.bg_color = LOCKED
		return "无头 · 戴上动物头开始充能"
	return "移动充能"
