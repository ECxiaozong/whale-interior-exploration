extends RefCounted

const BASE_PATH := "res://assets/data/physics_calibrated.json"
const SPEC_PATH := "res://assets/data/tuning.json"
const EXPORT_PATH := "user://physics_tuned.json"
var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC_PATH))
var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BASE_PATH))
var values: Dictionary
var preset := "Calibrated Baseline"
signal changed

func _init() -> void:
	# Godot's JSON reader represents numeric literals as floats. Keep the source's counts integral.
	baseline.tile_px = int(baseline.tile_px)
	baseline.simulation_hz = int(baseline.simulation_hz)
	for field in ["hitstop_frames", "pulse_frames", "cooldown_frames"]:
		baseline.shrimp[field] = int(baseline.shrimp[field])
	for field in ["abyss_drop_tiles", "float_depth_tiles"]:
		var samples: Array = baseline.calibration[field]
		for i: int in samples.size():
			samples[i] = int(samples[i])
	for key in spec.defaults:
		_write(baseline, key, spec.defaults[key])
	apply_preset(preset)

func _write(target: Dictionary, key: String, value: Variant) -> void:
	var path := key.split(".")
	if not target.has(path[0]):
		target[path[0]] = {}
	if key == "shrimp.hitstop_frames":
		target[path[0]][path[1]] = int(value)
	else:
		target[path[0]][path[1]] = value

func read(key: String) -> float:
	var path := key.split(".")
	return float(values[path[0]][path[1]])

func set_value(key: String, value: float) -> void:
	var limits: Array = spec.controls[key]
	var next := clampf(snappedf(value, limits[2]), limits[0], limits[1])
	_write(values, key, next)
	preset = "Custom"
	changed.emit()

func apply_preset(id: String) -> void:
	values = baseline.duplicate(true)
	for key in spec.presets[id]:
		_write(values, key, spec.presets[id][key])
	preset = id
	changed.emit()

func export_json(path: String = EXPORT_PATH) -> Error:
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(values, "  ", false, true) + "\n")
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error
