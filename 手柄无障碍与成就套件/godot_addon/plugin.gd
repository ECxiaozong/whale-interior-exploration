@tool
extends EditorPlugin

const MODULES := {
	"WRInput": "input_profile_manager.gd",
	"WRAssist": "accessibility_manager.gd",
	"WRRun": "achievement_and_speedrun.gd"
}

func _enable_plugin() -> void:
	var folder: String = get_script().resource_path.get_base_dir()
	for id in MODULES:
		if not ProjectSettings.has_setting("autoload/" + id):
			add_autoload_singleton(id, folder.path_join(MODULES[id]))

func _disable_plugin() -> void:
	var folder: String = get_script().resource_path.get_base_dir()
	for id in MODULES:
		if ProjectSettings.get_setting("autoload/" + id, "") == "*" + folder.path_join(MODULES[id]):
			remove_autoload_singleton(id)
