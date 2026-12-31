extends Node

# One local guest per browser. Only the Godot render target and Master audio
# are sent to the encoder. Inputs go directly to the existing LAN input frame.
const SIZE := Vector2i(1280, 720)
const MARK_POSITIONS := [Vector2(40, 148), Vector2(1060, 424), Vector2(1020, 158), Vector2(68, 432)]
const Controller := preload("res://scripts/characters/player_controller.gd")
const Flow := preload("res://scripts/game/playtest_flow.gd")
const PRESS_KEYS := ["Space", "KeyC", "KeyE", "KeyQ", "KeyF", "KeyA", "KeyD"]
const PRESS_BUTTONS := [0, 1, 2, 3, 5] # Standard browser gamepad A, B, X, Y, RB.
const PICK_BUTTONS := [14, 12, 15] # D-pad left, up, right.

var _session: Node
var _peer: StreamPeerTCP
var _audio: AudioEffectCapture
var _mark: Label
var _active := false
var _pending_id := ""
var _pending: Array[PackedByteArray] = []
var _line := ""
var _move := Vector2.ZERO
var _look := Vector2.ZERO
var _mouse := Vector2.ZERO
var _held := 0
var _down := 0
var _presses := 0
var _choices := 0
var _last_input := 0

func _ready() -> void:
	set_process(false)
	_session = get_node("/root/OnlineSession")
	if _session.stream_guest == 0:
		return
	var port := 0
	var code := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stream-port="):
			port = int(arg.get_slice("=", 1))
		if arg.begins_with("--stream-mark="):
			code = arg.get_slice("=", 1).left(12)
	if port == 0:
		return
	_peer = StreamPeerTCP.new()
	if _peer.connect_to_host("127.0.0.1", port) != OK or AudioServer.get_mix_rate() != 44100:
		push_error("Stream guest requires the local encoder and 44100 Hz audio")
		get_tree().quit(1)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	_session.stream_input = _capture_input
	_audio = AudioEffectCapture.new()
	AudioServer.add_bus_effect(0, _audio)
	var overlay := CanvasLayer.new()
	overlay.layer = 120
	add_child(overlay)
	_mark = Label.new()
	_mark.text = "内测 · P%d · %s" % [_session.stream_guest, code]
	_mark.theme = preload("res://assets/ui/playtest_theme.tres")
	_mark.add_theme_font_size_override("font_size", 16)
	_mark.add_theme_constant_override("outline_size", 4)
	_mark.modulate.a = 0.57
	overlay.add_child(_mark)
	RenderingServer.frame_post_draw.connect(_capture_frame)

func _process(_delta: float) -> void:
	_peer.poll()
	if _peer.get_status() == StreamPeerTCP.STATUS_CONNECTING:
		return
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		get_tree().quit()
		return
	var available := mini(_peer.get_available_bytes(), 16384)
	if available > 0:
		_line += _peer.get_utf8_string(available)
		var lines := _line.split("\n")
		_line = lines[-1] if lines[-1].length() < 2048 else ""
		for i in lines.size() - 1:
			var state = JSON.parse_string(lines[i])
			if state is Dictionary:
				_receive(state)
	if _pending_id != "" and _session.phase >= _session.Phase.ROOM:
		_session.confirm_id(_pending_id)
		_pending_id = ""
	_mark.position = MARK_POSITIONS[int(Time.get_ticks_msec() / 9000.0) % MARK_POSITIONS.size()]
	_flush()

func _capture_frame() -> void:
	if not _active or not _pending.is_empty():
		return
	var image := get_viewport().get_texture().get_image()
	if image == null or image.get_size() != SIZE:
		return
	var count := _audio.get_frames_available()
	if count > 0:
		_queue(2, _audio.get_buffer(count).to_byte_array()) # Stereo float32 LE.
	image.convert(Image.FORMAT_RGB8)
	_queue(1, image.get_data())
	_flush()

func _queue(kind: int, bytes: PackedByteArray) -> void:
	var header := PackedByteArray([kind, 0, 0, 0, 0])
	header.encode_u32(1, bytes.size())
	_pending.append(header)
	_pending.append(bytes)

# At most one frame in flight. Skip captures rather than blocking the game
# loop if the local encoder falls behind.
func _flush() -> void:
	while not _pending.is_empty():
		var chunk := _pending[0]
		var sent := _peer.put_partial_data(chunk)
		if sent[0] != OK:
			get_tree().quit(1)
			return
		if sent[1] < chunk.size():
			if sent[1] > 0:
				_pending[0] = chunk.slice(sent[1])
			return
		_pending.pop_front()

func _receive(state: Dictionary) -> void:
	if state.has("stream"):
		_active = state.stream == true
		_pending_id = ""
		if not _active:
			_session.clear_stream_id()
		else:
			_pending_id = Flow.clean_id(state.player_id)
		if _active and state.has("mark"):
			_mark.text = "内测 · P%d · %s" % [_session.stream_guest, state.mark]
		_audio.clear_buffer()
		_reset_input()
		return
	if not _active or _session.phase != _session.Phase.PLAYING:
		return
	var keys: Array = state.keys
	var pad: Array = state.pad
	var bits := int(state.bits)
	_last_input = Time.get_ticks_msec()
	var axis := Vector2(int("KeyD" in keys) - int("KeyA" in keys), int("KeyS" in keys) - int("KeyW" in keys))
	_move = (axis + _stick(pad[0], pad[1])).limit_length()
	_look = _stick(pad[2], pad[3])
	_mouse += Vector2(state.dx, state.dy).limit_length(1600.0)
	_held = (int(state.buttons) & 3) | ((bits >> 6) & 3)
	if "KeyR" in keys or bits & (1 << 4):
		_held |= 4
	var down := 0
	for i in PRESS_KEYS.size():
		if PRESS_KEYS[i] in keys or (i < PRESS_BUTTONS.size() and bits & (1 << PRESS_BUTTONS[i])):
			down |= 1 << i
	if _move.x < -0.55:
		down |= 1 << 5
	elif _move.x > 0.55:
		down |= 1 << 6
	if down & 1:
		_held |= 8
	_presses |= down & ~_down
	_down = down
	var choices := 0
	for i in PICK_BUTTONS.size():
		if "Digit%d" % (i + 1) in keys or bits & (1 << PICK_BUTTONS[i]):
			choices |= 1 << i
			if not (_choices & (1 << i)):
				_session.choose(i)
	_choices = choices

func _stick(x: float, y: float) -> Vector2:
	var value := Vector2(x, y)
	return Vector2.ZERO if value.length() < Controller.PAD_DEADZONE else value.limit_length()

func _reset_input() -> void:
	_move = Vector2.ZERO
	_look = Vector2.ZERO
	_mouse = Vector2.ZERO
	_held = 0
	_down = 0
	_presses = 0
	_choices = 0

func _capture_input(players: Node) -> Array:
	if Time.get_ticks_msec() - _last_input >= 400:
		_reset_input()
	var controller: Controller = players._local
	var look := _mouse * controller.mouse_sensitivity + _look * Controller.PAD_LOOK_SPEED * get_physics_process_delta_time()
	controller._yaw = wrapf(controller._yaw - look.x, -PI, PI)
	controller._pitch = clampf(controller._pitch - look.y, controller._minimum_look_pitch(), 1.1)
	controller._update_camera(0.0)
	var frame := [_move, Vector2(controller._yaw, controller._pitch), _held, _presses]
	_presses = 0
	_mouse = Vector2.ZERO
	return frame
