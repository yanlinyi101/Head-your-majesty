extends SceneTree

const Bindings := preload("res://scripts/util/control_bindings.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.gui_disable_input = false
	var game = load("res://scenes/TeamMain.tscn").instantiate()
	root.add_child(game)
	var panel = game.get_node_or_null("ControlSettings")
	if panel == null:
		push_error("Team playtest has no control settings.")
		quit(1)
		return
	var shortcut := InputEventKey.new()
	shortcut.keycode = KEY_F8
	shortcut.pressed = true
	root.push_input(shortcut, true)
	await process_frame
	if not paused or not panel.get_node("Overlay").visible:
		push_error("Control settings did not pause the match.")
		quit(1)
		return
	if "--isolated-settings" in OS.get_cmdline_user_args():
		if FileAccess.file_exists(Bindings.SAVE_PATH):
			push_error("Expected an empty user directory for the settings test.")
			quit(1)
			return
		panel._start_capture("jump")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_W
		key.pressed = true
		root.push_input(key, true)
		await process_frame
		var saved := ConfigFile.new()
		if saved.load(Bindings.SAVE_PATH) != OK or saved.get_value("keyboard", "jump", 0) != KEY_W or Bindings.keyboard_code("move_forward") != KEY_SPACE:
			push_error("Keyboard capture, conflict swap, or persistence failed.")
			quit(1)
			return
		Bindings._loaded = false
		InputMap.load_from_project_settings()
		Bindings.load_settings()
		if Bindings.keyboard_code("jump") != KEY_W or Bindings.restore("keyboard") != OK or Bindings.keyboard_code("jump") != KEY_SPACE:
			push_error("Settings reload or restore failed.")
			quit(1)
			return
		# Refresh the screen after restoring through the binding service.
		panel._select_profile(2)
		if DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.save_png(OS.get_environment("APPDATA").path_join("controls.png"))
	panel.close_panel()
	if paused or not game.local_players.join_device(0):
		push_error("Closing settings did not restore local play.")
		quit(1)
		return
	var pad = game.local_players.controllers_by_device[0]
	pad.pad_profile = "joycon"
	if not game.local_players.join_device(1):
		push_error("Could not add a second controller to the split screen.")
		quit(1)
		return
	var other_pad = game.local_players.controllers_by_device[1]
	other_pad.pad_profile = "joycon"
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = 0.8
	pad._unhandled_input(event)
	if pad._move_raw.x < 0.7 or pad._look_raw != Vector2.ZERO:
		push_error("Joy-Con stick did not move the player.")
		quit(1)
		return
	var click := InputEventJoypadButton.new()
	click.device = 0
	click.button_index = JOY_BUTTON_LEFT_STICK
	click.pressed = true
	pad._unhandled_input(click)
	event.device = 1
	pad._unhandled_input(event)
	other_pad._unhandled_input(event)
	if pad._look_raw != Vector2.ZERO or other_pad._move_raw.x < 0.7 or other_pad.joycon_looking:
		push_error("Another controller changed the Joy-Con camera.")
		quit(1)
		return
	event.device = 0
	pad._unhandled_input(event)
	if pad._move_raw != Vector2.ZERO or pad._look_raw.x < 0.7:
		push_error("Joy-Con stick did not switch to camera control.")
		quit(1)
		return
	click.button_index = JOY_BUTTON_LEFT_SHOULDER
	pad._unhandled_input(click)
	if not pad.is_grab_pressed("grab_left") or other_pad.is_grab_pressed("grab_left"):
		push_error("Joy-Con shoulder grab did not stay on its own controller.")
		quit(1)
		return
	click.pressed = false
	pad._unhandled_input(click)
	if pad.is_grab_pressed("grab_left"):
		push_error("Joy-Con shoulder release left the hand grabbing.")
		quit(1)
		return
	game.free()
	var practice = load("res://scenes/AbilityPlaytest.tscn").instantiate()
	root.add_child(practice)
	root.push_input(shortcut, true)
	if not paused or not practice.get_node("ControlSettings/Overlay").visible:
		push_error("F8 did not open control settings in the practice arena.")
		quit(1)
		return
	root.push_input(shortcut, true)
	if paused:
		push_error("F8 did not return to practice.")
		quit(1)
		return
	print("CONTROL SETTINGS PASSED")
	quit()
