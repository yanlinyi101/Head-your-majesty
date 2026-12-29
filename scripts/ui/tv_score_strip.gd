extends Control

const TV := preload("res://scripts/ui/tv_graphics.gd")
const HEIGHT := 65.0
const PULSE := 0.78
const SIDE := 218.0
var stage := ""
var left_name := "珊瑚"
var right_name := "青绿"
var left_score := 0
var right_score := 0
var clock := "03:00"
var status := ""
var target := ""
var practice := false
var goal := 0
var bowling := false
var gains := Vector2i.ZERO
var callout := ""
var _pulse := Vector2.ZERO
var _leader := 0
var _callout_time := 0.0
var _announcing := 0
var _initialized := false
var _pending := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	get_viewport().size_changed.connect(_fit)
	_fit()

func _fit() -> void:
	offset_bottom = HEIGHT * TV.scale_for(get_viewport_rect().size)
	queue_redraw()

func set_clock(value: String) -> void:
	if clock != value:
		clock = value
		queue_redraw()

func set_scores(left: int, right: int) -> void:
	if _initialized and left_score == left and right_score == right:
		return
	if not _initialized or left < left_score or right < right_score:
		_initialized = true
		_leader = signi(left - right)
		_pulse = Vector2.ZERO
		gains = Vector2i.ZERO
		callout = ""
		_callout_time = 0.0
	else:
		var changes := Vector2i(left - left_score, right - right_score)
		for i in 2:
			if changes[i] > 0:
				gains[i] = changes[i] + (gains[i] if bowling and _pulse[i] > 0 else 0)
				_pulse[i] = PULSE
		# Both teams can score in the same photo. Compare only the complete tally.
		if not _pending:
			_pending = true
			_compare_scores.call_deferred()
	left_score = left
	right_score = right
	queue_redraw()

func _compare_scores() -> void:
	_pending = false
	var side := signi(left_score - right_score)
	if side != _leader:
		callout = "追平" if side == 0 else ("反超" if _leader != 0 else "领先")
		_announcing = side if side != 0 else -_leader
		_callout_time = 1.3
	elif callout == "追平":
		callout = ""
	if side != 0:
		_leader = side
	queue_redraw()

func _process(delta: float) -> void:
	if _pulse == Vector2.ZERO and _callout_time <= 0:
		return
	for i in 2:
		_pulse[i] = maxf(0, _pulse[i] - delta)
		if _pulse[i] == 0:
			gains[i] = 0
	_callout_time = maxf(0, _callout_time - delta)
	if _callout_time == 0:
		callout = ""
	queue_redraw()

func _draw_team(x: float, index: int) -> void:
	var left := index == 0
	var color := TV.CORAL if left else TV.TEAL
	var score := left_score if left else right_score
	var leading := score > (right_score if left else left_score)
	var elapsed := PULSE - _pulse[index]
	var punch := sin(PI * minf(elapsed / 0.26, 1.0))
	var name_x := x + (8.0 if left else SIDE - 78)
	var score_x := x + (SIDE - 87 if left else 4.0)
	var tag_x := x + (78.0 if left else SIDE - 132)
	draw_rect(Rect2(x, 0, SIDE, HEIGHT), TV.WHITE.lerp(color, 0.55 * punch))
	draw_rect(Rect2(name_x - 8 if left else name_x + 70, 0, 7, HEIGHT), color)
	var note := "领先" if leading else ""
	if leading and goal > 0 and score >= goal - 10:
		note = "差 %d" % (goal - score) if score < goal else "达标"
	if callout != "" and _announcing == (1 if left else -1):
		note = callout
	TV.text(self, Rect2(name_x, 0, 70, 33 if note else 58), left_name if left else right_name, 21, TV.INK, HORIZONTAL_ALIGNMENT_CENTER)
	if note:
		draw_rect(Rect2(name_x + 6, 32, 58, 21), color if callout == "" else TV.LIME)
		TV.text(self, Rect2(name_x + 6, 31, 58, 22), note, 16, TV.INK, HORIZONTAL_ALIGNMENT_CENTER)
	var px := 39 if score >= 100 else 46
	TV.text(self, Rect2(score_x, 0, 83, 59), str(score), px + roundi(7 * punch), TV.INK, HORIZONTAL_ALIGNMENT_CENTER, true)
	if gains[index] > 0:
		var y := 15 - 5 * punch
		var alpha := minf(1, _pulse[index] * 5)
		draw_rect(Rect2(tag_x, y, 54, 30), Color(TV.INK, alpha))
		TV.text(self, Rect2(tag_x, y, 54, 30), "+%d" % gains[index], 23, Color(TV.LIME, alpha), HORIZONTAL_ALIGNMENT_CENTER, true)
	if goal > 0:
		draw_rect(Rect2(x, 58, SIDE, 7), Color("454b62"))
		var fill := SIDE * clampf(float(score) / goal, 0, 1)
		draw_rect(Rect2(x if left else x + SIDE - fill, 58, fill, 7), color)
		for i in range(1, 9):
			draw_rect(Rect2(x + SIDE * i / 9 - 1, 58, 2, 7), TV.INK)

func set_status(value: String) -> void:
	if status != value:
		status = value
		queue_redraw()

func _draw() -> void:
	var factor := TV.scale_for(get_viewport_rect().size)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * factor)
	var width := size.x / factor
	draw_rect(Rect2(0, 0, width, HEIGHT), TV.INK)
	var crown := PackedVector2Array([Vector2(30, 20), Vector2(41, 31), Vector2(51, 18),
		Vector2(58, 31), Vector2(77, 18), Vector2(66, 40), Vector2(39, 40)])
	draw_colored_polygon(crown, TV.LIME)
	draw_arc(Vector2(75, 37), 5.0, 0, TAU, 24, TV.LIME, 2, true)
	TV.text(self, Rect2(94, 0, 122, HEIGHT), "皇家电视台", 23, TV.WHITE)
	if width > 1050:
		draw_rect(Rect2(228, 22, 1, 21), Color("6b7083"))
		TV.text(self, Rect2(243, 0, 150, HEIGHT), stage, 17, Color("c5ccde"))
	var center := width * 0.5
	if practice:
		draw_rect(Rect2(center - 68, 0, 136, HEIGHT), TV.BLUE)
		TV.text(self, Rect2(center - 68, 0, 136, HEIGHT), "练习场", 26, TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_draw_team(center - 60 - SIDE, 0)
		_draw_team(center + 60, 1)
		var urgent := clock <= "00:10"
		draw_rect(Rect2(center - 60, 0, 120, HEIGHT), TV.LIME if urgent else TV.BLUE)
		TV.text(self, Rect2(center - 60, 0, 120, HEIGHT), clock, 39, TV.INK if urgent else TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
	var right := center + 294
	var available := width - right - 115
	if target != "":
		draw_rect(Rect2(right, 14, 100, 37), TV.LIME)
		TV.text(self, Rect2(right, 14, 100, 37), target, 21, TV.INK, HORIZONTAL_ALIGNMENT_CENTER)
		TV.text(self, Rect2(right + 116, 4, available - 116, 32), status, 20, TV.WHITE)
		TV.text(self, Rect2(right + 116, 33, available - 116, 26), "戴冠每秒 +1  ·  独持半速  ·  争持暂停", 15, Color("c5ccde"))
	elif status != "" and width > 1050:
		TV.text(self, Rect2(right, 0, available, HEIGHT), status, 17, TV.LIME, HORIZONTAL_ALIGNMENT_CENTER)
	if get_tree().has_meta(&"public_playtest"):
		draw_circle(Vector2(width - 89, 32), 4, TV.LIME, true, -1, true)
		TV.text(self, Rect2(width - 75, 0, 54, HEIGHT), "LIVE", 19, TV.WHITE, HORIZONTAL_ALIGNMENT_LEFT, true)
