extends SceneTree

const Game := preload("res://scenes/TeamMain.tscn")
const Players := preload("res://scripts/network/online_players.gd")
var failures: Array[String] = []

class MockSession extends Node:
	enum Phase { PLAYING }
	var phase := Phase.PLAYING
	var picks := []

	func choose(index: int) -> void:
		picks.append(index)

func _initialize() -> void:
	call_deferred("_run")

func _check(valid: bool, reason: String) -> void:
	if not valid:
		failures.append(reason)

func _run() -> void:
	var game := Game.instantiate()
	root.add_child(game)
	game.local_players.free()
	var players := Players.new()
	game.local_players = players
	game.add_child(players)
	players.setup_online(game, 1, [0, 1], -1, false)
	var guest := root.get_node("StreamGuest")
	var session := MockSession.new()
	guest._session = session
	guest._audio = AudioEffectCapture.new()
	var sample := {"keys": ["KeyW", "Space", "KeyR", "Digit2"], "buttons": 1,
		"dx": 25, "dy": -300, "bits": 0, "pad": [0, 0, 0, 0]}
	guest._receive(sample)
	_check(guest._held == 0 and session.picks.is_empty(), "No browser yet.")
	guest._receive({"stream": true})
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	guest._receive(JSON.parse_string(JSON.stringify(sample)))
	var frame: Array = guest._capture_input(players)
	_check(frame[0] == Vector2.UP and frame[2] == 13 and frame[3] == 1, "Keyboard/mouse mapping.")
	_check(is_equal_approx(frame[1].y, 0.55), "Mouse look.")
	guest._receive(sample)
	_check(guest._capture_input(players)[3] == 0 and session.picks == [1], "Repeated one-shot input.")
	sample.keys = []
	sample.buttons = 0
	sample.dy = 0
	sample.dx = 0
	sample.bits = (1 << 15) | (1 << 7) | (1 << 2)
	sample.pad = [1, 0, 0, 1]
	guest._receive(sample)
	frame = guest._capture_input(players)
	_check(frame[0] == Vector2.RIGHT and frame[2] == 2 and frame[3] == 68, "Gamepad mapping.")
	_check(frame[1].y < 1.1 and session.picks == [1, 2], "Gamepad look and choice.")
	guest._last_input -= 401
	frame = guest._capture_input(players)
	_check(frame[0] == Vector2.ZERO and frame[2] == 0, "Stale grip or motion.")
	guest._receive(sample)
	guest._receive({"stream": false})
	frame = guest._capture_input(players)
	_check(frame[0] == Vector2.ZERO and frame[2] == 0 and frame[3] == 0, "Revocation failed.")
	guest._session = root.get_node("OnlineSession")
	session.free()
	game.queue_free()
	# Let the audio thread release the match tracks before exiting the engine.
	await process_frame
	await process_frame
	await create_timer(0.15).timeout
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("PASS stream guest controls and expiry")
	quit(int(not failures.is_empty()))
