extends SceneTree

const OUTPUT := "res://artifacts/paris-vista"
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(OUTPUT.path_join(label + ".png"))
	if result != OK:
		failures.append("Could not save " + label)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Vista capture needs a graphical renderer.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/TeamMain.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	var vista = main.get_node("Arena/RevolutionSquareArt/ParisVista")
	if not vista.find_children("*", "CollisionObject3D", true, false).is_empty():
		failures.append("Decorative vista participates in physics.")
	var env: Environment = main.get_world_3d().environment
	if not env.fog_enabled or env.fog_mode != Environment.FOG_MODE_DEPTH:
		failures.append("Missing depth fog.")
	await _shot("spawn")
	var player: CharacterActor = main.player
	var controls = main.get_node("PlayerController")
	player.reset_from_out_of_bounds(Vector3(0, 2, 40))
	controls._yaw = PI
	controls._pitch = -0.28
	for tick in 8:
		await physics_frame
	await _shot("quayside")
	var cam: Camera3D = root.get_camera_3d()
	var with_vista := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	vista.hide()
	await _shot("quayside-before")
	print("Front-edge visible draw calls: vista=", with_vista, " hidden=", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	vista.show()
	controls._pitch = -0.02
	for tick in 4:
		await physics_frame
	await _shot("river-skyline")
	for slot in CharacterLoadout.SLOTS:
		player.get_node("Loadout").set_part(slot, "eagle")
	player.reset_from_out_of_bounds(Vector3(0, 36, 24))
	player.add_rune_energy(100)
	var wheel = instance_from_id(player.get_meta(&"ultra_wheel_spinning"))
	wheel._process(wheel.SPIN)
	if not player.request_ultra():
		failures.append("Could not activate eagle flight.")
	controls._pitch = -0.17
	for tick in 24:
		await physics_frame
	for bearing in [["river", 178.0], ["west", 86.0], ["palace", 0.0], ["east", -88.0]]:
		controls._yaw = deg_to_rad(bearing[1])
		for tick in 4:
			await physics_frame
		if not player.is_eagle_air_pose_active() or player.global_position.y < 20.0 or not cam.current:
			failures.append("Flight camera was not active at " + str(bearing[0]))
		await _shot("flight-" + str(bearing[0]))
	print("Flight capture altitude: ", player.global_position.y)
	var split = main.get_node("LocalPlayers")
	# Headless controller devices can be added to a graphical capture even when
	# the OS has focused the automation console instead of the game window.
	split.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if split.join_device(0) and split.join_device(1):
		await process_frame
		await _shot("split")
		split.leave_device(1)
		split.leave_device(0)
	else:
		failures.append("Split cameras did not join.")
	var probe := Camera3D.new()
	main.add_child(probe)
	probe.current = true
	# Render a diagnostic sky. A magenta pixel below the horizontal sightline
	# means that the ground, buildings and hills together left a visible hole.
	var mask := env.duplicate() as Environment
	mask.background_mode = Environment.BG_COLOR
	mask.background_color = Color.MAGENTA
	probe.environment = mask
	for overlay in main.find_children("*", "CanvasLayer", true, false):
		overlay.visible = false
	probe.position = Vector3(0, 54, 32)
	probe.rotation.x = PI * 0.48
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var sky_pixel := root.get_texture().get_image().get_pixel(640, 360)
	print("Overhead diagnostic sky: ", sky_pixel, " current=", root.get_camera_3d() == probe)
	if sky_pixel.r < 0.8 or sky_pixel.b < 0.8 or sky_pixel.g > 0.2:
		await _shot("diagnostic-overhead")
		failures.append("Diagnostic sky color did not render overhead.")
	var samples := 0
	var leaks := 0
	for origin in [Vector3(0, 4, 40), Vector3(-13, 8, -11), Vector3(12, 54, 32)]:
		probe.position = origin
		for step in 8:
			probe.rotation = Vector3(-0.32, step * TAU / 8, 0)
			await process_frame
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			for y in range(72, picture.get_height() - 110, 9):
				for x in range(8, picture.get_width() - 8, 12):
					if probe.project_ray_normal(Vector2(x, y)).y >= -0.035:
						continue
					samples += 1
					var pixel := picture.get_pixel(x, y)
					if pixel.r > 0.8 and pixel.b > 0.8 and pixel.g < 0.2:
						leaks += 1
	print("Below-horizon sky leaks: ", leaks, " / ", samples, " samples, 24 views")
	if leaks > 0 or samples == 0:
		failures.append("Below-horizon sky visible.")
	probe.environment = null
	main.free()
	for issue in failures:
		push_error(issue)
	if failures.is_empty():
		print("PARIS VISTA CAPTURE PASSED")
	quit(0 if failures.is_empty() else 1)
