extends SceneTree

const Team := preload("res://scenes/TeamMain.tscn")
const Wheel := preload("res://scripts/ui/ultra_wheel.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var game := Team.instantiate()
	root.add_child(game)
	await process_frame
	var actor: CharacterActor = game.player
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	actor.abilities.state._rng.seed = 18921
	loadout.set_part("head", "cat")
	loadout.equip_limb_pair("fore", "cat")
	loadout.equip_limb_pair("hind", "cat")
	var single_stops: Array[float] = []
	for draw in 12:
		actor.add_rune_energy(100)
		var solo := game.hud.get_node("Root/UltraWheel_player") as Wheel
		solo._process(Wheel.SPIN)
		single_stops.append(fposmod(solo._art_origin - solo._angle, TAU))
		_check(is_equal_approx(solo._art_origin, PI), "A full-circle board's artwork must keep the same local orientation on every draw")
		solo.dismiss({})
		solo.free()
		actor.request_ultra()
		actor.abilities.state.end_active_effect()
	_check(single_stops.max() - single_stops.min() > TAU / 3.0,
		"Repeated draws of the same Ultra must stop at different orientations over the full wheel")
	loadout.equip_limb_pair("fore", "frog")
	loadout.equip_limb_pair("hind", "ram")
	actor.add_rune_energy(100)
	var wheel: Wheel = game.hud.get_node_or_null("Root/UltraWheel_player")
	if wheel == null:
		push_error("A human reaching full charge should produce a wheel in the live HUD")
		quit(1)
		return
	wheel.set_process(false)
	var winner: String = actor.abilities.state.stored_species
	var landings: Array[CharacterActor] = []
	_check(wheel.has_signal("landed"), "The wheel must notify the HUD exactly once when it lands")
	if wheel.has_signal("landed"):
		wheel.connect("landed", func(subject: CharacterActor): landings.append(subject))
	_check(actor.has_meta(&"ultra_wheel_visible"), "The personal card must yield the corner to the wheel")
	_check(wheel.anchor_bottom == 1.0, "The wheel belongs in the bottom right of the player view")
	var frog_arc: Vector2 = wheel._arcs.frog
	var cat_arc: Vector2 = wheel._arcs.cat
	_check(is_equal_approx((cat_arc.y - cat_arc.x) / (frog_arc.y - frog_arc.x), 2.0),
		"Head and limb sectors must be proportional to eligible tickets")
	var previous_angle := 0.0
	var previous_step := INF
	var settled_scale := wheel.scale
	for i in 100:
		wheel._process(Wheel.SPIN / 100.0)
		var step := wheel._angle - previous_angle
		_check(step > 0.0 and step < previous_step, "The wheel face should slow continuously under the fixed peg")
		previous_angle = wheel._angle
		previous_step = step
		if i == 15:
			_check(wheel._sound.stream == Wheel.CLICK and wheel._sound.playing,
				"Wheel should issue a detent click while crossing pins")
			loadout.set_part("head", "crab")
	wheel._process(0.0001)
	var final_angle := fposmod(wheel._angle, TAU)
	var winning_arc: Vector2 = wheel._arcs[winner]
	_check(final_angle >= winning_arc.x and final_angle < winning_arc.y and wheel._caption.text == Wheel.TITLES[winner],
		"Pointer and caption must match the stored result even after changing parts")
	_check(wheel._sound.stream == Wheel.CHIME and wheel._sound.playing and not actor.has_meta(Wheel.SPIN_META),
		"Landing should play a distinct bell and reveal the result")
	_check(landings == [actor], "Landing must notify the correct seat exactly once")
	wheel._process(0.10)
	_check(wheel.scale.x > settled_scale.x and wheel.scale.x < settled_scale.x * 1.10,
		"Landing briefly enlarges the Ultra indicator without displacing other players")
	wheel._process(0.42)
	_check(wheel.scale.is_equal_approx(settled_scale), "The indicator returns to its original scale")
	_check(actor.request_ultra() and actor.abilities.state.active_species == winner, "Draw and gameplay ability diverged")
	game.local_players.join_device(5)
	var ally: CharacterActor = game.local_players.members[1].actor
	ally.get_node("Loadout").set_part("head", "frog")
	ally.add_rune_energy(100)
	var second: Wheel = game.hud.get_node_or_null("Root/UltraWheel_" + ally.participant_id)
	_check(second != null and second.anchor_right == 1.0 and wheel.anchor_right == 0.5, "Each seat needs its own wheel")
	wheel._process(0.01)
	_check(not actor.has_meta(&"ultra_wheel_visible"), "Using the stored Ultra must immediately uncover its running timer")
	game.local_players.join_device(6)
	game.local_players.join_device(7)
	var bottom_wheels: Array[Wheel] = []
	for index in [2, 3]:
		var local_actor: CharacterActor = game.local_players.members[index].actor
		local_actor.get_node("Loadout").set_part("head", "cat")
		local_actor.add_rune_energy(100)
		var local_wheel: Wheel = game.hud.get_node("Root/UltraWheel_" + local_actor.participant_id)
		var cell: Rect2 = game.local_players.get_hud_rect(local_actor)
		_check(cell.encloses(local_wheel.get_global_rect()), "Seat %d wheel %s must fit its cell %s" % [index + 1, local_wheel.get_global_rect(), cell])
		bottom_wheels.append(local_wheel)
	var early := bottom_wheels[0]
	_check(not early._actor.request_ultra() and early._actor.abilities.state.stored_species == "cat",
		"A local Ultra cannot be spent before the wheel reveals it")
	early._process(Wheel.SPIN)
	_check(early._actor.request_ultra(), "The local release button should work immediately after landing")
	early._process(0.01)
	_check(not early.visible and not early._actor.has_meta(Wheel.VISIBLE_META), "Releasing during the result must immediately show the new timer")
	var repeat_arcs: Dictionary[String, Vector2] = {"frog": Vector2(0, TAU)}
	game._on_ultra_drawn(repeat_arcs, "frog", 0.73, ally)
	var replacement := instance_from_id(ally.get_meta(Wheel.VISIBLE_META)) as Wheel
	second._process(0.01)
	_check(replacement != second and ally.get_meta(Wheel.SPIN_META, 0) == replacement.get_instance_id()
		and ally.get_meta(Wheel.VISIBLE_META, 0) == replacement.get_instance_id(),
		"Cleanup of a superseded wheel must preserve the new draw and its input gate")
	game.local_players.leave_device(5)
	await process_frame
	await process_frame
	_check(not is_instance_valid(replacement) and not ally.has_meta(Wheel.SPIN_META), "Leaving should clear a running spin")
	game.match_controller.finish_match()
	await process_frame
	await process_frame
	_check(not is_instance_valid(wheel) and not is_instance_valid(bottom_wheels[1]), "The result screen should clear its wheels")
	game.free()
	# Fixed simulation speed does not advance the dummy audio mixer's real-time cleanup.
	OS.delay_msec(300)
	await process_frame
	await process_frame
	if failures.is_empty():
		print("PASS test_ultra_wheel")
	else:
		for message in failures:
			push_error(message)
	quit(0 if failures.is_empty() else 1)

func _check(value: bool, message: String) -> void:
	if not value and not failures.has(message):
		failures.append(message)
