extends RefCounted
## 只替换主要键盘键位。方向键射击、其它备用键、摇杆与手柄事件保留原配置。
const DEFAULTS := [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_E, KEY_J, KEY_F, KEY_SHIFT, KEY_ALT, KEY_Q, KEY_M]
const ACTIONS := {KEY_A:"wr_left", KEY_D:"wr_right", KEY_W:"wr_up", KEY_S:"wr_down",
	KEY_SPACE:"wr_jump", KEY_J:"wr_shoot", KEY_F:"wr_inflate", KEY_SHIFT:"wr_cling"}
const RESERVED := [KEY_Z, KEY_X, KEY_K, KEY_C, KEY_L, KEY_V, KEY_H, KEY_R]
static var keys := DEFAULTS.duplicate()
static var originals := {}

static func code(default_key: int) -> int:
	var idx := DEFAULTS.find(default_key)
	return keys[idx] if idx >= 0 else default_key

static func held(default_key: int) -> bool:
	return Input.is_physical_key_pressed(code(default_key) as Key)

static func matches(event: InputEventKey, default_key: int) -> bool:
	var actual := event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	return actual == code(default_key)

static func valid(key: int) -> bool:
	return key not in RESERVED and (key in [KEY_SPACE, KEY_SHIFT, KEY_ALT] or (key >= KEY_A and key <= KEY_Z) or (key >= KEY_1 and key <= KEY_9))

static func apply(next: Array) -> bool:
	if next.size() != DEFAULTS.size():
		return false
	for key in next:
		if not key is int or not valid(key) or next.count(key) != 1:
			return false
	for base in ACTIONS:
		var action: StringName = ACTIONS[base]
		if not originals.has(action):
			originals[action] = InputMap.action_get_events(action)
		var binding: int = next[DEFAULTS.find(base)]
		if binding == code(base):
			continue
		Input.action_release(action)
		InputMap.action_erase_events(action)
		for original in originals[action]:
			if original is InputEventKey and original.physical_keycode == base:
				var event: InputEventKey = original.duplicate()
				event.physical_keycode = binding as Key
				InputMap.action_add_event(action, event)
			else:
				InputMap.action_add_event(action, original)
	keys = next.duplicate()
	return true

static func hint(key: String) -> String:
	if key == "SH":
		key = "SHIFT"
	var base: int = KEY_ALT if key == "ALT" else OS.find_keycode_from_string(key)
	if base not in DEFAULTS:
		return key
	var actual := code(base)
	if actual == KEY_SHIFT:
		return "SH"
	if actual == KEY_ALT:
		return "ALT"
	return OS.get_keycode_string(actual as Key).to_upper()
