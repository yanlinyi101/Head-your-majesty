extends RefCounted

const SAVE_PATH := "user://playtest-controls.cfg"
const ACTIONS := {
	"move_forward": "向前", "move_back": "向后", "move_left": "向左", "move_right": "向右",
	"grab_left": "左手抓取 / 左鹰爪", "grab_right": "右手抓取 / 右鹰爪",
	"jump": "跳跃 / 展翼 / 蛙跨跳", "lift_arms": "抬手 / 举头", "lunge": "飞扑 / 鹰 Ultra 加速",
	"talon_grab": "鹰爪 / 羊后踹 / Ultra 取头", "ultra": "Ultra", "fore_skill": "横扫 / 举钳 / 蛙掌撑地",
	"reward_bowling": "奖励：保龄球", "reward_delivery": "奖励：快递", "reward_photo": "奖励：拍照",
	"camera_mode": "单摇杆视角 / 决赛技能组合键",
}
const LEFT_TRIGGER := 128
const RIGHT_TRIGGER := 129
const PAD := {
	"grab_left": LEFT_TRIGGER, "grab_right": RIGHT_TRIGGER,
	"jump": JOY_BUTTON_A, "lift_arms": JOY_BUTTON_LEFT_SHOULDER, "lunge": JOY_BUTTON_B,
	"talon_grab": JOY_BUTTON_RIGHT_SHOULDER, "ultra": JOY_BUTTON_Y, "fore_skill": JOY_BUTTON_X,
	"camera_mode": JOY_BUTTON_LEFT_STICK,
}
const JOYCON := {
	"grab_left": JOY_BUTTON_LEFT_SHOULDER, "grab_right": JOY_BUTTON_RIGHT_SHOULDER,
	"jump": JOY_BUTTON_A, "lift_arms": JOY_BUTTON_X, "lunge": JOY_BUTTON_B,
	"talon_grab": JOY_BUTTON_PADDLE2, "fore_skill": JOY_BUTTON_PADDLE4, "ultra": JOY_BUTTON_Y, "camera_mode": JOY_BUTTON_LEFT_STICK,
}

static var _keyboard_defaults: Dictionary = {}
static var _overrides := ConfigFile.new()
static var _loaded := false

static func profile_for(device: int) -> String:
	if not Input.get_connected_joypads().has(device):
		return "pad"
	var info := Input.get_joy_info(device)
	if int(info.get("vendor_id", 0)) == 0x057e and int(info.get("product_id", 0)) in [0x2006, 0x2007]:
		return "joycon"
	var joy_name := Input.get_joy_name(device).to_lower()
	if "joy-con" in joy_name and ("(l)" in joy_name or "(r)" in joy_name):
		return "joycon"
	return "pad"

static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	for action in ACTIONS:
		if InputMap.has_action(action):
			_keyboard_defaults[action] = InputMap.action_get_events(action).duplicate()
	_overrides.load(SAVE_PATH)
	for profile in ["keyboard", "pad"]:
		if _overrides.has_section_key(profile, "animal_dive") and not _overrides.has_section_key(profile, "fore_skill"):
			var previous := int(_overrides.get_value(profile, "animal_dive"))
			if (profile == "keyboard" and previous != 0) or (profile == "pad" and previous >= 0):
				_overrides.set_value(profile, "fore_skill", previous)
			_overrides.erase_section_key(profile, "animal_dive")
	_apply_keyboard()

static func actions_for(profile: String) -> Array:
	match profile:
		"keyboard": return _keyboard_defaults.keys()
		"joycon": return JOYCON.keys()
		_: return PAD.keys()

static func pad_code(profile: String, action: String) -> int:
	var defaults := JOYCON if profile == "joycon" else PAD
	var default_code := int(defaults.get(action, -1))
	return int(_overrides.get_value(profile, action, default_code)) if _overrides.has_section_key(profile, action) else default_code

static func normalized_button(profile: String, device: int, button: int) -> int:
	if profile == "joycon" and Input.get_connected_joypads().has(device):
		var right := int(Input.get_joy_info(device).get("product_id", 0)) == 0x2007 or "(R)" in Input.get_joy_name(device)
		# The physical L/R and ZL/ZR buttons have different SDL codes on each half.
		if right and button == JOY_BUTTON_PADDLE1:
			return JOY_BUTTON_PADDLE2
		if right and button == JOY_BUTTON_PADDLE3:
			return JOY_BUTTON_PADDLE4
		if right and button == JOY_BUTTON_RIGHT_STICK:
			return JOY_BUTTON_LEFT_STICK
	return button

static func has_overrides(profile: String) -> bool:
	return _overrides.has_section(profile)

static func keyboard_code(action: String) -> int:
	var events := InputMap.action_get_events(action)
	if events.is_empty():
		return 0
	var event := events[0]
	if event is InputEventKey:
		return event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if event is InputEventMouseButton:
		return -event.button_index
	return 0

static func display_binding(profile: String, action: String, device_id := -1) -> String:
	if profile == "keyboard":
		var code := keyboard_code(action)
		if code < 0:
			return "鼠标左键" if code == -MOUSE_BUTTON_LEFT else "鼠标右键" if code == -MOUSE_BUTTON_RIGHT else "鼠标键%d" % -code
		return OS.get_keycode_string(code) if code != 0 else "未绑定"
	var pad_value := pad_code(profile, action)
	if profile == "joycon" and pad_value in [JOY_BUTTON_PADDLE2, JOY_BUTTON_PADDLE4]:
		return "L / R" if pad_value == JOY_BUTTON_PADDLE2 else "ZL / ZR"
	var names := {
		JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
		JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start",
		JOY_BUTTON_LEFT_STICK: "LS", JOY_BUTTON_RIGHT_STICK: "RS",
		LEFT_TRIGGER: "LT", RIGHT_TRIGGER: "RT",
	}
	if names.has(pad_value):
		return str(names[pad_value])
	return "手柄%d" % pad_value if pad_value >= 0 else "未绑定"

static func bind(profile: String, action: String, code: int) -> Error:
	for other in actions_for(profile):
		var other_code := keyboard_code(other) if profile == "keyboard" else pad_code(profile, other)
		if other == action or other_code != code:
			continue
		var previous := keyboard_code(action) if profile == "keyboard" else pad_code(profile, action)
		_overrides.set_value(profile, other, previous)
		break
	_overrides.set_value(profile, action, code)
	_apply_keyboard()
	return _overrides.save(SAVE_PATH)

static func restore(profile: String) -> Error:
	if _overrides.has_section(profile):
		_overrides.erase_section(profile)
	_apply_keyboard()
	return _overrides.save(SAVE_PATH)

static func release_keyboard() -> void:
	for action in _keyboard_defaults:
		Input.action_release(action)

static func _apply_keyboard() -> void:
	for action in _keyboard_defaults:
		InputMap.action_erase_events(action)
		if not _overrides.has_section_key("keyboard", action):
			for event in _keyboard_defaults[action]:
				InputMap.action_add_event(action, event)
			continue
		var code := int(_overrides.get_value("keyboard", action))
		if code > 0:
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(action, key)
		elif code < 0:
			var button := InputEventMouseButton.new()
			button.button_index = -code
			InputMap.action_add_event(action, button)
