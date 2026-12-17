extends Node2D
## 星梦珊瑚庭三合一河豚彩蛋（粉腮红河豚 + 收身吐星噗 + 长脸珊瑚树吹风掉海果战 + 胜利小舞 + 骑传送五角海星冲高台）。

enum Phase { IDLE, BATTLE, VICTORY }

const TREE_SHEET := preload("res://assets/environment/props/dream_coral_tree_sheet.png")
const ITEM_SHEET := preload("res://assets/environment/props/dream_tide_items.png")
enum TreeFrame { AWAKE, BLINK, PUFF, DIZZY }
enum Item { WARP_STAR, TOMATO, BERRY, RETURNED, PUFF, SHELL }
const TREE_X := 54.0
const TREE_NOSE := Vector2(46.0, 41.0)
const TOMATO_POS := Vector2(-74.0, 60.0)
const STAR_HOME := Vector2(-16.0, 46.0)
const RAINBOW := [
	Color("#ff6b9d"), Color("#ffa364"), Color("#ffe66d"),
	Color("#7bf1a8"), Color("#6ee7ff"), Color("#b993ff"),
]

static var _sfx_puff: AudioStreamWAV = null
static var _sfx_bonk: AudioStreamWAV = null
static var _sfx_fanfare: AudioStreamWAV = null
static var _sfx_warp: AudioStreamWAV = null

var flight_target := Vector2(-12.0, -138.0)
var phase := Phase.IDLE
var pink_blush_active := false
var tomato_taken := false
var tree_hits := 0
var tree_hurt_t := 0.0
var tree_blow_t := 0.9
var victory_dance_t := 0.0
var star_ready := false
var star_respawn_t := 0.0
var riding_star := false
var ride_t := 0.0
var ride_start := Vector2.ZERO
var star_puff_count := 0

var _time := 0.0
var _was_inflated := false
var _last_hero: CharacterBody2D = null
var _puffs: Array[Dictionary] = []
var _gusts: Array[Dictionary] = []
var _fruits: Array[Dictionary] = []
var _trails: Array[Dictionary] = []
var _voice := AudioStreamPlayer.new()
var _jingle := AudioStreamPlayer.new()

func configure(extra_dx: float, extra_dy: float) -> void:
	if not is_zero_approx(extra_dx) or not is_zero_approx(extra_dy):
		flight_target = STAR_HOME + Vector2(extra_dx, extra_dy)

func _ready() -> void:
	z_index = 2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_priority = 1
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat
	if _sfx_puff == null:
		_sfx_puff = _make_tone([740.0, 1108.7, 1480.0], 0.045, 15000.0)
		_sfx_bonk = _make_tone([320.0, 220.0, 520.0], 0.055, 16500.0)
		_sfx_warp = _make_tone([523.25, 659.25, 783.99, 1046.5, 1318.5, 1568.0], 0.055, 15500.0)
		_sfx_fanfare = _make_tone([523.25, 659.25, 783.99, 1046.5, 0.0, 880.0, 1046.5, 1318.5], 0.105, 16500.0)
	_voice.bus = &"Feedback"
	_voice.volume_db = -7.5
	add_child(_voice)
	_jingle.bus = &"Feedback"
	_jingle.volume_db = -7.0
	add_child(_jingle)

func _exit_tree() -> void:
	_restore_hero_tint()

func _restore_hero_tint() -> void:
	if is_instance_valid(_last_hero):
		var sp := _last_hero.get("body_sprite") as CanvasItem
		if sp != null:
			sp.self_modulate = Color.WHITE

func _play_sfx(stream: AudioStreamWAV, channel_jingle := false) -> void:
	var p := _jingle if channel_jingle else _voice
	p.stream = stream
	p.play()

func _physics_process(dt: float) -> void:
	_time += dt
	tree_hurt_t = maxf(0.0, tree_hurt_t - dt)
	victory_dance_t = maxf(0.0, victory_dance_t - dt)
	if star_respawn_t > 0.0:
		star_respawn_t = maxf(0.0, star_respawn_t - dt)
	var room := get_parent()
	var hero: CharacterBody2D = room.get("player") as CharacterBody2D if room != null else null
	if not is_instance_valid(hero):
		queue_redraw()
		return
	_last_hero = hero
	var rect_val: Rect2 = hero.call("body_rect") if hero.has_method("body_rect") else Rect2(hero.global_position - Vector2(8, 24), Vector2(16, 24))
	var center: Vector2 = rect_val.get_center()
	var hpos: Vector2 = to_local(center)
	var is_inflated: bool = bool(hero.get("inflated"))
	var cur_hp: int = int(hero.get("half_hearts"))
	var max_hp: int = int(hero.get("health_limit"))

	# 1. 触碰星纹梦境海番茄（或在庭院内首次变身胖河豚）唤醒樱花粉腮红河豚形态
	if not tomato_taken and hpos.distance_to(TOMATO_POS) <= 20.0:
		tomato_taken = true
		pink_blush_active = true
		if cur_hp > 0 and cur_hp < max_hp:
			hero.call("_change_health", mini(max_hp, cur_hp + 2), "dream_tomato")
		_play_sfx(_sfx_puff)
	if not pink_blush_active and is_inflated and absf(hpos.x) < 118.0 and absf(hpos.y) < 92.0:
		pink_blush_active = true
	if phase == Phase.IDLE and (pink_blush_active or absf(hpos.x) < 108.0) and hpos.y > -40.0:
		phase = Phase.BATTLE
		tree_blow_t = 0.30

	var sp := hero.get("body_sprite") as AnimatedSprite2D
	if sp != null:
		sp.self_modulate = Color(1.12, 0.74, 0.90, 1.0) if (pink_blush_active and is_inflated) else Color.WHITE

	# 2. 胖河豚收身放气瞬间 -> 「噗！」地吐出八位机五角星气噗
	if _was_inflated and not is_inflated and pink_blush_active and not riding_star:
		var dir_x: float = -1.0 if (sp != null and sp.flip_h) else 1.0
		var spawn_p: Vector2 = hpos + Vector2(dir_x * 14.0, -4.0)
		var puff_vel := Vector2(dir_x * 176.0, 0.0)
		if phase == Phase.BATTLE and hpos.x < TREE_X:
			dir_x = 1.0
			spawn_p = hpos + Vector2(14.0, -4.0)
			var aim_pt: Vector2 = TREE_NOSE
			for fr in _fruits:
				if not bool(fr.returned):
					aim_pt = fr.pos as Vector2
					break
			puff_vel = (aim_pt - spawn_p).normalized() * 182.0
		_puffs.append({
			"pos": spawn_p,
			"vel": puff_vel,
			"life": 1.15,
		})
		star_puff_count += 1
		_play_sfx(_sfx_puff)
	_was_inflated = is_inflated

	_step_battle(dt, hero, hpos)
	_step_warp_star(dt, hero, hpos)
	queue_redraw()

func _step_battle(dt: float, hero: CharacterBody2D, hpos: Vector2) -> void:
	if phase == Phase.BATTLE:
		tree_blow_t -= dt
		if tree_blow_t <= 0.0:
			tree_blow_t = 1.35
			# 长脸珊瑚古树鼓腮吹出两枚温柔气圈 + 震落一枚圆海果
			_gusts.append({"pos": TREE_NOSE + Vector2(-9, 10), "vx": -92.0, "life": 1.65})
			_gusts.append({"pos": TREE_NOSE + Vector2(-19, 17), "vx": -84.0, "life": 1.65})
			if _fruits.size() < 2:
				_fruits.append({
					"pos": Vector2(12.0 + (tree_hits % 2) * 14.0, 13.0),
					"vel": Vector2(0.0, 38.0),
					"returned": false,
					"life": 4.2,
				})

	var hero_inflated: bool = bool(hero.get("inflated"))
	for gi in range(_gusts.size() - 1, -1, -1):
		var g: Dictionary = _gusts[gi]
		var glife: float = float(g.life) - dt
		g.life = glife
		var gpos: Vector2 = (g.pos as Vector2) + Vector2(float(g.vx) * dt, 0.0)
		g.pos = gpos
		if glife <= 0.0 or gpos.x < -118.0:
			_gusts.remove_at(gi)
			continue
		if not riding_star and hpos.distance_to(gpos) <= (22.0 if hero_inflated else 14.0):
			# 趣味轻推气圈：零扣血，仅把胖河豚轻轻往左吹退一点
			hero.move_and_collide(Vector2(-68.0 * dt, 0.0))

	for fi in range(_fruits.size() - 1, -1, -1):
		var fr: Dictionary = _fruits[fi]
		var flife: float = float(fr.life) - dt
		fr.life = flife
		if flife <= 0.0:
			_fruits.remove_at(fi)
			continue
		if bool(fr.returned):
			var to_nose: Vector2 = TREE_NOSE - (fr.pos as Vector2)
			if to_nose.length() <= 12.0:
				_fruits.remove_at(fi)
				_register_tree_bonk()
				continue
			fr.pos = (fr.pos as Vector2) + to_nose.normalized() * 240.0 * dt
		else:
			var vel := fr.vel as Vector2
			vel.y = minf(120.0, vel.y + 150.0 * dt)
			var np: Vector2 = (fr.pos as Vector2) + vel * dt
			if np.y >= 73.0:
				np.y = 73.0
				vel.y = -62.0
			fr.vel = vel
			fr.pos = np

	for pi in range(_puffs.size() - 1, -1, -1):
		var pf: Dictionary = _puffs[pi]
		var plife: float = float(pf.life) - dt
		pf.life = plife
		var ppos: Vector2 = (pf.pos as Vector2) + (pf.vel as Vector2) * dt
		pf.pos = ppos
		if plife <= 0.0:
			_puffs.remove_at(pi)
			continue
		var consumed := false
		for fr in _fruits:
			if not bool(fr.returned) and ppos.distance_to(fr.pos as Vector2) <= 22.0:
				fr.returned = true
				fr.life = 1.6
				consumed = true
				_spawn_rainbow_burst(fr.pos as Vector2, 8)
				break
		if not consumed and phase == Phase.BATTLE and ppos.distance_to(TREE_NOSE) <= 24.0:
			consumed = true
			_register_tree_bonk()
		if consumed:
			_puffs.remove_at(pi)

func _register_tree_bonk() -> void:
	if phase != Phase.BATTLE:
		return
	tree_hits += 1
	tree_hurt_t = 0.55
	_spawn_rainbow_burst(TREE_NOSE, 12)
	if tree_hits >= 3:
		phase = Phase.VICTORY
		victory_dance_t = 2.4
		star_ready = true
		_gusts.clear()
		_fruits.clear()
		_play_sfx(_sfx_fanfare, true)
	else:
		_play_sfx(_sfx_bonk)

func _step_warp_star(dt: float, hero: CharacterBody2D, hpos: Vector2) -> void:
	var hero_inflated: bool = bool(hero.get("inflated"))
	for ti in range(_trails.size() - 1, -1, -1):
		var tr: Dictionary = _trails[ti]
		var tlife: float = float(tr.life) - dt
		tr.life = tlife
		if tlife <= 0.0:
			_trails.remove_at(ti)
		else:
			tr.pos = (tr.pos as Vector2) + (tr.vel as Vector2) * dt

	if not star_ready:
		return
	if not riding_star:
		if star_respawn_t <= 0.0 and hero_inflated and hpos.distance_to(STAR_HOME) <= 28.0:
			riding_star = true
			ride_t = 0.0
			ride_start = hpos
			_play_sfx(_sfx_warp)
			_spawn_rainbow_burst(STAR_HOME, 14)
		return

	ride_t = minf(1.0, ride_t + dt / 1.02)
	var ease_u: float = ride_t * ride_t * (3.0 - 2.0 * ride_t)
	var arc_x: float = sin(ride_t * PI) * -18.0
	var desired_local: Vector2 = ride_start.lerp(flight_target, ease_u) + Vector2(arc_x, 0.0)
	var rect_val: Rect2 = hero.call("body_rect") if hero.has_method("body_rect") else Rect2(hero.global_position - Vector2(12, 24), Vector2(24, 24))
	var cur_center: Vector2 = rect_val.get_center()
	var step_world: Vector2 = to_global(desired_local) - cur_center
	hero.velocity = Vector2.ZERO
	hero.move_and_collide(step_world)
	_trails.append({
		"pos": desired_local + Vector2(0, 10),
		"vel": Vector2(sin(_time * 14.0) * 14.0, 22.0),
		"col": RAINBOW[int(floor(_time * 24.0)) % RAINBOW.size()],
		"life": 0.45,
	})
	if ride_t >= 1.0:
		riding_star = false
		star_respawn_t = 1.6
		hero.velocity = Vector2(0.0, 12.0)
		_spawn_rainbow_burst(flight_target, 16)

func _spawn_rainbow_burst(at: Vector2, count: int) -> void:
	for k in count:
		var a := TAU * float(k) / float(count)
		_trails.append({
			"pos": at,
			"vel": Vector2(cos(a), sin(a)) * (26.0 + (k % 3) * 10.0),
			"col": RAINBOW[k % RAINBOW.size()],
			"life": 0.52,
		})

func _draw() -> void:
	_draw_coral_tree()
	_draw_item(Item.SHELL, TOMATO_POS + Vector2(0, 8))
	if not tomato_taken:
		_draw_item(Item.TOMATO, TOMATO_POS + Vector2(0, sin(_time * 3.4) * 2))

	for g in _gusts:
		var gp := (g.pos as Vector2).round()
		var radius := 5 + roundi((1.65 - float(g.life)) * 3.0)
		for k in 22:
			var angle := TAU * k / 22.0
			var offset := Vector2(cos(angle) * radius * 0.46, sin(angle) * radius).round()
			draw_rect(Rect2(gp + offset, Vector2.ONE), Color(0.69, 0.96, 1.0, 0.78 if k > 6 and k < 17 else 0.4))

	for fr in _fruits:
		_draw_item(Item.RETURNED if fr.returned else Item.BERRY, fr.pos)
	for pf in _puffs:
		_draw_item(Item.PUFF, pf.pos)

	for tr in _trails:
		var tp := (tr.pos as Vector2).round()
		var tc := tr.col as Color
		tc.a = clampf(float(tr.life) / 0.52, 0.0, 1.0) * 0.92
		draw_rect(Rect2(tp.x - 1, tp.y - 1, 3, 3), tc)

	if is_instance_valid(_last_hero):
		var h_rect: Rect2 = _last_hero.call("body_rect") if _last_hero.has_method("body_rect") else Rect2(_last_hero.global_position - Vector2(12, 24), Vector2(24, 24))
		var hp: Vector2 = to_local(h_rect.get_center()).round()
		var h_inf: bool = bool(_last_hero.get("inflated"))
		if pink_blush_active and h_inf:
			# 胖河豚双颊红扑扑像素腮红 + 樱花粉微晕
			draw_rect(Rect2(hp.x - 15, hp.y + 1, 4, 2), Color(1.0, 0.42, 0.65, 0.88))
			draw_rect(Rect2(hp.x + 11, hp.y + 1, 4, 2), Color(1.0, 0.42, 0.65, 0.88))
			var spk := Vector2(hp.x + roundi(cos(_time * 4.2) * 18.0), hp.y - 14 + roundi(sin(_time * 5.0) * 4.0))
			draw_rect(Rect2(spk, Vector2(2, 2)), Color("#ffd9ec"))
		if victory_dance_t > 0.0:
			for k in 3:
				var da: float = _time * 6.2 + k * TAU / 3.0
				var dp: Vector2 = hp + Vector2(roundi(cos(da) * 22.0), roundi(sin(da * 2.0) * 8.0 - 16.0))
				_draw_item(Item.PUFF, dp, RAINBOW[k * 2])
		if star_ready and (riding_star or star_respawn_t <= 0.0):
			var spos: Vector2 = (hp + Vector2(0, 14)) if riding_star else (STAR_HOME + Vector2(0.0, sin(_time * 3.2) * 3.5)).round()
			_draw_item(Item.WARP_STAR, spos)

func _draw_item(slot: Item, center: Vector2, tint := Color.WHITE) -> void:
	draw_texture_rect_region(ITEM_SHEET, Rect2(center.round() - Vector2(12, 12), Vector2(24, 24)),
			Rect2(slot * 24, 0, 24, 24), tint)

func _draw_coral_tree() -> void:
	var frame := TreeFrame.AWAKE
	if phase == Phase.VICTORY or tree_hurt_t > 0.0:
		frame = TreeFrame.DIZZY
	elif phase == Phase.BATTLE and (tree_blow_t < 0.35 or tree_blow_t > 1.22):
		frame = TreeFrame.PUFF
	elif fmod(_time, 3.25) > 3.10:
		frame = TreeFrame.BLINK
	# 14×10 格定位框，根脚始终贴住下沿，受击只水平摇动。
	var shake := roundi(sin(_time * 48.0) * 2.0) if tree_hurt_t > 0.0 else 0
	draw_texture_rect_region(TREE_SHEET, Rect2(TREE_X - 48 + shake, -32, 96, 112),
			Rect2(frame * 96, 0, 96, 112))

static func _make_tone(notes: Array, step_s: float, amp: float) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 22050
	var seg := roundi(clip.mix_rate * step_s)
	var pcm := PackedByteArray()
	pcm.resize(notes.size() * seg * 2)
	for n in notes.size():
		var f := float(notes[n])
		if f <= 0.0:
			continue
		for i in seg:
			var t := float(i) / clip.mix_rate
			var env := smoothstep(0.0, 0.003, t) * (1.0 - smoothstep(step_s * 0.65, step_s, t))
			var sq := 0.55 * signf(sin(TAU * f * t)) + 0.45 * sin(TAU * f * t)
			pcm.encode_s16((n * seg + i) * 2, clampi(roundi(sq * env * amp), -32000, 32000))
	clip.data = pcm
	return clip
