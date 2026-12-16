extends Control

signal landed(actor: CharacterActor)

const TV := preload("res://scripts/ui/tv_graphics.gd")
const CLICK := preload("res://assets/audio/actions/wheel-click.wav")
const CHIME := preload("res://assets/audio/actions/wheel-land.wav")
const TITLES := TV.NAMES
const DETAILS := {"eagle": "空中飞行", "ram": "直线冲锋", "crab": "双钳抓投", "frog": "两次弹舌"}
const SECTOR_COLORS := {"cat": Color("#d4dfef"), "eagle": Color("#98b2da"), "ram": Color("#c1b5d2"),
	"crab": Color("#d4dfef"), "frog": Color("#91bdc8")}
const BOX := Vector2(438, 214)
const HUB := Vector2(107, 110)
const RADIUS := 95.0
const SPIN := 1.65
const HOLD := 1.1
const PULSE := 0.36
const PINS := 12
const SPIN_META := &"ultra_wheel_spinning"
const VISIBLE_META := &"ultra_wheel_visible"

var _actor: CharacterActor
var _seats: Node
var _winner: String
var _arcs: Dictionary[String, Vector2] = {}
var _art_origin := 0.0
var _target: float
var _angle := 0.0
var _elapsed := 0.0
var _landed := false
var _fit := 1.0
var _pulse := 0.0
var _caption := Label.new()
var _sound := AudioStreamPlayer.new()

func present(actor: CharacterActor, arcs: Dictionary[String, Vector2], winner: String, stop_angle: float, seats: Node) -> void:
	_actor = actor
	_seats = seats
	_winner = winner
	_arcs = arcs
	_target = 2.0 * TAU + stop_angle
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_actor.set_meta(SPIN_META, get_instance_id())
	_actor.set_meta(VISIBLE_META, get_instance_id())
	# Lay out the artwork once for this loadout, independently of where the spin ends.
	var widest := 0.0
	for arc: Vector2 in _arcs.values():
		var width := arc.y - arc.x
		if width > widest:
			widest = width
			_art_origin = (arc.x + arc.y) * 0.5
	add_child(_sound)
	_sound.volume_db = -13
	_sound.stream = CLICK
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.position = Vector2(231, 87)
	_caption.size = Vector2(198, 49)
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_override("font", TV.font())
	_caption.add_theme_font_size_override("font_size", 37)
	_caption.add_theme_color_override("font_color", TV.WHITE)
	_caption.add_theme_constant_override("outline_size", 0)
	_caption.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	_caption.text = "抽取中"
	add_child(_caption)
	if _seats != null:
		_seats.members_changed.connect(_place_in_view)
	get_parent_control().resized.connect(_place_in_view, CONNECT_DEFERRED)
	_place_in_view()

func _place_in_view() -> void:
	var bounds := Rect2(Vector2.ZERO, get_parent_control().size)
	if _seats != null:
		if not _seats.get_local_actors().has(_actor):
			dismiss({})
			return
		bounds = _seats.get_hud_rect(_actor)
	if not bounds.has_area():
		return
	var anchor := bounds.end / get_parent_control().size
	anchor_left = anchor.x
	anchor_right = anchor.x
	anchor_top = anchor.y
	anchor_bottom = anchor.y
	var largest := BOX * 1.055 + Vector2(31, 31)
	_fit = minf(TV.scale_for(bounds.size), minf(bounds.size.x / largest.x, bounds.size.y / largest.y))
	pivot_offset = BOX
	offset_right = -31.0 * _fit
	offset_bottom = -31.0 * _fit
	offset_left = offset_right - BOX.x
	offset_top = offset_bottom - BOX.y
	scale = Vector2.ONE * _fit * (1.0 + 0.055 * _pulse)

func _process(delta: float) -> void:
	if not is_instance_valid(_actor) or _actor.get_meta(VISIBLE_META, 0) != get_instance_id() or _actor.abilities.state.stored_species != _winner:
		# An early release exposes the live timer immediately. Let a landing chime ring out.
		hide()
		_clear_meta(VISIBLE_META)
		_clear_meta(SPIN_META)
		set_process(false)
		if _landed and _sound.playing:
			_sound.finished.connect(queue_free, CONNECT_ONE_SHOT)
		else:
			queue_free()
		return
	_elapsed += delta
	if not _landed:
		var t := minf(_elapsed / SPIN, 1.0)
		var previous_pin := floori(_angle * PINS / TAU)
		_angle = _target * (1.0 - (1.0 - t) * (1.0 - t))
		if t >= 1.0:
			_landed = true
			_clear_meta(SPIN_META)
			_caption.text = TITLES[_winner]
			_sound.stream = CHIME
			_sound.pitch_scale = 1.0
			_sound.play()
			landed.emit(_actor)
		elif floori(_angle * PINS / TAU) != previous_pin:
			_sound.pitch_scale = lerpf(1.12, 0.84, t)
			_sound.play()
	if _landed:
		var since_landing := _elapsed - SPIN
		_pulse = sin(PI * since_landing / PULSE) if since_landing < PULSE else 0.0
		scale = Vector2.ONE * _fit * (1.0 + 0.055 * _pulse)
		modulate.a = clampf((HOLD - since_landing) / 0.2, 0.0, 1.0)
		if since_landing >= HOLD:
			dismiss({})
			return
	queue_redraw()

func dismiss(_result: Dictionary) -> void:
	hide()
	set_process(false)
	_clear_meta(SPIN_META)
	_clear_meta(VISIBLE_META)
	_sound.stop()
	queue_free()

func _clear_meta(key: StringName) -> void:
	if is_instance_valid(_actor) and _actor.get_meta(key, 0) == get_instance_id():
		_actor.remove_meta(key)

func _exit_tree() -> void:
	_clear_meta(SPIN_META)
	_clear_meta(VISIBLE_META)

func _draw() -> void:
	if _arcs.is_empty():
		return
	var card := Rect2(161, 42, 277, 143)
	draw_rect(Rect2(card.position + Vector2(0, 3), card.size), Color("#141d3135"))
	draw_rect(card, TV.INK.lerp(TV.BLUE, 0.22 * _pulse))
	draw_rect(Rect2(161, 42, 277, 4), TV.BLUE.lerp(TV.LIME, _pulse))
	draw_colored_polygon(PackedVector2Array([Vector2(233, 70), Vector2(250, 70), Vector2(248, 74), Vector2(231, 74)]), TV.LIME)
	TV.text(self, Rect2(257, 59, 157, 28), "随机 ULTRA", 16, Color("#c7cfe6"))
	if _landed:
		if _winner == "cat":
			var gain := roundi(100.0 * (_actor.abilities.CAT_SPEED_MULTIPLIER - 1.0))
			TV.text(self, Rect2(231, 138, 37, 28), "移速", 16, TV.LIME)
			TV.text(self, Rect2(268, 138, 84, 28), "+%d%%" % gain, 19, TV.LIME, HORIZONTAL_ALIGNMENT_LEFT, true)
		else:
			TV.text(self, Rect2(231, 138, 195, 28), DETAILS[_winner], 16, TV.LIME)
	draw_circle(HUB + Vector2(0, 3), 107, Color("#12182c50"), true, -1, true)
	draw_circle(HUB, 107, TV.WHITE, true, -1, true)
	draw_circle(HUB, 105, TV.INK, true, -1, true)
	# The board, portraits and odds rotate together. Its fixed peg always points up.
	draw_set_transform(HUB, _art_origin - _angle)
	for species: String in _arcs:
		_draw_sector(species)
	for species: String in _arcs:
		_draw_ticket(species)
	draw_set_transform(Vector2.ZERO)
	draw_circle(HUB, 10, TV.INK, true, -1, true)
	draw_circle(HUB, 8, TV.WHITE, true, -1, true)
	draw_circle(HUB, 5, TV.INK, true, -1, true)
	draw_colored_polygon(PackedVector2Array([Vector2(97, -1), Vector2(117, -1), Vector2(107, 21)]), TV.INK)
	draw_colored_polygon(PackedVector2Array([Vector2(100, 1), Vector2(114, 1), Vector2(107, 15)]), TV.LIME)

func _draw_sector(species: String) -> void:
	var arc: Vector2 = _arcs[species]
	var width := arc.y - arc.x
	var peg := fposmod(_angle, TAU)
	var selected := peg >= arc.x and peg < arc.y
	var color: Color = TV.LIME if selected else SECTOR_COLORS[species]
	if _arcs.size() == 1:
		draw_circle(Vector2.ZERO, RADIUS, color, true, -1, true)
	else:
		var wedge := PackedVector2Array([Vector2.ZERO])
		var steps := ceili(96 * width / TAU)
		for i in steps + 1:
			var bearing := lerpf(arc.x, arc.y, float(i) / steps) - _art_origin
			wedge.append(Vector2.UP.rotated(bearing) * RADIUS)
		draw_colored_polygon(wedge, color)
		draw_line(Vector2.ZERO, wedge[1], TV.INK, 2.5, true)

func _draw_ticket(species: String) -> void:
	var arc: Vector2 = _arcs[species]
	var width := arc.y - arc.x
	var angle := (arc.x + arc.y) * 0.5 - _art_origin
	var odds := str(snappedf(100.0 * width / TAU, 0.1)).trim_suffix(".0") + "%"
	var face := TV.PORTRAITS[species] as Texture2D
	if width >= PI - 0.001 and absf(sin(angle)) < 0.35:
		var center := Vector2.UP.rotated(angle) * 51.0
		draw_texture_rect(face, Rect2(center + Vector2(-50, -35), Vector2(70, 70)), false)
		TV.text(self, Rect2(center + Vector2(28, -16), Vector2(48, 32)), odds, 21, TV.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	else:
		var small := width < TAU * 0.20
		var center := Vector2.UP.rotated(angle) * (71.0 if small else 62.0)
		var side := 32.0 if small else 41.0
		draw_texture_rect(face, Rect2(center - Vector2(side * 0.5, side * 0.80), Vector2(side, side)), false)
		TV.text(self, Rect2(center + Vector2(-23, side * 0.24), Vector2(46, 21)), odds, 13 if small else 16, TV.INK, HORIZONTAL_ALIGNMENT_CENTER, true)
