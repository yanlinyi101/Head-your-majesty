extends SubViewport

const Character := preload("res://scenes/Character.tscn")

var avatar: CharacterActor
var _rig: PhysicalRig
var _visual: Node3D
var height := 0.0

func setup(winner: CharacterActor, favorite_head: String) -> void:
	own_world_3d = true
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	size = Vector2i(960, 960)
	msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.0
	camera.position = Vector3(0, 0.56, -6)
	camera.rotation.y = PI
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("edf0ff")
	camera.environment.ambient_light_energy = 0.67
	add_child(camera)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 150, 0)
	key.light_color = Color("fff1dc")
	key.light_energy = 1.5
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-24, -28, 0)
	rim.light_energy = 2.1
	add_child(rim)

	# Keep the final limbs but show the most worn animal head of this round.
	avatar = Character.instantiate()
	avatar.process_mode = Node.PROCESS_MODE_DISABLED
	avatar.team_id = winner.team_id
	avatar.participant_id = winner.participant_id
	for slot in CharacterLoadout.SLOTS:
		avatar.get_node("Loadout").set_part(slot, favorite_head if slot == "head" else winner.get_node("Loadout").get_part(slot))
	add_child(avatar)
	_rig = avatar.get_node("PhysicalRig")
	_rig.freeze_limb_bodies()
	_rig.set_raised(true)
	for hand in [_rig.get_node("LeftHandGrabber"), _rig.get_node("RightHandGrabber")]:
		hand.remove_from_group("hand_grabbers")
	avatar.abilities.head_abilities.remove_from_group("head_abilities")
	_visual = avatar.get_node("CatVisual")
	pose(0.0)

func pose(seconds: float) -> void:
	if seconds < 2.3:
		_cheer(seconds)
	elif seconds < 4.4:
		_spin(seconds - 2.3)
	else:
		_curtain_call(seconds - 4.4)

func _cheer(t: float) -> void:
	var jump := _arc(t, 0.55, 1.24)
	var pump := sin(TAU * (t - 1.24) / 0.48) * _arc(t, 1.24, 2.1)
	var lift := smoothstep(0.48, 0.84, t) - smoothstep(1.91, 2.3, t)
	_apply(0.49 * jump, 0.2 * pump, -0.24 * _arc(t, 0.29, 0.55), 0.1 * pump,
		Vector2(0.24, 0.24) + Vector2.ONE * (1.98 * lift + 0.3 * pump), jump * 0.58)

func _spin(t: float) -> void:
	var jump := _arc(t, 0.38, 1.45)
	var turn := TAU * smoothstep(0.26, 1.6, t) - 0.46 * _arc(t, 0.0, 0.46)
	var spread := smoothstep(0.12, 0.59, t) - smoothstep(1.5, 2.1, t)
	_apply(0.43 * jump, turn, -0.18 * _arc(t, 1.45, 1.87), -0.16 * jump,
		Vector2(0.24, 0.24) + Vector2(1.55, 1.1) * spread, 0.33 * jump)

func _curtain_call(t: float) -> void:
	var wave := smoothstep(0, 0.27, t) - smoothstep(0.93, 1.25, t)
	var bow := smoothstep(1.1, 1.48, t) - smoothstep(1.65, 2.08, t)
	var finish := smoothstep(1.78, 2.15, t)
	_apply(0, -0.27 * wave + 0.28 * finish, -0.76 * bow, -0.12 * wave + 0.1 * finish,
		Vector2(0.24 + wave * (1.97 + 0.36 * sin(15 * t)) + finish,
		0.24 + 0.45 * wave + 0.66 * bow + 1.94 * finish), 0)

func _arc(t: float, start: float, end: float) -> float:
	var u := clampf((t - start) / (end - start), 0, 1)
	return 4 * u * (1 - u)

func _apply(rise: float, yaw: float, pitch: float, lean: float, arms: Vector2, legs: float) -> void:
	height = rise
	var body := Basis.from_euler(Vector3(pitch, yaw, lean))
	var hip := Basis(Vector3.UP, yaw)
	var origin := Vector3.UP * rise
	_rig.get_upper_body().transform = Transform3D(body, origin + body.y * 0.42)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var arm := body * Basis(Vector3.BACK, side * arms[i])
		var shoulder := origin + body * Vector3(side * 0.42, 0.45, 0)
		var hand := _rig.get_hand_body("left" if i == 0 else "right")
		hand.transform = Transform3D(arm, shoulder - arm.y * 0.49)
		var leg := hip * Basis(Vector3.BACK, side * legs)
		var foot := _rig.get_node("LeftLeg" if i == 0 else "RightLeg") as Node3D
		foot.transform = Transform3D(leg, origin + hip * Vector3(side * 0.24, -0.1, 0) - leg.y * 0.4)
	# Reuse the gameplay skinning for animal parts, wood joints and mixed pairs.
	_visual._process(0.1)
