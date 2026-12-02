extends Node
## Autoload as WRRun. clock_ms can be replaced by a deterministic test clock before start_run().
signal achievement_unlocked(api_name: String)
signal split_recorded(segment: String, cumulative_ms: int, segment_ms: int)
signal run_finished(total_ms: int)

const ACT_COUNT := 6
const MILESTONES := ["gift_shrimp", "gift_puffer", "gift_octopus", "mirror_remains", "clean_chase"]
const EVENTS := {
	"shrimp_shoot_hard": "WR_RECOIL",
	"shrimp_shoot_soft_muffled": "WR_MUFFLED",
	"octo_cling": "WR_CLING",
	"octo_slip_mucus": "WR_SLIP",
	"puffer_inflate": "WR_INFLATE",
	"orange_eaten": "WR_ORANGE",
	"anchor_pulled": "WR_ANCHOR"
}
const SPEED_GOAL_MS := 1800000
var clock_ms: Callable = Time.get_ticks_msec
var save_path := "user://wr_records.json"
var unlocked := {}
var best_segments := {} # Durations, independent of full-run PB
var pb := {} # Total and cumulative splits from the SAME completed run
var splits := {}
var running := false
var next_act := 1
var full_route := false
var milestones := {}
var _chase_hit := false
var _start := 0
var _paused_at := -1
var _pause_sources := {}
var _paused_ms := 0
var _final_ms := 0
var _previous_act := 0
var _deaths := 0
var _directions := 0
var _steam: Object

func _ready() -> void:
	# Pause notifications are delivered to pausable nodes, including this autoload.
	process_mode = PROCESS_MODE_PAUSABLE
	load_records()
	if Engine.has_singleton("Steam"):
		bind_steam(Engine.get_singleton("Steam"))

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		set_pause_source("tree", true)
	elif what == NOTIFICATION_UNPAUSED:
		set_pause_source("tree", false)

func _save() -> void:
	var tmp := save_path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("Could not open records for writing")
		return
	file.store_string(JSON.stringify({"version": 1, "unlocked": unlocked, "best_segments": best_segments, "pb": pb}, "\t"))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(tmp, save_path) != OK:
		push_warning("Could not commit records")

func load_records() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not data is Dictionary or data.get("version") != 1:
		return
	for key in ["unlocked", "best_segments", "pb"]:
		if not data.get(key) is Dictionary:
			return
	unlocked = data.unlocked
	best_segments = data.best_segments
	pb = data.pb

func start_run(act: int = 1) -> void:
	_start = clock_ms.call()
	_paused_ms = 0
	_pause_sources.clear()
	_paused_at = -1
	milestones = {}
	_chase_hit = false
	full_route = act == 1
	_previous_act = 0
	_deaths = 0
	_final_ms = 0
	splits = {}
	next_act = act
	running = true
	if is_inside_tree() and get_tree().paused:
		set_pause_source("tree", true)

func snapshot() -> Dictionary:
	return {"next_act": next_act, "full_route": full_route, "elapsed_ms": elapsed_ms(),
		"splits": splits.duplicate(), "deaths": _deaths, "chase_hit": _chase_hit,
		"milestones": milestones.duplicate()}

func resume_run(act: int, saved: Dictionary) -> void:
	start_run(act)
	# Old checkpoints can time the remaining route, but lack a full run history.
	full_route = false
	if saved.get("next_act", 0) != act or not saved.get("splits") is Dictionary:
		return
	var elapsed = saved.get("elapsed_ms")
	if typeof(elapsed) not in [TYPE_FLOAT, TYPE_INT] or elapsed < 0:
		return
	var restored := {}
	var previous := 0
	for n in range(1, act):
		var key := "A%02d" % n
		if saved.splits.has(key):
			var split = saved.splits[key]
			if typeof(split) not in [TYPE_FLOAT, TYPE_INT] or split < previous or split > elapsed:
				return
			restored[key] = int(split)
			previous = int(split)
	var deaths = saved.get("deaths")
	if typeof(deaths) not in [TYPE_FLOAT, TYPE_INT] or deaths < 0:
		return
	splits = restored
	_previous_act = previous
	_start -= int(elapsed)
	_deaths = int(deaths)
	full_route = saved.get("full_route") == true and splits.size() == act - 1
	_chase_hit = saved.get("chase_hit", true) == true
	if saved.get("milestones") is Dictionary:
		for key in MILESTONES:
			if saved.milestones.get(key) == true:
				milestones[key] = true

func set_pause_source(source: String, enabled: bool) -> void:
	if not running or enabled == _pause_sources.has(source):
		return
	var now := int(clock_ms.call())
	if enabled:
		if _pause_sources.is_empty():
			_paused_at = now
		_pause_sources[source] = true
	else:
		_pause_sources.erase(source)
		if _pause_sources.is_empty():
			_paused_ms += now - _paused_at
			_paused_at = -1

func elapsed_ms() -> int:
	if not running:
		return _final_ms
	var now := _paused_at if _paused_at >= 0 else int(clock_ms.call())
	return now - _start - _paused_ms

func record_event(event: String) -> void:
	if not running:
		return
	if event in MILESTONES:
		milestones[event] = true
	if next_act == 6 and event in ["death", "hurt"]:
		_chase_hit = true
	if event == "death":
		_deaths += 1
	elif EVENTS.has(event):
		_unlock(EVENTS[event])

func shot_fired(direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	_directions |= 1 << posmod(roundi(direction.angle() / (TAU / 8.0)), 8)
	if _directions == 255:
		_unlock("WR_COMPASS")

func _unlock(id: String) -> void:
	if unlocked.has(id):
		return
	unlocked[id] = true
	_save()
	achievement_unlocked.emit(id)
	sync_steam([id])

## GodotSteam 4.x. Call sync_steam() again if the host initializes Steam later.
func bind_steam(api: Object) -> void:
	if is_instance_valid(_steam) and _steam.has_signal("current_stats_received") and _steam.is_connected("current_stats_received", _on_stats_received):
		_steam.disconnect("current_stats_received", _on_stats_received)
	_steam = api
	if is_instance_valid(api):
		if api.has_signal("current_stats_received"):
			api.connect("current_stats_received", _on_stats_received)
		if api.has_method("loggedOn") and api.call("loggedOn"):
			sync_steam.call_deferred()

func _on_stats_received(_game_id: int, result: int, _user_id: int = 0) -> void:
	if result == 1:
		sync_steam()

## Replay local unlocks on stats-ready/reconnect. The local ledger survives failed uploads.
func sync_steam(ids: Array = []) -> void:
	if not is_instance_valid(_steam):
		return
	if not _steam.has_method("setAchievement") or not _steam.has_method("storeStats"):
		return
	var dirty := false
	for id in (unlocked.keys() if ids.is_empty() else ids):
		if not unlocked.has(id):
			continue
		_steam.call("setAchievement", id)
		dirty = true
	if dirty:
		_steam.call("storeStats")

## The flagship has one gated exit per act. A direct act start is a practice run.
func finish_act(act: int) -> bool:
	if not running or act != next_act:
		return false
	var cumulative := elapsed_ms()
	next_act += 1
	_record_split("A%02d" % act, cumulative, cumulative - _previous_act)
	_previous_act = cumulative
	_unlock("WR_ACT_%02d" % act)
	if act == ACT_COUNT:
		if not _chase_hit:
			record_event("clean_chase")
		_final_ms = cumulative
		running = false
		if full_route:
			if pb.is_empty() or cumulative < int(pb.get("total_ms", cumulative + 1)):
				pb = {"total_ms": cumulative, "splits_ms": splits.duplicate()}
			if _deaths == 0:
				_unlock("WR_UNBROKEN")
			if cumulative < SPEED_GOAL_MS:
				_unlock("WR_UNDERTOW")
		run_finished.emit(cumulative)
	_save()
	return true

static func display_time(ms: int) -> String:
	return "%d:%02d.%03d" % [floori(ms / 60000.0), floori(ms / 1000.0) % 60, ms % 1000]

func _record_split(segment: String, cumulative: int, duration: int) -> void:
	splits[segment] = cumulative
	if not best_segments.has(segment) or duration < int(best_segments[segment]):
		best_segments[segment] = duration
	split_recorded.emit(segment, cumulative, duration)
