extends Node
## The analyzer consumes only the schema-v1 file. The companion action trace
## carries resolved gameplay facts that have no v1 representation.
var telemetry_path := ""
var experience := "new"
var path := ""
var action_path := ""
var sid := ""
var room: Variant
var protocol: FileAccess
var actions: FileAccess
var seq := 0
var action_seq := 0
var pending := {}
var seen := {}
var previous_hp := -1
var started_ms := 0
var frozen_ms := 0
var frozen_at := -1
var background := false
var paused_clock := false

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED: paused_clock = true
		NOTIFICATION_UNPAUSED: paused_clock = false
		NOTIFICATION_APPLICATION_FOCUS_OUT: background = true
		NOTIFICATION_APPLICATION_FOCUS_IN: background = false
		_: return
	_update_clock()

func _update_clock() -> void:
	if actions == null:
		return
	var now := Time.get_ticks_msec()
	if paused_clock or background:
		if frozen_at < 0:
			frozen_at = now
	elif frozen_at >= 0:
		frozen_ms += now - frozen_at
		frozen_at = -1

func active_ms() -> int:
	var now := frozen_at if frozen_at >= 0 else Time.get_ticks_msec()
	return maxi(0, now - started_ms - frozen_ms)

func begin(locale: String, route: String) -> void:
	finish("withdrew")
	sid = "%d-%d-%d" % [int(Time.get_unix_time_from_system()), OS.get_process_id(), Time.get_ticks_usec()]
	path = telemetry_path if not telemetry_path.is_empty() else "user://playtest_session_%s.jsonl" % sid
	action_path = path.get_basename() + ".actions.csv"
	# A custom output names one session. Never truncate an earlier participant's log.
	if FileAccess.file_exists(path) or FileAccess.file_exists(action_path):
		push_warning("Telemetry destination already exists: " + path)
		return
	var platform: String = {"macOS":"macos", "Windows":"windows", "Web":"html5"}.get(OS.get_name(), "")
	var language := locale.get_slice("_", 0)
	actions = FileAccess.open(action_path, FileAccess.WRITE)
	if actions == null:
		push_warning("Cannot open local action trace: " + action_path)
		return
	actions.store_csv_line(PackedStringArray(["sid","seq","ms","room","action","data"]))
	if platform != "" and language in ["en","zh"]:
		protocol = FileAccess.open(path, FileAccess.WRITE)
		if protocol == null:
			push_warning("Cannot open schema-v1 log: " + path)
	var meta := {"build":"platinum-v1", "variant":"godot6", "platform":OS.get_name() if platform.is_empty() else platform,
		"language":language, "experience":experience, "source":"runtime", "route":route}
	seq = 0
	action_seq = 0
	room = null
	previous_hp = -1
	started_ms = Time.get_ticks_msec()
	frozen_ms = 0
	frozen_at = -1
	_update_clock()
	_record("session_start", meta, 0)

func enter(number: int) -> void:
	room = "G%02d" % number
	seen.clear()
	pending.clear()
	_record("room_enter", {})

func leave(result: String) -> void:
	if room != null:
		_record("room_leave", {"result":result})
		room = null

func finish(result: String) -> void:
	if actions == null:
		return
	leave("cleared" if result == "coast" else "stopped")
	_record("session_end", {"result":result})
	protocol = null
	actions = null

func _exit_tree() -> void:
	finish("withdrew")

func _record(event: String, data: Dictionary, ms := -1) -> void:
	if actions == null:
		return
	if ms < 0:
		ms = active_ms()
	if protocol != null:
		seq += 1
		protocol.store_line(JSON.stringify({"v":1, "sid":sid, "seq":seq, "ms":ms, "room":room, "event":event, "data":data}))
		protocol.flush()
		if protocol.get_error() != OK:
			protocol = null
			push_warning("Local telemetry write failed: " + path)
	_action_line(event, data, ms)

func _action_line(event: String, data: Dictionary, ms: int) -> void:
	action_seq += 1
	var room_id := "" if room == null else String(room)
	actions.store_csv_line(PackedStringArray([sid, str(action_seq), str(ms), room_id, event, JSON.stringify(data)]))
	actions.flush()
	if actions.get_error() != OK:
		actions = null
		protocol = null
		push_warning("Local trace write failed: " + action_path)

func observe(event: String, data: Dictionary) -> void:
	if room == null or actions == null:
		return
	match event:
		"rule_seen":
			var rule: String = data.rule
			if not seen.has(rule):
				seen[rule] = true
				pending[rule] = true
				_record(event, data)
		"rule_solved", "hint":
			if pending.has(data.rule):
				_record(event, data)
				if event == "rule_solved":
					pending.erase(data.rule)
		"room_reset":
			_action_line(event, data, active_ms())
			_record("reset", {})
		"health_change":
			# Five-heart assist, capacity changes and full-health fruit have no v1
			# transition. Preserve exact values in the action trace. Resume v1
			# health only at a genuine, continuous three-heart transition.
			var before: int = data.before
			var after: int = data.after
			var representable: bool = data.limit == 6 and before <= 6 and data.cause != "capacity"
			if representable and previous_hp in [-1,before] and (data.cause != "orange" or before < 6):
				previous_hp = after
				_record("health", {"cause":data.cause, "before":before, "after":after})
			else:
				_action_line(event, data, active_ms())
		_:
			_action_line(event, data, active_ms())
