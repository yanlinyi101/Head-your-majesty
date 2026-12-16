extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var script := load("res://scripts/game/ultra_state.gd") as Script
	if script == null:
		_fail("Ultra state script is missing")
		return
	var state = script.new(10.0, 3.0, 4.0, 7)
	var first_default = script.new()
	var second_default = script.new()
	if first_default._rng.seed == second_default._rng.seed:
		_fail("Default Ultra RNG seeds were identical")
		return
	var cat_only := {"head": "cat", "fore_left": "cat", "fore_right": "cat", "hind_left": "cat", "hind_right": "cat"}
	var eagle_only := {"head": "eagle", "fore_left": "eagle", "fore_right": "eagle", "hind_left": "eagle", "hind_right": "eagle"}
	var mixed := {"head": "cat", "fore_left": "cat", "fore_right": "cat", "hind_left": "eagle", "hind_right": "eagle"}
	var headless := {"head": "", "fore_left": "cat", "fore_right": "eagle", "hind_left": "cat", "hind_right": "eagle"}
	var empty_head_new_species := {"head": "", "fore_left": "crab", "fore_right": "crab", "hind_left": "frog", "hind_right": "frog"}
	var distinct := {"head": "ram", "fore_left": "eagle", "fore_right": "eagle", "hind_left": "frog", "hind_right": "frog"}
	for ticket in 8:
		var expected := "ram" if ticket < 4 else "eagle" if ticket < 6 else "frog"
		if state.resolve_species(distinct, ticket) != expected:
			_fail("Three species did not receive exactly 4:2:2 tickets")
			return
	distinct.erase("fore_left")
	distinct.erase("fore_right")
	for ticket in 6:
		if state.resolve_species(distinct, ticket) != ("ram" if ticket < 4 else "frog"):
			_fail("One missing pair did not redistribute 4:2 tickets")
			return
	for species: String in CharacterLoadout.SPECIES:
		var solo := UltraState.new()
		solo.add_energy(100.0, {"head": species})
		if solo.stored_species != species or not solo.release() or solo.active_species != species:
			_fail("An animal head alone could not charge, store and release " + species)
			return
	if state.can_charge(cat_only) == false or state.can_charge(eagle_only) == false:
		_fail("Ordinary animal heads were not eligible to charge Ultra")
		return
	if state.can_charge(headless):
		_fail("Headless loadout was eligible to charge Ultra")
		return
	for index in range(5):
		if state.resolve_species(cat_only, index) != "cat":
			_fail("Full cat loadout did not resolve to cat")
			return
	for index in range(8):
		var expected := "cat" if index < 6 else "eagle"
		if state.resolve_species(mixed, index) != expected:
			_fail("Mixed loadout weighted slot %d incorrectly" % index)
			return
	for index in range(5):
		if state.resolve_species(eagle_only, index) != "eagle":
			_fail("Full eagle loadout did not resolve to eagle")
			return
	for index in range(4):
		var expected := "cat" if index % 2 == 0 else "eagle"
		if state.resolve_species(headless, index) != expected:
			_fail("Headless loadout weighted slot %d incorrectly" % index)
			return
	for index in range(4):
		var expected := "crab" if index < 2 else "frog"
		if state.resolve_species(empty_head_new_species, index) != expected:
			_fail("Empty-head loadout did not reweight the two limb pairs at slot %d" % index)
			return
	state.add_energy(6.0, mixed)
	if state.energy != 6.0 or state.stored_species != "":
		_fail("Partial energy was not retained")
		return
	state.set_crowned(true)
	if state.can_charge(cat_only):
		_fail("Crowned state reported Ultra charge eligibility")
		return
	state.add_energy(5.0, cat_only)
	if state.energy != 6.0:
		_fail("Crown did not pause partial energy")
		return
	state.set_crowned(false)
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = 7
	var expected_stored := "cat" if (expected_rng.randi() + 0.5) / 4294967296.0 < 0.75 else "eagle"
	state.add_energy(4.0, mixed)
	if state.energy != 10.0 or state.stored_species != expected_stored:
		_fail("Threshold did not store a roll from the current loadout")
		return
	if state.can_charge(mixed):
		_fail("Stored Ultra state reported charge eligibility")
		return
	state.add_energy(2.0, cat_only)
	if state.energy != 10.0 or state.stored_species != expected_stored:
		_fail("Stored roll changed or energy exceeded one stored charge")
		return
	if not state.release() or state.stored_species != "" or state.energy != 0.0:
		_fail("Release did not consume stored roll and reset energy")
		return
	if state.active_species != expected_stored or not state.blocks_legitimacy():
		_fail("Eagle active state did not block legitimacy")
		return
	state.add_energy(10.0, cat_only)
	if state.stored_species != "cat" or state.energy != 10.0:
		_fail("Energy did not recharge while an effect was active")
		return
	if state.release():
		_fail("Active effect allowed another release")
		return
	state.set_crowned(true)
	if state.active_species != "" or state.active_time_remaining != 0.0 or state.release():
		_fail("Crown did not end the effect and lock release")
		return
	state.set_crowned(false)
	if not state.release() or state.active_species != "cat":
		_fail("Losing crown did not unlock stored release")
		return
	state.tick(3.0)
	if state.active_species != "" or state.blocks_legitimacy():
		_fail("Timed effect did not end")
		return
	state.set_crowned(true)
	state.set_crowned(false)
	state.add_energy(10.0, headless)
	if state.energy != 0.0 or state.stored_species != "":
		_fail("Headless state increased or stored Ultra energy")
		return
	state.add_energy(10.0, cat_only)
	if not state.release():
		_fail("Ordinary animal head could not release its stored effect")
		return
	state.end_active_effect()
	if state.try_eagle_grab(true, true, true) != state.GrabOutcome.NOT_EAGLE:
		_fail("Cat effect exposed Eagle grab")
		return
	state.add_energy(10.0, eagle_only)
	if not state.release() or state.active_species != "eagle":
		_fail("Eagle loadout could not activate Eagle effect")
		return
	if state.try_eagle_grab(true, true, true) != state.GrabOutcome.NEED_FREE_HAND:
		_fail("Full hands did not return explicit free-hand result")
		return
	if state.eagle_grab_chance_used:
		_fail("Full hands consumed Eagle grab chance")
		return
	if state.try_eagle_grab(false, false, true) != state.GrabOutcome.MISSED:
		_fail("Empty grab did not return miss")
		return
	if not state.eagle_grab_chance_used:
		_fail("Empty grab did not consume Eagle grab chance")
		return
	if state.try_eagle_grab(true, false, false) != state.GrabOutcome.CHANCE_USED:
		_fail("Used Eagle grab chance was not enforced")
		return
	state.set_crowned(true)
	state.set_crowned(false)
	state.add_energy(10.0, eagle_only)
	if not state.release() or state.eagle_grab_chance_used:
		_fail("Fresh Eagle activation did not reset its grab chance")
		return
	if state.try_eagle_grab(true, false, false) != state.GrabOutcome.GRAB_ALLOWED:
		_fail("Available Eagle grab did not return allowed")
		return
	if not state.eagle_grab_chance_used:
		_fail("Successful Eagle grab did not consume its chance")
		return
	if not _check_distribution(cat_only, {"cat": 8}, 12879):
		return
	if not _check_distribution({"head": "frog", "fore_left": "ram", "fore_right": "ram", "hind_left": "cat", "hind_right": "cat"},
			{"cat": 2, "ram": 2, "frog": 4}, 52067):
		return
	if not _check_distribution({"head": "ram", "fore_right": "eagle", "hind_left": "frog", "hind_right": "frog"},
			{"eagle": 1, "ram": 4, "frog": 2}, 9133):
		return
	print("PASS test_ultra_state")
	quit(0)

func _check_distribution(parts: Dictionary, weights: Dictionary, roll_seed: int) -> bool:
	const SAMPLES := 108000
	var bins := PackedInt32Array()
	bins.resize(360)
	var state := UltraState.new(1.0, 8.0, 8.0, roll_seed)
	var draw := {}
	state.drawn.connect(func(arcs: Dictionary[String, Vector2], winner: String, stop_angle: float):
		draw.arcs = arcs
		draw.winner = winner
		draw.angle = stop_angle)
	var counts := {}
	var angles_seen := {}
	var ticket_count := 0.0
	for species: String in weights:
		counts[species] = 0
		ticket_count += weights[species]
	for sample in SAMPLES:
		draw.clear()
		state.add_energy(1.0, parts)
		if draw.is_empty() or draw.angle < 0.0 or draw.angle >= TAU or not weights.has(draw.winner):
			_fail("Every full charge must emit one eligible award and an angle in [0, 2π)")
			return false
		if sample == 0:
			var start := 0.0
			if draw.arcs.keys() != weights.keys():
				_fail("Wheel sectors must use a stable species order and include every eligible species")
				return false
			for species: String in weights:
				var end := start + TAU * float(weights[species]) / ticket_count
				if not draw.arcs[species].is_equal_approx(Vector2(start, end)):
					_fail("Wheel sectors must be contiguous and proportional to the loadout")
					return false
				start = end
		var winning_arc: Vector2 = draw.arcs[draw.winner]
		if draw.winner != state.stored_species or draw.angle < winning_arc.x or draw.angle >= winning_arc.y:
			_fail("The needle must land inside the sector belonging to the granted Ultra")
			return false
		bins[floori(rad_to_deg(draw.angle))] += 1
		angles_seen[draw.angle] = true
		counts[draw.winner] += 1
		state.release()
		state.end_active_effect()
	var expected := SAMPLES / 360.0
	var chi_squared := 0.0
	for count in bins:
		chi_squared += pow(count - expected, 2) / expected
	# 359 degrees of freedom. Fix the seed so the check stays reproducible.
	if chi_squared > 500.0 or bins.count(0) > 0 or angles_seen.size() < SAMPLES * 0.99:
		_fail("Full-circle samples were clustered or snapped: chi² %.1f, distinct %d" % [chi_squared, angles_seen.size()])
		return false
	for species: String in weights:
		var odds: float = weights[species] / ticket_count
		var tolerance := 6.0 * sqrt(SAMPLES * odds * (1.0 - odds))
		if absf(counts[species] - SAMPLES * odds) > tolerance:
			_fail("Observed %s awards were inconsistent with ticket weights" % species)
			return false
	print("360-bin wheel draw: n=%d, chi²=%.1f, distinct=%d, awards=%s" % [SAMPLES, chi_squared, angles_seen.size(), counts])
	return true

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
