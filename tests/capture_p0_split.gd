extends SceneTree

const Flow := preload("res://scripts/game/playtest_flow.gd")
const OUTPUT := "res://artifacts/p0-2026-12-13/hud/screens/"
const TV := preload("res://scripts/ui/tv_graphics.gd")
var failures: Array[String] = []
var prefix := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	set_meta(Flow.ACTIVE, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	for resolution in [Vector2i(1440, 810), Vector2i(1920, 1080)]:
		root.size = resolution
		await process_frame
		for count in [4, 2]:
			prefix = OUTPUT + "%dx%d-%dp-" % [resolution.x, resolution.y, count]
			await _crown(count)
			await _photo(count)
	for message in failures:
		push_error(message)
	OS.delay_msec(400)
	await process_frame
	if failures.is_empty():
		print("PASS 20 split-screen captures, crown seat, actual print and HUD bounds")
	quit(0 if failures.is_empty() else 1)

func _start(stage: String, count: int) -> Node:
	seed(716)
	var game: Node = load(Flow.SCENES[stage]).instantiate()
	root.add_child(game)
	for device in range(count - 1):
		if not game.local_players.join_device(device):
			failures.append("Join failed %d" % device)
	for frame in 6:
		await process_frame
	return game

func _crown(count: int) -> void:
	var game := await _start("crown", count)
	await _capture(game, "opening")
	game.match_presentation._opening_skip_available = false
	game.match_presentation._cue_remaining = 0
	game._wear_head(game.bot)
	game.match_controller.advance_match_time(5.0)
	var opponent: CharacterActor = game.get_node("bot_2")
	opponent.get_node("Loadout").set_part("head", "cat")
	opponent.abilities.state.stored_species = "cat"
	opponent.abilities.state.release()
	await _capture(game, "pick-ultra")
	for member: Dictionary in game.local_players.members:
		game.get_node("PartPicks")._on_chosen(member.actor.participant_id, 0)
	await _capture(game, "crown")
	game.free()
	await process_frame

func _photo(count: int) -> void:
	var game := await _start("photo", count)
	await _capture(game, "photo-opening")
	game.match_presentation._opening_skip_available = false
	game.match_presentation._cue_remaining = 0
	for actor: CharacterActor in [game.player, game.bot]:
		var direction := -1.0 if actor == game.player else 1.0
		actor.reset_from_out_of_bounds(game.round_objective._station_position() + Vector3(direction, 1.05, 0))
		actor.set_facing_yaw(PI)
		actor.get_node("Loadout").set_part("head", "cat")
	for frame in 8:
		await process_frame
	game.round_objective._take_photo()
	for frame in 14:
		await process_frame
	if not game.round_objective.review.visible:
		failures.append("Actual print did not appear")
	await _capture(game, "print")
	game.free()
	await process_frame

func _capture(game: Node, title: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := prefix + title + ".png"
	var strip: Control = game.hud.get_node("Root/BroadcastScore")
	print(path, " ", image.get_size(), " ", strip.stage, " ", strip.status, " ", strip.left_score, ":", strip.right_score)
	if image.save_png(path) != OK or not path.contains("%dx%d" % [image.get_width(), image.get_height()]):
		failures.append("Wrong screenshot resolution: " + path)
	if title == "pick-ultra" and (not strip.status.contains("青绿队 P3") or strip.right_score != 5 or game.local_players.members[0].overlay._opponent != game.get_node("bot_2")):
		failures.append("Wrong live score " + path)
	if game.round_objective != null and (strip.target != "" or strip.status.is_empty()):
		failures.append("Missing photo objective or stray crown target " + path)
	var cue: Control = game.match_presentation.get_node("PresentationRoot/CueCard")
	var panels: Array = game.get_node("PartPicks").panel._root.get_children()
	if title != "crown" and panels.size() != game.local_players.members.size():
		failures.append("Missing seat offer " + path)
	if cue.visible:
		panels.append(cue)
	if game.round_objective != null and game.round_objective.review.visible:
		panels.append(game.round_objective.review)
	if game.hud.get_node("Root/PromptCard").visible:
		panels.append(game.hud.get_node("Root/PromptCard"))
	for i in panels.size():
		var rect: Rect2 = panels[i].get_global_rect()
		for member: Dictionary in game.local_players.members:
			var view: Rect2 = member.overlay.get_global_rect()
			var scale := TV.scale_for(view.size)
			var personal := Rect2(view.end - (member.overlay.PERSONAL_SIZE + Vector2(30, 32)) * scale, member.overlay.PERSONAL_SIZE * scale)
			var badge := Rect2(view.position.x + 30 * scale, view.end.y - 70 * scale, member.overlay.TEAM_BADGE_WIDTH * scale, 38 * scale)
			if rect.intersects(personal) or rect.intersects(badge):
				failures.append("Seat or Ultra occluded by %s in %s" % [panels[i].name, path])
		for j in range(i):
			if rect.intersects(panels[j].get_global_rect()):
				failures.append("%s overlap %s %s vs %s %s" % [path, panels[i].name, rect, panels[j].name, panels[j].get_global_rect()])
