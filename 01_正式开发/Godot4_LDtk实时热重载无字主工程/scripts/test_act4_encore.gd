## @playthrough_test
extends "res://scripts/test_act4_traces.gd"
## 先完成原谱和余音井，再经谱页重演。只在示范首音取时，之后靠物理帧回奏。
func result_name() -> String:
	return "ACT4_ENCORE"

func route_sections() -> Array[Callable]:
	return [west_arm, east_arm, learn_grip, unlock_crown, crown_prize, face_maestro,
		hidden_duet, traces, flip_records, replay_songs, encore_boss]

func tap_key(code: Key) -> void:
	key(code,true)
	key(code,false)

func open_book() -> void:
	tap_key(KEY_ESCAPE)
	tap_key(KEY_J)
	await process_frame
	check(paused and game.pause_menu.reading, "打开第四幕谱页")

func flip_records() -> void:
	game.enter("A4_22","from_A4_21")
	await ticks(24)
	var album = game.room.get_node("TideRecord")
	await walk(7)
	jump_input()
	await ticks(165)
	jump_input()
	await ticks(50)
	# ANTI_CHEESE: 点播间隔超过一小节不翻面，前一次也不能带到邻盘。
	check(album.gag == -1 and not album.found.has(false), "重新点播无奖励")
	for i in [1,0,2]:
		await walk([7,16,25][i])
		jump_input()
		await ticks(48)
		check(album.gag == -1, "第一跳只换曲")
		jump_input()
		await ticks(18)
		check(album.gag == i and album.found[i], "第二跳回听已取得的曲目")
		await ticks(42)
		check(album.stylus.stream is AudioStreamOggVorbis and not album.stylus.stream.loop, "回听整套重奏一次")
		jump_input()
		await ticks(50)
		check(album.parody and not album.stylus.voices[0].playing, "恶搞尾声不叠放伴奏")
		check(album.stylus.stream == album.jokes[i] and album.theatre.side == i, "三段小剧场与恶搞对应")
		await open_book()
		check(game.pause_menu.book.can_flip, "三枚印记解锁反面")
		tap_key(KEY_ESCAPE)
	await walk(0,0,24,320)
	check(game.current == "A4_21" and not game.room.by_kind.Gate[0].visible, "唱片室返程无阻")

func restart_song(b: bool) -> void:
	await open_book()
	var book = game.pause_menu.book
	check(book.can_replay(), "已通关房间可重演")
	if b != book.remix:
		tap_key(KEY_RIGHT)
	tap_key(KEY_E)
	await ticks(3)
	var pulse = game.room.by_kind.Act4Pulse[0]
	check(not paused and pulse.replaying and pulse.remix == b, "谱页启动重演")
	check(game.room.channels.has(pulse.fields.channel), "重演保留通关记录")

func replay_songs() -> void:
	game.enter("A4_22","from_A4_21")
	await ticks(5)
	check(game.room.get_node("TideRecord").found == [true,true,true], "再次入房保留三枚印记")
	game.enter("A4_09","from_A4_10")
	await ticks(12)
	await walk(16)
	var pulse = game.room.by_kind.Act4Pulse[0]
	await restart_song(false)
	await repeat_line([4])
	await repeat_line([2,4,5])
	check(pulse.cleared and pulse.records[0] == 3, "原谱无失误精准三星")
	await restart_song(false)
	await repeat_line([4],Vector2.UP,5)
	await repeat_line([2,4,5],Vector2.UP,5)
	check(pulse.stars == 2 and pulse.records[0] == 3, "晚五帧两星不覆盖最高成绩")
	await restart_song(true)
	if not await listen_for_call(1):
		return
	await ticks(beat_frames(11))
	fire_input(Vector2.UP)
	await ticks(4)
	check(pulse.broken, "原谱答案不能通过反面")
	await open_book()
	tap_key(KEY_R)
	await ticks(6)
	check(pulse.cleared and not pulse.replaying and not game.room.by_kind.Gate[0].visible, "退出重演不关门")
	await restart_song(true)
	await repeat_line([1,3,6])
	await repeat_line([1,2,3,5,6])
	check(pulse.cleared and pulse.records == [3,3], "正反面独立计星")
	game.enter("A4_12","from_A4_13")
	await ticks(12)
	await walk(16)
	await restart_song(true)
	for line in [[1,3,4,6],[1,2,3,4,6],[0,1,2,3,4,6,7]]:
		await repeat_line(line)
	check(game.room.by_kind.Act4Pulse[0].stars == 3, "低音室七连切分")
	await walk(32)
	if not check(game.current == "A4_13","进入切分隙"):
		return
	await walk(14.4)
	await restart_song(true)
	await trade([1,4,7], &"wr_right")
	await trade([0,2,5,7], &"wr_left")
	check(game.room.by_kind.Act4Pulse[0].stars == 3, "连续折返切分")
	await walk(32)
	if not check(game.current == "A4_14","进入三心祭室"):
		return
	await walk(14)
	await restart_song(true)
	for line in [[0,1,4,6],[1,2,3,5,7],[0,1,2,4,5,6,7]]:
		await repeat_line(line)
	check(game.room.by_kind.Act4Pulse[0].stars == 3, "体心反面静音仍要补上")

func trade(notes: Array, direction: StringName) -> void:
	if not await listen_for_call(notes[0]):
		return
	if direction == &"wr_left":
		Input.action_press(&"wr_right")
		await ticks(28)
		Input.action_release(&"wr_right")
		await ticks(beat_frames(8)-28)
	else:
		await ticks(beat_frames(8))
	for i in notes.size():
		fire_input(Vector2.UP)
		if i+1 < notes.size():
			var frames := beat_frames(notes[i+1]-notes[i])
			Input.action_press(direction)
			await ticks(28)
			Input.action_release(direction)
			await ticks(frames-28)
			direction = &"wr_left" if direction == &"wr_right" else &"wr_right"
	await ticks(5)

func encore_boss() -> void:
	game.enter("A4_20","from_A4_19")
	await ticks(18)
	await drop_valve()
	await drop_valve()
	await walk(15)
	var pulse = game.room.by_kind.Act4Pulse[0]
	await restart_song(true)
	var hp: int = hero.half_hearts
	if not await listen_for_call(1):
		return
	await ticks(beat_frames(7))
	fire_input(Vector2.UP)
	await ticks(116)
	check(hero.half_hearts == hp and pulse.failures > 0, "重演错拍不伤身")
	await repeat_line([1,2,5,7])
	await repeat_line([0,1,2,4,5,7])
	if not check(pulse.stage == 1, "反面左壁"):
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
	await repeat_line([0,3,4,6],Vector2.LEFT)
	await repeat_line([0,2,3,4,6,7],Vector2.LEFT)
	if not check(pulse.stage == 2, "反面穹顶"):
		return
	Input.action_press(&"wr_up")
	for i in 110:
		if hero.last_cling == Vector2.UP:
			break
		await physics_frame
	Input.action_release(&"wr_up")
	await walk(19.4,0,5,110)
	for line in [[1,2,4,7],[0,1,2,4,6,7],[0,1,2,3,4,6,7],[5]]:
		await repeat_line(line,Vector2.ZERO)
	Input.action_release(&"wr_cling")
	await ticks(150)
	check(pulse.cleared and pulse.stars == 1 and not game.room.by_kind.Gate[0].visible, "错拍重试后保留一星与捷径")
	await open_book()
	check(game.pause_menu.book.songs[0].grades == [3,3], "离房后保留正反面成绩")
	tap_key(KEY_ESCAPE)
