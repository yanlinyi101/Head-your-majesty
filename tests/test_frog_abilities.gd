extends SceneTree

const FrogAbilitiesScript := preload("res://scripts/characters/frog_abilities.gd")

var failures: Array[String] = []

func _initialize() -> void:
	var frog := FrogAbilitiesScript.new()
	frog.activate_ultra()
	if frog.tongue_uses_remaining != 2:
		failures.append("Activating Frog Ultra must reset the two tongue opportunities.")
	frog.reset()
	if frog.tongue_uses_remaining != 0:
		failures.append("Frog reset must clear tongue opportunities and action lock.")
	frog.queue_free()
	if failures.is_empty():
		print("PASS test_frog_abilities")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
