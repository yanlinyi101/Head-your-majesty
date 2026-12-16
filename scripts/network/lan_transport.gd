extends Node

# Poll the peer directly so Steam and ENet deliver the same application packets.
signal opened
signal joined(peer: int)
signal left(peer: int)
signal packet(peer: int, data: PackedByteArray)
signal failed(reason: String)

const PORT := 27615
var _net: ENetMultiplayerPeer
var _hosting := false
var _departed: Array[int] = []

# Loading five copies of the arena may block a worker's ENet poll for several
# seconds. Keep it alive through the same loading window as OnlineSession.
func _allow_stream_load(id: int) -> void:
	_net.get_peer(id).set_timeout(32, 60000, 65000)

func host(loopback_only := false) -> void:
	_hosting = true
	_net = ENetMultiplayerPeer.new()
	if loopback_only:
		_net.set_bind_ip("127.0.0.1")
	# Allow a handshake beyond capacity so a fifth player gets a useful rejection.
	if _net.create_server(PORT, 8) != OK:
		failed.emit("建房失败，请确认 UDP 27615 端口未被占用")
		return
	if loopback_only:
		_net.peer_connected.connect(_allow_stream_load)
	_net.peer_connected.connect(joined.emit)
	_net.peer_disconnected.connect(func(id): _departed.append(id))
	opened.emit()

func join_address(address: String, streaming := false) -> void:
	_hosting = false
	if not address.is_valid_ip_address():
		failed.emit("请输入房主的局域网 IP 地址")
		return
	_net = ENetMultiplayerPeer.new()
	if _net.create_client(address, PORT) != OK:
		failed.emit("无法连接，请检查地址和网络")
		return
	_net.peer_connected.connect(func(id):
		if id == 1:
			if streaming:
				_allow_stream_load(id)
			opened.emit())

func _process(_delta: float) -> void:
	if _net == null:
		return
	_net.poll()
	if _net == null:
		return
	if _net.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		failed.emit("房主已离开或连接已中断")
		return
	for peer in _departed:
		left.emit(peer)
	_departed.clear()
	while _net != null and _net.get_available_packet_count() > 0:
		var sender := _net.get_packet_peer()
		var data := _net.get_packet()
		if _hosting or sender == 1:
			packet.emit(sender, data)

func send(peer: int, data: PackedByteArray, reliable: bool) -> void:
	if _net == null or peer in _departed or _net.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_net.set_target_peer(peer)
	_net.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	_net.put_packet(data)

func close() -> void:
	_departed.clear()
	if _net != null:
		if _net.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_net.host.flush()
		_net.close()
		_net = null
