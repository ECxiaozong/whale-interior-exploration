## @playthrough_test
extends "res://scripts/test_act3_tanks.gd"

const Link := preload("res://scripts/switch_link_fx.gd")
const Weight := preload("res://scripts/weight_link_fx.gd")
var effects: Array[String] = []
var draws := 0

func control(channel: String) -> Link.ControlTrace:
	for child in game.room.get_children():
		if child is Link.ControlTrace and child.source.channel == channel:
			return child
	return null

func count_arcs() -> int:
	var count := 0
	for child in game.room.get_children():
		if child is WindJelly.ContactArc:
			count += 1
	return count

func feedback_case() -> void:
	var wire := control("a315_a_touch")
	var other := control("a315_b_touch")
	var blade := control("a315_a")
	if not check(wire != null and other != null and blade != null, "双闸和拨杆都有独立线路"):
		return
	var trace := wire.trace
	check(wire.gate == exit_door and trace.tone == Color(wire.source.get_meta("fields").signal_color),
		"按 required_channels 连接琥珀触点与出口")
	check(wire.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED and wire.is_visible_in_tree()
		and trace.core(0, 0).get_luminance() - Link.INK.get_luminance() > 0.45, "深色包边和常亮槽芯")
	check(trace.duration() > maxf(Link.MAX_TRAVEL, Weight.TRAVEL) * 2, "余波明显长于开门时钟")
	# ANTI_CHEESE: 未送风时不得发声、放电或错误点亮相邻闸门。
	await ticks(45)
	check(count_arcs() == 0 and not effects.has("jelly_contact_zap") and not trace.powered, "空闲不触发")
	await walk(20.5, 0, 5)
	await interact()
	check(blade.trace.age >= 0 and blade.onset > 0, "拨杆启动挡板时高亮")
	if not await wait_for(func(): return touched("a"), "水母实际触碰琥珀开关", 1050):
		return
	await ticks(3)
	var zap: AudioStreamWAV = root.get_node("AudioManager").streams.get("jelly_contact_zap")
	check(zap != null and zap.get_length() > 0.1 and zap.get_length() < 0.25
		and zap.data.decode_s16(240) != 0, "短电声波形已合成")
	check(count_arcs() == 1 and effects.count("jelly_contact_zap") == 1, "触碰沿仅放电一次")
	check(trace.powered and trace.age >= 0 and trace.age < trace.duration() and wire.onset > 0
		and not wire.gate.visible and effects.has("gate_open"), "出口随接触打开，余波仍在路上")
	check(not other.trace.powered and other.trace.age < 0 and other.gate.visible, "未触碰侧无脉冲")
	wire.draw.connect(func(): draws += 1)
	await ticks(150)
	check(effects.count("jelly_contact_zap") == 1 and count_arcs() == 0, "锁存后不重复放电")
	check(trace.age < 0 and trace.powered and draws > 1 and wire.is_visible_in_tree()
		and trace.core(0, 0) != trace.core(0, 0.5), "收门后仍持续重绘流光")
	if not await start_case("A3_06", "A3_07"):
		return
	var lift := control("hs_b")
	if not check(lift != null and lift.gate == gate("hs_b"), "触点直接连接同频道升降台"):
		return
	effects.clear()
	if not await wait_for(func(): return lift.onset > 0, "水母触顶后升降台启动", 420):
		return
	check(lift.trace.powered and lift.gate.progress > 0 and lift.trace.tone == lift.gate.accent()
		and effects.count("jelly_contact_zap") == 1 and effects.count("switch_latch") == 1, "台阶同色闪光并发出一次启动声")
	await ticks(10)
	check(effects.count("jelly_contact_zap") == 1 and effects.count("switch_latch") == 1, "持续接触不刷声")

func pressure_case() -> void:
	game.enter("A1_05", "from_west")
	await ticks(35)
	var target: StaticBody2D = game.room.by_kind.Gate[0]
	var wiring = target.get_meta("plate_wiring")
	var trace: Link.Trace = wiring.traces[0]
	var tray: Weight = wiring.plates[0].get_node("WeightLink")
	var idle := trace.core(24, 0.0)
	check(target.visible and not trace.powered and idle.get_luminance() > 0.5, "承盘空闲仍显示亮青槽芯")
	await walk(4.8, 0, 4)
	await walk(8.0, 1, 12)
	await interact()
	if not await wait_for(func(): return not target.visible, "拨杆落箱压下承盘", 120):
		return
	check(tray.elapsed == Weight.TRAVEL and trace.age >= 0 and trace.age < trace.duration(), "箱子开门后余波继续传导")
	await ticks(150)
	check(tray.wire_strength() == 0 and trace.powered and trace.core(24, 0.0) != idle
		and wiring.is_visible_in_tree(), "瞬时信号消退后锁存支路仍明亮")
	check(not control("a1_05_weight").trace.powered, "压板开门不点亮旁路拉杆")

func run() -> void:
	root.get_node("AudioManager").effect_played.connect(func(id): effects.append(id))
	if await setup_case():
		await feedback_case()
		await pressure_case()
	tank_clock(1)
	await finish_act3("CIRCUIT_AND_JELLY_FEEDBACK")
