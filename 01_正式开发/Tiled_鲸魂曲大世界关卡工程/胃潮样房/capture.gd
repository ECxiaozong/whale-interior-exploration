extends "res://scripts/capture_formal_gallery.gd"

func save_frame(rid: String, mode: int, basename_: String) -> String:
	if OS.get_environment("HULL_MONO") == "1":
		load(get_script().resource_path.get_base_dir().path_join("mono.gd")).attach(self)
	return await super.save_frame(rid,mode,basename_)
