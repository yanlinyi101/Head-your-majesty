class_name CharacterLoadout
extends Node

signal slot_changed(slot: String, old_species: String, new_species: String)

const SLOTS := ["head", "fore_left", "fore_right", "hind_left", "hind_right"]
const SPECIES := ["cat", "eagle", "ram", "crab", "frog"]
const NAMES := {"cat": "猫", "eagle": "鹰", "ram": "公羊", "crab": "螃蟹", "frog": "青蛙"}

var _parts := {
	"head": "cat",
	"fore_left": "cat",
	"fore_right": "cat",
	"hind_left": "cat",
	"hind_right": "cat",
}

func get_part(slot: String) -> String:
	return str(_parts.get(slot, ""))

func set_part(slot: String, species: String) -> bool:
	if not SLOTS.has(slot) or (species != "" and not SPECIES.has(species)):
		return false
	var old_species := get_part(slot)
	if old_species == species:
		return true
	_parts[slot] = species
	slot_changed.emit(slot, old_species, species)
	return true

func get_parts() -> Dictionary:
	return _parts.duplicate()

func equip_limb_pair(limbs: String, species: String) -> void:
	if limbs not in ["fore", "hind"] or (species != "" and species not in SPECIES):
		return
	var left_slot := limbs + "_left"
	var right_slot := limbs + "_right"
	var old_left := get_part(left_slot)
	var old_right := get_part(right_slot)
	# Both slots are committed before grabbers and visuals observe either change.
	_parts[left_slot] = species
	_parts[right_slot] = species
	if old_left != species:
		slot_changed.emit(left_slot, old_left, species)
	if old_right != species:
		slot_changed.emit(right_slot, old_right, species)
