extends Control

const TV := preload("res://scripts/ui/tv_graphics.gd")
const HEIGHT := 65.0
var stage := ""
var left_name := "珊瑚"
var right_name := "青绿"
var left_score := 0
var right_score := 0
var clock := "03:00"
var status := ""
var target := ""
var practice := false

func _ready() -> void:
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
	left_score = left
	right_score = right
	queue_redraw()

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
		var name_width := 47
		var clock_width := 119
		var left_box := maxi(120, 74 + name_width + str(left_score).length() * 20)
		var right_box := maxi(120, 74 + name_width + str(right_score).length() * 20)
		var x := center - (left_box + right_box + clock_width) * 0.5
		draw_rect(Rect2(x, 0, left_box, HEIGHT), TV.WHITE)
		draw_rect(Rect2(x, HEIGHT - 4, left_box, 4), TV.CORAL)
		draw_colored_polygon(PackedVector2Array([Vector2(x + 22, 26), Vector2(x + 27, 36), Vector2(x + 17, 36)]), TV.CORAL)
		TV.text(self, Rect2(x + 38, 0, name_width, HEIGHT - 4), left_name, 21, TV.INK)
		TV.text(self, Rect2(x + 85, 0, left_box - 104, HEIGHT - 4), str(left_score), 44, TV.INK, HORIZONTAL_ALIGNMENT_RIGHT, true)
		x += left_box
		draw_rect(Rect2(x, 0, clock_width, HEIGHT), TV.BLUE)
		TV.text(self, Rect2(x, 0, clock_width, HEIGHT), clock, 39, TV.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
		x += clock_width
		draw_rect(Rect2(x, 0, right_box, HEIGHT), TV.WHITE)
		draw_rect(Rect2(x, HEIGHT - 4, right_box, 4), TV.TEAL)
		TV.text(self, Rect2(x + 18, 0, right_box - 106, HEIGHT - 4), str(right_score), 44, TV.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
		TV.text(self, Rect2(x + right_box - 84, 0, name_width, HEIGHT - 4), right_name, 21, TV.INK)
		draw_circle(Vector2(x + right_box - 22, 31), 5, Color("2d958e"), true, -1, true)
	var right := center + 246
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
