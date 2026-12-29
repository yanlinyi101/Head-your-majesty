extends SceneTree

const Link := preload("res://scripts/network/steam_transport.gd")

# No Steam account or network access is needed. Lobby callbacks are injected below.
class FakeSteam:
	var calls := []
	var incoming := []
	var owner := 101

	func loggedOn(): return true
	func createLobby(kind, count): calls.append(["create", kind, count])
	func joinLobby(lobby): calls.append(["join", lobby])
	func leaveLobby(lobby): calls.append(["leave", lobby])
	func getSteamID(): return 202
	func getLobbyOwner(_lobby): return owner
	func getLobbyData(_lobby, _key): return "101"
	func setLobbyData(_lobby, _key, _value): return true
	func isOverlayEnabled(): return true
	func activateGameOverlayInviteDialog(lobby): calls.append(["overlay", lobby])
	func setLobbyJoinable(lobby, open): calls.append(["open", lobby, open])
	func setLobbyMemberLimit(lobby, count):
		calls.append(["limit", lobby, count])
		return true
	func acceptSessionWithUser(user): calls.append(["accept", user])
	func closeSessionWithUser(user): calls.append(["close", user])
	func run_callbacks(): pass
	func receiveMessagesOnChannel(_channel, _limit): return incoming
	func sendMessageToUser(user, data, flags, channel):
		calls.append(["send", user, data, flags, channel])
		return 1

var failures: Array[String] = []

func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)

func _initialize() -> void:
	if OS.get_name() == "Windows":
		_check(Engine.has_singleton("Steam"), "GodotSteam extension not imported")
		if Engine.has_singleton("Steam"):
			var api := Engine.get_singleton("Steam")
			for method in ["isSteamRunning", "steamInit", "getLaunchCommandLine", "initRelayNetworkAccess", "loggedOn",
					"createLobby", "joinLobby", "leaveLobby", "getSteamID", "getLobbyOwner", "getLobbyData",
					"setLobbyData", "isOverlayEnabled", "activateGameOverlayInviteDialog", "setLobbyJoinable", "setLobbyMemberLimit",
					"acceptSessionWithUser", "closeSessionWithUser", "run_callbacks", "receiveMessagesOnChannel",
					"sendMessageToUser"]:
				_check(api.has_method(method), "Missing API: " + method)
			for callback in ["join_requested", "new_launch_url_parameters", "lobby_created", "lobby_joined",
					"lobby_chat_update", "network_messages_session_request", "network_messages_session_failed", "steam_shutdown"]:
				_check(api.has_signal(callback), "Missing signal: " + callback)
	var link := Link.new()
	var steam := FakeSteam.new()
	var events := []
	link.opened.connect(func(): events.append("open"))
	link.failed.connect(func(reason): events.append(reason))
	link.joined.connect(func(peer): events.append(["join", peer]))
	link.left.connect(func(peer): events.append(["left", peer]))
	link.packet.connect(func(peer, packet): events.append([peer, packet]))
	link.host()
	_check(events == [Link.NO_STEAM], "No Steam fallback")
	events.clear()
	link._steam = steam
	link.host()
	link._on_created(1, 50)
	link._on_joined(50, 0, false, 1)
	_check(events == ["open"] and steam.calls[0] == ["create", 0, 4], "Private lobby, single open")
	_check(link.set_member_limit(6) and steam.calls.back() == ["limit", 50, 6], "Expand to 3v3")
	_check(link.set_member_limit(2) and steam.calls.back() == ["limit", 50, 2], "Shrink to 1v1")
	_check(link.invite_friends() and steam.calls.back() == ["overlay", 50], "Invite dialog")
	link.set_joinable(false)
	_check(steam.calls.back() == ["open", 50, false], "Close late joins")
	link._on_request(301)
	link._on_request(999)
	link._on_member(99, 999, 999, 1)
	link._on_member(50, 301, 301, 1)
	link._on_member(50, 301, 301, 1)
	_check(steam.calls.has(["accept", 301]) and not steam.calls.has(["accept", 999]), "Membership gate")
	var data := PackedByteArray([7])
	steam.incoming = [{"identity": 999, "payload": data}, {"identity": 301, "payload": data}]
	link._process(0)
	_check(events == ["open", ["join", 2], [2, data]], "Anonymous peer mapping and inbox filtering")
	link.send(2, data, false)
	_check(steam.calls.back() == ["send", 301, data, 1, 0], "Unreliable host packet")
	link._on_member(50, 301, 301, 4)
	_check(events.back() == ["left", 2], "Disconnect")
	link.close()
	link._parse_invite(PackedStringArray(["+connect_lobby", "bad"]))
	_check(not link.has_invite(), "Malformed invitation")
	link._parse_invite(PackedStringArray(["+connect_lobby", "10000000000000001"]))
	link.join_invite()
	_check(steam.calls.back() == ["join", 10000000000000001] and not link.has_invite(), "64 bit launch invite")
	link._on_joined(10000000000000001, 0, false, 1)
	link.send(1, data, true)
	_check(steam.calls.back() == ["send", 101, data, 9, 0], "Reliable client packet")
	link._on_member(10000000000000001, 101, 101, 2)
	_check(events.back().contains("房主已离开"), "No automatic host migration")
	link._on_invite(60, 101)
	link.join_invite()
	link._on_joined(60, 0, false, 4)
	_check(events.back() == "房间已满", "Full room")
	link._on_invite(61, 101)
	link.join_invite()
	link.close()
	link._on_joined(61, 0, false, 1)
	_check(steam.calls.back() == ["leave", 61], "Cancelled join")
	link.free()
	for error in failures:
		push_error(error)
	if failures.is_empty():
		print("STEAM TRANSPORT API AND SIMULATED CALLBACKS PASSED")
	quit(0 if failures.is_empty() else 1)
