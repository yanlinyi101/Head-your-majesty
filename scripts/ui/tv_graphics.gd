extends RefCounted

const INK := Color("#12172d")
const BLUE := Color("#243ed3")
const LIME := Color("#ddf850")
const WHITE := Color("#f1f2eb")
const CORAL := Color("#f97964")
const TEAL := Color("#67d3c7")
const PORTRAITS := {
	"cat": preload("res://assets/ui/paper-theater/cat.png"),
	"eagle": preload("res://assets/ui/paper-theater/eagle.png"),
	"ram": preload("res://assets/ui/telecast/ram.png"),
	"crab": preload("res://assets/ui/telecast/crab.png"),
	"frog": preload("res://assets/ui/telecast/frog.png"),
}
const NAMES := {"cat": "猫疾跑", "eagle": "鹰飞行", "ram": "公羊冲锋", "crab": "蟹抓投", "frog": "蛙弹舌"}

static var _body_font: SystemFont
static var _number_font: SystemFont

static func font(numbers := false) -> Font:
	if numbers:
		if _number_font == null:
			_number_font = SystemFont.new()
			_number_font.font_names = PackedStringArray(["Bahnschrift", "Arial Narrow", "DejaVu Sans"])
			_number_font.font_weight = 800
		return _number_font
	if _body_font == null:
		_body_font = SystemFont.new()
		_body_font.font_names = PackedStringArray(["Noto Sans SC", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "SimHei"])
		_body_font.font_weight = 800
	return _body_font

static func text(canvas: Control, rect: Rect2, value: String, px: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, numbers := false) -> void:
	var face := font(numbers)
	var baseline := (rect.size.y - face.get_height(px)) * 0.5 + face.get_ascent(px)
	canvas.draw_string(face, rect.position + Vector2(0, baseline), value, align, rect.size.x, px, color)

static func scale_for(bounds: Vector2) -> float:
	return maxf(0.52, minf(bounds.x / 1600.0, bounds.y / 900.0))

# Joining a controller can transfer a bot's actor to any free local seat.
static func seat_number(game: Node, actor: CharacterActor) -> int:
	if actor.has_meta(&"online_seat"):
		return int(actor.get_meta(&"online_seat")) + 1
	var local: Array = game.local_players.get_local_actors() if is_instance_valid(game.local_players) else []
	var index := local.find(actor)
	if index >= 0:
		return index + 1
	var number := local.size()
	for candidate in game.actors:
		if not local.has(candidate):
			number += 1
			if candidate == actor:
				return number
	return 0
