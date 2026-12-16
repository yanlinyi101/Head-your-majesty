extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const OUT_DIR := "res://artifacts/revolution-square-playtest-2026-11-26"

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Revolution Square capture requires a graphical Godot display.")
		quit(1)
		return
	var size := Vector2i(1280, 720)
	DisplayServer.window_set_size(size)
	get_root().size = size
	var main: Node3D = TeamScene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	var output_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_dir)
	await _save_frame(output_dir, "default-spawn-1280x720.png")
	var overview := Camera3D.new()
	overview.name = "AcceptanceOverviewCamera"
	main.add_child(overview)
	overview.global_position = Vector3(0.0, 24.0, 45.0)
	overview.look_at(Vector3(0.0, 1.0, 10.0), Vector3.UP)
	overview.current = true
	await process_frame
	await _save_frame(output_dir, "overview-high-front-1280x720.png")
	var player := main.get_node("Player") as CharacterActor
	for slot in CharacterLoadout.SLOTS:
		player.get_node("Loadout").set_part(slot, "eagle")
	player.reset_from_out_of_bounds(Vector3(0.0, 8.0, 4.0))
	player.add_rune_energy(100.0)
	var wheel = instance_from_id(player.get_meta(&"ultra_wheel_spinning"))
	wheel._process(wheel.SPIN)
	if not player.request_ultra():
		push_error("Could not start real eagle Ultra flight for capture.")
		quit(1)
		return
	var player_controller := main.get_node("PlayerController")
	player_controller._move_raw = Vector2(0.0, -1.0)
	for _frame in range(65):
		await physics_frame
	if not player.is_eagle_air_pose_active() or player.global_position.y <= 2.8:
		push_error("Real eagle flight did not become airborne before capture: pose=%s y=%.3f" % [player.is_eagle_air_pose_active(), player.global_position.y])
		quit(1)
		return
	var flight_camera := player.get_node("CameraPivot/CameraSpringArm/Camera3D") as Camera3D
	flight_camera.current = true
	await _save_frame(output_dir, "flight-view-1280x720.png")
	var local_players := main.get_node("LocalPlayers") as LocalPlayers
	if local_players == null or not local_players.join_device(0) or not local_players.join_device(1):
		push_error("Could not establish two real local-player viewports for split capture.")
		quit(1)
		return
	await process_frame
	await _save_frame(output_dir, "split-screen-2pads-1280x720.png")
	local_players.leave_device(1)
	local_players.leave_device(0)
	await process_frame
	main.free()
	await process_frame
	# Use a fresh fixture: prior Ultra and split-player state must not affect BOT behavior.
	main = TeamScene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	var natural_head := main.get_node("KingHead")
	var natural_carrier_seen := false
	for _frame in range(1800):
		await physics_frame
		var live_carrier: String = main.get_node("MatchController").current_carrier_id
		if live_carrier != "" and live_carrier != "player":
			natural_carrier_seen = true
	var carrier: String = main.get_node("MatchController").current_carrier_id
	await process_frame
	await _save_frame(output_dir, "bot-run-claim-1280x720.png")
	print("REVOLUTION SQUARE CAPTURED output=%s head_state=%s carrier=%s bot_carrier_seen=%s" % [output_dir, natural_head.state, carrier, natural_carrier_seen])
	main.free()
	quit(0)

func _save_frame(output_dir: String, filename: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s" % [output_dir, filename]
	if get_root().get_texture().get_image().save_png(path) != OK:
		push_error("Failed to save revolution-square frame: %s" % path)
		quit(1)
	else:
		print("CAPTURED ", path)
