extends Node

const Flow := preload("res://scripts/game/playtest_flow.gd")
const Lan := preload("res://scripts/network/lan_transport.gd")
const SteamLink := preload("res://scripts/network/steam_transport.gd")
const Replica := preload("res://scripts/network/world_replica.gd")
const Wire := preload("res://scripts/network/playtest_wire.gd")
const Request := Wire.Request
const OnlineMenu := preload("res://scripts/network/match_menu.gd")
const SNAPSHOT_STEP := Replica.STEP
const TIMEOUT_MS := 15000
const LOADING_MS := 60000
enum Phase { OFF, CONNECTING, ROOM, LOADING, PLAYING, RESULT }

signal changed
var phase := Phase.OFF
var steam := SteamLink.new()
var lan := Lan.new()
var transport: Node
var hosting := false
var spectating := false
var stream_guest := 0
var stream_input: Callable
var stream_slots := 0
var _stream_auto := false
var seat := -1
var seats: Array = []
var player_ids := {}
var team_size := Flow.DEFAULT_TEAM_SIZE
var device := -1
var status := ""
var session_id := ""
var round_id := 0
var build := Flow.build_id()
var game: Node
var _world := Replica.new()
var _peers := {} # Private transport handles are never serialized or logged.
var _loaded := {}
var _last_seen := {}
var _last_request := {}
var _next_ping := 0
var _ping_at := 0
var _ping_serial := 0
var _sequence := 0
var _last_event := 0
var _snapshot := 0
var _crown_epoch := 0
var _missed := 0
var _elapsed := 0.0
var _offer_serial := {}
var _sent_cards := {}
var _spin := []
var _deadline := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for link in [steam, lan]:
		link.opened.connect(_opened)
		link.left.connect(_left)
		link.packet.connect(_packet)
		link.failed.connect(func(reason):
			if link == transport:
				leave(reason))
		add_child(link)
	steam.invited.connect(changed.emit)
	_start_stream()

# Streaming workers use a separate handshake on loopback. Each URL maps to a
# fixed seat regardless of process launch order. Normal LAN/Steam clients
# continue to receive the first free seat from their host.
func _start_stream() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		var mode := arg.get_slice("=", 0)
		if mode not in ["--stream-guest", "--stream-host", "--stream-play"]:
			continue
		var number := arg.get_slice("=", 1)
		if number not in ["1", "2", "3", "4"] or (mode == "--stream-play" and number == "4"):
			push_error("Invalid streaming seat count")
			get_tree().quit(1)
			return
		if mode == "--stream-guest":
			stream_guest = int(number)
			get_tree().root.gui_disable_input = true
		else:
			stream_slots = int(number)
			spectating = mode == "--stream-host"
			_stream_auto = args.has("--stream-auto")
		connect_room(stream_guest == 0, false, "127.0.0.1")
		return

func connect_room(as_host: bool, use_steam: bool, address := "") -> void:
	if phase != Phase.OFF:
		return
	phase = Phase.CONNECTING
	hosting = as_host
	transport = steam if use_steam else lan
	status = "正在创建房间…" if hosting else "正在连接房主…"
	_deadline = Time.get_ticks_msec() + TIMEOUT_MS
	changed.emit()
	if as_host and stream_slots > 0:
		lan.host(true)
	elif as_host:
		transport.host()
	elif use_steam:
		steam.join_invite()
	else:
		lan.join_address(address.strip_edges(), stream_guest > 0)

func _opened() -> void:
	if phase != Phase.CONNECTING:
		return
	if hosting:
		session_id = "%08x" % randi()
		phase = Phase.ROOM
		seat = -1 if spectating else 0
		seats = [] if spectating else [0]
		status = "等待好友加入"
		_log("room opened")
		changed.emit()
		if _stream_auto and not spectating:
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--stream-test-id="):
					confirm_id(arg.trim_prefix("--stream-test-id="))
	else:
		_request(Request.HELLO, [build + ("-stream%d" % stream_guest if stream_guest > 0 else "")])

func ids_ready() -> bool:
	return not seats.is_empty() and player_ids.has_all(seats)

func confirm_id(value: String) -> void:
	var id := Flow.clean_id(value)
	if (phase != Phase.ROOM and stream_guest == 0) or seat < 0 or id == "":
		return
	if hosting:
		_set_player_id(seat, id)
	else:
		_request(Request.CONFIRM_ID, [id])

func clear_stream_id() -> void:
	# The worker keeps its seat when the browser disconnects.
	if stream_guest > 0 and phase == Phase.ROOM:
		_request(Request.CLEAR_STREAM_ID)

func _set_player_id(slot: int, id: String) -> void:
	if id == "" or player_ids.get(slot) == id:
		return
	player_ids[slot] = id
	_broadcast("ids", [player_ids])
	changed.emit()
	if _stream_auto and phase == Phase.ROOM and stream_ready() and ids_ready():
		start_round.call_deferred()

func can_set_team_size(value: int) -> bool:
	if not hosting or phase != Phase.ROOM or value < 1 or value > Flow.MAX_TEAM_SIZE:
		return false
	if stream_slots + (0 if spectating else 1) > value * 2:
		return false
	# Keep existing seat IDs stable even when a lower seat has become vacant.
	return seats.is_empty() or seats.max() < value * 2

func set_team_size(value: int) -> void:
	if value == team_size or not can_set_team_size(value):
		return
	if transport == steam and not steam.set_member_limit(value * 2):
		status = "Steam 房间人数更新失败，请重试"
		changed.emit()
		return
	team_size = value
	status = "已切换至 %dv%d" % [value, value]
	_broadcast("seats", [seats, team_size])
	changed.emit()

func _packet(peer: int, data: PackedByteArray) -> void:
	if phase < Phase.ROOM and (hosting or phase == Phase.OFF):
		return
	if hosting:
		_handle_request(peer, data)
	elif peer == 1:
		var fields := Wire.read_message(data)
		# A late unreliable snapshot may belong to a previous roster.
		if not fields.is_empty() and fields[0] == "state" and (phase != Phase.PLAYING or fields[1] != round_id):
			return
		if fields.is_empty() or not Wire.valid_payload(fields[0], fields[3], seat, stream_guest, team_size):
			leave("房主数据异常，请确认双方试玩版本")
			return
		_last_seen[1] = Time.get_ticks_msec()
		_handle_message(fields[0], fields[1], fields[2], fields[3])

func _accept(peer: int, version: String) -> void:
	var reason := ""
	var slot := 1
	if stream_slots > 0:
		slot = version.right(1).to_int() - 1
		var first := 0 if spectating else 1
		if version != build + "-stream%d" % (slot + 1) or slot < first or slot >= first + stream_slots or seats.has(slot):
			reason = "串流席位无效或已占用"
	else:
		while seats.has(slot):
			slot += 1
	if stream_slots == 0 and version != build:
		reason = "版本不一致，请更新到相同的试玩版本"
	elif _peers.has(peer):
		reason = "已加入此房间，请勿重复加入"
	elif phase != Phase.ROOM:
		reason = "比赛已经开始，请等房主返回房间"
	elif slot >= team_size * 2:
		reason = "房间已满，最多 %d 人" % (team_size * 2)
	if reason != "":
		_send(peer, "reject", [reason])
		_log(reason)
		return
	_peers[peer] = slot
	seats.append(slot)
	_last_seen[peer] = Time.get_ticks_msec()
	_send(peer, "welcome", [slot, session_id, seats, team_size])
	_send(peer, "ids", [player_ids])
	_broadcast("seats", [seats, team_size])
	status = "P%d 已加入" % (slot + 1)
	_log(status)
	changed.emit()

func _handle_request(peer: int, data: PackedByteArray) -> void:
	if data.size() < 9 or data.size() > 128:
		return
	var kind := data[0]
	if kind == Request.HELLO:
		_accept(peer, data.slice(9).get_string_from_utf8())
		return
	if not _peers.has(peer):
		return
	var serial := data.decode_u32(5)
	if serial <= _last_request.get(peer, 0):
		return
	_last_request[peer] = serial
	_last_seen[peer] = Time.get_ticks_msec()
	if kind == Request.LEAVE:
		_left(peer)
		return
	if kind == Request.PING:
		_send(peer, "pong", [serial])
		return
	if data.decode_u32(1) != round_id:
		return
	# A browser can reconnect to its own streaming seat during a round.
	if kind == Request.CONFIRM_ID and (phase == Phase.ROOM or stream_slots > 0):
		var body := data.slice(9)
		var value := body.get_string_from_utf8()
		if value.to_utf8_buffer() == body:
			_set_player_id(_peers[peer], Flow.clean_id(value))
		return
	if phase == Phase.ROOM and kind == Request.CLEAR_STREAM_ID and stream_slots > 0:
		if player_ids.erase(_peers[peer]):
			_broadcast("ids", [player_ids])
			changed.emit()
		return
	if phase == Phase.LOADING and kind == Request.LOADED:
		_loaded[peer] = true
		_try_begin()
		return
	if phase != Phase.PLAYING:
		return
	var slot: int = _peers[peer]
	if kind == Request.INPUT and data.size() == 27:
		game.local_players.apply_input(slot, Wire.input(data))
	elif kind == Request.PICK and data.size() == 14 and data.decode_u32(9) == _offer_serial.get(slot, -1):
		game.get_node("PartPicks")._on_chosen(game.actors[slot].participant_id, data[13])

func _request(kind: int, values: Array = []) -> void:
	_sequence += 1
	transport.send(1, Wire.request(kind, round_id, _sequence, values), true)

func _send(peer: int, kind: String, payload: Array) -> void:
	_sequence += 1
	transport.send(peer, Wire.message([kind, round_id, _sequence, payload]), true)

func _broadcast(kind: String, payload: Array) -> void:
	_sequence += 1
	var data := Wire.message([kind, round_id, _sequence, payload])
	for peer in _peers:
		transport.send(peer, data, true)

func _handle_message(kind: String, number: int, serial: int, payload: Array) -> void:
	if kind == "state":
		if phase != Phase.PLAYING or number != round_id or serial <= _snapshot or payload.size() != 2 or payload[0] != _crown_epoch:
			return
		_missed += serial - _snapshot - 1
		_snapshot = serial
		_world.apply(game, payload[1])
		_show_spin()
		return
	if serial <= _last_event:
		return
	_last_event = serial
	if kind == "reject":
		leave(payload[0])
	elif kind == "closed":
		leave("房主已离开，房间已解散")
	elif kind == "welcome" and phase == Phase.CONNECTING:
		seat = payload[0]
		session_id = payload[1]
		seats = payload[2]
		team_size = payload[3]
		round_id = number
		phase = Phase.ROOM
		status = "已连接，等待房主开赛"
		_log("joined")
		changed.emit()
	elif kind == "load" and number == round_id + 1 and phase in [Phase.ROOM, Phase.RESULT]:
		if not ids_ready():
			leave("玩家 ID 尚未确认，无法开赛")
			return
		_load_round()
	elif number != round_id or phase < Phase.ROOM:
		return
	elif kind == "pong":
		if payload[0] == _ping_serial and phase != Phase.LOADING:
			_log("rtt_ms=%d missing_snapshots=%d/%d" % [Time.get_ticks_msec() - _ping_at, _missed, _snapshot])
	elif kind == "ids" and (phase == Phase.ROOM or stream_guest > 0):
		for slot in payload[0]:
			if not seats.has(slot):
				leave("房主发来的玩家 ID 与席位不符")
				return
		player_ids = payload[0]
		changed.emit()
	elif kind == "seats":
		if phase != Phase.ROOM and payload[1] != team_size:
			leave("比赛中不能更改队伍人数")
			return
		for previous in seats:
			if not payload[0].has(previous):
				player_ids.erase(previous)
				if is_instance_valid(game):
					game.local_players.replace_with_bot(previous)
					_log("P%d disconnected -> BOT" % (previous + 1))
		seats = payload[0]
		team_size = payload[1]
		changed.emit()
	elif kind == "play" and phase == Phase.LOADING and is_instance_valid(game):
		_begin()
	elif kind == "room" and phase == Phase.RESULT:
		_back_to_room()
	elif phase == Phase.PLAYING:
		match kind:
			"crown":
				_crown_epoch = payload[0]
				_world.apply(game, payload[1])
			"cards":
				_offer_serial[seat] = payload[0]
				game.get_node("PartPicks").receive_offer(payload[1], payload[2])
			"spin":
				_spin = payload
				_show_spin()
			"result":
				_world.apply(game, payload[0])
				_world.interpolate(1.0)
				game.match_controller._finished = true
				game.match_controller._finish_reason = payload[1].finish_reason
				game.event_log.record("match_finished", payload[1])
				game.match_controller.match_finished.emit(payload[1])

func stream_ready() -> bool:
	return _peers.size() == stream_slots

func start_round() -> void:
	if not hosting or phase not in [Phase.ROOM, Phase.RESULT] or not ids_ready():
		return
	if stream_slots > 0 and not stream_ready():
		return
	if transport == steam:
		steam.set_joinable(false)
	_load_round()
	if phase == Phase.LOADING:
		_broadcast("load", [])

func _load_round() -> void:
	phase = Phase.LOADING
	round_id += 1
	_snapshot = 0
	_crown_epoch = 0
	_ping_serial = 0
	_missed = 0
	_elapsed = 0
	_spin.clear()
	_sent_cards.clear()
	_offer_serial.clear()
	_loaded.clear()
	_world = Replica.new()
	game = null
	_deadline = Time.get_ticks_msec() + LOADING_MS
	get_tree().set_meta(Flow.ACTIVE, Flow.SCENES.crown)
	get_tree().paused = true
	_log("loading")
	if get_tree().change_scene_to_file(Flow.SCENES.crown) != OK:
		leave("比赛场景加载失败")

func scene_ready(main: Node) -> void:
	game = main
	if device >= 0 and not Input.get_connected_joypads().has(device):
		device = -1
	game.local_players.setup_online(game, seat, seats, device, hosting)
	var menu := OnlineMenu.new()
	menu.name = "OnlineMenu"
	game.add_child(menu)
	menu.setup(self)
	game.match_controller.match_finished.connect(_finish)
	game.king_head.worn.connect(_crown_change.bind("crown"))
	game.king_head.loosened.connect(_crown_change.bind("drop"))
	game.king_head.reset_to_center.connect(_crown_change.bind("center", "reset"))
	if not hosting:
		_world.setup(game)
	game.ready.connect(_scene_loaded, CONNECT_ONE_SHOT)

func _crown_change(id: String, action: String) -> void:
	_log(action + " " + id)
	if hosting and phase == Phase.PLAYING:
		# Later unreliable poses cannot skip or undo a transient drop/re-wear.
		_crown_epoch += 1
		_broadcast("crown", [_crown_epoch, _world.capture(game)])

func _scene_loaded() -> void:
	if hosting:
		_loaded[1] = true
		_try_begin()
	else:
		_request(Request.LOADED)

func _try_begin() -> void:
	if phase != Phase.LOADING or not _loaded.has(1):
		return
	for peer in _peers:
		if not _loaded.has(peer):
			return
	_broadcast("play", [])
	_begin()
	sync_cards()

func _begin() -> void:
	phase = Phase.PLAYING
	for peer in _last_seen:
		_last_seen[peer] = Time.get_ticks_msec()
	_next_ping = 0
	get_tree().paused = false
	_log("playing seats=%s" % str(seats))
	changed.emit()

func _finish(result: Dictionary) -> void:
	if phase != Phase.PLAYING:
		return
	phase = Phase.RESULT
	if hosting:
		_broadcast("result", [_world.capture(game), result])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_log("result teams=%s winners=%s" % [str(result.team_scores), str(result.winners)])
	changed.emit()

func return_to_room() -> void:
	if hosting and phase == Phase.RESULT:
		_broadcast("room", [])
		if transport == steam:
			steam.set_joinable(true)
		_back_to_room()

func _back_to_room() -> void:
	phase = Phase.ROOM
	game = null
	status = "已返回房间，可轮换队员"
	get_tree().change_scene_to_file(Flow.MENU)

func sync_cards() -> void:
	if not hosting or phase != Phase.PLAYING:
		return
	var picks := game.get_node("PartPicks") as Node
	for peer in _peers:
		var slot: int = _peers[peer]
		var id: String = game.actors[slot].participant_id
		var cards: Array = picks.offers.get(id, [])
		var count: int = picks.pending.get(id, 0)
		if _sent_cards.get(slot) == [cards, count]:
			continue
		_sent_cards[slot] = [cards.duplicate(true), count]
		_offer_serial[slot] = _offer_serial.get(slot, 0) + 1
		_send(peer, "cards", [_offer_serial[slot], cards, count])

func choose(index: int) -> void:
	if phase == Phase.PLAYING and _offer_serial.has(seat):
		_request(Request.PICK, [_offer_serial[seat], index])

func send_spin(actor: CharacterActor, arcs: Dictionary, winner: String, angle: float) -> void:
	var peer: Variant = _peers.find_key(actor.get_meta(&"online_seat"))
	if peer == null:
		return
	_send(peer, "spin", [arcs, winner, angle])
	# The presentation normally holds the activation lock. No remote wheel is drawn here.
	actor.set_meta(&"ultra_wheel_spinning", true)
	var timer := get_tree().create_timer(preload("res://scripts/ui/ultra_wheel.gd").SPIN, false)
	timer.timeout.connect(actor.remove_meta.bind(&"ultra_wheel_spinning"))

func _show_spin() -> void:
	if _spin.is_empty() or game.player.abilities.state.stored_species != _spin[1]:
		return
	var arcs: Dictionary[String, Vector2] = {}
	arcs.assign(_spin[0])
	game._on_ultra_drawn(arcs, _spin[1], _spin[2], game.player)
	_spin.clear()

func _physics_process(_delta: float) -> void:
	if phase != Phase.PLAYING:
		return
	if hosting:
		game.local_players.expire_inputs(Time.get_ticks_msec())
	else:
		var frame: Array = []
		if stream_guest == 0:
			frame = game.local_players.capture_input()
		elif stream_input.is_valid():
			frame = stream_input.call(game.local_players)
		if not frame.is_empty():
			_request(Request.INPUT, frame)

func _process(delta: float) -> void:
	if phase == Phase.OFF:
		return
	var now := Time.get_ticks_msec()
	if phase == Phase.CONNECTING:
		if now >= _deadline:
			leave("连接超时，请确认双方版本、网络及房间状态")
		return
	if not hosting and phase != Phase.LOADING and now >= _next_ping:
		_next_ping = now + 3000
		_ping_at = now
		_request(Request.PING)
		_ping_serial = _sequence
	if phase == Phase.LOADING:
		if now >= _deadline:
			if hosting:
				for peer in _peers.keys():
					if not _loaded.has(peer):
						_send(peer, "reject", ["场景加载超时，请重新加入"])
						_left(peer)
			else:
				leave("等待开赛超时，请重新加入")
		return
	for peer in _last_seen.keys():
		if now - _last_seen[peer] > TIMEOUT_MS:
			if not hosting:
				leave("房主已离开或连接超时")
				return
			_send(peer, "reject", ["连接超时，请重新加入"])
			_left(peer)
	if phase != Phase.PLAYING:
		return
	if not hosting:
		_world.interpolate(delta)
		return
	_elapsed += delta
	if _elapsed >= SNAPSHOT_STEP and not _peers.is_empty():
		_elapsed = fmod(_elapsed, SNAPSHOT_STEP)
		_snapshot += 1
		var data := Wire.message(["state", round_id, _snapshot, [_crown_epoch, _world.capture(game)]])
		for peer in _peers:
			transport.send(peer, data, false)

func _left(peer: int) -> void:
	if not hosting or not _peers.has(peer):
		return
	var slot: int = _peers[peer]
	_peers.erase(peer)
	_loaded.erase(peer)
	_last_seen.erase(peer)
	_last_request.erase(peer)
	seats.erase(slot)
	player_ids.erase(slot)
	if is_instance_valid(game):
		game.local_players.replace_with_bot(slot)
	status = "P%d 已离开，电脑补位" % (slot + 1)
	_log(status)
	_broadcast("seats", [seats, team_size])
	changed.emit()
	_try_begin()

func leave(reason := "") -> void:
	if phase == Phase.OFF:
		return
	var was_in_game := phase >= Phase.LOADING
	if hosting:
		_broadcast("closed", [])
	elif seat >= 0:
		_request(Request.LEAVE)
	_log("leave " + reason)
	phase = Phase.OFF
	transport.close()
	transport = null
	status = reason
	_peers.clear()
	_last_seen.clear()
	_last_request.clear()
	seats.clear()
	player_ids.clear()
	seat = -1
	team_size = Flow.DEFAULT_TEAM_SIZE
	session_id = ""
	round_id = 0
	_last_event = 0
	_sequence = 0
	_next_ping = 0
	game = null
	_world = Replica.new()
	hosting = false
	if stream_guest > 0 or stream_slots > 0:
		get_tree().quit(1 if reason != "" else 0)
		return
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if was_in_game:
		get_tree().change_scene_to_file(Flow.MENU)
	changed.emit()

func _log(event: String) -> void:
	print("[online] %s room=%s P%d round=%d %s" % [build, session_id, seat + 1, round_id, event])
