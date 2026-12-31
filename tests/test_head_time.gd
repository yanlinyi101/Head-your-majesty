extends SceneTree

const Flow := preload("res://scripts/game/playtest_flow.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for mode in Flow.STAGES:
		change_scene_to_file(Flow.SCENES[mode])
		await scene_changed
		await process_frame
		var game := current_scene
		var rules: MatchController = game.match_controller
		rules.set_process(false)
		var player: CharacterLoadout = game.player.get_node("Loadout")
		var other: CharacterLoadout = game.bot.get_node("Loadout")
		player.set_part("head", "frog")
		other.set_part("head", "eagle")
		rules.advance_match_time(1.5)
		player.set_part("head", "cat")
		other.set_part("head", "ram")
		rules.advance_match_time(1.5)
		other.set_part("head", "")
		rules.advance_match_time(1.0)
		player.set_part("head", "frog")
		rules.advance_match_time(1.5)
		player.set_part("head", "crab")
		rules.advance_match_time(0.25)
		if mode == "crown":
			game._wear_head(game.player)
			_check(game.player.is_carrier, "Player must be crowned at the finish")
		else:
			player.set_part("head", "")
		rules.advance_match_time(20)
		var favorites: Dictionary = rules.finish_match().get("favorite_heads", {})
		_check(favorites.get("player") == "frog", mode + " sums repeated wear and excludes crown and empty time")
		_check(favorites.get("bot_1") == "eagle", mode + " breaks equal time by first worn")
		_check(favorites.get("ally_1") == "", mode + " leaves unused slots empty")
		player.set_part("head", "ram")
		rules.advance_match_time(30)
		_check(rules.finish_match().get("favorite_heads") == favorites, mode + " freezes the result")
		game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("HEAD TIME TESTS PASSED")
	quit(0 if failures.is_empty() else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		failures.append(message)
