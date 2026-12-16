class_name RuneSpawner
extends Node3D

signal rune_collected(actor: CharacterActor, amount: float)

const RuneScript := preload("res://scripts/game/energy_rune.gd")

@export var energy_per_rune := 30.0
@export var spawn_interval := 8.0
@export var max_active_runes := 3
@export var spawn_positions: Array[Vector3] = [Vector3(-3.5, 1.85, 0.0), Vector3(0.0, 1.85, -3.5), Vector3(3.5, 1.85, 0.0)]

var _active_runes: Array[EnergyRune] = []
var _spawning := true
var _time_until_spawn := 8.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_time_until_spawn = maxf(0.1, spawn_interval)
	_spawn_rune()

func _process(delta: float) -> void:
	if not _spawning:
		return
	_prune_runes()
	_time_until_spawn -= delta
	if _time_until_spawn <= 0.0:
		_time_until_spawn = maxf(0.1, spawn_interval)
		_spawn_rune()

func get_active_runes() -> Array[EnergyRune]:
	_prune_runes()
	return _active_runes.duplicate()

func is_spawning() -> bool:
	return _spawning

func stop_spawning() -> void:
	_spawning = false
	set_process(false)
	for rune in _active_runes:
		if is_instance_valid(rune):
			rune.queue_free()
	_active_runes.clear()

func _spawn_rune() -> void:
	_prune_runes()
	if not _spawning or _active_runes.size() >= max_active_runes or spawn_positions.is_empty():
		return
	var available_positions: Array[int] = []
	for index in range(spawn_positions.size()):
		var occupied := false
		for active_rune in _active_runes:
			if active_rune.global_position.distance_to(spawn_positions[index]) < 1.25:
				occupied = true
				break
		if not occupied:
			available_positions.append(index)
	if available_positions.is_empty():
		return
	var rune: EnergyRune = RuneScript.new()
	rune.energy_amount = energy_per_rune
	add_child(rune)
	var position_index: int = available_positions[_rng.randi_range(0, available_positions.size() - 1)]
	rune.global_position = spawn_positions[position_index]
	rune.collected.connect(_on_rune_collected.bind(rune))
	_active_runes.append(rune)

func _on_rune_collected(actor: CharacterActor, amount: float, rune: EnergyRune) -> void:
	_active_runes.erase(rune)
	rune_collected.emit(actor, amount)

func _prune_runes() -> void:
	_active_runes = _active_runes.filter(func(rune: EnergyRune): return is_instance_valid(rune) and not rune.is_queued_for_deletion())
