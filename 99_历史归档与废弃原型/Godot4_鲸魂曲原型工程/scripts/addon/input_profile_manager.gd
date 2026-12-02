extends Node
## Autoload as WRInput. All game actions below are installed before the first frame.
signal profile_changed(profile_name: String, device: int)

const KEYBOARD := "Keyboard+Mouse"
const XBOX := "Xbox"
const PS := "PlayStation"
const DECK := "Steam Deck"
const ACTIVITY_FLOOR := 0.02
const DEADZONE := 0.24
const RELEASE := 0.18
const STEP := TAU / 8.0
const GLYPHS := {
	KEYBOARD: ["Space", "LMB", "Shift", "E", "R", "Esc"],
	XBOX: ["A", "RT", "LT", "B / Y", "LB", "☰"],
	PS: ["×", "R1", "L1", "○ / △", "L2", "Options"],
	DECK: ["A", "R2", "L2", "B / Y", "L1", "☰"]
}
const COMMANDS := ["wr_jump", "wr_shoot", "wr_cling", "wr_inflate", "wr_reset", "wr_pause"]
const AIM_AXES := ["wr_aim_left", "wr_aim_right", "wr_aim_up", "wr_aim_down"]
const MOVEMENT := ["wr_left", "wr_right", "wr_up", "wr_down"]
var profile := KEYBOARD
var device := -1
var single_stick := false
var last_aim := Vector2.RIGHT
var _tracking := false
var _sector := 0
var _overrides := {}
var _families := {}
var _pad_events := {} # Only kit-managed shoulder/trigger bindings are device-specific.

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for action in COMMANDS + MOVEMENT + AIM_AXES:
		if not InputMap.has_action(action):
			InputMap.add_action(action, DEADZONE)
	for i in MOVEMENT.size():
		_bind(MOVEMENT[i], _key([KEY_A, KEY_D, KEY_W, KEY_S][i]))
		_bind(MOVEMENT[i], _key([KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN][i]))
		var axis := _axis(JOY_AXIS_LEFT_X if i < 2 else JOY_AXIS_LEFT_Y, -1)
		axis.axis_value = -1.0 if i % 2 == 0 else 1.0
		_bind(MOVEMENT[i], axis)
		var aim_axis := _axis(JOY_AXIS_RIGHT_X if i < 2 else JOY_AXIS_RIGHT_Y, -1)
		aim_axis.axis_value = axis.axis_value
		_bind(AIM_AXES[i], aim_axis)
	for i in COMMANDS.size():
		if i == 1:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			_bind(COMMANDS[i], mouse)
		else:
			_bind(COMMANDS[i], _key([KEY_SPACE, KEY_NONE, KEY_SHIFT, KEY_E, KEY_R, KEY_ESCAPE][i]))
	_bind("wr_jump", _button(JOY_BUTTON_A, -1))
	_bind("wr_inflate", _button(JOY_BUTTON_B, -1))
	_bind("wr_inflate", _button(JOY_BUTTON_Y, -1))
	_bind("wr_pause", _button(JOY_BUTTON_START, -1))
	# The snippet supplies generic defaults for projects using the map without this node.
	for action in ["wr_shoot", "wr_cling", "wr_reset"]:
		for event in InputMap.action_get_events(action):
			if event.device == -1 and _is_default_shoulder(action, event):
				InputMap.action_erase_event(action, event)
	Input.joy_connection_changed.connect(_on_connection)
	for id in Input.get_connected_joypads():
		_on_connection(id, true)

func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

func _button(index: JoyButton, id: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.device = id
	return e

func _axis(index: JoyAxis, id: int) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = index
	e.axis_value = 1.0
	e.device = id
	return e

func _bind(action: String, event: InputEvent) -> void:
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)

func _is_default_shoulder(action: String, e: InputEvent) -> bool:
	if e is InputEventJoypadMotion and e.axis_value > 0:
		return (action == "wr_shoot" and e.axis == JOY_AXIS_TRIGGER_RIGHT) or (action == "wr_cling" and e.axis == JOY_AXIS_TRIGGER_LEFT)
	return action == "wr_reset" and e is InputEventJoypadButton and e.button_index == JOY_BUTTON_LEFT_SHOULDER

static func classify(raw_name: String, internal_deck := false) -> String:
	var n := raw_name.to_lower()
	for tag in ["playstation", "dualshock", "dualsense", "ps4", "ps5", "sony"]:
		if tag in n:
			return PS
	if internal_deck or "steam deck" in n or "steam virtual gamepad" in n and OS.get_environment("SteamDeck") == "1":
		return DECK
	return XBOX

func _detect_layout(id: int) -> String:
	if _overrides.has(id):
		return _overrides[id]
	var info := Input.get_joy_info(id)
	if int(info.get("vendor_id", 0)) == 0x054c or Input.get_joy_guid(id).substr(8, 4).to_lower() == "4c05":
		return PS
	var index := int(info.get("steam_input_index", info.get("xinput_index", -1)))
	if index >= 0 and Engine.has_singleton("Steam"):
		var steam := Engine.get_singleton("Steam")
		if steam.has_method("getControllerForGamepadIndex") and steam.has_method("getInputTypeForHandle"):
			var handle := int(steam.call("getControllerForGamepadIndex", index))
			if handle != 0:
				match int(steam.call("getInputTypeForHandle", handle)):
					5, 12, 13: return PS
					14: return DECK
					2, 3: return XBOX
	var names := Input.get_joy_name(id) + " " + str(info.get("raw_name", ""))
	return classify(names, OS.get_environment("SteamDeck") == "1" and id == 0)

## Steam Input can expose a virtual Xbox device. Supply its physical family when known.
func override_device(id: int, family: String) -> void:
	if family not in [PS, XBOX, DECK]:
		return
	_overrides[id] = family
	_install_pad(id, family)
	if device == id:
		_select(family, id)

## Refresh after Steam Input initialization if it occurs after the devices connect.
func refresh_devices() -> void:
	for id in Input.get_connected_joypads():
		var family := _detect_layout(id)
		if _families.get(id) != family:
			_install_pad(id, family)
			if id == device:
				_select(family, id)

func _remove_pad(id: int) -> void:
	var events: Dictionary = _pad_events.get(id, {})
	for action in events:
		Input.action_release(action)
		InputMap.action_erase_event(action, events[action])
	_pad_events.erase(id)
	_families.erase(id)

func _install_pad(id: int, family: String) -> void:
	_remove_pad(id)
	var events := {
		"wr_shoot": _axis(JOY_AXIS_TRIGGER_RIGHT, id),
		"wr_cling": _axis(JOY_AXIS_TRIGGER_LEFT, id),
		"wr_reset": _button(JOY_BUTTON_LEFT_SHOULDER, id)
	}
	if family == PS:
		events = {
			"wr_shoot": _button(JOY_BUTTON_RIGHT_SHOULDER, id),
			"wr_cling": _button(JOY_BUTTON_LEFT_SHOULDER, id),
			"wr_reset": _axis(JOY_AXIS_TRIGGER_LEFT, id)
		}
	for action in events:
		InputMap.action_add_event(action, events[action])
	_pad_events[id] = events
	_families[id] = family

func _on_connection(id: int, connected: bool) -> void:
	if connected:
		_install_pad(id, _detect_layout(id))
	else:
		_remove_pad(id)
		_overrides.erase(id)
		if device == id:
			_select(KEYBOARD, -1)

func _select(family: String, id: int) -> void:
	if family != profile or id != device:
		profile = family
		device = id
		_tracking = false
		profile_changed.emit(profile, device)

func _input(e: InputEvent) -> void:
	observe_event(e)

func observe_event(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		if e is InputEventJoypadMotion and absf(e.axis_value) < ACTIVITY_FLOOR:
			return
		if not _families.has(e.device):
			_on_connection(e.device, true)
		_select(_families[e.device], e.device)
		if e is InputEventJoypadMotion:
			_sample_stick()
	elif e is InputEventKey or e is InputEventMouse:
		_select(KEYBOARD, -1)

func glyph(action: String) -> String:
	var i := COMMANDS.find(action)
	return GLYPHS[profile][i] if i >= 0 else ""

func quantize(stick: Vector2) -> Vector2:
	var radius := stick.length()
	if radius < RELEASE:
		_tracking = false
	if radius + 0.000001 < (RELEASE if _tracking else DEADZONE):
		return last_aim
	var angle := stick.angle()
	if not _tracking or absf(angle_difference(float(_sector) * STEP, angle)) > STEP * 0.5 + deg_to_rad(6.0):
		_sector = roundi(angle / STEP)
	_tracking = true
	last_aim = Vector2.RIGHT.rotated(_sector * STEP)
	return last_aim

func _sample_stick() -> Vector2:
	var left := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
	var right := Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y))
	return aim_from_sticks(left, right)

func aim_from_sticks(left: Vector2, right: Vector2) -> Vector2:
	return quantize(left if single_stick else right)

func aim(mouse_offset: Vector2) -> Vector2:
	if profile != KEYBOARD:
		return _sample_stick()
	if not mouse_offset.is_zero_approx():
		last_aim = Vector2.RIGHT.rotated(roundi(mouse_offset.angle() / STEP) * STEP)
	return last_aim

## UI Label adapter. The callable disconnects automatically when the label is freed.
func bind_prompt(label: Label, action: String) -> void:
	label.text = glyph(action)
	var update := func(_family: String, _id: int):
		if is_instance_valid(label):
			label.text = glyph(action)
	profile_changed.connect(update)
	label.tree_exiting.connect(func(): profile_changed.disconnect(update), CONNECT_ONE_SHOT)
