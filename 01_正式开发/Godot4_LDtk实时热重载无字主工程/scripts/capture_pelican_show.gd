extends SceneTree
## 开发工具：逐帧录制 A2_13C 鹈鹕首领整段演出（非测试）。
## 用法：Godot --audio-driver Dummy --fixed-fps 30 --path <工程> --script res://scripts/capture_pelican_show.gd -- --out <目录> [--seconds 11]
## 输出 <目录>/f_0000.png ...（原生 512×288 游戏像素）与 timeline.txt（每帧状态）。

const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var out := "/tmp/pelican_show"
var seconds := 11.0
var game
var boss
var frame := 0
var log_lines := PackedStringArray()

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i] == "--out":
			out = args[i + 1]
		elif args[i] == "--seconds":
			seconds = args[i + 1].to_float()
	run.call_deferred()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	root.add_child(game)
	game.watcher.set_process(false)
	await process_frame
	game.player.shrimp_unlocked = true
	game.enter("A2_13C", "from_A2_13B")
	await process_frame
	var bosses: Array = game.room.by_kind.get("PelicanBoss", [])
	if bosses.is_empty():
		printerr("CAPTURE_FAIL no PelicanBoss in A2_13C")
		quit(1)
		return
	boss = bosses[0]
	# 导演脚本：先让玩家立在水面/近岸被白鹈鹕蓄力扑叼进喉囊再吐出，再在全宽水池震飞 3 条银鱼喂饱吐徽章
	var cues := {4.8: 1, 7.4: 2, 10.0: 3}
	var total := int(seconds * 30.0)
	for i in total:
		var t := float(i) / 30.0
		if absf(t - 1.55) < 0.017 and is_instance_valid(game.player):
			game.player.global_position = Vector2(boss.arena.position.x + 280.0, boss.arena.position.y + 160.0)
			game.player.velocity = Vector2.ZERO
			boss.cooldown = 0.0
		for cue_t in cues.keys():
			if absf(t - float(cue_t)) < 0.017:
				_launch(int(cues[cue_t]))
		await RenderingServer.frame_post_draw
		_save()
	var f := FileAccess.open(out.path_join("timeline.txt"), FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	f.close()
	print("CAPTURE_DONE frames=%d out=%s" % [frame, out])
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	quit(0)

func _launch(n: int) -> void:
	for fi in boss.fishes:
		if fi.state == "swim":
			fi.pos = Vector2(boss.pool_rect.position.x + 120.0 + 34.0 * n, boss.water_y + 6.0)
			boss.launch_fish(fi)
			return

func _save() -> void:
	var img: Image = game.get_viewport().get_texture().get_image()
	if img.get_width() != 512:
		img.resize(512, 288, Image.INTERPOLATE_NEAREST)
	img.save_png(out.path_join("f_%04d.png" % frame))
	var fi: Variant = boss._find_airborne_fish() if boss.has_method("_find_airborne_fish") else null
	var extra := ""
	if fi != null and boss.has_method("_scoop_point"):
		extra = " fish=%s scoop=%s tgt=%s" % [str((fi.pos as Vector2).round()), str(boss._scoop_point().round()), str(boss.lunge_target.round())]
	log_lines.append("%04d %.2fs state=%s fed=%d%s" % [frame, float(frame) / 30.0, str(boss.state), int(boss.fed_count), extra])
	frame += 1
