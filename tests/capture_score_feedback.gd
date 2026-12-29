extends SceneTree

const Flow := preload("res://scripts/game/playtest_flow.gd")
const OUTPUT := "res://artifacts/score-feedback/"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	set_meta(Flow.ACTIVE, Flow.SCENES.photo)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	root.size = Vector2i(1440, 810)
	var game := await _start("crown", 1)
	var rules: MatchController = game.match_controller
	game._wear_head(game.bot)
	rules.advance_match_time(20.0)
	await process_frame
	await process_frame
	game.king_head.detach_from_carrier(Vector3.ZERO)
	game._wear_head(game.player)
	rules.advance_match_time(20.0)
	await create_timer(1.9).timeout
	rules.advance_match_time(1.35)
	await _shot("reversal", 5)
	rules.advance_match_time(3.0)
	await create_timer(0.9).timeout
	rules.advance_match_time(1.0)
	await _shot("milestone", 5)
	rules.advance_match_time(57.0)
	for member in game.local_players.members:
		game.get_node("PartPicks")._on_chosen(member.actor.participant_id, 0)
	await create_timer(2.2).timeout
	rules.advance_match_time(1.3)
	await _shot("goal", 5)
	game.impact_confirmed.emit(game.bot, game.player, 12.0)
	game.player.abilities.ram_crab.contact_blocked.emit(game.bot, game.player)
	rules.advance_match_time(7.0)
	await _shot("result", 55)
	game.free()
	await process_frame
	game = await _start("bowling", 1)
	for n in 4:
		game.match_controller.award_bowling_pin("teal", "player")
	await _shot("pins", 6)
	game.free()
	await process_frame
	game = await _start("delivery", 1)
	var desk: Node3D = game.round_objective
	game.player.reset_from_out_of_bounds(desk.global_position + Vector3(-1.55, 1.06, 0))
	game.get_node("PlayerController")._yaw = -PI / 2.0
	game.player.get_node("Loadout").set_part("head", desk.requested_species)
	await _shot("delivery", 10)
	if game.match_controller.scores.player != 1:
		push_error("Delivery fixture did not score")
		quit(1)
		return
	game.free()
	await process_frame
	game = await _start("photo", 4)
	for actor: CharacterActor in [game.player, game.bot]:
		var dir := -1.0 if actor == game.player else 1.0
		actor.reset_from_out_of_bounds(game.round_objective._station_position() + Vector3(dir, 1.05, 0))
		actor.set_facing_yaw(PI)
		actor.get_node("Loadout").set_part("head", "cat")
	await create_timer(0.32).timeout
	game.round_objective._take_photo()
	await _shot("split-photo", 10)
	game.match_controller.finish_match()
	await _shot("photo-result", 54)
	root.size = Vector2i(960, 540)
	await _shot("small-result", 5)
	game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	print("SCORE CAPTURES COMPLETE")
	quit(0)

func _start(stage: String, players: int) -> Node:
	seed(716)
	set_meta(Flow.HANDOFF, {"winners": {}, "seats": [], "team_size": 3})
	var game: Node = load(Flow.SCENES[stage]).instantiate()
	root.add_child(game)
	game.match_controller.set_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	for device in range(players - 1):
		game.local_players.join_device(device)
	for n in 8:
		await process_frame
	for member in game.local_players.members:
		game.get_node("PartPicks")._on_chosen(member.actor.participant_id, 0)
	game.match_presentation._opening_skip_available = false
	game.match_presentation._cue_remaining = 0
	return game

func _shot(label: String, frames: int) -> void:
	for n in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_png(OUTPUT + label + ".png") != OK:
		push_error(label)
		quit(1)
	print("CAPTURE ", label, " ", image.get_size())
