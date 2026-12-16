extends SceneTree

const TEAM := "res://scenes/TeamMain.tscn"
const BOWLING := "res://scenes/RoyalBowling.tscn"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file(TEAM)
	await scene_changed
	if not await _switch(KEY_F4, BOWLING):
		return
	var game := current_scene
	var rules: MatchController = game.match_controller
	var field := game.get_node("RoyalBowling")
	if rules.match_mode != "bowling" or game.actors.size() != 4 or field.get_pins().size() != 20:
		_fail("The 2v2 match did not open with two ten-pin racks")
		return
	if game.king_head.visible or game.king_head.can_be_grabbed() or game.has_node("KingHead/HeadDirectionMarker"):
		_fail("The crown was active during the preliminary")
		return
	if not game.local_players.join_device(17) or game.local_players.members.size() != 2:
		_fail("A local player could not take a bowling BOT seat")
		return
	game.local_players.leave_device(17)
	rules.award_bowling_pin("coral")
	rules.advance_match_time(rules.match_time_remaining)
	var result := rules.finish_match()
	if result.team_scores.teal != 1 or result.has("final_start_points") or not game.hud.result_shade.visible:
		_fail("The defending team's opponent did not win the preliminary on time")
		return
	if not await _switch(KEY_F5, BOWLING):
		return
	if current_scene.match_controller._finished or current_scene.match_controller.team_scores != {"coral": 0, "teal": 0}:
		_fail("F5 did not reset the bowling match")
		return
	if not await _switch(KEY_F4, TEAM):
		return
	if current_scene.match_controller.match_mode != "crown" or not current_scene.king_head.visible:
		_fail("F4 did not restore the crown match")
		return
	print("BOWLING MODE SWITCH PASSED: F4 entry and return, 2v2, local seat, result, F5 replay")
	quit(0)

func _switch(key: Key, path: String) -> bool:
	var previous := current_scene.get_instance_id()
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	for frame in 25:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != previous and current_scene.scene_file_path == path:
			return true
	_fail("Mode key %s did not open %s" % [OS.get_keycode_string(key), path])
	return false

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
