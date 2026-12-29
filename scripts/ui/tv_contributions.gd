extends Control

const TV := preload("res://scripts/ui/tv_graphics.gd")
const WIDTH := 868.0
const ROW := 49.0
const MUTED := Color("c5ccde")
var _header: PanelContainer
var _columns := {"coral": [], "teal": []}
var _best := [0.0, 0, 0]
var _unit := ""
var _heading_height := 0
var _winner := ""
var honorees := [[], [], []]
var _titles := ["", "命中王", "格挡王"]
var _note := ""

func setup(game: Node, result: Dictionary) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header = get_parent().get_node("ResultCard")
	_header.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_header.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var title: Label = game.hud.result_label
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.add_theme_font_override("font", TV.font())
	title.add_theme_color_override("font_color", TV.WHITE)
	title.add_theme_font_size_override("font_size", 26)
	var mode: String = game.match_controller.match_mode
	if not result.is_tie:
		_winner = result.winners[0]
	_unit = {"crown": "合法性", "bowling": "倒瓶", "delivery": "交单", "photo": "合照分"}[mode]
	_titles[0] = {"crown": "夺分王", "bowling": "神投手", "delivery": "金牌快递", "photo": "最佳上镜"}[mode]
	if mode == "crown":
		_note = "个人分显示到十分位，队分合并后取整"
	elif mode == "bowling":
		_note = "乌龙和无人击球只计队分"
	_heading_height = 100 if mode == "crown" else 132
	if mode != "crown" and not result.is_tie:
		_heading_height = 168
	var scores: Dictionary = result.get("contributions", result.scores)
	for actor: CharacterActor in game.actors:
		var id := actor.participant_id
		var seat := TV.seat_number(game, actor)
		var values := [float(scores.get(id, 0)), result.get("hits", {}).get(id, 0), result.get("blocks", {}).get(id, 0)]
		for i in 3:
			if values[i] <= 0:
				continue
			if values[i] > _best[i] and not is_equal_approx(values[i], _best[i]):
				_best[i] = values[i]
				honorees[i].clear()
			if is_equal_approx(values[i], _best[i]):
				honorees[i].append("P%d" % seat)
		_columns[actor.team_id].append({"seat": seat, "bot": actor.is_bot, "values": values})
	var footer := 60 if _best.max() > 0 else 10
	size = Vector2(WIDTH, _heading_height + 34 + ROW * game.team_size + footer + (30 if _note else 0))
	get_viewport().size_changed.connect(_fit)
	_fit.call_deferred()

func _fit() -> void:
	var bounds := get_viewport_rect().size
	var bottom := minf(96, bounds.y * 0.16)
	var factor := minf(1.2, minf(bounds.x / (WIDTH + 44), (bounds.y * 0.42 + bottom) / size.y))
	scale = Vector2.ONE * factor
	position = (bounds * 0.5 + Vector2(0, bottom) - Vector2(size.x * 0.5, size.y) * factor).round()
	_header.scale = scale
	_header.size = Vector2(WIDTH, _heading_height)
	_header.position = position

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), TV.INK)
	draw_rect(Rect2(0, 0, WIDTH / 2, 6), TV.CORAL)
	draw_rect(Rect2(WIDTH / 2, 0, WIDTH / 2, 6), TV.TEAL)
	var mid := _heading_height * 0.5
	for side in [-1, 1]:
		var origin := Vector2(98 if side == -1 else WIDTH - 98, mid)
		for i in range(-2, 3):
			var ray := Vector2(side, 0.24 * i)
			draw_line(origin + ray * 52, origin + ray * 86, TV.BLUE, 6, true)
		var crown := PackedVector2Array([Vector2(-39,-19), Vector2(-17,0), Vector2(0,-26),
			Vector2(17,0), Vector2(39,-19), Vector2(27,15), Vector2(-27,15)])
		draw_colored_polygon(Transform2D(side * 0.2, origin) * crown, TV.LIME)
	for team in _columns:
		var accent := TV.CORAL if team == "coral" else TV.TEAL
		var x := 12 if team == "coral" else 440
		var y := _heading_height
		draw_rect(Rect2(x, y, 416, 34), accent)
		TV.text(self, Rect2(x + 16, y, 100, 34), "珊瑚队" if team == "coral" else "青绿队", 19, TV.INK)
		if team == _winner:
			draw_rect(Rect2(x + 83, y + 5, 50, 24), TV.INK)
			TV.text(self, Rect2(x + 83, y + 5, 50, 24), "胜方", 15, TV.LIME, HORIZONTAL_ALIGNMENT_CENTER)
		for i in 3:
			TV.text(self, Rect2(x + 140 + i * 90, y, 90, 34), [_unit, "命中", "格挡"][i], 17, TV.INK, HORIZONTAL_ALIGNMENT_CENTER)
		y += 34
		for member in _columns[team]:
			draw_rect(Rect2(x, y + 3, 416, ROW - 3), Color("222943") if member.bot else TV.BLUE)
			TV.text(self, Rect2(x + 14, y + 2, 50, ROW), "P%d" % member.seat, 27, TV.WHITE, HORIZONTAL_ALIGNMENT_LEFT, true)
			TV.text(self, Rect2(x + 63, y + 2, 74, ROW), "电脑" if member.bot else "玩家", 16, MUTED)
			for i in 3:
				var value: float = member.values[i]
				var best: bool = value > 0 and is_equal_approx(value, float(_best[i]))
				var number := str(int(value))
				if value != int(value):
					number = "%.1f" % (floorf(value * 10 + 0.00001) / 10.0) if value >= 0.1 else "<0.1"
				var cell := Rect2(x + 140 + i * 90, y + 6, 90, ROW - 9)
				if best:
					draw_rect(cell.grow(-2), TV.LIME)
				TV.text(self, cell, number, 26, TV.INK if best else TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
			y += int(ROW)
	var bottom := size.y
	if _note:
		bottom -= 30
		TV.text(self, Rect2(0, bottom - 6, WIDTH, 30), _note, 15, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var count := 3 - honorees.count([])
	var start := (WIDTH - 280 * count) * 0.5
	for i in 3:
		if honorees[i].is_empty():
			continue
		var origin := Vector2(start, bottom - 48)
		var seats := " ".join(honorees[i])
		draw_colored_polygon(PackedVector2Array([origin + Vector2(9, 0), origin + Vector2(278, 0),
			origin + Vector2(269, 36), origin + Vector2(0, 36)]), TV.BLUE)
		TV.text(self, Rect2(origin + Vector2(12, 0), Vector2(100, 36)), _titles[i], 20, TV.LIME, HORIZONTAL_ALIGNMENT_CENTER)
		TV.text(self, Rect2(origin + Vector2(112, 0), Vector2(150, 36)), seats, 17 if seats.length() > 11 else 24, TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
		start += 280
