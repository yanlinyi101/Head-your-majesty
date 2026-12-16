extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const BotBrain := preload("res://scripts/characters/bot_brain.gd")

# Observe the decision before attach releases any grips or changes the crown state.
class ObservedHead extends HeadSystem:
	var first := ""
	var start_frame := 0
	var requests := {}
	var request_frame := -1

	func can_pick_up(actor: Node3D) -> bool:
		var eligible := super(actor)
		if request_frame != Engine.get_physics_frames():
			request_frame = Engine.get_physics_frames()
			requests.clear()
		if eligible and not requests.has(actor):
			requests[actor] = "%.8f" % global_position.distance_to(actor.global_position)
		return eligible

	func attach_to_carrier(id: String, carrier: Node3D) -> void:
		var frame := Engine.get_physics_frames() - start_frame
		var positions := PackedStringArray()
		for actor: CharacterActor in get_parent().actors:
			if actor.is_bot:
				positions.append("%s=%s/%.8f(%s)" % [actor.participant_id, requests.get(actor, "-"),
					global_position.distance_to(actor.global_position), super.can_pick_up(actor)])
		var held := is_grabbed()
		super(id, carrier)
		if first.is_empty() and state == State.WORN:
			first = carrier_id
			print("frame=%d time=%.3f grabbed=%s request/attach_m(eligible) %s first=%s" % [
				frame, float(frame) / Engine.physics_ticks_per_second, held, " ".join(positions), first])

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var runs := 30 if OS.get_cmdline_user_args().has("--sample") else 1
	var distribution := {}
	for run in range(1, runs + 1):
		var id := await _opening(run, true, false)
		distribution[id] = distribution.get(id, 0) + 1
	print("FOUR BOT openings ", distribution)
	for run in range(1, 4):
		var normal := await _opening(run, false, false)
		var early := await _opening(run, false, true)
		if normal != early:
			failures.append("First crown changed for seed %d with early bot_2: %s -> %s" % [run, normal, early])
	await _check_nearest_and_grip()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("BOT PICKUP TESTS PASSED")
	quit(0 if failures.is_empty() else 1)

func _opening(run: int, four_bots: bool, early: bool) -> String:
	seed(run)
	var game := TeamScene.instantiate()
	var head: HeadSystem = game.get_node("KingHead")
	var origin := head.drop_origin
	head.set_script(ObservedHead)
	head.drop_origin = origin
	var probe := head as ObservedHead
	probe.start_frame = Engine.get_physics_frames()
	root.add_child(game)
	await process_frame
	await physics_frame
	if four_bots:
		game.get_node("PlayerController").set_physics_process(false)
		game.player.is_bot = true
		var brain := BotBrain.new()
		brain.actor_path = ^"../Player"
		brain.player_path = ^"../Player"
		brain.head_path = ^"../KingHead"
		game.add_child(brain)
	if early:
		game.get_node("SecondEnemyBrain").process_physics_priority = -1
	print("seed=%d bots=%d bot_2_priority=%d" % [run, 4 if four_bots else 3, -1 if early else 0])
	for tick in 360:
		await physics_frame
		if not probe.first.is_empty():
			break
	var id := probe.first
	if id.is_empty() or game.match_controller.current_carrier_id != id:
		failures.append("Expected the first bot pickup to establish a scoring carrier.")
	game.free()
	await process_frame
	return id

func _check_nearest_and_grip() -> void:
	var game := TeamScene.instantiate()
	# This synthetic fixture wears and drops a crown within two ticks, faster
	# than the audio mixer can release its clips at shutdown. Keep audio on in _opening.
	game.get_node("MatchAudio").free()
	root.add_child(game)
	await process_frame
	await physics_frame
	var head: HeadSystem = game.king_head
	var far := game.get_node("AllyBrain")
	var near := game.get_node("SecondEnemyBrain")
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
		brain._opening_head_grace = 0.0
	for actor: CharacterActor in game.actors:
		actor.set_physics_process(false)
	game.get_node("PlayerController").set_physics_process(false)
	head.mark_landed()
	head.global_position = Vector3.UP * 3.0
	far.actor.global_position = head.global_position + Vector3.LEFT * 1.5
	near.actor.global_position = head.global_position + Vector3.RIGHT * 1.1
	far._seek_head()
	near._seek_head()
	await process_frame
	print("nearest: ally_1=1.50 bot_2=1.10 first=", head.carrier_id)
	if head.carrier_id != "bot_2" or not near.actor.is_carrier or far.actor.is_carrier:
		failures.append("The closer eligible bot must win even if the other requests first.")
	if head.carrier_node:
		game._drop_head(head.carrier_node, Vector3.ZERO)
	head.global_position = game.player.get_node("PhysicalRig").get_hand_position("left")
	near.actor.global_position = head.global_position + Vector3.RIGHT * 1.1
	var hand: HandGrabber = game.player.get_node("PhysicalRig/LeftHandGrabber")
	# The hand closes between the first request and the frame's final decision.
	near._seek_head()
	if not hand.grab(head):
		failures.append("Failed to establish a real player hand joint.")
	await process_frame
	near._seek_head()
	await process_frame
	print("held: hand=", hand.is_holding(head), " carrier=", head.carrier_id)
	if not hand.is_holding(head) or head.state != HeadSystem.State.LOOSE:
		failures.append("A bot took the crown from the player's hand.")
	game.free()
	await process_frame
