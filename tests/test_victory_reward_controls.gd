extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")

class StubRewards extends Node:
	var allowed := false
	var calls: Array[String] = []

	func has_rewards(_actor: CharacterActor) -> bool:
		return allowed

	func activate(_actor: CharacterActor, mode: String) -> bool:
		calls.append(mode)
		return true

	func status_for(_actor: CharacterActor, _profile: String) -> String:
		return "奖励测试状态" if allowed else ""

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := TeamScene.instantiate()
	root.add_child(game)
	await process_frame
	var rewards := StubRewards.new()
	rewards.name = "VictoryRewards"
	game.add_child(rewards)
	var keyboard := game.get_node("PlayerController") as Node
	var pad1_ok: bool = game.local_players.join_device(0)
	var pad2_ok: bool = game.local_players.join_device(1)
	_check(pad1_ok and pad2_ok, "Two independent controller seats can join")
	var pad1 := game.local_players.controllers_by_device[0] as Node
	var pad2 := game.local_players.controllers_by_device[1] as Node
	pad1.pad_profile = "joycon"
	pad2.pad_profile = "pad"

	# No reward: preserve the old immediate camera toggle and normal A jump path.
	rewards.allowed = false
	_send_button(pad1, 0, JOY_BUTTON_LEFT_STICK, true)
	_check(pad1.joycon_looking, "No-reward Joy-Con stick press keeps the old camera toggle")
	_send_button(pad1, 0, JOY_BUTTON_A, true)
	_check(pad1.actor.wants_jump, "No-reward A still reaches normal jump input")
	_send_button(pad1, 0, JOY_BUTTON_A, false)
	_send_button(pad1, 0, JOY_BUTTON_LEFT_STICK, false)

	# Reward: defer camera until release, and consume A/B/X without normal actions.
	pad1._clear_pad_state()
	pad1.actor.wants_jump = false
	_send_button(pad1, 0, JOY_BUTTON_LEFT_SHOULDER, true)
	pad1.joycon_looking = false
	rewards.allowed = true
	_send_button(pad1, 0, JOY_BUTTON_LEFT_STICK, true)
	_check(not pad1.joycon_looking, "Reward-ready stick press does not switch camera immediately")
	_send_button(pad1, 0, JOY_BUTTON_A, true)
	_check(rewards.calls == ["bowling"] and not pad1.actor.wants_jump, "Reward A activates bowling without forwarding jump")
	_check(pad1.is_grab_pressed("grab_left"), "A reward chord does not release an existing left-hand grip")
	_send_button(pad1, 0, JOY_BUTTON_LEFT_STICK, false)
	_check(not pad1._pad_action_pressed("jump"), "Releasing the modifier before A does not leak a held jump or glide")
	_send_button(pad1, 0, JOY_BUTTON_A, false)
	_send_button(pad1, 0, JOY_BUTTON_LEFT_SHOULDER, false)
	_check(not pad1.joycon_looking, "Consumed reward chord does not leave camera mode changed")
	_check(rewards.calls == ["bowling"], "One held reward chord activates only once")

	# A second controller cannot activate the first seat's reward.
	_send_button(pad1, 0, JOY_BUTTON_LEFT_STICK, true)
	_send_button(pad2, 1, JOY_BUTTON_LEFT_STICK, true)
	_send_button(pad2, 1, JOY_BUTTON_X, true)
	_check(rewards.calls == ["bowling", "photo"], "Each controller routes its own reward chord")
	_send_button(pad2, 1, JOY_BUTTON_X, false)
	_check(not pad2.joycon_looking, "A standard pad keeps left-stick movement during a reward chord")
	_send_button(pad1, 0, JOY_BUTTON_LEFT_STICK, false)
	_send_button(pad2, 1, JOY_BUTTON_LEFT_STICK, false)
	await process_frame
	_check(not game.get_node("HUD")._reward_card.visible, "Split screen hides the global reward card")
	game.local_players.leave_device(0)
	game.local_players.leave_device(1)
	await process_frame

	# Keyboard 4 remains a seat-local reward action.
	rewards.calls.clear()
	var key := InputEventKey.new()
	key.keycode = KEY_4
	key.physical_keycode = KEY_4
	key.pressed = true
	keyboard._unhandled_input(key)
	_check(rewards.calls == ["bowling"], "Keyboard 4 activates the keyboard seat reward")
	await process_frame
	_check(game.get_node("HUD")._reward_card.visible and str(game.get_node("HUD")._reward_card_label.text).contains("奖励测试状态"), "Single-player HUD displays the visible reward card")
	game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("VICTORY REWARD CONTROLS PASSED")
	quit(0 if failures.is_empty() else 1)

func _send_button(controller: Node, device: int, button: int, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	controller._unhandled_input(event)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
