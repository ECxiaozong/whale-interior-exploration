## @playthrough_test
extends "res://scripts/test_lung_abc.gd"
## 东壁点烛走实际脆岩井，另核对三个鲸歌实体的取帧和碰撞尺寸。
const Art := preload("res://scripts/mechanism_art.gd")
const Song := preload("res://scripts/act3_song_progress.gd")

func east_niche() -> void:
	var candle: Area2D = game.room.by_kind.PurpleCandle[0]
	var fields: Dictionary = candle.get_meta("fields")
	check(fields.get("decorative_only", false) and fields.get("skull_candle", false), "东侧壁龛为独立骷髅烛")
	await walk(28.5, 0, 20)
	jump_input()
	await ticks(19)
	fire_input(Vector2.UP)
	await ticks(46)
	# ANTI_CHEESE: 隔层下开虾只能破岩，不能直接点烛。
	check(not candle.get_meta("lit", false), "未抵达壁龛前烛火保持熄灭")
	fire_input(Vector2.DOWN)
	await ticks(24)
	fire_input(Vector2.DOWN)
	await ticks(15)
	await stride(1, 12)
	await ticks(21)
	await walk(28.45, 0, 3)
	jump_input()
	await ticks(17)
	fire_input(Vector2.DOWN)
	await ticks(12)
	await walk(29.5, 0, 18)
	if not check(hero.is_on_floor() and hero.position.distance_to(candle.position) < 16, "从东侧落脚台跳到烛旁"):
		return
	fire_input(Vector2.UP)
	await ticks(35)
	check(candle.get_meta("lit", false) and candle.get_node("Art").region_rect.position.x > 0, "点火后退出未燃帧")
	check(not game.room.abc_controller.solved and not game.room.channels.has(""), "装饰烛不打开空频道或解谜")

func song_carvings() -> void:
	var keys := []
	for pair in [["A3_11", "from_A3_15"], ["A3_09", "from_A3_10"], ["A3_07", "from_A2_28"]]:
		game.enter(pair[0], pair[1])
		await ticks(8)
		for candle in game.room.by_kind.get("PurpleCandle", []):
			var sync: String = candle.get_meta("fields").get("sync_key", "")
			var art: Sprite2D = candle.get_node("Art")
			if not sync.begins_with("lung_song_"):
				check(art.texture != Art.whale_candle(), "其他支线保留普通烛")
				continue
			keys.append("candle_sync:" + sync)
			check(art.texture == Art.whale_candle() and art.region_rect.size == Vector2(16,28), "鲸烛复用四帧图集")
			check((art.region_rect.size * art.scale).is_equal_approx(Vector2(candle.get_meta("size")) * Vector2(1.5, 35.0/16.0)), "高烛柱保留鲸座触发范围")
			check(not candle.get_meta("lit", false), "独立点烛不解锁鲸歌")
	check(keys == Array(Song.KEYS), "三枚鲸歌同步键各有一根烛")

func run() -> void:
	if await start_act3("A3_03", "from_A3_11", Rect2i(0,1152,512,288)):
		await east_niche()
		await song_carvings()
	await finish_act3("ACT3_CANDLE_ART")
