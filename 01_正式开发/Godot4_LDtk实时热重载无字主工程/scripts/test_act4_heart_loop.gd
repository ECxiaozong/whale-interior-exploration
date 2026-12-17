## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"
## 从第三幕交接点出发，保留前两种能力。章鱼只能在章鱼圣龛交互取得。

func result_name() -> String:
	return "ACT4_HEART_LOOP"

func route_sections() -> Array[Callable]:
	return [east_arm, west_arm, learn_grip, unlock_crown, crown_prize, face_maestro, return_path, pool_vault, release_at_sill, side_chamber, check_book]

func drop_valve() -> void:
	Input.action_press(&"wr_down")
	await ticks(3)
	jump_input()
	await ticks(55)
	Input.action_release(&"wr_down")

func west_arm() -> void:
	# 初访第四幕的存档已击败水母，第三幕连续实走另测写入。
	game.saved_unlocked_channels["A3_13:perm_jelly_v3"] = true
	game.enter("A4_01", "start")
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	await ticks(8)
	check(game.room.get_node("HeartChoir").parts.size() == 1, "初音门廊独唱")
	# ANTI_CHEESE: 初访从入口直跳加空中反冲，不应越上十格高橘龛。
	await walk(5.5)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	var peak := 16.0
	for frame in 65:
		peak = minf(peak, hero.position.y / 16)
		await physics_frame
	check(peak > 6.0 and hero.position.y > 15 * 16, "低路无法直上橘龛")
	await walk(23.5, 0, 36, 430)
	await drop_valve()
	if not check(game.current == "A4_02", "门廊下穿到悬锚中殿"):
		return
	await walk(6.3, 0, 10, 220)
	await shoot(Vector2.LEFT)
	await walk(26.9, 0, 8, 260)
	# ANTI_CHEESE: 从圣龛带来的虾炮不能直接开高门。
	check(hero.position.x < 27 * 16 and game.room.by_kind.Gate[0].visible, "初访高门封闭")
	await walk(19.5)
	await drop_valve()
	await drop_valve()
	await walk(15.5)
	await drop_valve()
	check(game.current == "A4_02" and hero.position.y < 15 * 16, "中井只允许回流")
	await walk(0)
	if not check(game.current == "A4_03", "进入西廊"):
		return
	await walk(24.5)
	check(not game.room.by_kind.Gate[0].visible, "踩板后中闸抬起")
	await walk(22.5)
	await ticks(200)
	# ANTI_CHEESE: 近瓣打开不能替代已经耗尽的五拍余量。
	check(game.room.by_kind.Gate[0].visible, "离板三拍后闸门复位")
	await walk(24.5)
	await wait_phase(game.room.by_kind.ToggleBlock[0], true)
	await wait_phase(game.room.by_kind.ToggleBlock[0], false)
	await walk(7.3, 0, 40, 420)
	await drop_valve()
	if not check(game.current == "A4_04", "穿过错拍双瓣进入回声池"):
		return
	await drop_valve()
	await shoot(Vector2.LEFT)
	await walk(3.5, 0, 18, 60)
	check(not game.saved_special_oranges.has("44"), "池岸实岩挡住暗龛")
	await walk(6.5)
	await walk(11, 1)
	await shoot(Vector2.RIGHT)
	check(game.room.by_kind.Gate[0].visible, "岸上平射无法开水底靶")
	await walk(16.5, 1)
	await shoot(Vector2.RIGHT)
	check(not game.room.by_kind.Gate[0].visible, "潜到底部对齐靶标")
	await walk(21.5)
	await walk(21.5, 1)
	await walk(32)
	check(game.current == "A4_05", "由池岸到达多腕龛")

func learn_grip() -> void:
	await walk(14.5)
	# ANTI_CHEESE: 未授能时用虾炮尝试同一条竖井，落回坛边。
	await walk(14.6, 2, 68)
	if not check(game.current == "A4_05" and hero.position.y > 13 * 16 and not hero.octopus_unlocked, "虾炮不能越过双柱"):
		return
	await walk(15.5)
	await drop_valve()
	if not check(game.current == "A4_09", "穿过薄膜到初鸣心房"):
		return
	await ticks(60)
	await walk(25)
	check(hero.position.x < 26 * 16 and game.room.by_kind.Gate[1].visible, "东门未从背面打开")
	await walk(16)
	if not await listen_for_call(4):
		return
	# ANTI_CHEESE: 离开听答区，在正确节拍用虾炮赶路，不得开门或判错。
	var call = game.room.by_kind.Act4Pulse[0]
	var misses: int = call.failures
	await walk(9.6,0,5)
	await ticks(88)
	fire_input(Vector2.DOWN)
	await ticks(75)
	check(call.failures == misses and not call.cleared and not call.broken, "远处射击不干扰乐师")
	await walk(16)
	await answer([[4],[2,4,5]], true)
	await walk(0)
	if not check(game.current == "A4_10", "两轮回奏开西门"):
		return
	await walk(11.35, 0, 35, 500)
	# ANTI_CHEESE: 贴底起跳加虾炮仍回到下层。
	await walk(11.35, 2, 140)
	check(hero.position.y > 27 * 16, "虾炮起跳不能代替整段浮力")
	await float_up(230)
	check(hero.position.y < 12 * 16, "从水底浮到上层")
	await walk(7)
	await walk(0)
	if not check(game.current == "A4_11", "逆水穿过倒灌水榭"):
		return
	await walk(20.5)
	await drop_valve()
	check(absf(hero.position.y / 16 - 16) < 0.1, "右侧红橘龛落在干台上")
	await walk(20.5, 1)
	check(absf(hero.position.y / 16 - 14) < 0.1, "不用鼓起河豚就能跳回膜上")
	await walk(7.5, 0, 36, 430)
	check(game.effective_camera_mode() == "snap" and is_equal_approx(game.camera.position.y, 144.0), "上屏看到第一道横瓣")
	await drop_valve()
	await ticks(80)
	# ANTI_CHEESE: 左侧是实岩，不能一直下穿。
	await drop_valve()
	check(absf(hero.position.y / 16 - 19) < 0.1, "左侧落钟台截住直落")
	await walk(10.5)
	check(is_equal_approx(game.camera.position.y, 432.0), "换线时镜头停在钟楼下屏")
	await drop_valve()
	await ticks(80)
	await walk(7.5)
	for i in 3:
		await drop_valve()
	if not check(game.current == "A4_12", "从落钟楼进入低音室"):
		return
	await drop_valve()
	await drop_valve()
	await walk(15)
	check_shell(false, false, false)
	await answer([[0,4],[0,3,6],[0,1,3,6]])
	await walk(32)
	if not check(game.current == "A4_13", "三句叠奏开门到切分隙"):
		return
	await solve_rest()
	await walk(32)
	if not check(game.current == "A4_14", "留白换位后进入三心祭室"):
		return
	await walk(14)
	await solve_trio()
	await walk(32)
	if not check(game.current == "A4_15" and not hero.octopus_unlocked, "三心齐响后才能抵达章鱼圣龛"):
		return
	await walk(10)
	await interact()
	await ticks(120)
	if not check(hero.octopus_unlocked and game.checkpoint_room == "A4_15", "章鱼授能并记录祭坛"):
		return
	check_shell(true, false, true)
	await upper_route()
	if failures:
		return
	await walk(16.5)
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	await ticks(65)
	Input.action_release(&"wr_up")
	Input.action_release(&"wr_cling")
	check(hero.last_cling == Vector2.ZERO and hero.is_on_floor(), "黏液井壁无法攀升")
	await walk(14.5)
	await climb_left_wall()
	if not check(game.current == "A4_16", "爬到反牵室"):
		return
	await walk(23.45)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(10)
	await walk(25.6)
	Input.action_press(&"wr_cling")
	await ticks(6)
	check(hero._grip != null, "从左吸住回流锚")
	fire_input(Vector2.RIGHT)
	await ticks(6)
	Input.action_release(&"wr_cling")
	await ticks(45)
	await walk(0)
	if not check(game.current == "A4_09", "从背面沿捷径重回初鸣心房"):
		return
	await walk(24.5)
	await turn_onto_ceiling(28)
	await walk(32)
	if not check(game.current == "A4_16" and hero.position.y < 9 * 16, "从上井借道反牵室"):
		return
	await walk(6.5)
	check(game.saved_special_oranges.has("47"), "进入隔层上龛")
	await walk(4.8)
	await walk(2.5, 1)
	await walk(0, 1)
	if not check(game.current == "A4_09", "从隔舱返回"):
		return
	await walk(14.5)
	await climb_left_wall()
	if not check(game.current == "A4_05", "直上回多腕龛"):
		return
	await walk(14.5)
	await climb_left_wall()
	check(game.current == "A4_02", "吸住左侧心肌爬回中殿")

# 只取示范第一声的起点。之后按 60 Hz 输入回放，不逐击读取机关时钟。
func beat_frames(slots: float) -> int:
	var bpm: float = {"A4_09":96.0, "A4_20":120.0}.get(game.current, 108.0)
	return roundi(slots * 1800.0 / bpm)

func listen_for_call(first := 0) -> bool:
	var pulse = game.room.by_kind.Act4Pulse[0]
	var audio = root.get_node("AudioManager")
	if not check(is_equal_approx(audio.music.pitch_scale, pulse.guide.pitch_scale) and
			absf(150.0 / audio.music.pitch_scale - beat_frames(8)) < 0.51, "伴奏和示范拍长一致"):
		return false
	for frame in 650:
		if pulse.started and pulse.last_slot == first and pulse.flash > 0.145 and pulse.accent >= 0:
			return true
		await physics_frame
	return check(false,"未等到完整示范")

func repeat_line(notes: Array, aim := Vector2.UP, delay_frames := 0) -> void:
	if not await listen_for_call(notes[0]):
		return
	var elapsed := 0
	for beat in notes:
		var at := beat_frames(8 + beat - notes[0]) + delay_frames
		await ticks(at-elapsed)
		if aim == Vector2.ZERO:
			button(&"wr_shoot", true)
			button(&"wr_shoot", false)
		else:
			fire_input(aim)
		elapsed = at
	await ticks(5)

func answer(lines: Array, try_wrong := false) -> void:
	var conductor = game.room.by_kind.Act4Pulse[0]
	if try_wrong:
		# ANTI_CHEESE: 提前在空拍开炮，不能靠追加射击抢开门。
		if not await listen_for_call(4):
			return
		await ticks(94)
		fire_input(Vector2.UP)
		await ticks(18)
		check(conductor.broken and game.room.by_kind.Gate[0].visible, "抢拍失败，闸门保持关闭")
	for i in lines.size():
		await repeat_line(lines[i])
		if i + 1 < lines.size():
			if not check(conductor.line == i+1 and not conductor.cleared and game.room.by_kind.Gate[0].visible, "单句成功不放行"):
				return
			if game.current == "A4_12" and i == 1:
				# ANTI_CHEESE: 最后一轮漏掉新增的反拍，前两轮保留，门仍关闭。
				await repeat_line([0,3,6])
				check(conductor.broken and conductor.line == 2 and not conductor.cleared, "旧答案不能替代叠奏")
	await ticks(46)
	check(conductor.cleared and not game.room.by_kind.Gate[0].visible, "完整复奏才过关")

func float_up(frames: int) -> void:
	for wait in [frames, 2]:
		button(&"wr_inflate", true)
		button(&"wr_inflate", false)
		await ticks(wait)

func solve_rest() -> void:
	var pulse = game.room.by_kind.Act4Pulse[0]
	await walk(12.8)
	# ANTI_CHEESE: 拍点正确但没换边，或用第三声填满留白，都不能开门。
	await repeat_line([0,4])
	check(pulse.broken and not pulse.cleared, "原地双音被拒绝")
	await repeat_line([0,2,4])
	check(pulse.broken and not pulse.cleared, "中途多射被拒绝")
	if not await listen_for_call():
		return
	await ticks(beat_frames(8)-5)
	check(pulse.time < pulse.BAR and pulse.time >= pulse.BAR - pulse.window() and pulse.cue_beat() == 0, "提前应答时光点已回到左侧")
	fire_input(Vector2.UP)
	Input.action_press(&"wr_right")
	await ticks(55)
	Input.action_release(&"wr_right")
	await ticks(beat_frames(4)-55)
	fire_input(Vector2.UP)
	await ticks(5)
	if not check(pulse.line == 1 and not pulse.cleared, "左右换位后要反向答第二句"):
		return
	if not await listen_for_call():
		return
	await ticks(beat_frames(8))
	fire_input(Vector2.UP)
	Input.action_press(&"wr_left")
	await ticks(beat_frames(3))
	Input.action_release(&"wr_left")
	fire_input(Vector2.UP)
	Input.action_press(&"wr_right")
	await ticks(beat_frames(3))
	Input.action_release(&"wr_right")
	fire_input(Vector2.UP)
	await ticks(40)
	check(pulse.cleared and not game.room.by_kind.Gate[0].visible, "休止拍换位")

func solve_trio() -> void:
	var trio = game.room.by_kind.Act4Pulse[0]
	# ANTI_CHEESE: 上轮评审复现的等分三连，第二下就应被拒绝。
	if not await listen_for_call():
		return
	await ticks(beat_frames(6)+5)
	check(trio.accent == 1 and trio.flash == 0, "示范第七格只有体心收缩，不示范低音")
	await ticks(beat_frames(2)+1)
	for i in 3:
		fire_input(Vector2.UP)
		await ticks(beat_frames(8.0/3.0) if i < 2 else 12)
	check(not trio.cleared and game.room.by_kind.Gate[0].visible, "等距三连不能替代体心")
	# ANTI_CHEESE: 1、3、5 前两击有效，白点要停在按早处，不能靠补射翻案。
	var before: int = trio.failures
	await repeat_line([0,2,4])
	var frozen: float = trio.trio_early_beat
	check(trio.broken and trio.hits == 2 and trio.trio_feedback == "early"
		and absf(frozen - 4) < 0.12, "抢拍停在第五格")
	check(trio.trio_miss_voice.bus == &"Feedback" and trio.trio_miss_voice.playing,
		"抢拍音独立于虾炮冷却")
	await ticks(beat_frames(2)-5)
	fire_input(Vector2.UP)
	await ticks(4)
	check(trio.trio_early_beat == frozen and trio.cue_beat() > 6 and trio.trio_feedback_left > 0
		and trio.failures == before + 1 and not trio.cleared, "光继续汇合，补射不重判")
	# ANTI_CHEESE: 超时后第一次补射只触发散光，后续开火不能重播或重新判罚。
	before = trio.failures
	await repeat_line([0,2])
	await ticks(beat_frames(4)+5)
	check(trio.broken and trio.trio_feedback == "missing" and trio.trio_feedback_left == 0,
		"超时仅留红影")
	fire_input(Vector2.UP)
	await ticks(3)
	check(trio.trio_feedback == "late" and trio.trio_feedback_left > 0, "迟到只散光一次")
	await ticks(14)
	fire_input(Vector2.UP)
	await ticks(4)
	check(trio.trio_feedback == "late" and trio.trio_feedback_left == 0
		and trio.failures == before + 1 and game.room.by_kind.Gate[0].visible, "追加迟答不刷新散光也不放行")
	if not await listen_for_call():
		return
	check(trio.trio_feedback == "" and trio.missing_heart > 0, "换句清空时机提示，只保留红影")
	# ANTI_CHEESE: 只答两个可听音。体心红影必须跨到下一次示范。
	await repeat_line([0,2])
	check(trio.hits == 2 and not trio.cleared, "两个可听音不足以解开三心")
	var red_frames := 0
	for i in 135:
		if trio.missing_heart > 0:
			red_frames += 1
			if trio.trio_feedback_left > 0:
				check(false, "漏拍不应出现抢拍或迟答光效")
				return
		await physics_frame
	check(red_frames >= 50 and game.room.by_kind.Gate[0].visible, "漏拍保留体心提示")
	# 在靠近西侧边界处再次抢拍，趁提示仍应可见时离场。
	await walk(8.6, 0, 5)
	await repeat_line([0,2,4])
	check(trio.trio_feedback_left > 0 and trio.missing_heart > 0, "离场前抢拍提示亮起")
	await walk(6.5, 0, 3)
	check(not trio.engaged and trio.time > trio.BAR and trio.trio_feedback == ""
		and trio.trio_feedback_left == 0 and trio.missing_heart == 0, "离场立即清空白点和红影")
	await walk(14)
	# 只看示范起点，按 108 BPM 演奏。方向键在同一帧内按下松开也要收到三拍。
	if not await listen_for_call():
		return
	await ticks(beat_frames(8)+4)
	for i in 3:
		key(KEY_UP, true)
		key(KEY_UP, false)
		check(trio.voices[i].playing and trio.hits == i, "按下立即起音，物理结算前不提前开门")
		await ticks(1)
		if not check((trio.hits == i + 1 if i < 2 else trio.line == 1) and not trio.broken, "短点方向键在下一物理帧只发射一次"):
			return
		await ticks([beat_frames(2)-1, beat_frames(4)-1, 4][i])
	await ticks(40)
	if not check(trio.line == 1 and not trio.cleared, "体心入拍后接弱起句"):
		return
	await repeat_line([1,4,7])
	if not check(trio.line == 2 and not trio.cleared, "弱起后尚有双侧加花"):
		return
	await repeat_line([0,1,3,4,6])
	await ticks(40)
	check(trio.cleared and not game.room.by_kind.Gate[0].visible, "稍晚回奏仍能开门")
	check(not root.get_node("AudioManager")._listening, "听答完成后恢复伴奏")

func turn_onto_ceiling(x: float) -> void:
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	# 持续按上会沿顶面继续前进，首次吸顶就换键。
	for frame in 180:
		await physics_frame
		if hero.last_cling == Vector2.UP:
			break
	Input.action_release(&"wr_up")
	check(hero.last_cling == Vector2.UP, "从井壁转上顶面")
	await walk(x,0,8)
	Input.action_release(&"wr_cling")
	await ticks(40)

func check_shell(awake: bool, collected: bool, called: bool) -> void:
	for shell in game.room.by_kind.get("DecorProp", []):
		if shell.get_meta("fields").get("sprite") != "echo_conch":
			continue
		check(shell.variant_id == 46 and shell.awake == awake and shell.collected == collected
			and shell.called == called and shell.halo.visible != collected, "回声螺与授能、果龛和音画状态一致")
		return
	check(false, "缺少回声螺")

func upper_route() -> void:
	await walk(7.53)
	await turn_onto_ceiling(1.5)
	await walk(0)
	await walk(23.5)
	check(game.current == "A4_14" and absf(hero.position.y / 16 - 8) < 0.1, "从授能井抵达上层红橘龛")
	await walk(20.5,1)
	await walk(6.5,0,30,440)
	await walk(3,1)
	await walk(0)
	await walk(19.1)
	await walk(15,1)
	check(game.current == "A4_13" and absf(hero.position.y / 16 - 4) < 0.1, "跳上休止房中央拱顶")
	await walk(0)
	if not check(game.current == "A4_12" and hero.position.y < 7*16, "逆行三室到达低音室上层"):
		return
	await walk(27.5)
	check_shell(true, false, true)
	await walk(27.5,1)
	await walk(27.5,2)
	await walk(25.5)
	await walk(23.5,1)
	await shoot(Vector2.LEFT)
	await walk(18)
	check(game.current == "A4_11" and game.saved_special_oranges.has("46"), "借道上层取钟楼隔舱橘子")
	check_shell(false, true, true)
	await walk(27.5)
	await drop_valve()
	check_shell(false, true, false)
	await walk(32)
	await walk(12.9)
	await walk(17,1)
	await walk(32)
	await walk(6.5)
	await walk(9,1)
	await walk(24.5,0,30,500)
	await walk(27.5,1)
	await walk(32)
	await walk(10)
	check(game.current == "A4_15" and hero.is_on_floor(), "沿高廊回授能点")
	check_shell(false, true, false)

func side_chamber() -> void:
	game.enter("A4_07","from_A4_06")
	await ticks(40)
	await walk(32)
	if not check(game.current == "A4_17" and game.entry == "from_A4_07_vault", "逆搏井进悬铃楼隔舱"):
		return
	await walk(6.5)
	await walk(9,1)
	await walk(15.5)
	await walk(20,1,12,65)
	check(hero.position.x < 16*16 and not game.room.by_kind.KeyDoor[0].unlocked, "暗沟直走被锁挡住")
	await walk(11)
	await walk(8.5,1)
	await walk(8)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(6)
	await walk(14.5)
	check(game.room.by_kind.KeyChest[0].opened, "反冲登楼开箱")
	await walk(8)
	await walk(15.5)
	await walk(20.5,1)
	check(game.saved_special_oranges.has("52"), "持钥匙取侧仓暗果")
	check(game.effective_camera_mode() == "snap" and is_equal_approx(game.camera.position.x, 256.0), "隔舱不提前露出吸顶主廊")
	# ANTI_CHEESE: 隔舱无法步行通往主廊。
	await walk(30)
	check(hero.position.x < 22 * 16, "侧仓与主廊隔开")
	await walk(11)
	await walk(8.5,1)
	await walk(3.5)
	await walk(0,1)
	check(game.current == "A4_07", "悬铃楼隔舱原路撤回")

func pool_vault() -> void:
	game.enter("A4_12","from_A4_11")
	await ticks(55)
	for i in 3:
		await walk(7.5,2)
	for lane in [Vector2(10.5,19), Vector2(7.5,14)]:
		await walk(lane.x)
		for i in 5:
			if hero.position.y < (lane.y + 0.1) * 16:
				break
			await walk(lane.x,2)
	await walk(32,0,45,430)
	if not check(game.current == "A4_10", "逆着钟摆返回西岸"):
		return
	await walk(2.5)
	await climb_left_wall(55)
	await walk(3.5)
	check(game.current == "A4_04" and game.saved_special_oranges.has("44"), "爬西井取得池边暗果")
	await drop_valve()
	check(game.current == "A4_10", "原路回到西岸")
	await walk(12)
	await ticks(180)
	await walk(32,0,50,500)
	check(game.current == "A4_09", "顺水沉降返回初鸣心房")

func release_at_sill() -> void:
	# 单向回流不能靠出屏复位把人送上岸。已在主线中取得章鱼。
	for trip in [["A4_05","from_A4_04","A4_02"], ["A4_21","from_A4_20","A4_18"]]:
		game.enter(trip[0],trip[1])
		await ticks(40)
		await walk(14.5,0,18)
		await climb_left_wall(10)
		check(game.current == trip[2] and hero.is_on_floor(), "跨房第十帧松手仍落在接收面")

func climb_left_wall(release_delay := -1) -> void:
	var origin: String = game.current
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	var climbing := 0
	for frame in 460:
		if game.current != origin or hero.last_cling == Vector2.UP:
			break
		if hero.last_cling == Vector2.LEFT:
			climbing += 1
		await physics_frame
	if release_delay >= 0:
		await ticks(release_delay)
		Input.action_release(&"wr_up")
		Input.action_release(&"wr_cling")
		var lowest: float = hero.position.y
		for i in 90:
			lowest = maxf(lowest,hero.position.y)
			await physics_frame
		check(lowest < 18*16 and climbing > 65, "中途放开不会跌出井口")
		return
	if origin != "A4_08":
		var stable := 0
		await ticks(180 if origin == "A4_17" else 85)
		for frame in 180:
			if hero.is_on_floor() and hero.last_cling == Vector2.ZERO:
				stable += 1
			await physics_frame
		check(stable == 180 and game.current != origin, "穿膜后持续按住吸附和上，180 帧稳定落地")
	Input.action_release(&"wr_up")
	if origin != "A4_08":
		Input.action_release(&"wr_cling")
		await ticks(50)
	check(climbing > 65, "沿柔肉连续爬升")

func unlock_crown() -> void:
	await walk(12.5)
	await walk(12.4, 2)
	await walk(12.5, 2)
	await walk(6.3, 0, 20, 120)
	Input.action_press(&"wr_cling")
	await ticks(6)
	# ANTI_CHEESE: 单独吸附无法拔掉重锚。
	check(hero._grip != null and game.room.by_kind.Gate[0].visible, "只吸附无法开门")
	fire_input(Vector2.LEFT)
	await ticks(5)
	Input.action_release(&"wr_cling")
	await ticks(60)
	if not check(not game.room.by_kind.Gate[0].visible, "吸住并反冲打开东侧高门"):
		return
	await walk(32)
	check(game.current == "A4_06" and game.entry == "from_A4_02_high", "高门落在唱席上层")
	check(game.room.get_node("HeartChoir").parts.size() == 2, "双层唱席左右应答")
	await walk(13)
	await walk(17.5, 1)
	await walk(21.5)
	await walk(23.5, 1)
	await walk(32)
	check(game.current == "A4_08", "进入冠冕厅")

func east_arm() -> void:
	hero.shrimp_unlocked = true
	hero.puffer_unlocked = true
	game.enter("A4_02", "from_A4_01")
	await ticks(60)
	await walk(19.5)
	await drop_valve()
	await drop_valve()
	await walk(32)
	if not check(game.current == "A4_06" and game.entry == "from_A4_02", "低门落在唱席下层"):
		return
	await walk(7.5, 0, 4)
	# ANTI_CHEESE: 实体瓣膜要挡住射线，变虚后同一点再射才开闸。
	var shutter = game.room.by_kind.ToggleBlock[0]
	await wait_phase(shutter, false)
	await wait_phase(shutter, true)
	jump_input()
	await ticks(10)
	await shoot(Vector2.UP)
	check(game.room.by_kind.Gate[0].visible, "闭瓣阻挡射线")
	await wait_phase(shutter, false)
	jump_input()
	await ticks(10)
	await shoot(Vector2.UP)
	if not check(not game.room.by_kind.Gate[0].visible, "趁瓣膜打开射中水晶"):
		return
	await walk(24.5, 0, 30, 420)
	await drop_valve()
	if not check(game.current == "A4_07", "落入逆搏井"):
		return
	await drop_valve()
	await walk(0, 0, 48, 480)
	check(game.current == "A4_05", "由东翼进入多腕龛")

func wait_phase(block: Node, solid: bool) -> void:
	for i in 165:
		if block.is_solid == solid:
			return
		await physics_frame
	check(false, "一个周期内瓣膜未切换")

func crown_prize() -> void:
	await walk(9)
	await walk(13.5, 0, 30, 350)
	await climb_left_wall()
	check(hero.last_cling == Vector2.UP, "内角从侧壁转到穹顶")
	Input.action_press(&"wr_down")
	await ticks(16)
	Input.action_release(&"wr_down")
	check(hero.last_cling == Vector2.LEFT, "顶角按下回到墙面")
	Input.action_press(&"wr_up")
	await ticks(24)
	Input.action_release(&"wr_up")
	check(hero.last_cling == Vector2.UP, "改向重新上顶")
	Input.action_press(&"wr_right")
	var on_ceiling := 0
	for frame in 320:
		if hero.last_cling == Vector2.UP:
			on_ceiling += 1
		if hero.position.x > 26 * 16:
			break
		await physics_frame
	Input.action_release(&"wr_right")
	Input.action_release(&"wr_cling")
	await ticks(40)
	check(on_ceiling > 100, "吸顶横穿高瓣")
	await walk(27)
	check(game.saved_special_oranges.has("45"), "取到冠冕厅奇异橘子")

func fight() -> void:
	var pulse = game.room.by_kind.Act4Pulse[0]
	await walk(15)
	# ANTI_CHEESE: 起战后退回入口，等高平台上即使完美复奏也无法破冠。
	await walk(7.5)
	await walk(7.5,2)
	check(hero.position.y < 10.1 * 16, "回到入口平台")
	await ticks(310)
	for beat in [0, 3, 6]:
		for i in 320:
			if absf(pulse.time - 2.5 - beat * 0.3125) < 0.012:
				break
			await physics_frame
		fire_input(Vector2.UP)
		await ticks(12)
	check(pulse.stage == 0 and game.room.by_kind.Gate[0].visible, "在台上无法拆冠")
	await drop_valve()
	await walk(15)
	if not await listen_for_call():
		return
	var health: int = hero.half_hearts
	await ticks(beat_frames(8)+36)
	check(pulse.wave >= 0,"漏拍预警")
	await ticks(37)
	jump_input()
	await ticks(54)
	check(hero.half_hearts == health and pulse.wave < 0, "起跳躲过贴地浪")
	await repeat_line([0,3,6])
	if not check(pulse.stage == 0 and pulse.line == 1 and not pulse.cleared, "底鼓后还要在地面填两拍"):
		return
	await repeat_line([0,2,3,6,7])
	if not check(pulse.stage == 1, "地面听答拆第一层"):
		return
	await walk(12.44,0,1)
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	for i in 90:
		if hero.position.y < 9.5*16:
			break
		await physics_frame
	Input.action_release(&"wr_up")
	await ticks(2)
	check(hero.last_cling == Vector2.LEFT and pulse.engaged, "左壁吸附进入第二段")
	# ANTI_CHEESE: 停在墙上漏答也有危险，波峰会追到当时的高度。
	for frame in 620:
		if hero.half_hearts < health:
			break
		await physics_frame
	check(hero.half_hearts == health-1 and pulse.stage == 1, "失拍锁高扫过墙面，保留上一段进度")
	await repeat_line([1,4,7],Vector2.LEFT)
	if not check(pulse.stage == 1 and pulse.line == 3, "贴墙保留弱起再加双击"):
		return
	await repeat_line([1,2,4,5,7],Vector2.LEFT)
	check(pulse.stage == 2, "墙面三心回奏")
	# ANTI_CHEESE: 停在旧墙无法开启穹顶应答。
	await ticks(310)
	check(not pulse.started and not pulse.cleared, "停在左侧不能答第三句")
	Input.action_press(&"wr_up")
	for i in 110:
		if hero.last_cling == Vector2.UP:
			break
		await physics_frame
	Input.action_release(&"wr_up")
	await walk(19.4,0,5,110)
	check(hero.last_cling == Vector2.UP and pulse.engaged, "转角爬到右上发亮处")
	await repeat_line([0,2,5],Vector2.ZERO)
	await repeat_line([0,2,5,7],Vector2.ZERO)
	if not check(pulse.line == 6 and not pulse.cleared, "穹顶两句后还有六击合奏"):
		return
	await repeat_line([0,1,2,4,5,7],Vector2.ZERO)
	if not check(pulse.line == 7 and not pulse.cleared, "六击后还需静数四拍"):
		return
	if not await listen_for_call(6):
		return
	await ticks(beat_frames(4))
	check(pulse.count_in_silence() and pulse.guide.pitch_scale == 1.25, "静拍收起画面提示，速度保持不变")
	var guide: PackedByteArray = pulse.next_guide.data
	var tail := guide.slice(2*roundi((pulse.PRE_ROLL + pulse.BAR)*pulse.MIX_RATE))
	check(tail.count(0) == tail.size(), "末句回奏没有镲、拍手或人声提示")
	await ticks(beat_frames(4))
	button(&"wr_shoot", true)
	button(&"wr_shoot", false)
	await ticks(5)
	check(pulse.farewell >= 0.0, "最后一击唤回唱诗班")
	await ticks(40)
	check(pulse.cleared and not game.room.by_kind.Gate[0].visible, "吸顶切分破冠")
	Input.action_release(&"wr_cling")
	await ticks(55)

func climb_to_orange() -> void:
	await walk(14.48,0,4)
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	for i in 170:
		if hero.last_cling == Vector2.UP:
			break
		await physics_frame
	Input.action_release(&"wr_up")
	await walk(19.4,0,2,90)
	check(hero.last_cling == Vector2.UP, "沿战后上井攀到橘龛上方")
	Input.action_release(&"wr_cling")
	await ticks(30)
	check(hero.is_on_floor() and absf(hero.position.y/16-5) < 0.05, "主动松手精准落进橘龛")

func cross_bells(east: bool) -> void:
	if east:
		await walk(35.5)
		await shoot(Vector2.UP)
		check(lit_wicks() == 1 and game.room.by_kind.Gate[0].visible, "点亮下烛仍缺高烛")
	else:
		check(lit_wicks() == 2 and not game.room.by_kind.Gate[0].visible, "回程双烛常亮")
	await walk(33.46 if east else 58.54)
	check(is_equal_approx(game.camera.position.x, 768.0), "起跳前已看清悬铃和对岸")
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	await ticks(140)
	Input.action_release(&"wr_up")
	check(hero.last_cling == Vector2.UP, "悬铃楼转顶")
	if east:
		await walk(40.5,0,6,180)
		await shoot(Vector2.UP)
		check(lit_wicks() == 2 and not game.room.by_kind.Gate[0].visible, "倒挂照亮高烛开闸")
	await walk(56.5 if east else 35.0,0,4,480)
	check(hero.last_cling == Vector2.UP, "穿过悬铃保持吸顶")
	Input.action_release(&"wr_cling")
	await ticks(60)

func face_maestro() -> void:
	for i in 3:
		await drop_valve()
	if not check(game.current == "A4_17", "冠冕厅下井去悬铃楼"):
		return
	await drop_valve()
	await drop_valve()
	await cross_bells(true)
	await drop_valve()
	if not check(game.current == "A4_18", "到达离心岔口"):
		return
	await drop_valve()
	await drop_valve()
	await walk(14.5)
	await shoot(Vector2.UP)
	check(game.room.by_kind.Gate[0].visible, "隔层射击无法拔栓")
	await climb_to_orange()
	await walk(18.45)
	Input.action_press(&"wr_cling")
	await ticks(5)
	check(hero._grip == game.room.by_kind.LoosePlug[0], "从右吸住骨栓")
	Input.action_press(&"wr_right")
	await ticks(8)
	Input.action_release(&"wr_right")
	Input.action_release(&"wr_cling")
	await ticks(24)
	check(not game.room.by_kind.Gate[0].visible, "反向拽出骨栓打开西门")
	await walk(15)
	await walk(0,0,45,400)
	if not check(game.current == "A4_19", "从岔口进入静息廊"):
		return
	check(game.room.get_node("HeartChoir").parts.size() == 3, "静息廊祭坛三声合唱")
	await walk(15)
	await interact()
	await ticks(80)
	await walk(7.5)
	await drop_valve()
	if not check(game.current == "A4_20", "进入司祭厅"):
		return
	await drop_valve()
	await drop_valve()
	await fight()
	if failures:
		return
	await walk(32)
	if not check(game.current == "A4_21" and game.entry == "from_A4_20", "先从下层看见余音井果龛"):
		return
	await walk(4.5)
	# ANTI_CHEESE: 在果龛正下方向上射击，隔着实岩不能取果。
	await shoot(Vector2.UP)
	check(not game.saved_special_oranges.has("48"), "下层直射不能取果")
	await walk(0)
	if not check(game.current == "A4_20" and game.entry == "from_A4_21", "由下门折回司祭厅"):
		return
	check(not game.room.by_kind.Gate[0].visible, "折返时破冠通道保持开放")
	await walk(26.85)
	await float_up(110)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_left")
	await ticks(9)
	Input.action_release(&"wr_left")
	Input.action_press(&"wr_up")
	await ticks(125)
	Input.action_release(&"wr_up")
	await walk(28.5,0,5)
	Input.action_release(&"wr_cling")
	await ticks(30)
	await walk(32)
	if not check(game.current == "A4_21" and hero.position.y < 6*16, "浮起换章鱼，从司祭厅进上口"):
		return
	await walk(6.5)
	await drop_valve()
	await walk(4.5)
	check(game.saved_special_oranges.has("48"), "战后暗袋取果")
	await walk(6.4)
	await walk(6.5,1)
	await walk(6.5,1,10)
	await walk(0)
	await walk(27.5)
	await drop_valve()
	await walk(32)
	if not check(game.current == "A4_21", "打破骨冠进入余音井"):
		return
	await walk(32,0,32,360)
	if not check(game.current == "A5_17" and game.entry == "from_A4_21" and hero.is_on_floor(), "穿过血藤拱，落在鲸脑镜厅西台"):
		return
	await walk(10.2)
	await walk(15.5,1)
	if not check(hero.is_on_floor() and hero.position.y < 7.1 * 16, "从西台跳到镜轴拉杆"):
		return
	var hearts_before_bridge: int = hero.half_hearts
	await walk(18.4)
	for x in [21.0, 24.7, 27.6, 29.6]:
		await walk(x, 1)
	await walk(32)
	if not check(game.current == "A5_02" and game.entry == "from_A5_17", "经隐形桥前往倒影渡廊"):
		return
	await walk(0)
	await walk(27.6)
	await walk(21, 1)
	await walk(17.35, 1)
	if not check(game.current == "A5_17" and hero.half_hearts == hearts_before_bridge, "从渡廊无伤回到镜厅中央"):
		return
	await walk(13.6)
	await walk(9.5,1)
	await walk(0)
	if not check(game.current == "A4_21" and game.entry == "from_A5_17" and hero.is_on_floor() and hero.position.y > 13 * 16, "从镜厅退回余音井下层"):
		return
	await walk(14.5)
	await climb_left_wall()
	if not check(game.current == "A4_18", "从余音井爬回岔口"):
		return
	await climb_to_orange()
	await walk(24.5,1)
	await walk(24.5,2)
	await walk(24.5,2)
	if not check(game.current == "A4_17", "岔口向上回悬铃楼"):
		return
	await cross_bells(false)
	await walk(26.45)
	await climb_left_wall()
	check(game.current == "A4_08", "高廊返回冠冕厅")

func return_path() -> void:
	await walk(12.6, 0, 25, 320)
	await walk(9.1, 1, 25, 230)
	var west_lift = game.room.by_kind.Act2Platform[0]
	for i in 170:
		if west_lift.position.y > 11.4 * 16:
			break
		await physics_frame
	await walk(7, 1, 16)
	for i in 180:
		if hero.position.y < 7 * 16:
			break
		await physics_frame
	await walk(3, 1)
	await walk(0)
	if not check(game.current == "A4_06", "冠冕厅沿西台折返"):
		return
	await walk(17.5)
	await walk(13, 1)
	await walk(9.5)
	await walk(7, 1)
	await walk(0)
	if not check(game.current == "A4_02" and game.entry == "from_A4_06_high", "从高廊回到中殿上层"):
		return
	await walk(23.5)
	await walk(23.4, 2)
	if not check(game.current == "A4_01", "沿入口井返回门廊"):
		return
	await walk(19.55)
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	for frame in 190:
		if hero.last_cling == Vector2.UP:
			break
		await physics_frame
	Input.action_release(&"wr_up")
	check(hero.last_cling == Vector2.UP, "门廊右墙转入穹顶")
	await walk(7.5, 0, 0)
	Input.action_release(&"wr_cling")
	await ticks(40)
	check(hero.position.y < 6.1 * 16 and hero.position.x < 8 * 16, "从顶面落在初访时见过的红橘旁")
	await walk(6.0)
	await drop_valve()
	check(hero.position.y > 15 * 16, "橘龛落回入口，绕过脉动门")
	await walk(0, 0, 32, 420)
	check(game.current == "A3_13" and game.entry == "from_A4_01" and hero.position.x > 29 * 16, "从门廊直回水母厅东侧")
	await walk(31.5)
	check(game.current == "A4_01" and game.entry == "start", "从水母厅再入门廊")

func check_book() -> void:
	check(is_equal_approx(root.get_node("AudioManager").music.pitch_scale, 1.0), "离开乐师房恢复探索速度")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	key(KEY_J, true)
	key(KEY_J, false)
	await process_frame
	var menu = game.pause_menu
	check(paused and menu.reading and menu.book.songs.all(func(song): return song.done), "破冠后谱页记录全部回奏")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await process_frame

func reverse_wings() -> void:
	# 从两翼的汇合点分别回到中殿，覆盖未授能就原路撤退的情况。
	game.enter("A4_05", "from_A4_07")
	await ticks(12)
	await walk(0, 0, 24, 360)
	if not check(game.current == "A4_04", "多腕龛西口"):
		return
	await walk(12)
	await walk(7.4, 1)
	await walk(9, 2)
	await walk(7.5, 2)
	await walk(7.4, 2)
	if not check(game.current == "A4_03", "回声池西井返程"):
		return
	await walk(9.5)
	await wait_phase(game.room.by_kind.ToggleBlock[1], true)
	await wait_phase(game.room.by_kind.ToggleBlock[1], false)
	await walk(32, 0, 50, 430)
	check(game.current == "A4_02", "从西翼回中殿")
	game.enter("A4_05", "from_A4_04")
	await ticks(12)
	await walk(32, 0, 24, 360)
	if not check(game.current == "A4_07", "多腕龛东口"):
		return
	await walk(22, 0, 10, 420)
	var lift = game.room.by_kind.Act2Platform[1]
	for frame in 165:
		if lift.position.y > 12.4 * 16:
			break
		await physics_frame
	await walk(24.5, 1, 12)
	for frame in 165:
		if hero.is_on_floor() and hero.position.y < 7 * 16:
			break
		await physics_frame
	await walk(24.4, 1)
	await walk(24.5, 2)
	if not check(game.current == "A4_06", "逆搏井乘台回唱席"):
		return
	if game.room.by_kind.Gate[0].visible:
		await walk(24.5)
		await wait_phase(game.room.by_kind.ToggleBlock[1], true)
		await wait_phase(game.room.by_kind.ToggleBlock[1], false)
		jump_input()
		await ticks(10)
		await shoot(Vector2.UP)
	await walk(0,0,48,420)
	check(game.current == "A4_02" and game.entry == "from_A4_06", "从东翼下层回中殿")
