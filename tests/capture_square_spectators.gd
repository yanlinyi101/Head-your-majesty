extends SceneTree

# Run with --fixed-fps 30. Pass -- split to go from two to four local views.
const TeamScene := preload("res://scenes/TeamMain.tscn")

func _initialize() -> void:
	call_deferred("_record")

func _record() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	var main = TeamScene.instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	var split := "split" in OS.get_cmdline_user_args()
	var output := ProjectSettings.globalize_path("res://artifacts/square-spectators/frames-" + ("split" if split else "single"))
	DirAccess.make_dir_recursive_absolute(output)
	var reactions: Array[String] = []
	main.get_node("SpectatorDirector").reaction_started.connect(func(kind: String):
		reactions.append(kind)
		print("CROWD EVENT ", kind, " engine_frame=", Engine.get_process_frames()))
	if split:
		main.local_players.join_device(701)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
		brain.actor.set_move_direction(Vector3.ZERO)
	var player: CharacterActor = main.player
	var opponent: CharacterActor = main.bot
	var team_positions := [Vector3(7.3, 2.48, -9.5), Vector3(8.4, 2.48, -12.8), Vector3(5.4, 2.48, -11.8), Vector3(3.8, 2.48, -12.5)]
	for i in main.actors.size():
		main.actors[i].reset_from_out_of_bounds(team_positions[i])
	_aim(main)
	for frame in range(540):
		await process_frame
		match frame:
			45:
				main._wear_head(opponent)
			120:
				main._on_lunge_hit(player, opponent, 10.0)
			165:
				main._wear_head(player)
			305:
				if split:
					main.local_players.join_device(702)
					main.local_players.join_device(703)
					_aim(main)
			340:
				main._on_lunge_hit(opponent, player, 10.0)
			390:
				main._wear_head(opponent)
		if frame in [60, 126, 270, 349, 500]:
			print("frame=", frame, " carrier=", main.king_head.carrier_id, " teams=", main.match_controller.team_scores)
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		if picture.get_size() != Vector2i(1280, 720) or picture.save_jpg(output + "/%04d.jpg" % frame, 0.94) != OK:
			push_error("Could not save a 1280×720 gameplay frame")
			quit(1)
			return
	print("CROWD RECORDING COMPLETE split=", split)
	quit(0 if "drop" in reactions and "reversal" in reactions else 1)

func _aim(main: Node) -> void:
	for member in main.local_players.members:
		var actor: CharacterActor = member.actor
		var direction := Vector3(13, 3, -16) - actor.global_position
		member.controller._yaw = atan2(-direction.x, -direction.z)
		member.controller._pitch = -0.085
