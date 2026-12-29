class_name UltraState
extends RefCounted

signal drawn(arcs: Dictionary[String, Vector2], winner: String, stop_angle: float)
signal released

enum GrabOutcome { GRAB_ALLOWED, MISSED, NEED_FREE_HAND, CHANCE_USED, NOT_EAGLE }

# Four tickets for the head and two for each pair. A legacy asymmetric pair
# still splits its two tickets; unoccupied slots contribute no tickets.
const DRAW_SLOTS := ["head", "head", "head", "head", "fore_left", "fore_right", "hind_left", "hind_right"]

var energy_threshold: float
var cat_duration: float
var eagle_duration: float
var energy := 0.0
var stored_species := ""
var active_species := ""
var active_time_remaining := 0.0
var crowned := false
var eagle_grab_chance_used := false

var _rng := RandomNumberGenerator.new()

func _init(threshold: float = 100.0, cat_effect_duration: float = 8.0, eagle_effect_duration: float = 8.0, seed_value: Variant = null) -> void:
	energy_threshold = threshold
	cat_duration = cat_effect_duration
	eagle_duration = eagle_effect_duration
	if seed_value == null:
		_rng.randomize()
	else:
		_rng.seed = int(seed_value)

func can_charge(parts: Dictionary) -> bool:
	return can_charge_head(str(parts.get("head", "")))

func can_charge_head(head_species: String) -> bool:
	return head_species in CharacterLoadout.SPECIES and not crowned and stored_species == ""

# Caller verifies active movement and rune energy before passing a positive amount.
func add_energy(amount: float, parts: Dictionary) -> void:
	if amount <= 0.0 or not can_charge(parts):
		return
	energy = minf(energy + amount, energy_threshold)
	if energy >= energy_threshold:
		var tickets := _draw_tickets(parts)
		# Sample the center of one of 2^32 equal angular steps around the entire wheel.
		var stop_angle := TAU * (_rng.randi() + 0.5) / 4294967296.0
		var arcs: Dictionary[String, Vector2] = {}
		var used := 0
		for species: String in CharacterLoadout.SPECIES:
			var count := tickets.count(species)
			if count == 0:
				continue
			var arc := Vector2(TAU * used / tickets.size(), TAU * (used + count) / tickets.size())
			arcs[species] = arc
			if stop_angle >= arc.x and stop_angle < arc.y:
				stored_species = species
			used += count
		drawn.emit(arcs, stored_species, stop_angle)

func resolve_species(parts: Dictionary, roll_index: int) -> String:
	var tickets := _draw_tickets(parts)
	return "" if tickets.is_empty() else tickets[posmod(roll_index, tickets.size())]

func _draw_tickets(parts: Dictionary) -> Array[String]:
	var eligible: Array[String] = []
	for slot in DRAW_SLOTS:
		var species := str(parts.get(slot, ""))
		if species in CharacterLoadout.SPECIES:
			eligible.append(species)
	return eligible

func release() -> bool:
	if crowned or stored_species == "" or active_species != "":
		return false
	active_species = stored_species
	active_time_remaining = cat_duration if active_species == "cat" else eagle_duration if active_species == "eagle" else 8.0
	stored_species = ""
	energy = 0.0
	eagle_grab_chance_used = false
	released.emit()
	return true

func tick(delta: float) -> void:
	if active_species == "" or delta <= 0.0:
		return
	active_time_remaining = maxf(active_time_remaining - delta, 0.0)
	if active_time_remaining == 0.0:
		end_active_effect()

func set_crowned(value: bool) -> void:
	crowned = value
	if crowned:
		end_active_effect()

func end_active_effect() -> void:
	active_species = ""
	active_time_remaining = 0.0
	eagle_grab_chance_used = false

func blocks_legitimacy() -> bool:
	return active_species != ""

func try_eagle_grab(target_available: bool, left_hand_full: bool, right_hand_full: bool) -> GrabOutcome:
	if active_species != "eagle":
		return GrabOutcome.NOT_EAGLE
	if eagle_grab_chance_used:
		return GrabOutcome.CHANCE_USED
	if left_hand_full and right_hand_full:
		return GrabOutcome.NEED_FREE_HAND
	eagle_grab_chance_used = true
	return GrabOutcome.GRAB_ALLOWED if target_available else GrabOutcome.MISSED
