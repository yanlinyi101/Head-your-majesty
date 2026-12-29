extends Node

# SteamIDs stay inside this adapter. The room only sees transient peer numbers.
signal invited
signal opened
signal joined(peer: int)
signal left(peer: int)
signal packet(peer: int, data: PackedByteArray)
signal failed(reason: String)

const LOBBY_PRIVATE := 0
const Flow := preload("res://scripts/game/playtest_flow.gd")
const RELIABLE_NO_NAGLE := 9
const UNRELIABLE_NO_NAGLE := 1
const SUCCESS := 1
const MEMBER_ENTERED := 1
const ROOM_FULL := 4
const NO_STEAM := "请登录 Steam，从库中启动已获资格的测试版"

var _steam: Object
var _invite := 0
var _hosting := false
var _creating := false
var _joining := 0
var _lobby := 0
var _next_peer := 2
var _peers: Dictionary[int, int] = {}
var _pending: Array[int] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not Engine.has_singleton("Steam"):
		return
	var api := Engine.get_singleton("Steam")
	# Only the SDK decides whether this launch has a valid AppID and license.
	if not api.isSteamRunning() or not api.steamInit():
		return
	_steam = api
	_steam.join_requested.connect(_on_invite)
	_steam.new_launch_url_parameters.connect(_read_launch_invite)
	_steam.lobby_created.connect(_on_created)
	_steam.lobby_joined.connect(_on_joined)
	_steam.lobby_chat_update.connect(_on_member)
	_steam.network_messages_session_request.connect(_on_request)
	_steam.network_messages_session_failed.connect(_on_session_failed)
	_steam.steam_shutdown.connect(_on_shutdown)
	_steam.initRelayNetworkAccess()
	_read_launch_invite()
	if not has_invite():
		_parse_invite(OS.get_cmdline_args() + OS.get_cmdline_user_args())

func _read_launch_invite() -> void:
	var command: String = _steam.getLaunchCommandLine()
	_parse_invite(command.split(" ", false))

func _parse_invite(args: PackedStringArray) -> void:
	var index := args.find("+connect_lobby")
	if index >= 0 and index + 1 < args.size() and args[index + 1].is_valid_int():
		_on_invite(args[index + 1].to_int(), 0)

func _on_invite(lobby: int, _friend: int) -> void:
	if lobby > 0 and lobby != _lobby and lobby != _joining:
		_invite = lobby
		invited.emit()

func has_invite() -> bool:
	return _invite != 0

func available() -> bool:
	return _steam != null and _steam.loggedOn()

func host() -> void:
	if not available():
		failed.emit(NO_STEAM)
		return
	if _creating:
		failed.emit("Steam 仍在处理上一次建房，请稍后重试")
		return
	_creating = true
	_hosting = true
	_steam.createLobby(LOBBY_PRIVATE, Flow.DEFAULT_TEAM_SIZE * 2)

func join_invite() -> void:
	if not available():
		failed.emit(NO_STEAM)
	elif not has_invite():
		failed.emit("请先在 Steam 中接受好友的房间邀请")
	else:
		_joining = _invite
		_invite = 0
		_steam.joinLobby(_joining)

func invite_friends() -> bool:
	if not _hosting or _lobby == 0 or not _steam.isOverlayEnabled():
		return false
	_steam.activateGameOverlayInviteDialog(_lobby)
	return true

func set_joinable(enabled: bool) -> void:
	if _hosting and _lobby != 0:
		_steam.setLobbyJoinable(_lobby, enabled)

func set_member_limit(count: int) -> bool:
	return _hosting and _lobby != 0 and _steam.setLobbyMemberLimit(_lobby, count)

func _on_created(result: int, lobby: int) -> void:
	_creating = false
	if not _hosting:
		if result == SUCCESS:
			_steam.leaveLobby(lobby)
		return
	if result != SUCCESS:
		_abort("Steam 建房失败，请确认网络和测试资格")
		return
	_lobby = lobby
	# Steam can silently elect another lobby owner. This game has no host migration.
	if not _steam.setLobbyData(lobby, "hop_owner", str(_steam.getSteamID())):
		_abort("Steam 房间初始化失败")
		return
	opened.emit()

func _on_joined(lobby: int, _permissions: int, _locked: bool, response: int) -> void:
	# Creating a lobby also emits lobby_joined.
	if _hosting or (lobby != 0 and lobby == _lobby):
		return
	if _joining == 0 or (lobby != 0 and lobby != _joining):
		if response == SUCCESS:
			_steam.leaveLobby(lobby)
		return
	_joining = 0
	if response != SUCCESS:
		_abort("房间已满" if response == ROOM_FULL else "邀请已失效、房间已关闭或已开赛")
		return
	_lobby = lobby
	var owner: int = _steam.getLobbyOwner(lobby)
	if owner == 0 or owner == _steam.getSteamID() or _steam.getLobbyData(lobby, "hop_owner") != str(owner):
		_abort("原房主已离开或测试版本不兼容")
		return
	_peers[1] = owner
	opened.emit()

func _on_member(lobby: int, user: int, _by: int, state: int) -> void:
	if _lobby == 0 or lobby != _lobby:
		return
	if state == MEMBER_ENTERED:
		if _hosting and user != _steam.getSteamID() and not _peers.values().has(user):
			_peers[_next_peer] = user
			if _pending.has(user):
				_pending.erase(user)
				_steam.acceptSessionWithUser(user)
			_next_peer += 1
			joined.emit(_next_peer - 1)
	elif user == _steam.getSteamID():
		_abort("已离开 Steam 房间")
	else:
		_drop(user)

func _on_request(user: int) -> void:
	# Membership can arrive after a session request. Never accept an outsider.
	if _peers.values().has(user):
		_steam.acceptSessionWithUser(user)
	elif _hosting and _lobby != 0 and not _pending.has(user):
		if _pending.size() == Flow.MAX_TEAM_SIZE * 2:
			_pending.pop_front()
		_pending.append(user)

func _on_session_failed(_reason: int, user: int, _state: int, _detail: String) -> void:
	_drop(user)

func _drop(user: int) -> void:
	var peer = _peers.find_key(user)
	if peer == null:
		return
	_peers.erase(peer)
	_steam.closeSessionWithUser(user)
	if _hosting:
		left.emit(peer)
	else:
		_abort("房主已离开或 Steam 连接中断")

func send(peer: int, data: PackedByteArray, reliable: bool) -> void:
	if not _peers.has(peer):
		return
	var user := _peers[peer]
	var flags := RELIABLE_NO_NAGLE if reliable else UNRELIABLE_NO_NAGLE
	var result: int = _steam.sendMessageToUser(user, data, flags, 0)
	if reliable and result != SUCCESS:
		_drop.call_deferred(user)

func _process(_delta: float) -> void:
	if _steam == null:
		return
	_steam.run_callbacks()
	if _lobby == 0:
		return
	for message: Dictionary in _steam.receiveMessagesOnChannel(0, 128):
		var peer = _peers.find_key(message.identity)
		if peer != null:
			packet.emit(peer, message.payload)

func close() -> void:
	if _lobby != 0:
		for user in _peers.values():
			_steam.closeSessionWithUser(user)
		_steam.leaveLobby(_lobby)
	_peers.clear()
	_pending.clear()
	_lobby = 0
	_hosting = false
	_joining = 0

func _abort(reason: String) -> void:
	close()
	failed.emit(reason)

func _on_shutdown() -> void:
	var active := _hosting or _joining != 0 or _lobby != 0
	close()
	_steam = null
	if active:
		failed.emit("Steam 客户端已退出")

func _exit_tree() -> void:
	close()
