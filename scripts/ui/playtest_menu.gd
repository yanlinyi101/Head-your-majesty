extends Control

const Flow := preload("res://scripts/game/playtest_flow.gd")
const Settings := preload("res://scripts/ui/control_settings.gd")
const Bindings := preload("res://scripts/util/control_bindings.gd")
const LobbyPlayers := preload("res://scripts/game/local_players.gd")
const PlayerIdForm := preload("res://scripts/ui/player_id_form.gd")
const GOLD := Color("f7c772")
const CREAM := Color("fff1d4")
const STAGE_ART := preload("res://assets/ui/playtest_menu.png")

var _sheet := VBoxContainer.new()
var _home := VBoxContainer.new()
var _lobby := VBoxContainer.new()
var _online := VBoxContainer.new()
var _session: Node
var _online_entry: Button
var _address := LineEdit.new()
var _device := OptionButton.new()
var _settings := Settings.new()
var _quick_start: Button
var _first_stage: String
var _route: Label
var _launch: Button
var _team_size := Flow.DEFAULT_TEAM_SIZE
var _local_sizes: HBoxContainer
var _join_hint: Label
var _seat_labels: Array[Label] = []
var _devices: Array[int] = []
var _leaving := false
var _id_form: PlayerIdForm

func _ready() -> void:
	get_window().title = "Heads Off Party · 陛下，头掉了！"
	get_tree().paused = false
	get_tree().remove_meta(Flow.ACTIVE)
	get_tree().remove_meta(Flow.HANDOFF)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Bindings.load_settings()
	var artwork := TextureRect.new()
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.texture = STAGE_ART
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(artwork)
	artwork.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.34, 0.63, 1.0])
	gradient.colors = PackedColorArray([Color("131b21fa"), Color("18202ce8"), Color("1720321c"), Color.TRANSPARENT])
	var wash := GradientTexture2D.new()
	wash.gradient = gradient
	wash.fill_to = Vector2.RIGHT
	var shade := TextureRect.new()
	shade.texture = wash
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_sheet)
	_sheet.add_child(_home)
	_sheet.add_child(_lobby)
	_sheet.add_child(_online)
	_home.add_theme_constant_override("separation", 8)
	_lobby.add_theme_constant_override("separation", 10)
	_label(_home, "H E A D S   O F F   P A R T Y", 16, GOLD)
	var title := _label(_home, "陛下，\n头掉了！", 62, CREAM)
	var title_font := SystemFont.new()
	title_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "Noto Serif CJK SC", "SimSun"])
	title_font.font_weight = 900
	title.add_theme_font_override("font", title_font)
	title.add_theme_constant_override("line_spacing", -14)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_color_override("font_shadow_color", Color("10161e"))
	_space(_home, 9)
	_quick_start = _button(_home, "快速抢头", _show_lobby.bind("crown"))
	_session = get_node_or_null("/root/OnlineSession")
	if _session != null:
		_online_entry = _button(_home, "好友联机", _show_online)
		_session.changed.connect(_network_changed)
	_button(_home, "四场巡回", _show_lobby.bind("photo"))
	_button(_home, "练习场", _start_practice)
	_label(_home, "练习场含 30 秒抓举教学 · 可跳过", 14, GOLD)
	_button(_home, "按键设置", _settings.open_panel)
	_button(_home, "试玩反馈", _open_feedback)
	_button(_home, "退出游戏", get_tree().quit)
	_label(_home, "试玩版   " + Flow.build_id(), 13, Color("ddceb5"))
	_build_lobby()
	add_child(_settings)
	_settings.name = "ControlSettings"
	Input.joy_connection_changed.connect(_on_connection_changed)
	resized.connect(_place_sheet)
	_show_home()
	if _session != null:
		if _session.stream_slots > 0:
			get_window().title += " · 房主"
		_network_changed()
		if _session.stream_guest > 0:
			get_window().title = "P%d · 后台串流窗口" % _session.stream_guest
			set_process_input(false)
		if _session.phase == _session.Phase.ROOM or _session.status != "" or _session.steam.has_invite():
			_show_online()

func _network_changed() -> void:
	if not is_inside_tree():
		return
	_online_entry.text = "好友联机  ·  有新邀请" if _session.steam.has_invite() else "好友联机"
	if _online.visible:
		_show_online()

func _show_online() -> void:
	_home.hide()
	_lobby.hide()
	_online.show()
	_settings.set_process_input(false)
	if _session.phase == _session.Phase.ROOM and _session.seat >= 0 and _session.stream_guest == 0 and not _session.player_ids.has(_session.seat):
		# Seat changes and other players confirming must not erase an edit in progress.
		if _id_form == null:
			_open_ids(_session.seat + 1, 1, "确认 ID")
			_id_form.confirmed.connect(func(ids): _session.confirm_id(ids[0]))
			_id_form.cancelled.connect(_session.leave)
		return
	if _id_form != null:
		_close_ids()
	for child in _online.get_children():
		_online.remove_child(child)
		if child != _address and child != _device:
			child.queue_free()
	_online.add_theme_constant_override("separation", 9)
	_label(_online, "O N L I N E    ·    " + _session.build, 14, GOLD)
	_label(_online, "好友联机", 40, CREAM)
	var focus: Button
	if _session.phase == _session.Phase.OFF:
		_label(_online, "快速抢头   ·   1v1 / 2v2 / 3v3", 16, CREAM)
		var steam_ready: bool = _session.steam.available()
		_label(_online, "接受好友邀请后即可加入" if steam_ready else "Steam 未连接，请从 Steam 库启动测试版", 15, GOLD)
		var create := _button(_online, "Steam 创建私密房间", _session.connect_room.bind(true, true))
		create.disabled = not steam_ready
		var join := _button(_online, "接受 Steam 房间邀请", _session.connect_room.bind(false, true))
		join.disabled = not steam_ready or not _session.steam.has_invite()
		_space(_online, 4)
		var local := _button(_online, "局域网建房", _session.connect_room.bind(true, false))
		_address.placeholder_text = "房主 IP · 本机双开用 127.0.0.1"
		_address.custom_minimum_size = Vector2(310, 38)
		_address.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_online.add_child(_address)
		_button(_online, "加入局域网房间", func(): _session.connect_room(false, false, _address.text))
		_button(_online, "返回主菜单", _exit_online)
		focus = join if not join.disabled else (create if steam_ready else local)
	elif _session.phase == _session.Phase.ROOM:
		var streaming: bool = _session.stream_slots > 0 or _session.stream_guest > 0
		var room := "Steam 私密房" if _session.transport == _session.steam else "局域网"
		if streaming:
			room = "封闭串流试玩" + ("   ·   房主观战" if _session.spectating else "")
		_label(_online, room + "   ·   " + _session.session_id, 16, GOLD)
		if _session.hosting:
			_team_size_row(_online, _session.team_size)
		else:
			_label(_online, "快速抢头   ·   %dv%d   ·   空位由电脑补齐" % [_session.team_size, _session.team_size], 16, CREAM)
		for i in _session.team_size * 2:
			var owner_name := "电脑"
			if _session.seats.has(i):
				owner_name = "串流席位" if streaming else "在线"
			if i == _session.seat:
				owner_name = "你"
			if i == 0 and (not streaming or (_session.hosting and not _session.spectating)):
				owner_name += "  ·  房主"
			if _session.seats.has(i):
				owner_name += "  ·  " + str(_session.player_ids.get(i, "待确认 ID"))
			_label(_online, "P%d    %s队   ·   %s" % [i + 1, "珊瑚" if i % 2 == 0 else "青绿", owner_name], 17, Color("ffb294") if i % 2 == 0 else Color("a2e0cf"))
		if not _session.spectating and _session.stream_guest == 0:
			_add_device_selector()
		if streaming and _session.hosting:
			_label(_online, "请先确认各玩家浏览器已连接，再开始比赛", 14, CREAM)
		elif not streaming:
			_label(_online, "Esc 打开退出菜单，联机对局不会暂停", 14, CREAM)
		if _session.hosting:
			if _session.transport == _session.steam:
				focus = _button(_online, "邀请 Steam 好友", _invite)
			var launch := _button(_online, "开始比赛", _session.start_round)
			launch.disabled = not _session.ids_ready() or (not _session.stream_ready() if streaming else _session.seats.size() < 2)
			if not launch.disabled:
				focus = launch
		if _session.stream_guest == 0:
			_button(_online, "解散房间" if _session.hosting else "退出房间", _session.leave)
			if focus == null and not _session.spectating:
				focus = _device
	elif _session.stream_guest == 0:
		focus = _button(_online, "取消连接", _session.leave)
	_label(_online, _session.status, 15, GOLD)
	if focus != null:
		focus.grab_focus()
	_place_sheet.call_deferred()

func _invite() -> void:
	if not _session.steam.invite_friends():
		_session.status = "请先启用 Steam 游戏中界面"
		_show_online()

func _add_device_selector() -> void:
	_device.clear()
	_device.add_item("本机操作   ·   键鼠", 0)
	for id in Input.get_connected_joypads():
		_device.add_item("本机操作   ·   手柄 %d" % (id + 1), id + 1)
	_device.select(maxi(0, _device.get_item_index(_session.device + 1)))
	_session.device = _device.get_selected_id() - 1
	if not _device.item_selected.is_connected(_select_device):
		_device.item_selected.connect(_select_device)
	_online.add_child(_device)

func _select_device(index: int) -> void:
	_session.device = _device.get_item_id(index) - 1

func _build_lobby() -> void:
	_label(_lobby, "L O C A L    P A R T Y", 14, GOLD)
	_label(_lobby, "赛前准备", 40, CREAM)
	_route = _label(_lobby, "", 17, CREAM)
	_local_sizes = _team_size_row(_lobby, _team_size)
	for i in Flow.MAX_TEAM_SIZE * 2:
		_seat_labels.append(_label(_lobby, "", 17, CREAM))
	_join_hint = _label(_lobby, "", 15, CREAM)
	_space(_lobby, 4)
	_launch = _button(_lobby, "下一步 · 玩家 ID", _show_local_ids)
	_button(_lobby, "返回", _show_home)
	_label(_lobby, "比赛中按 Esc 暂停", 14, CREAM)

func _team_size_row(parent: VBoxContainer, selected: int) -> HBoxContainer:
	var online := parent == _online
	_label(parent, "玩法设置   ·   空位由电脑补齐", 14, GOLD)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	parent.add_child(row)
	var group := ButtonGroup.new()
	var active := get_theme_stylebox("normal", "Button").duplicate() as StyleBoxFlat
	active.bg_color = GOLD
	for count in range(1, Flow.MAX_TEAM_SIZE + 1):
		var button := _button(row, "%dv%d" % [count, count], _select_team_size.bind(count, online))
		button.custom_minimum_size = Vector2(85, 39)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = count == selected
		button.disabled = online and not _session.can_set_team_size(count)
		if button.disabled:
			button.tooltip_text = "已有玩家或预留席位超出这个模式的容量"
		button.add_theme_stylebox_override("pressed", active)
		button.add_theme_stylebox_override("hover_pressed", active)
		button.add_theme_color_override("font_pressed_color", Color("18202c"))
		button.add_theme_color_override("font_hover_pressed_color", Color("18202c"))
	return row

func _select_team_size(count: int, online: bool) -> void:
	if online:
		_session.set_team_size(count)
	elif _devices.size() < count * 2:
		_team_size = count
		_update_seats()
		_place_sheet.call_deferred()

func _label(parent: Control, value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(268, 43)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", 19)
	parent.add_child(button)
	if action != get_tree().quit:
		button.button_down.connect($ButtonClick.play)
	button.pressed.connect(action)
	return button

func _space(parent: Control, height: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	parent.add_child(gap)

func _place_sheet() -> void:
	_sheet.reset_size()
	var factor := minf(size.x / 960.0, size.y / maxf(590.0, _sheet.size.y + 40.0))
	_sheet.scale = Vector2.ONE * factor
	_sheet.position = Vector2(size.x * 0.061, (size.y - _sheet.size.y * factor) * 0.5)

func _exit_online() -> void:
	_session.status = ""
	_show_home()

func _show_home() -> void:
	_online.hide()
	_settings.set_process_input(true)
	_lobby.hide()
	_home.show()
	_quick_start.grab_focus()
	_place_sheet.call_deferred()

func _show_lobby(first_stage: String) -> void:
	_first_stage = first_stage
	_route.text = "快速抢头   ·   先到 90 分获胜" if first_stage == "crown" else "合照   ›   快递   ›   保龄球   ›   抢头决赛"
	_home.hide()
	_lobby.show()
	_update_seats()
	_launch.grab_focus()
	_place_sheet.call_deferred()

func _update_seats() -> void:
	var limit := mini(LobbyPlayers.LOCAL_PLAYER_LIMIT, _team_size * 2)
	_join_hint.text = "手柄按 Start 加入  ·  横握 Joy-Con 按 − / +"
	if _devices.size() + 1 == limit:
		_join_hint.text = "本地席位已满   ·   %d 人分屏" % limit
	elif _team_size * 2 > limit:
		_join_hint.text = "手柄按 Start 加入   ·   本地最多 %d 人分屏" % limit
	for button: Button in _local_sizes.get_children():
		var count := button.get_index() + 1
		button.disabled = _devices.size() >= count * 2
		button.tooltip_text = "已加入的玩家超过这个模式的容量" if button.disabled else ""
		button.button_pressed = count == _team_size
	for i in _seat_labels.size():
		_seat_labels[i].visible = i < _team_size * 2
		# Local players appear first. A guest takes the first ally unless this is a duel.
		var is_coral := i % 2 == 0
		if _team_size > 1 and not _devices.is_empty() and i in [1, 2]:
			is_coral = i == 1
		var owner_name := "键鼠" if i == 0 else "电脑"
		if i > 0 and i <= _devices.size():
			owner_name = "手柄 %d" % (_devices[i - 1] + 1)
		_seat_labels[i].text = "P%d     %s队     ·     %s" % [i + 1, "珊瑚" if is_coral else "青绿", owner_name]
		_seat_labels[i].add_theme_color_override("font_color", Color("ffb294") if is_coral else Color("a2e0cf"))

func _on_connection_changed(device: int, connected: bool) -> void:
	if _online.visible:
		_show_online()
	elif not connected and _devices.has(device):
		if _id_form != null:
			_close_ids()
		_devices.erase(device)
		_update_seats()

func _input(event: InputEvent) -> void:
	if _id_form != null:
		return
	if _online.visible and event.is_action_pressed("ui_cancel") and not _device.get_popup().visible:
		if _session.phase == _session.Phase.OFF:
			_exit_online()
		elif _session.phase == _session.Phase.CONNECTING:
			_session.leave()
		get_viewport().set_input_as_handled()
		return
	if not _lobby.visible or get_tree().paused:
		return
	if event is InputEventJoypadButton and event.pressed:
		var join: bool = event.button_index == JOY_BUTTON_START or (event.button_index == JOY_BUTTON_BACK and Bindings.profile_for(event.device) == "joycon")
		if join:
			if not _devices.has(event.device) and _devices.size() + 1 < mini(LobbyPlayers.LOCAL_PLAYER_LIMIT, _team_size * 2):
				_devices.append(event.device)
				$SeatJoin.pitch_scale = 0.9 + 0.1 * _devices.size()
				$SeatJoin.play()
				_update_seats()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel"):
		_show_home()
		get_viewport().set_input_as_handled()

func _start_practice() -> void:
	_enter(Flow.PRACTICE)

func _open_feedback() -> void:
	var previous := get_viewport().gui_get_focus_owner()
	var feedback := preload("res://scripts/ui/playtest_feedback.gd").new()
	add_child(feedback)
	if previous != null:
		feedback.tree_exited.connect(func():
			if is_instance_valid(previous) and previous.is_inside_tree():
				previous.grab_focus(), CONNECT_ONE_SHOT)

func _open_ids(first: int, count: int, action: String) -> void:
	_sheet.hide()
	_settings.set_process_input(false)
	_id_form = PlayerIdForm.new()
	add_child(_id_form)
	_id_form.setup(first, count, action)

func _close_ids() -> void:
	_id_form.hide()
	_id_form.queue_free()
	_id_form = null
	_sheet.show()
	if _lobby.visible:
		_settings.set_process_input(true)
		_launch.grab_focus()

func _show_local_ids() -> void:
	_open_ids(1, _devices.size() + 1, "确认 ID 并开赛")
	_id_form.confirmed.connect(_start_match)
	_id_form.cancelled.connect(_close_ids)

func _start_match(ids: Array[String]) -> void:
	var seats: Array[Dictionary] = []
	var player_ids := {-1: ids[0]}
	for i in _devices.size():
		var actor: String = "Bot" if _team_size == 1 else LobbyPlayers.BOT_JOIN_ORDER[i]
		seats.append({"device": _devices[i], "actor": NodePath(actor)})
		player_ids[_devices[i]] = ids[i + 1]
	get_tree().set_meta(Flow.HANDOFF, {"winners": {}, "seats": seats, "team_size": _team_size, "player_ids": player_ids})
	_enter(Flow.SCENES[_first_stage])

func _enter(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().set_meta(Flow.ACTIVE, path)
	Bindings.release_keyboard()
	if get_tree().change_scene_to_file(path) != OK:
		get_tree().remove_meta(Flow.ACTIVE)
		get_tree().remove_meta(Flow.HANDOFF)
		_leaving = false

func _exit_tree() -> void:
	for control in [_address, _device]:
		if control.get_parent() == null:
			control.free()
