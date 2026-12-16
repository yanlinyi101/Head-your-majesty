extends "res://scripts/game/main_game.gd"

# Practice has one puppet. A stick or button takes control without adding a seat.
func _ready() -> void:
	super()
	set_process_input(get_tree().has_meta(PlaytestFlow.ACTIVE))
	Input.joy_connection_changed.connect(_on_pad_connection)

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and absf(event.axis_value) > 0.3:
		_use_device(event.device)
	elif event is InputEventJoypadButton and event.pressed:
		_use_device(event.device)
	elif (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		_use_device(-1)

func _on_pad_connection(device: int, connected: bool) -> void:
	if not connected and $PlayerController.device_id == device:
		_use_device(-1)

func _use_device(device: int) -> void:
	var controller := $PlayerController
	if controller.device_id == device:
		return
	controller._clear_pad_state()
	controller._release_hands()
	controller.device_id = device
	controller.pad_profile = ControlBindings.profile_for(device) if device >= 0 else "pad"

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and is_node_ready():
		$PlayerController._clear_pad_state()
		$PlayerController._release_hands()
