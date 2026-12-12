extends "res://scripts/capture_formal_gallery.gd"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	load(get_script().resource_path.get_base_dir().path_join("tiles.gd")).bind(self,args[args.find("--world")+1])
	super._initialize()

func save_frame(rid: String, mode: int, basename_: String) -> String:
	if OS.get_environment("HULL_MONO") == "1":
		load(get_script().resource_path.get_base_dir().path_join("mono.gd")).attach(self)
	return await super.save_frame(rid,mode,basename_)
