extends Control

signal finished

const TV := preload("res://scripts/ui/tv_graphics.gd")
const Performer := preload("res://scripts/ui/victory_performer.gd")
const DURATION := 7.0
const DESIGN := Vector2(1600, 900)
const CENTER := Vector2(1200, 450)
const CROWN := [Vector2(-40, -17), Vector2(-18, 1), Vector2(0, -25), Vector2(18, 1),
	Vector2(40, -17), Vector2(29, 24), Vector2(-29, 24)]

var performer := Performer.new()
var seat_id := ""
var player_id := ""
var character := ""
var _id_lines: Array[String] = []
var _id_size := 0
var _winner := ""
var _accent: Color
var _credit := ""
var _tally := ""
var _elapsed := 0.0

func setup(game: Node, result: Dictionary) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var actor := _choose_mvp(game, result)
	var seat := TV.seat_number(game, actor)
	seat_id = "P%d" % seat
	if actor.is_bot:
		player_id = "电脑%d" % seat
	elif game.online != null:
		player_id = game.online.player_ids[seat - 1]
	else:
		var device: int = game.local_players.members[seat - 1].device_id
		player_id = game.local_players.player_ids.get(device, "玩家%d" % seat)
	_fit_id()
	_credit = "电脑" if actor.is_bot else "玩家"
	var points: float = result.contributions[actor.participant_id]
	if points > 0:
		var value := String.num(floorf(points * 10 + 0.00001) / 10, 1) if points >= 0.1 else "<0.1"
		_credit += "  ·  贡献 %s 分" % value
	var head: String = result.favorite_heads[actor.participant_id]
	character = CharacterLoadout.NAMES.get(head, "木偶")
	_winner = "珊瑚队" if actor.team_id == "coral" else "青绿队"
	_accent = TV.CORAL if actor.team_id == "coral" else TV.TEAL
	_tally = "珊瑚  %d     /     青绿  %d" % [result.team_scores.coral, result.team_scores.teal]
	add_child(performer)
	performer.setup(actor, head)
	modulate.a = 0

func _fit_id() -> void:
	var face := TV.font()
	var width := face.get_string_size(player_id, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
	if width > 590:
		var middle := ceili(player_id.length() * 0.5)
		_id_lines = [player_id.left(middle), player_id.substr(middle)]
	else:
		_id_lines = [player_id]
	_id_size = 246 if _id_lines.size() == 1 else 145
	for line in _id_lines:
		width = face.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
		_id_size = mini(_id_size, floori(73000 / maxf(1, width)))

func _choose_mvp(game: Node, result: Dictionary) -> CharacterActor:
	var best: CharacterActor
	var best_score := -1.0
	var best_contacts := -1
	for actor: CharacterActor in game.actors:
		if actor.team_id != result.winners[0]:
			continue
		var id := actor.participant_id
		var score: float = result.contributions[id]
		var contacts := int(result.hits.get(id, 0)) + int(result.blocks.get(id, 0))
		if absf(score - best_score) <= MatchController.SCORE_EPSILON:
			if contacts < best_contacts:
				continue
			if contacts == best_contacts and TV.seat_number(game, actor) > TV.seat_number(game, best):
				continue
		elif score < best_score:
			continue
		best = actor
		best_score = score
		best_contacts = contacts
	return best

func _input(event: InputEvent) -> void:
	if visible and event.is_action("ui_accept"):
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION:
		hide()
		queue_free()
		finished.emit()
		return
	modulate.a = smoothstep(0.13, 0.43, _elapsed) - smoothstep(DURATION - 0.3, DURATION, _elapsed)
	performer.pose(_elapsed)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), TV.INK)
	var fit := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	var origin := (size - DESIGN * fit) * 0.5
	var layout := Transform2D(0, Vector2.ONE * fit, 0, origin)
	var stage := layout * Transform2D(0, Vector2.ONE * 0.88, 0, CENTER * 0.12)
	draw_set_transform_matrix(stage)
	_draw_stage(stage)
	_draw_confetti()
	draw_texture_rect(performer.get_texture(), Rect2(CENTER - Vector2(440, 440), Vector2(880, 880)), false)
	if character == "木偶":
		var laurel := CENTER - Vector2(0, 178 + 220 * performer.height + 12 * sin(_elapsed * 5))
		var award := Transform2D(0.14 * sin(_elapsed * 4), Vector2.ONE * 2.2, 0, laurel)
		draw_colored_polygon(award.scaled_local(Vector2.ONE * 1.16) * PackedVector2Array(CROWN), TV.INK)
		draw_colored_polygon(award * PackedVector2Array(CROWN), TV.LIME)

	# Two staggered title hits, timed with the takeoff and the landing.
	var slide := 1.0 - smoothstep(0.16, 0.56, _elapsed)
	draw_set_transform_matrix(layout * Transform2D(-0.055, Vector2(112 - 700 * slide, 120)))
	_banner(Rect2(8, 10, 504, 96), TV.BLUE)
	_banner(Rect2(0, 0, 504, 96), _accent)
	draw_colored_polygon(Transform2D(0, Vector2(85, 44)) * PackedVector2Array(CROWN), TV.INK)
	TV.text(self, Rect2(154, -3, 342, 96), _winner + "获胜！", 55, TV.INK)
	var punch := 1.0 - smoothstep(0.42, 0.82, _elapsed)
	var title := Transform2D(-0.045, Vector2.ONE * (1 + 0.16 * punch), 0.09, Vector2(96 - 1000 * punch, 399))
	draw_set_transform_matrix(layout * title)
	for i in _id_lines.size():
		var y := (i - (_id_lines.size() - 1) * 0.5) * _id_size * 1.14
		var rect := Rect2(0, y - 150, 750, 300)
		TV.text(self, Rect2(rect.position + Vector2(5, 10), rect.size), _id_lines[i], _id_size, TV.BLUE)
		TV.text(self, rect, _id_lines[i], _id_size, TV.LIME)
	var enter := 1.0 - smoothstep(0.54, 0.88, _elapsed)
	draw_set_transform_matrix(layout * Transform2D(-0.045, Vector2(110 - 810 * enter, 592)))
	_banner(Rect2(0, 7, 156, 60), _accent)
	TV.text(self, Rect2(0, 5, 156, 60), "MVP", 45, TV.INK, HORIZONTAL_ALIGNMENT_CENTER, true)
	TV.text(self, Rect2(182, 0, 450, 70), seat_id + "   " + character, 48, TV.WHITE)
	TV.text(self, Rect2(186, 68, 475, 43), _credit, 30, _accent)
	draw_set_transform_matrix(layout)
	TV.text(self, Rect2(116, 742, 570, 57), _tally, 32, TV.WHITE)
	draw_rect(Rect2(116, 815, 465, 5), Color("343c5a"))
	draw_rect(Rect2(116, 815, 465 * _elapsed / DURATION, 5), _accent)

func _banner(rect: Rect2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([rect.position + Vector2(22, 0), Vector2(rect.end.x, rect.position.y),
		rect.end - Vector2(22, 0), Vector2(rect.position.x, rect.end.y)]), color)

func _draw_stage(layout: Transform2D) -> void:
	for i in 26:
		var ray := Vector2.from_angle(i * TAU / 26 + _elapsed * 0.055)
		draw_colored_polygon(PackedVector2Array([CENTER, CENTER + ray * 1900, CENTER + ray.rotated(0.095) * 1900]),
			TV.INK.lerp(_accent, 0.045))
	draw_circle(CENTER, 394, _accent, false, 3, true)
	draw_circle(CENTER, 374, _accent, true, -1, true)
	for i in 20:
		var ray := Vector2.from_angle(i * TAU / 20 - _elapsed * 0.11)
		draw_colored_polygon(PackedVector2Array([CENTER, CENTER + ray * 373, CENTER + ray.rotated(0.14) * 373]),
			Color(1, 1, 1, 0.16))
	draw_circle(CENTER, 298, Color(1, 1, 1, 0.16), true, -1, true)
	for i in 8:
		var angle := i * PI / 4 + _elapsed * 0.21
		draw_arc(CENTER, 410, angle, angle + 0.43, 32, TV.LIME if i % 2 else TV.BLUE, 10, true)
	draw_set_transform_matrix(layout * Transform2D(0, Vector2(1, 0.16), 0, CENTER + Vector2(0, 333)))
	draw_circle(Vector2(0, 156), 277, TV.INK, true, -1, true)
	draw_circle(Vector2(0, 100), 274, TV.BLUE, true, -1, true)
	draw_circle(Vector2.ZERO, 274, TV.WHITE, true, -1, true)
	draw_circle(Vector2.ZERO, 252, TV.INK, true, -1, true)
	draw_circle(Vector2.ZERO, 148 * (1 - performer.height), Color("080a1c"), true, -1, true)
	draw_set_transform_matrix(layout)

func _draw_confetti() -> void:
	var colors := [TV.LIME, _accent, TV.WHITE, TV.BLUE]
	for i in 88:
		var y := fmod(i * 113.0 + _elapsed * (91 + i % 6 * 25), 990) - 45
		var x := fmod(i * 379.0, 1670) + 35 * sin(i + _elapsed * 3)
		if x < 800 and y > 40 and y < 866:
			continue
		var dir := Vector2.from_angle(i + _elapsed * (i % 3 + 1))
		draw_line(Vector2(x, y), Vector2(x, y) + dir * (12 + i % 4 * 5), colors[i % 4], 2 + 7 * absf(sin(_elapsed * 5 + i)), true)
