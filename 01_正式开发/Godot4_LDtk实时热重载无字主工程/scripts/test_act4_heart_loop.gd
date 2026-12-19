## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"
## 从第三幕交接点出发，保留前两种能力。章鱼只能在章鱼圣龛交互取得。

func result_name() -> String:
	return "ACT4_HEART_LOOP"

func route_sections() -> Array[Callable]:
	return [west_arm, earn_octopus, cross_pipe, pull_hub_plug, lab_prize, pull_lab_anchor, bass_detour,
		harp_well, pearl_recital, upper_route, reflux, unlock_crown, crown_prize, face_maestro,
		return_path, pool_vault, release_at_sill, side_chamber, check_book]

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
	check_oasis()
	await walk(3.5)
	# ANTI_CHEESE: 低路直走不能穿过池沿。
	await walk(6.5, 0, 5, 35)
	check(hero.position.x < 4*16, "初访须跳上西岸")
	await walk(6.5, 1)
	# ANTI_CHEESE: 在西池直接跳射不能穿过实岩取得上龛红橘。
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	var peak := 16.0
	for frame in 80:
		peak = minf(peak, hero.position.y / 16)
		await physics_frame
	check(peak > 9 and peak < 14 and hero.position.y > 15*16 and hero.nearby_orange() == null, "低路无法直上橘龛")
	await walk(19.4, 0, 12, 480)
	await walk(23.5, 1, 90)
	if not check(game.current == "A4_02", "穿过绿洲水池落入中殿"):
		return
	check_monoliths(false)
	await walk(8.55)
	await walk(8.55, 2, 75)
	# ANTI_CHEESE: 未学章鱼时跳射不能登上悬锚高台。
	check(hero.position.y > 10*16 and gate_closed("perm_crown"), "初访高门封闭")
	await walk(15.5)
	await drop_valve()
	check(game.current == "A4_02" and hero.position.y < 15 * 16, "中井只允许回流")
	await walk(0)
	if not check(game.current == "A4_03", "进入启蒙鼓厅"):
		return
	await walk(19)
	if not await listen_for_call(4):
		return
	var call = game.room.by_kind.Act4Pulse[0]
	var misses: int = call.failures
	# ANTI_CHEESE: 离开鼓台再开炮，不得开门或判错。
	var start_frame := Engine.get_physics_frames()
	await walk(28.5)
	await ticks(beat_frames(16) - (Engine.get_physics_frames() - start_frame))
	fire_input(Vector2.DOWN)
	await ticks(75)
	check(not call.engaged and call.failures == misses and not call.cleared
		and game.room.by_kind.Gate[0].visible, "远处射击不干扰回奏")
	await walk(19)
	await answer([[4], [0, 4]], true)
	if not check(game.room.channels.has("perm_call"), "两句回奏打开西闸"):
		return
	await walk(7.5, 0, 95)
	check(game.current == "A4_04" and game.entry == "from_A4_03" and hero.is_on_floor(), "自然落入章鱼圣龛")

func earn_octopus() -> void:
	await walk(7.5)
	await shoot(Vector2.LEFT)
	check(not game.saved_special_oranges.has("44"), "圣龛实岩隔开暗果")
	# ANTI_CHEESE: 路过不授能，贴管起跳加反冲仍够不到弯头。
	await walk(16.55)
	jump_input()
	var peak: float = hero.position.y
	for frame in 110:
		if frame == 16:
			fire_input(Vector2.DOWN)
		await physics_frame
		peak = minf(peak, hero.position.y)
	if not check(not hero.octopus_unlocked and peak > 5*16 and peak < 12*16 and hero.is_on_floor(), "未授能跳射不能越管"):
		return
	await walk(12)
	await interact()
	await ticks(125)
	check(hero.octopus_unlocked and game.checkpoint_room == "A4_04", "圣龛授予章鱼并存档")

func cross_pipe() -> void:
	# 首次通过全程零跳，竖管到顶后松手走过一格高的横管。
	await walk(16.55)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	for frame in 180:
		await physics_frame
		if hero.position.y <= 5*16:
			break
	Input.action_release(&"wr_up")
	Input.action_release(&"wr_cling")
	if not check(hero.position.y <= 5*16 and floori(hero.position.x/16) == 16, "只吸附上行至弯头"):
		return
	await walk(22)
	check(hero.position.x >= 22*16 and hero.position.y <= 5*16, "横穿一格管道")
	await walk(27)
	await walk(32)
	check(game.current == "A4_05" and game.entry == "from_A4_04", "东井落地进入祭坛庭")

func pull_hub_plug() -> void:
	await walk(8)
	await interact()
	check(game.checkpoint_room == "A4_05", "轻栓庭祭坛存档")
	await walk(17.55)
	var plug = game.room.by_kind.LoosePlug[0]
	Input.action_press(&"wr_cling")
	await ticks(5)
	check(hero._grip == plug and game.room.by_kind.Gate[0].visible, "只吸附尚未拔栓")
	Input.action_press(&"wr_left")
	await ticks(12)
	Input.action_release(&"wr_left")
	Input.action_release(&"wr_cling")
	await ticks(24)
	if not check(plug.collision_layer == 0 and game.room.channels.has("perm_hub_plug")
			and not game.room.by_kind.Gate[0].visible, "反向拉出轻栓打开东闸"):
		return
	await walk(32)
	check(game.current == "A4_07" and game.entry == "from_A4_05", "进入重锚实验室")

func lab_prize() -> void:
	await walk(8.55)
	jump_input()
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	for frame in 140:
		await physics_frame
		if hero.position.y <= 7.4*16:
			break
	Input.action_release(&"wr_up")
	check(hero.last_cling == Vector2.RIGHT and hero.position.y <= 7.4*16, "贴西井右壁爬到裂纹")
	Input.action_release(&"wr_cling")
	fire_input(Vector2.RIGHT)
	await ticks(60)
	# ANTI_CHEESE: 击碎岩壁不能隔空拿果或打开锚闸。
	check(not game.saved_special_oranges.has("53") and game.room.by_kind.Gate[0].visible, "裂纹后仍须入龛")
	await walk(8.55)
	await turn_onto_ceiling(12)
	await walk(18.5)
	check(game.saved_special_oranges.has("53"), "爬西井穿过裂纹取果")
	await walk(8)
	check(hero.position.y > 13*16, "原路回到锚前")

func pull_lab_anchor() -> void:
	await walk(11.55)
	var anchor = game.room.by_kind.HeavyAnchor[0]
	var gate = game.room.by_kind.Gate[0]
	Input.action_press(&"wr_cling")
	await ticks(5)
	check(hero._grip == anchor, "抓住重锚")
	# ANTI_CHEESE: 轻栓的拉法无法打开重锚闸。
	Input.action_press(&"wr_left")
	await ticks(30)
	Input.action_release(&"wr_left")
	check(anchor.visible and gate.visible and not game.room.channels.has("perm_anchor_lab"), "单拉重锚无效")
	await walk(11.55)
	await ticks(5)
	check(hero._grip == anchor, "反冲前仍抓住锚")
	key(KEY_J, true)
	await ticks(3)
	key(KEY_J, false)
	Input.action_release(&"wr_cling")
	await ticks(50)
	if not check(not anchor.visible and not gate.visible and game.room.channels.has("perm_anchor_lab"), "吸附开炮拔锚"):
		return
	await walk(23.5)
	check(hero.position.x > 22*16, "穿过锚闸")
	await walk(0, 0, 48, 400)
	check(game.current == "A4_05" and not game.room.by_kind.Gate[0].visible, "折回祭坛庭轻栓闸保持开放")

func check_oasis() -> void:
	var harp = game.room.find_child("CoralHarp", true, false)
	check(game.room.settings.get("oasis", false) and harp != null and harp.strings.size() == 8, "绿洲八弦就位")

func check_monoliths(lit: bool) -> void:
	var ids := []
	for stone in game.room.by_kind.get("Act4Monolith", []):
		ids.append(stone.stem_id)
		check(stone.channel == "perm_stem_" + stone.stem_id and stone.awake == lit
			and stone.light.enabled == lit, "碑座频道与光源 " + stone.stem_id)
	ids.sort()
	check(ids == ["bass", "harp", "lead", "perc"], "中殿四座声部碑各一")

func gate_closed(channel: String) -> bool:
	var gates: Array = game.room.by_kind.get("Gate", [])
	return gates.size() == 1 and gates[0].get_meta("fields").channel == channel and gates[0].visible and not game.room.channels.has(channel)

func check_shortcut(channel: String) -> void:
	var gates: Array = game.room.by_kind.get("Gate", [])
	check(gates.size() == 1 and gates[0].get_meta("fields").channel == channel
		and not gates[0].visible and game.room.channels.has(channel)
		and game.saved_unlocked_channels.has(game.current + ":" + channel), "开闸并永久记录 " + channel)

func pull_bass() -> void:
	var anchor = game.room.by_kind.HeavyAnchor[0]
	Input.action_press(&"wr_cling")
	await walk(17.5, 0, 6, 350)
	check(hero.wind_anchored and hero._grip == anchor and anchor.get_meta("fields").channel == "perm_stem_bass", "逆风吸地抵达低音重锚")
	# ANTI_CHEESE: 仅吸住重锚不解锁。
	check(gate_closed("perm_stem_bass"), "吸附时低音闸仍闭合")
	fire_input(Vector2.RIGHT)
	await ticks(46)
	Input.action_release(&"wr_cling")
	check(not anchor.visible, "反冲拔出低音锚")
	check_shortcut("perm_stem_bass")

func bass_detour() -> void:
	await walk(14.5)
	await climb_left_wall()
	await walk(32)
	if not check(game.current == "A4_06" and game.entry == "from_A4_02", "中殿低门进入飓风廊"):
		return
	await pull_bass()
	await walk(2)
	await walk(0, 1)
	if not check(game.current == "A4_02", "顺风回中殿"):
		return
	# 中井只许上行，沿已打通的低音闸回实验室。
	await walk(32)
	check_shortcut("perm_stem_bass")
	Input.action_press(&"wr_cling")
	await walk(24.5, 0, 12, 430)
	Input.action_release(&"wr_cling")
	await drop_valve()
	await drop_valve()
	await drop_valve()
	if not check(game.current == "A4_07", "从低音廊下井回实验室"):
		return
	await walk(0, 0, 48, 400)
	check(game.current == "A4_05", "从实验室回轻栓庭")

func harp_well() -> void:
	await walk(14.55)
	await drop_valve()
	await ticks(70)
	if not check(game.current == "A4_09" and game.entry == "from_A4_05", "穿膜到竖琴长井"):
		return
	await walk(27, 0, 15, 140)
	check(hero.position.x < 26*16 and game.room.by_kind.Gate[0].visible, "东闸未从背面打开")
	await walk(0, 0, 48, 400)
	if not check(game.current == "A4_10", "向西进入倒灌水榭"):
		return
	await walk(27)
	for x in [24.3, 20.6, 16.7, 12.8, 9.8, 13.1, 17.1, 20.5]:
		await walk(x, 1)
	await walk(19.5, 0, 0)
	await walk(15.5, 1)
	await walk(13.5, 1)
	check(hero.is_on_floor() and hero.position.y < 14.1*16, "沿交错骨台跳到上层")
	await walk(7)
	await walk(0)
	if not check(game.current == "A4_11", "穿过水榭上层"):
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
	await ticks(60)
	check_shell(true, false, false)
	await solve_relay()
	await walk(28)
	await walk(32, 1)
	if not check(game.current == "A4_13", "回声抵达开门到切分隙"):
		return
	await solve_rest()
	await walk(32)
	if not check(game.current == "A4_14", "留白换位后进入和弦室"):
		return
	await cross_step()
	await solve_chord()
	await walk(28)
	await walk(32, 1)
	check(game.current == "A4_15" and hero.octopus_unlocked, "三声和弦后抵达珍珠蚌秘窟")

func solve_relay() -> void:
	await walk(10, 0, 8)
	fire_input(Vector2.LEFT)
	await ticks(beat_frames(2))
	var wave = game.room.instruments.waves.get("perm_echo")
	if not check(wave != null and not wave.charged and absf(wave.elapsed_beats - 1.0) < 0.1, "锣声飞行一拍抵达同步窗"):
		return
	fire_input(Vector2.RIGHT)
	await ticks(4)
	# ANTI_CHEESE: 同步成功也要等声波飞完第二拍。
	check(wave.charged and gate_closed("perm_echo"), "充能后仍在飞行")
	await ticks(42)
	check(game.room.instruments.waves.is_empty() and wave.receiver.bloom > 0, "充能声波抵达接收鼓")
	check_shortcut("perm_echo")

func cross_step() -> void:
	await walk(3.4)
	await walk(8, 1)
	check(hero.position.x > 7*16 and hero.is_on_floor(), "翻过两格台阶到骨箱右侧")

func solve_chord() -> void:
	var crate = game.room.by_kind.Crate[0]
	var pedal = game.room.by_kind.Act4ChordNode.filter(func(d): return d.role == "pedal")[0]
	await walk(7.3, 0, 8, 35)
	Input.action_press(&"wr_cling")
	await ticks(5)
	check(hero._grip == crate and crate.position.x < 7*16 and hero.position.x > crate.position.x, "从右侧吸住贴墙骨箱")
	await walk(13.5, 0, 8)
	Input.action_release(&"wr_cling")
	await walk(17.5)
	check(pedal.held and absf(crate.position.x - pedal.position.x) < 8, "人已离开，拉出的骨箱压住踏板")
	# ANTI_CHEESE: 骨箱与竖琴仍缺铜铃。
	check(gate_closed("perm_stem_harp"), "缺少第三声仍闭闸")
	await walk(21.5)
	fire_input(Vector2.UP)
	await ticks(12)
	check(game.room.by_kind.Act4ChordNode.all(func(d): return d.bloom > 0), "踏板、竖琴、铜铃同时共鸣")
	check_shortcut("perm_stem_harp")

func pearl_recital() -> void:
	await walk(26.4)
	fire_input(Vector2.DOWN)
	await ticks(21)
	fire_input(Vector2.DOWN)
	await ticks(8)
	await walk(23, 0, 48, 65)
	var clam = game.room.get_node("PearlClam")
	# ANTI_CHEESE: 抵达蚌壳和看完示范都不能取得奖励。
	await interact()
	await ticks(274)
	if not check(clam.state == clam.State.READY and not game.saved_special_oranges.has("57"), "示范结束等待抛接"):
		return
	for i in 15:
		key(KEY_E, true)
		key(KEY_E, false)
		await ticks(roundi(21600.0 / clam.TEMPO[i]))
		key(KEY_E, true)
		key(KEY_E, false)
		if not check(clam.index == i+1 and game.saved_special_oranges.has("57") == (i == 14), "接完十五颗珍珠才发果"):
			return
		await ticks(56)
	await ticks(145)
	await walk(26.4)
	await walk(12)
	check_shell(true, false, false)

func reflux() -> void:
	# ANTI_CHEESE: 右侧黏液截断吸附，必须走左侧一格管道。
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
	check(game.room.get_node("Act4ArteryFX").heart_core
		and is_equal_approx(game.picture.material.get_shader_parameter("pressure"), 0.24), "反牵室启用心压")
	await walk(23.45)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(10)
	await walk(25.6)
	Input.action_press(&"wr_cling")
	await ticks(6)
	check(hero._grip != null and game.room.by_kind.HeavyAnchor[0].visible, "只吸不拔，重锚仍在")
	await ticks(24)
	check(not game.room.channels.has("perm_reflux"), "光吸住不能开门")
	fire_input(Vector2.RIGHT)
	await ticks(6)
	Input.action_release(&"wr_cling")
	await ticks(45)
	await walk(0)
	if not check(game.current == "A4_09", "从背面沿捷径重回竖琴长井"):
		return
	check(not game.room.by_kind.Gate[0].visible, "拔锚后竖琴长井回流闸常开")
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
	if not check(game.current == "A4_05" and game.entry == "from_A4_09", "直上回轻栓庭"):
		return
	await walk(14.5)
	await climb_left_wall()
	check(game.current == "A4_02", "吸住左侧心肌爬回中殿")

# 只取示范第一声的起点。之后按 60 Hz 输入回放，不逐击读取机关时钟。
func beat_frames(slots: float) -> int:
	var bpm: float = 120.0 if game.current == "A4_20" else 96.0
	return roundi(slots * 1800.0 / bpm)

func listen_for_call(first := 0) -> bool:
	var pulse = game.room.by_kind.Act4Pulse[0]
	var audio = root.get_node("AudioManager")
	if not pulse.boss and not pulse.engaged:
		await interact()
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
		var at := beat_frames(16 + beat - notes[0]) + delay_frames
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
		await ticks(beat_frames(5))
		var before: int = conductor.failures
		button(&"wr_shoot", true)
		button(&"wr_shoot", false)
		await ticks(12)
		check(not conductor.broken and conductor.hits == 0 and conductor.failures == before, "准备小节可试奏，不得分不判错")
		await ticks(beat_frames(13) - beat_frames(5) - 12)
		fire_input(Vector2.UP)
		await ticks(18)
		check(conductor.broken and game.room.by_kind.Gate[0].visible, "抢拍失败，闸门保持关闭")
	for i in lines.size():
		await repeat_line(lines[i])
		if i + 1 < lines.size():
			if not check(conductor.line == i+1 and not conductor.cleared and game.room.by_kind.Gate[0].visible, "单句成功不放行"):
				return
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
	check(gate_closed("perm_stem_perc") and pulse.broken and not pulse.cleared and pulse.miss_kind == "wrong_side" and pulse.timing_left > 0, "原地双音被拒绝，提示正确鼓面")
	# ANTI_CHEESE: 休止拍补射不能凑齐击数。
	await repeat_line([0,2,4])
	check(gate_closed("perm_stem_perc") and pulse.broken and not pulse.cleared, "中途多射被拒绝")
	if not await listen_for_call():
		return
	await ticks(beat_frames(16)-5)
	check(pulse.time < pulse.ANSWER and pulse.time >= pulse.ANSWER - pulse.window() and pulse.cue_beat() == 0, "提前应答时光点已回到左侧")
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
	await ticks(beat_frames(16))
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
	check_shortcut("perm_stem_perc")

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
			and shell.called == called and shell.halo.visible != collected
			and (not collected or not shell.voice.playing), "回声螺与授能、果龛和音画状态一致")
		return
	check(false, "缺少回声螺")

func upper_route() -> void:
	await walk(7.53)
	await turn_onto_ceiling(1.5)
	check_shell(true, false, true)
	await walk(0)
	await walk(23.5)
	check(game.current == "A4_14" and absf(hero.position.y / 16 - 6) < 0.1
		and hero.nearby_orange() != null, "从珍珠蚌秘窟抵达上层红橘龛")
	await walk(0, 0, 36, 360)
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
	await walk(32, 0, 36, 400)
	await walk(10)
	check(game.current == "A4_15" and hero.is_on_floor(), "沿高廊回珍珠蚌秘窟")
	check_shell(false, true, false)

func side_chamber() -> void:
	game.enter("A4_07","from_A4_06")
	await ticks(40)
	await drop_valve()
	await walk(32)
	if not check(game.current == "A4_17" and game.entry == "from_A4_07_vault", "重锚实验室东井进悬铃楼隔舱"):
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
	await ticks(60)
	await walk(4.45)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(14)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	for i in 230:
		if game.current == "A4_11" and hero.position.y < 29*16:
			break
		await physics_frame
	Input.action_release(&"wr_up")
	Input.action_release(&"wr_cling")
	await ticks(36)
	if not check(game.current == "A4_11" and hero.position.y < 29.1*16, "沿回声室西壁转角攀回钟楼"):
		return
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
	check(game.current == "A4_04" and game.entry == "from_A4_10_vault" and game.saved_special_oranges.has("44"), "从水榭西井进入圣龛隔舱取果")
	await drop_valve()
	check(game.current == "A4_10", "原路回到西岸")
	await walk(18.5)
	for i in 3:
		await drop_valve()
	await walk(24.5)
	await walk(27, 1)
	await walk(32,0,50,500)
	check(game.current == "A4_09", "逐层落回竖琴长井")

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
			if origin == "A4_21":
				# 新管廊仅一格高，按住上会吸在接收膜正上方。
				if hero.last_cling == Vector2.UP and absf(hero.position.y / 16 - 13.85) < 0.05:
					stable += 1
			elif hero.is_on_floor() and hero.last_cling == Vector2.ZERO:
				stable += 1
			await physics_frame
		check(stable == 180 and game.current != origin, "穿膜后持续按住吸附和上，180 帧稳定留在接收面")
	Input.action_release(&"wr_up")
	if origin != "A4_08":
		Input.action_release(&"wr_cling")
		await ticks(50)
		check(hero.is_on_floor(), "松开吸附后稳定落地")
	check(climbing > 65, "沿柔肉连续爬升")

func unlock_crown() -> void:
	await walk(8.55)
	jump_input()
	await ticks(16)
	fire_input(Vector2.DOWN)
	await ticks(12)
	Input.action_press(&"wr_cling")
	Input.action_press(&"wr_up")
	await ticks(61)
	Input.action_release(&"wr_up")
	# ANTI_CHEESE: 单独吸附无法拔掉重锚。
	check(hero._grip == game.room.by_kind.HeavyAnchor[0] and gate_closed("perm_crown"), "只吸附无法开门")
	fire_input(Vector2.LEFT)
	await ticks(5)
	Input.action_release(&"wr_cling")
	await ticks(60)
	if not check(not game.room.by_kind.Gate[0].visible, "吸住并反冲打开东侧高门"):
		return
	for x in [16.3, 21.3, 26.3]:
		await walk(x, 1)
		if not check(hero.position.y < 7.1*16, "跳过中殿碑座间隙"):
			return
	await walk(32)
	if not check(game.current == "A4_06" and game.entry == "from_A4_02_high", "高门落在飓风廊上层"):
		return
	await walk(25.5)
	await walk(32, 1)
	check(game.current == "A4_08", "进入冠冕厅")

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
	check(is_equal_approx(game.picture.material.get_shader_parameter("pressure"), 0.42), "司祭厅加强心压")
	await walk(15)
	# ANTI_CHEESE: 起战后退回入口，等高平台上即使完美复奏也无法破冠。
	await walk(7.5)
	await walk(7.5,2)
	check(hero.position.y < 10.1 * 16, "回到入口平台")
	await ticks(310)
	for beat in [0, 3, 6]:
		for i in 520:
			if absf(pulse.time - 5.0 - beat * 0.3125) < 0.012:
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
	await ticks(beat_frames(16)+36)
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
	await ticks(beat_frames(12))
	check(pulse.count_in_silence() and pulse.guide.pitch_scale == 1.25, "静拍收起画面提示，速度保持不变")
	var guide: PackedByteArray = pulse.next_guide.data
	var tail := guide.slice(2*roundi((pulse.PRE_ROLL + pulse.ANSWER)*pulse.MIX_RATE))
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

func tune_organ() -> void:
	var valves: Array = game.room.by_kind.get("Act4OrganValve", []).duplicate()
	valves.sort_custom(func(a,b): return a.fields.valve_index < b.fields.valve_index)
	if not check(valves.size() == 4 and gate_closed("perm_stem_lead"), "四管初始关闸"):
		return
	for i in 4:
		var valve = valves[i]
		# 从右侧吸住底面，再向左转入一格管道。
		await walk(valve.position.x / 16 + 1.0)
		Input.action_press(&"wr_cling")
		Input.action_press(&"wr_up")
		await ticks(4)
		Input.action_press(&"wr_left")
		for frame in 145:
			if valve.opened and (i < 3 or hero.position.y <= 4.95*16):
				break
			await physics_frame
		Input.action_release(&"wr_left")
		Input.action_release(&"wr_up")
		Input.action_release(&"wr_cling")
		if not check(valve.fields.valve_index == i and valve.opened and valve.channel == "perm_stem_lead"
				and valves.filter(func(v): return v.opened).size() == i+1, "依次吸附开阀 %d" % i):
			return
		if i < 3:
			await ticks(55)
			# ANTI_CHEESE: 未开齐四阀时，每次落地仍须闭闸。
			check(gate_closed("perm_stem_lead") and not game.saved_unlocked_channels.has("A4_18:perm_stem_lead"), "缺阀不能激活主旋律")
	await walk(8.5)
	check(game.saved_special_oranges.has("54"), "穿过末管进入上龛取奇异橘子54")
	check_shortcut("perm_stem_lead")
	await walk(6.5)
	await ticks(60)
	check(hero.is_on_floor() and hero.position.y > 13*16, "沿原管落回底廊")

func climb_to_bells() -> void:
	await walk(23.45)
	await climb_left_wall()
	check(game.current == "A4_17" and game.entry == "from_A4_18", "攀东井回悬铃楼")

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
	if not check(game.current == "A4_18", "到达管风琴圣厅"):
		return
	await ticks(65)
	await tune_organ()
	if failures:
		return
	check(game.saved_unlocked_channels.has("perm_symphony_complete"), "四声部合奏完成")
	await walk(0,0,45,400)
	if not check(game.current == "A4_19", "从管风琴圣厅进入绿洲"):
		return
	check_oasis()
	await walk(10.5)
	await interact()
	await walk(0)
	if not check(game.current == "A4_22" and game.entry == "from_A4_19", "扳杆后从绿洲进入动脉捷径"):
		return
	await walk(32)
	if not check(game.current == "A4_19" and not game.room.by_kind.Gate[0].visible, "动脉返回绿洲西门常开"):
		return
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
	if not check(game.current == "A4_18", "从余音井爬回管风琴圣厅"):
		return
	check_shortcut("perm_stem_lead")
	await climb_to_bells()
	if failures:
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
	await walk(30.05, 0, 0)
	await walk(25, 1)
	await walk(0, 0, 48, 350)
	if not check(game.current == "A4_02" and game.entry == "from_A4_06_high", "从高廊回到中殿上层"):
		return
	await walk(25.5)
	await walk(23.45, 2, 0)
	for frame in 55:
		if game.current == "A4_01":
			break
		await physics_frame
	if not check(game.current == "A4_01", "沿入口井返回门廊"):
		return
	check_oasis()
	await walk(18.5, 1)
	await walk(15.5)
	await walk(15.5, 2, 80)
	await walk(15.05, 0, 0)
	await walk(8.5, 1)
	check(absf(hero.position.y/16 - 9) < 0.1 and hero.nearby_orange() != null, "经中间骨台跳回绿洲橘龛")
	await walk(14.5)
	check(hero.position.y > 15*16, "橘龛东侧落回水池")
	await walk(5.5, 0, 36, 500)
	await walk(2, 1)
	await walk(0)
	check(game.current == "A3_13" and game.entry == "from_A4_01" and hero.position.x > 29 * 16, "从门廊直回水母厅东侧")
	await walk(31.5)
	check(game.current == "A4_01" and game.entry == "start", "从水母厅再入门廊")

func check_book() -> void:
	for variant in ["44", "45", "46", "47", "48", "52", "53", "54", "57"]:
		check(game.saved_special_oranges.has(variant), "保留第四幕奇异橘子 " + variant)
	check(is_equal_approx(root.get_node("AudioManager").music.pitch_scale, 1.0), "离开乐师房恢复探索速度")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	key(KEY_J, true)
	key(KEY_J, false)
	await process_frame
	var menu = game.pause_menu
	check(paused and menu.reading and menu.book.songs.size() == 3 and menu.book.songs.all(func(song): return song.done), "破冠后谱页记录全部回奏")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await process_frame
