## @playthrough_test
extends "res://scripts/test_act4_heart_loop.gd"
## 各段从正式入口出发。只预置三种能力，所有声部均由实走解锁。
## 共用 SceneTree 回放器的物理步长、输入、停音与孤立节点断言。

func result_name() -> String:
	return "ACT4_SYMPHONY_MASTERY"

func route_sections() -> Array[Callable]:
	return [rotunda, hurricane, echo_flight, dual_drums, corner_crate, organ_pipes, white_snow]

func rotunda() -> void:
	game.enter("A4_02", "from_A4_05")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	hero.octopus_unlocked = true
	await ticks(24)
	check_monoliths(false)

func hurricane() -> void:
	game.enter("A4_06", "from_A4_02")
	await ticks(24)
	var anchor = game.room.by_kind.HeavyAnchor[0]
	var furthest: float = hero.position.x
	var pushed_back := false
	var anchored := false
	Input.action_press(&"wr_right")
	for frame in 210:
		await physics_frame
		pushed_back = pushed_back or hero.position.x < furthest - 0.1
		furthest = maxf(furthest, hero.position.x)
		anchored = anchored or hero.wind_anchored
	Input.action_release(&"wr_right")
	# ANTI_CHEESE: 已授能但不按吸附，连续向右超过无风走完全程所需帧数。
	if not check(hero.dry_horizontal_wind and pushed_back and not anchored and furthest < 6*16
			and furthest < anchor.position.x and gate_closed("perm_stem_bass"), "逆风空走被吹回风口"):
		return
	await pull_bass()

func echo_flight() -> void:
	game.enter("A4_12", "from_A4_11")
	await ticks(65)
	await walk(10, 0, 8)
	fire_input(Vector2.LEFT)
	await ticks(6)
	var wave = game.room.instruments.waves.get("perm_echo")
	if not check(wave != null and wave.gong.role == "gong" and wave.receiver.role == "receiver"
			and is_equal_approx(wave.flight_beats, 2.0), "锣声确实发出，飞行两拍"):
		return
	await ticks(beat_frames(5))
	# ANTI_CHEESE: 不碰同步铃，等过两拍半，确认接收鼓退回未充能声波。
	check(not wave.charged and wave.receiver.guide > 0 and game.room.instruments.waves.is_empty()
		and gate_closed("perm_echo") and not game.saved_unlocked_channels.has("A4_12:perm_echo"), "漏拍未解锁")
	await solve_relay()

func dual_drums() -> void:
	game.enter("A4_13", "from_A4_12")
	await ticks(24)
	# ANTI_CHEESE: solve_rest 先尝试原地双音和留白多射，再左右换位完成两句。
	await solve_rest()
	check(game.saved_unlocked_channels.has("A4_13:perm_stem_perc"), "切分鼓写入打击乐声部")

func corner_crate() -> void:
	game.enter("A4_14", "from_A4_13")
	await ticks(24)
	await cross_step()
	var crate = game.room.by_kind.Crate[0]
	var voices := {}
	for device in game.room.by_kind.Act4ChordNode:
		voices[device.role] = device
	await walk(17.5)
	await walk(21.5)
	fire_input(Vector2.UP)
	await ticks(12)
	# ANTI_CHEESE: 先确认竖琴和铜铃都已发声，空踏板不能凑成和弦。
	if not check(voices.harp.active() and voices.chime.active() and not voices.pedal.held
			and crate.position.x < 7*16 and gate_closed("perm_stem_harp"), "缺低音踏板不能成和弦"):
		return
	await walk(12.5)
	# ANTI_CHEESE: 两声持续期间本人走回踏板，也不能代替贴墙骨箱。
	check(voices.harp.active() and voices.chime.active() and not voices.pedal.held
		and gate_closed("perm_stem_harp"), "本人站在踏板上仍缺骨箱")
	await ticks(ceilf(60 * maxf(voices.harp.active_left, voices.chime.active_left)) + 2)
	await walk(8)
	await solve_chord()

func organ_pipes() -> void:
	game.enter("A4_18", "from_A4_17")
	await ticks(65)
	# ANTI_CHEESE: 缺主旋律不能提前完成交响。逐阀闭闸断言和无跳攀管共用主线输入。
	check(gate_closed("perm_stem_lead") and not game.saved_unlocked_channels.has("perm_symphony_complete"), "三声部不能成曲")
	await tune_organ()
	if failures:
		return
	check(game.saved_unlocked_channels.has("perm_symphony_complete")
		and game.room.channels.has("perm_symphony_complete"), "末阀自动记录完整交响")
	game.enter("A4_02", "from_A4_05")
	await ticks(24)
	check_monoliths(true)

func pluck(harp, index: int) -> void:
	# 戴帽走过中间弦，等水平速度归零后在目标弦处松手。
	Input.action_press(&"wr_cling")
	await ticks(3)
	await walk(harp.strings[index].x / 16.0, 0, 36, 420)
	check(harp.muted and absf(hero.position.x - harp.strings[index].x) < 8, "闷弦走到 %d" % index)
	Input.action_release(&"wr_cling")
	await ticks(4)
	check(harp.strings[index].age < 0.1 and not harp._pluck_history.is_empty() and harp._pluck_history.back() == index, "实拨第 %d 弦" % index)

func white_snow() -> void:
	game.enter("A4_19", "from_A4_18")
	await ticks(90)
	check_oasis()
	var harp = game.room.find_child("CoralHarp", true, false)
	var audio = root.get_node("AudioManager")
	# 西闸贴着第零弦，先开闸避免再次戴帽时吸在闸面。
	Input.action_press(&"wr_cling")
	await walk(10.5)
	Input.action_release(&"wr_cling")
	await interact()
	await ticks(40)
	check_shortcut("perm_sanctuary_artery")
	for i in [0, 1, 2, 3]:
		await pluck(harp, i)
	# ANTI_CHEESE: 确认四弦确实按错序响过，独奏仍静音，主旋律仍在。
	if not check(harp._pluck_history == [0, 1, 2, 3] and not game.room.channels.has("perm_stem_solo")
			and not game.saved_unlocked_channels.has("A4_19:perm_stem_solo")
			and audio._symphony_targets.solo == 0.0 and audio._symphony_targets.lead > 0.15, "顺拨四弦不能触发白雪终演"):
		return
	for i in [1, 4, 3, 6]:
		await pluck(harp, i)
	await ticks(90)
	check(harp._pluck_history == [1, 4, 3, 6] and game.room.channels.has("perm_stem_solo")
		and game.saved_unlocked_channels.has("A4_19:perm_stem_solo"), "暗谱解锁第五声部")
	var solo: AudioStreamPlayer = audio._symphony_players.solo
	var lead: AudioStreamPlayer = audio._symphony_players.lead
	check(solo.playing and audio._symphony_targets.solo > 0 and db_to_linear(solo.volume_db) > 0.15
		and lead.playing and audio._symphony_targets.lead > 0.0 and audio._symphony_targets.lead < 0.15 and db_to_linear(lead.volume_db) < 0.15,
		"吉他淡入并压低主旋律")
	game.enter("A4_02", "from_A4_05")
	await ticks(24)
	check(game.room.channels.has("perm_stem_solo") and audio._symphony_targets.solo > 0, "跨房保留独奏")
