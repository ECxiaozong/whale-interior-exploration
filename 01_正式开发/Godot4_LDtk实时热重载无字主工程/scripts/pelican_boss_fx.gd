extends Node2D
## 《动物井》式巨型白鹈鹕首领（三层叠加）：
## ① 部件层（pelican_rig.gd）：水线裁切的半浸水羽身、无缝渐细 S 形羽颈、铰链巨喙喉囊、独立瞳孔/眼睑；
## ② 姿态层：姿态到姿态（pose-to-pose）关键帧 + 明确缓动 + 长静止，不用全程指数插值漂移；
## ③ 演出层：顿帧(hitstop)、推镜、震屏、局部闪光、水花/羽毛/落尘粒子、水面扰动与倒影。
## 节拍：长静止 → 蓄力盘颈(挤压) → 0.12s 鱼叉出击(拉伸+残影) → 命中顿帧 → 仰头滚喉吞咽 → 甩头回味。

signal badge_collected(badge_id: String)

const Art := preload("res://scripts/pelican_boss_art.gd")
const Rig := preload("res://scripts/pelican_rig.gd")
const Atmos := preload("res://scripts/atmosphere_fx.gd")
const BODY_TEX_PATH := "res://assets/npc/pelican_boss/pelican_body_part.png"
var _pixel_fx := preload("res://scripts/pixel_fx.gd")

var arena := Rect2()
var pool_rect := Rect2()
var water_y := 192.0
var channel := "pelican_badge"
var fish_needed := 3
var fed_count := 0
var _school_side := 0
## dormant / intro / idle / telegraph / lunge / recoil / swallow / retract / satisfied
var state := "dormant"
var state_t := 0.0      # 本拍已经过的时间
var cooldown := 1.6
var lunge_target := Vector2.ZERO
var player: Node2D
var room_root: Node2D
var badge_active := false
var badge_taken := false
var badge_pos := Vector2.ZERO
var fishes: Array[Dictionary] = []
var urchins: Array[Dictionary] = []

var rig: Node2D
var _anchor := Vector2.ZERO
var _cur_head_joint := Vector2.ZERO
var _cur_head_rot := 0.0
var _cur_body_shift := Vector2.ZERO
var _from_head := Vector2.ZERO   # 本拍起点姿态（关键帧插值用）
var _from_rot := 0.0
var _strike_head := Vector2.ZERO
var _strike_rot := 0.0
var _gaze_off := Vector2.ZERO    # 静止时的眼动/头动（离散跳格）
var _gaze_timer := 0.0
var _gesture_timer := 5.5
var _gesture := ""
var _blink := 0.0
var _blink_timer := 3.0
var _hitstop_t := 0.0
var _bob_t := 0.0
var _pool_synced := false
var _badge_arc_t := 0.0
var _badge_arc_from := Vector2.ZERO
var _badge_spat := false
var _player_grabbed := false
var _lunge_for_player := false

var _fish_frames: Array[ImageTexture] = []
var _urchin_calm: Array[ImageTexture] = []
var _urchin_primed: Array[ImageTexture] = []
var _feather_tex: Array[ImageTexture] = []
var _drop_small: ImageTexture
var _drop_big: ImageTexture
var _badge_tex: ImageTexture
var _aura_light: PointLight2D
var _flash_light: PointLight2D
var _badge_light: PointLight2D
var _particles: Array[Dictionary] = []

func configure(center: Vector2, sz: Vector2, f: Dictionary, p: Node2D, r: Node2D, already_won := false) -> void:
	arena = Rect2(center - sz * 0.5, sz)
	channel = str(f.get("channel", "pelican_badge"))
	fish_needed = maxi(1, int(f.get("fish_needed", 3)))
	player = p
	room_root = r
	badge_taken = already_won
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for fr in 4:
		_fish_frames.append(Art.fish_tex(fr))
	for fr in 2:
		_urchin_calm.append(Art.urchin_tex(false, fr))
		_urchin_primed.append(Art.urchin_tex(true, fr))
		_feather_tex.append(Art.feather_particle_tex(fr))
	_drop_small = Art.splash_drop_tex(false)
	_drop_big = Art.splash_drop_tex(true)
	_badge_tex = Art.badge_tex()
	rig = Rig.new()
	var body: Texture2D = load(BODY_TEX_PATH) if ResourceLoader.exists(BODY_TEX_PATH) else Art.body_tex()
	rig.body_origin = Vector2(-roundf(body.get_width() * 0.5), -body.get_height() + 4.0)
	# 颈根落在身体右前方的胸肩隆起处（羽颈圆盘会盖住接口）
	rig.neck_base_local = Vector2(roundf(body.get_width() * 0.34), -float(body.get_height()) + 12.0)
	rig.setup(body, Color(0.96, 0.99, 1.0))
	add_child(rig)
	_detect_pool_bounds(f)
	_aura_light = _make_light(Color("#cfe8f4"), 2.4, 0.26, _anchor + Vector2(0, -60))
	_flash_light = _make_light(Color("#e8fbff"), 2.2, 0.0, _anchor + Vector2(80, -10))
	_badge_light = _make_light(Color("#ffe278"), 1.35, 0.0, _default_badge_pos())
	_spawn_pond_life()
	# 让鱼群与棘刺在暗水里可读，保留鸟身随场景受光。
	var pigment := CanvasItemMaterial.new()
	pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = pigment
	if already_won:
		set_already_won()
	else:
		_set_pose(_pose("sleep"))
	if is_instance_valid(player) and player.has_signal("shot_impact"):
		player.shot_impact.connect(_on_player_shot)

func _detect_pool_bounds(f: Dictionary) -> void:
	var best := Rect2()
	if is_instance_valid(room_root) and room_root.get("grid") != null and room_root.grid.get("water_pools") != null:
		for entry in room_root.grid.water_pools:
			if int(entry.get("kind", 1)) != 1:
				continue
			var clipped := (entry.get("rect", Rect2()) as Rect2).intersection(arena)
			if clipped.get_area() > best.get_area():
				best = clipped
				_pool_synced = true
	if best.get_area() > 64.0:
		pool_rect = best
	else:
		var wy := float(f.get("water_y", arena.end.y - 96.0))
		pool_rect = Rect2(arena.position.x + 128.0, wy, maxf(160.0, arena.size.x - 224.0), 64.0)
	water_y = pool_rect.position.y
	# 巨鸟盘踞在左岸石台上：尾背压实石台，仅胸缘略探入池边，把整座水池完全留给玩家与鱼群
	var half_w := float(rig.body_tex.get_width()) * 0.5 if rig != null else 60.0
	_anchor = Vector2(roundf(pool_rect.position.x - half_w + 16.0), water_y + 1.0)
	if rig != null:
		rig.anchor = _anchor
		rig.water_y = water_y

func _exit_tree() -> void:
	_release_grabbed_player()

func _release_grabbed_player() -> void:
	if _player_grabbed and is_instance_valid(player):
		player.visible = true
		player.set_physics_process(true)
	_player_grabbed = false

func _sfx(id: String, trim_db := 4.0) -> void:
	if is_instance_valid(player):
		player.sound(id, trim_db)

func _default_badge_pos() -> Vector2:
	# 优先选池面最靠东的单向台，和东岸的紫烛、门闩错开。
	var best := Vector2(-INF, 0)
	var grid = room_root.get("grid") if is_instance_valid(room_root) else null
	for ledge: Rect2 in grid.solids if grid != null else []:
		var x := ledge.get_center().x
		if ledge.size.y > 4.0 or x <= best.x or x <= pool_rect.position.x or x >= pool_rect.end.x:
			continue
		if ledge.position.y > arena.position.y + 20.0 and ledge.position.y < water_y:
			best = Vector2(x, ledge.position.y - 10.0)
	if best.is_finite():
		return best
	return Vector2(minf(arena.end.x - 68.0, pool_rect.end.x + 18.0), water_y - 10.0)

func _make_light(col: Color, sc: float, en: float, pos: Vector2) -> PointLight2D:
	var lt := PointLight2D.new()
	lt.texture = Atmos.light_texture()
	lt.texture_scale = sc
	lt.color = col
	lt.energy = en
	lt.position = pos
	add_child(lt)
	return lt

func _main_director() -> Node:
	if not is_instance_valid(room_root) or room_root.get_parent() == null or room_root.get_parent().get_parent() == null:
		return null
	return room_root.get_parent().get_parent().get_parent()

func _disturb_water(pt: Vector2, amp := 3.4, rad := 28.0, glow := 1.0) -> void:
	if is_instance_valid(room_root) and room_root.get("water_fx") != null and room_root.water_fx.has_method("disturb_at"):
		room_root.water_fx.disturb_at(pt, amp, rad, glow)

# ---------------- 演出层：粒子 ----------------
## kind: 0 小水珠 / 1 大水珠 / 2,3 飘羽 / 4 洞顶落尘
func _burst_particles(origin: Vector2, drops: int, feathers: int, spread_vx := 96.0, vy_base := -145.0) -> void:
	for i in drops:
		var ang := lerpf(-1.18, 1.18, float(i) / maxf(1.0, float(drops - 1))) + randf_range(-0.14, 0.14)
		var spd := randf_range(0.65, 1.15)
		_particles.append({"kind": 1 if i % 3 == 0 else 0,
			"pos": origin + Vector2(randf_range(-6, 6), randf_range(-3, 2)),
			"vel": Vector2(sin(ang) * spread_vx * spd, vy_base * cos(ang * 0.55) * spd),
			"life": randf_range(0.34, 0.62), "max_life": 0.62, "phase": randf() * TAU})
	for j in feathers:
		_particles.append({"kind": 2 + j % 2,
			"pos": origin + Vector2(randf_range(-10, 10), randf_range(-10, 4)),
			"vel": Vector2(randf_range(-42, 46), randf_range(-62, -24)),
			"life": randf_range(0.9, 1.5), "max_life": 1.5, "phase": randf() * TAU})

func _dust_fall(count: int) -> void:
	for i in count:
		_particles.append({"kind": 4,
			"pos": Vector2(randf_range(arena.position.x + 24, arena.end.x - 24), arena.position.y + 30.0 + randf_range(0, 6)),
			"vel": Vector2(randf_range(-4, 4), randf_range(18, 46)),
			"life": randf_range(1.0, 1.8), "max_life": 1.8, "phase": randf() * TAU})

func _step_particles(dt: float) -> void:
	var idx := _particles.size() - 1
	while idx >= 0:
		var pt: Dictionary = _particles[idx]
		pt.life = float(pt.life) - dt
		var k := int(pt.kind)
		if float(pt.life) <= 0.0:
			_particles.remove_at(idx)
			idx -= 1
			continue
		if k == 2 or k == 3:
			pt.vel.y = minf(26.0, float(pt.vel.y) + 46.0 * dt)
			pt.vel.x = lerpf(float(pt.vel.x), sin(_bob_t * 4.5 + float(pt.phase)) * 18.0, minf(1.0, dt * 3.5))
		elif k == 4:
			pt.vel.y = minf(60.0, float(pt.vel.y) + 30.0 * dt)
		else:
			pt.vel.y = float(pt.vel.y) + 360.0 * dt
		pt.pos += (pt.vel as Vector2) * dt
		if k <= 1 and float(pt.pos.y) >= water_y + 2.0 and float(pt.vel.y) > 0.0:
			pt.life = 0.0
		if k == 4 and float(pt.pos.y) >= water_y:
			pt.life = 0.0
		idx -= 1

# ---------------- 池塘生态 ----------------
func _fish_x_range() -> Vector2:
	# 巨鸟退上左岸后，整片水域完全开放给鱼群与玩家
	return Vector2(pool_rect.position.x + 16.0, maxf(pool_rect.position.x + 40.0, pool_rect.end.x - 16.0))

# 每次扑食后，鱼群逃向相反的浅滩。游速随饱食度增加，深水仍可避开长喙。
func _shoal(xr: Vector2) -> Vector2:
	if _school_side < 0:
		return Vector2(xr.x, lerpf(xr.x, xr.y, 0.27))
	if _school_side > 0:
		return Vector2(lerpf(xr.x, xr.y, 0.73), xr.y)
	return xr

func _spawn_pond_life() -> void:
	var xr := _fish_x_range()
	var y0 := pool_rect.position.y + 13.0
	var y1 := maxf(y0 + 10.0, pool_rect.end.y - 12.0)
	for i in 4:
		var fy := lerpf(y0 + 4.0, minf(y1 - 4.0, y0 + 24.0), float(i % 2))
		fishes.append({"slot": i, "pos": Vector2(lerpf(xr.x + 10.0, xr.y - 10.0, float(i) / 3.0), fy), "home_y": fy,
			"vel": Vector2(28.0 if i % 2 == 0 else -28.0, 0.0), "state": "swim", "respawn": 0.0})
	for i in 3:
		var uy := lerpf(y0 + 18.0, y1 - 2.0, float((i + 1) % 2))
		var ux := lerpf(xr.x + 24.0, xr.y - 24.0, float(i) * 0.5)
		urchins.append({"home": Vector2(ux, uy), "pos": Vector2(ux, uy), "phase": float(i) * 2.1, "prime": -1.0, "respawn": 0.0})

func _on_player_shot(_target: Object, impact: Vector2) -> void:
	if not is_instance_valid(player):
		return
	var blast: Vector2 = ((player.call("body_rect") as Rect2).get_center() + impact) * 0.5
	for ur in urchins:
		if float(ur.respawn) > 0.0 or float(ur.prime) >= 0.0:
			continue
		if ur.pos.distance_to(impact) <= 34.0 or ur.pos.distance_to(blast) <= 32.0:
			ur.prime = 0.36
			player.sound("puffer_spike_poke")
	# 一发只惊起离冲击最近的鱼，其余鱼继续游动。
	if state == "satisfied":
		return
	var closest := {}
	var distance := INF
	for fi in fishes:
		if fi.state != "swim":
			continue
		var pos: Vector2 = fi.pos
		var d := minf(pos.distance_to(impact), pos.distance_to(blast))
		if d <= 48.0 or pos.distance_to(player.global_position) <= 50.0:
			if d < distance:
				distance = d
				closest = fi
	if not closest.is_empty():
		launch_fish(closest)

func launch_fish(fi: Dictionary) -> void:
	fi.state = "airborne"
	fi.pos.y = water_y - 4.0
	fi.launch_x = fi.pos.x
	var target_x := pool_rect.get_center().x
	fi.vel = Vector2(clampf((target_x - fi.pos.x) * 0.62, -96.0, 44.0), -242.0)
	if state == "dormant":
		_enter("intro")
	if is_instance_valid(player):
		player.sound("puffer_water_breach")
	if is_instance_valid(room_root):
		_pixel_fx.play(room_root, &"water_breach_spray", Vector2(fi.pos.x, water_y))
	_disturb_water(Vector2(fi.pos.x, water_y), 3.1, 24.0, 0.9)
	_burst_particles(Vector2(fi.pos.x, water_y - 2.0), 7, 0, 64.0, -118.0)

func _physics_process(dt: float) -> void:
	if not _pool_synced and is_instance_valid(room_root) and room_root.get("grid") != null and not room_root.grid.water_pools.is_empty():
		_detect_pool_bounds({})
	if _flash_light != null and _flash_light.energy > 0.0:
		_flash_light.energy = maxf(0.0, _flash_light.energy - dt * 11.0)
	# 顿帧：首领、鱼、粒子、呼吸全部定格在咬合极点，只有镜头推镜/闪光继续衰减
	if _hitstop_t > 0.0:
		_hitstop_t = maxf(0.0, _hitstop_t - dt)
		queue_redraw()
		return
	_bob_t += dt
	if _badge_arc_t > 0.0:
		_badge_arc_t = maxf(0.0, _badge_arc_t - dt * 1.35)
	_step_particles(dt)
	_step_pond(dt)
	_step_boss(dt)
	_step_badge(dt)
	if _aura_light != null:
		_aura_light.position = _cur_head_joint + Vector2(20, 10)
	if _badge_light != null:
		_badge_light.position = _visual_badge_pos()
		_badge_light.energy = 1.28 + sin(_bob_t * 5.0) * 0.25 if (_badge_spat and badge_active and not badge_taken) else 0.0
	queue_redraw()

func _step_pond(dt: float) -> void:
	var xr := _fish_x_range()
	var shoal := _shoal(xr)
	var speed := 28.0 + 8.0 * fed_count
	var y_top := pool_rect.position.y + 11.0
	var y_bot := maxf(y_top + 6.0, pool_rect.end.y - 10.0)
	for fi in fishes:
		# 分层错开回游范围，避免逃到岸边后四条鱼重叠。
		var band := shoal
		if _school_side:
			var margin := (shoal.y - shoal.x) * 0.44
			if fi.slot < 2:
				band.y -= margin
			else:
				band.x += margin
		if fi.state == "respawn":
			fi.respawn -= dt
			if fi.respawn <= 0.0:
				fi.state = "swim"
				fi.pos = Vector2(lerpf(band.x, band.y, 0.5), clampf(float(fi.home_y), y_top, y_bot))
				fi.vel = Vector2(speed, 0)
		elif fi.state == "swim":
			var shore := clampf(fi.pos.x, band.x, band.y)
			if not is_equal_approx(fi.pos.x, shore):
				fi.vel.x = signf(shore-fi.pos.x) * (128.0 + 24.0 * fed_count)
				fi.pos.x = move_toward(fi.pos.x, shore, absf(fi.vel.x) * dt)
			else:
				fi.vel.x = signf(fi.vel.x) * speed
				fi.pos.x += fi.vel.x * dt
				if fi.pos.x < band.x or fi.pos.x > band.y:
					fi.vel.x = -fi.vel.x
					fi.pos.x = clampf(fi.pos.x, band.x, band.y)
			fi.pos.y = clampf(float(fi.home_y) + sin(_bob_t * 3.6 + fi.pos.x * 0.05) * 2.8, y_top, y_bot)
		elif fi.state == "airborne":
			fi.vel.y += 285.0 * dt
			fi.pos += fi.vel * dt
			fi.pos.x = clampf(fi.pos.x, xr.x - 40.0, xr.y)
			if fi.pos.y >= water_y + 8.0 and fi.vel.y > 0.0:
				fi.state = "swim"
				fi.pos = Vector2(clampf(fi.pos.x, xr.x, xr.y), clampf(float(fi.home_y), y_top, y_bot))
				fi.vel = Vector2(speed if randf() > 0.5 else -speed, 0.0)
				_disturb_water(Vector2(fi.pos.x, water_y), 1.8, 18.0, 0.5)
	for ur in urchins:
		if ur.respawn > 0.0:
			ur.respawn = maxf(0.0, ur.respawn - dt)
			continue
		ur.phase += dt * 1.9
		ur.pos = Vector2(clampf(ur.home.x + sin(ur.phase) * 14.0, xr.x + 6.0, xr.y - 6.0),
			clampf(ur.home.y + cos(ur.phase * 1.3) * 3.0, y_top + 6.0, y_bot - 4.0))
		if ur.prime >= 0.0:
			ur.prime -= dt
			if ur.prime <= 0.0:
				_detonate_urchin(ur)

func _detonate_urchin(ur: Dictionary) -> void:
	ur.prime = -1.0
	ur.respawn = 3.2
	if is_instance_valid(room_root):
		_pixel_fx.play(room_root, &"shrimp_hard_hitstop", ur.pos)
		_pixel_fx.play(room_root, &"water_breach_spray", Vector2(ur.pos.x, water_y))
	_disturb_water(Vector2(ur.pos.x, water_y), 3.8, 30.0, 1.0)
	_burst_particles(Vector2(ur.pos.x, water_y), 9, 0, 88.0, -135.0)
	if is_instance_valid(player):
		player.sound("shrimp_shoot_hard", 2.0)
		var m := _main_director()
		if m != null and m.has_method("shake_camera"):
			m.shake_camera(3.2, 0.22)
		var p_rect: Rect2 = player.call("body_rect")
		if p_rect.get_center().distance_to(ur.pos) <= 40.0:
			player.velocity = (p_rect.get_center() - ur.pos).normalized() * 160.0 + Vector2(0.0, -96.0)
			player._hurt(2, "urchin_bomb", false)

## 命中/砸水的多系统同帧演出：顿帧 + 局部闪光 + 推镜 + 震屏 + 镜头踢 + 水面扰动 + 水花羽毛
func _trigger_impact_show(pt: Vector2, heavy: bool, final_strike := false) -> void:
	_hitstop_t = 0.12 if heavy else 0.07
	if _flash_light != null:
		_flash_light.position = pt
		_flash_light.energy = 1.38 if heavy else 0.95
	var m := _main_director()
	if m != null:
		if heavy and m.has_method("punch_camera_zoom"):
			m.punch_camera_zoom(pt, 0.26, 0.12, 0.40)
		if m.has_method("shake_camera"):
			m.shake_camera(3.4 if heavy else 2.4, 0.18 if heavy else 0.14)
		if m.has_method("kick_camera"):
			m.kick_camera(Vector2(1.0, 0.25).normalized(), 4.0 if heavy else 2.4)
	var splash := Vector2(clampf(pt.x, pool_rect.position.x + 8.0, pool_rect.end.x - 8.0), water_y)
	if final_strike:
		_disturb_water(splash, 6.0, 68.0)
		_burst_particles(splash, 18, 1, 130.0, -165.0)
	else:
		_disturb_water(splash, 4.4 if heavy else 3.6, 34.0)
	if is_instance_valid(room_root) and pt.y >= water_y - 26.0:
		_pixel_fx.play(room_root, &"water_breach_spray", Vector2(pt.x, water_y))
	_burst_particles(pt, 12 if heavy else 9, 4 if heavy else 1, 106.0, -152.0)

var _from := {}

## 进入新一拍：快照当前完整姿态作为起点关键帧（之后只在两个固定关键姿态间插值，不做逐帧追赶）
func _enter(next: String) -> void:
	if is_inside_tree():
		if next == "intro":
			get_node("/root/AudioManager").start_encounter(self, "08_pelican")
		elif next == "satisfied":
			get_node("/root/AudioManager").end_encounter(self)
	state = next
	state_t = 0.0
	_from_head = _cur_head_joint
	_from_rot = _cur_head_rot
	if rig != null:
		_from = {"head": rig.head_joint, "rot": rig.head_rot, "jaw": rig.jaw, "pouch": rig.pouch_stage,
			"shift": rig.body_shift, "scale": rig.body_scale, "brot": rig.body_rot}

# ---------------- 姿态层：关键姿态 + 明确缓动 ----------------
func _nb() -> Vector2:
	return _anchor + rig.neck_base_local

## 关键姿态库（颅底关节相对颈根）。jaw=下颌张角，pouch=喉囊形态 0收 1微张 2大兜 3含鱼
func _pose(name: String, target := Vector2.ZERO) -> Dictionary:
	var nb := _nb()
	match name:
		"sleep":  # 长喙搁在胸前、颈子折叠，像真鹈鹕休息
			return {"head": nb + Vector2(18, -16), "rot": 0.38, "jaw": 0.0, "pouch": 0, "shift": Vector2(0, 1), "scale": Vector2(1.0, 0.98), "brot": 0.0}
		"half":
			return {"head": nb + Vector2(16, -40), "rot": 0.16, "jaw": 0.0, "pouch": 0, "shift": Vector2.ZERO, "scale": Vector2.ONE, "brot": 0.0}
		"coil":  # 蓄力：头后缩下沉成 S，身体后坐挤压
			var aim := clampf((target - (nb + Vector2(-14, -36))).angle() * 0.5, -0.3, 0.3)
			return {"head": nb + Vector2(-14, -36), "rot": aim, "jaw": 0.06, "pouch": 1, "shift": Vector2(-6, 1), "scale": Vector2(1.07, 0.93), "brot": -0.04}
		"strike":  # 出击：颈子拉直成鱼叉，身体前扑拉伸；按限幅后的喙角反推头位，保证喙尖正中目标
			var aim_rot := clampf((target - nb).angle(), -0.95, 0.68)
			return {"head": target - Vector2.RIGHT.rotated(aim_rot) * 52.0, "rot": aim_rot, "jaw": 0.40, "pouch": 2, "shift": Vector2(10, -2), "scale": Vector2(0.94, 1.07), "brot": 0.06}
		"gulp":  # 仰头吞咽
			return {"head": nb + Vector2(6, -68), "rot": -0.55, "jaw": 0.0, "pouch": 3, "shift": Vector2(2, -1), "scale": Vector2.ONE, "brot": 0.0}
		"cough":  # 吐徽章
			return {"head": nb + Vector2(30, -52), "rot": 0.10, "jaw": 0.36, "pouch": 1, "shift": Vector2(3, 0), "scale": Vector2(0.98, 1.02), "brot": 0.02}
	return {"head": nb + Vector2(14, -60), "rot": 0.0, "jaw": 0.0, "pouch": 0, "shift": Vector2.ZERO, "scale": Vector2.ONE, "brot": 0.0}

func _blend(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	return {"head": (a.head as Vector2).lerp(b.head, u), "rot": lerpf(a.rot, b.rot, u),
		"jaw": lerpf(a.jaw, b.jaw, u), "pouch": b.pouch if u >= 0.5 else a.pouch,
		"shift": (a.shift as Vector2).lerp(b.shift, u), "scale": (a.scale as Vector2).lerp(b.scale, u),
		"brot": lerpf(a.brot, b.brot, u)}

func _from_pose() -> Dictionary:
	if _from.is_empty():
		return _pose("rest")
	return _from.duplicate()

static func _ease_out(u: float) -> float:
	return 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 3.0)

static func _ease_in_out(u: float) -> float:
	var x := clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

static func _back_out(u: float) -> float:
	var x := clampf(u, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * x * x * x + 1.7 * x * x

## 区间进度：t 在 [a,b] 内映射到 0..1
static func _seg(t: float, a: float, b: float) -> float:
	return clampf((t - a) / maxf(0.001, b - a), 0.0, 1.0)

func _set_pose(p: Dictionary, eye_closed := false, glint := false, bulge := -1.0) -> void:
	rig.head_joint = p.head
	rig.head_rot = p.rot
	rig.jaw = p.jaw
	rig.pouch_stage = p.pouch
	rig.body_shift = p.shift
	rig.body_scale = p.scale
	rig.body_rot = p.brot
	rig.eye_closed = eye_closed or _blink > 0.0
	rig.eye_glint = glint
	rig.neck_bulge = bulge
	var focus := _focus_point()
	rig.gaze = focus - (rig.head_joint + Vector2(6, -6))
	rig.apply()
	_cur_head_joint = rig.head_joint
	_cur_head_rot = rig.head_rot
	_cur_body_shift = rig.body_shift

func _focus_point() -> Vector2:
	var fi: Variant = _find_airborne_fish()
	if fi != null:
		return fi.pos
	if is_instance_valid(player):
		return (player.call("body_rect") as Rect2).get_center()
	return _nb() + Vector2(160, 0)

func _scoop_point() -> Vector2:
	return _cur_head_joint + Vector2.RIGHT.rotated(_cur_head_rot) * 52.0

func _player_in_reach() -> bool:
	if _player_grabbed or not is_instance_valid(player) or float(player._invulnerable) > 0.0:
		return false
	var c: Vector2 = (player.call("body_rect") as Rect2).get_center()
	var nb := _nb()
	return arena.grow(-6.0).has_point(c) and c.x > nb.x - 12.0 and c.x < pool_rect.end.x - 8.0 and c.y > arena.position.y + 36.0 and c.y <= water_y + 34.0

# ---------------- 时间轴：每一拍都是「关键姿态 → 停顿 → 关键姿态」 ----------------
var _gaze_target := Vector2.ZERO
var _gesture_t := 0.0
var _telegraph_dur := 0.30
const WARNING := [0.82, 0.70, 0.56]
const LOCK_TIME := 0.32

static func _crossed(t: float, dt: float, mark: float) -> bool:
	return t - dt < mark and t >= mark

func _step_boss(dt: float) -> void:
	state_t += dt
	_blink = maxf(0.0, _blink - dt)
	var t := state_t
	match state:
		"dormant":
			var p := _pose("sleep")
			p.shift += Vector2(0, -1) if fmod(_bob_t, 1.6) < 0.7 else Vector2.ZERO
			_set_pose(p, true)
			if is_instance_valid(player) and arena.grow(-6.0).has_point((player.call("body_rect") as Rect2).get_center()):
				_enter("intro")
		"intro":
			_beat_intro(t, dt)
		"idle":
			_beat_idle(dt)
		"telegraph":
			var fi: Variant = _find_airborne_fish()
			var rem := maxf(0.0, _telegraph_dur - t) + 0.10
			if fi != null:
				_lunge_for_player = false
				lunge_target = (fi.pos as Vector2) + (fi.vel as Vector2) * rem + Vector2(0, 142.0 * rem * rem)
			elif _lunge_for_player and t < _telegraph_dur - LOCK_TIME and is_instance_valid(player):
				lunge_target = (player.call("body_rect") as Rect2).get_center()
			var p := _blend(_from_pose(), _pose("coil", lunge_target), _ease_out(_seg(t, 0.0, _telegraph_dur * 0.55)))
			if t > _telegraph_dur * 0.55:
				p.head += Vector2(randi_range(-1, 1), randi_range(-1, 1))
			_set_pose(p, false, true)
			if t >= _telegraph_dur:
				var nb := _nb()
				lunge_target.x = clampf(lunge_target.x, nb.x + 24.0, minf(pool_rect.end.x - 10.0, nb.x + 295.0))
				lunge_target.y = clampf(lunge_target.y, arena.position.y + 42.0, water_y + 38.0)
				_sfx("bill_dive", 0.0)
				_enter("lunge")
				rig.smear.clear()
		"lunge":
			_beat_lunge(t)
		"recoil":
			_beat_recoil(t, dt)
		"swallow":
			_swallow_frame(t, dt)
			if t >= 0.95:
				_enter("retract")
		"eat_player":
			_beat_eat_player(t, dt)
		"retract":
			var p := _pose("rest")
			if t > 0.15 and t < 0.38:
				p.rot += sin(t * 38.0) * 0.07
			_set_pose(p, t < 0.1)
			if t >= 0.42:
				cooldown = 0.95 if fed_count == 1 else 0.60
				_enter("idle")
		"satisfied":
			_beat_satisfied(t, dt)

func _beat_intro(t: float, dt: float) -> void:
	var sleep := _pose("sleep")
	var half := _pose("half")
	var p: Dictionary = sleep
	if t >= 0.40 and t < 0.58:
		p = _blend(sleep, half, _ease_out(_seg(t, 0.40, 0.58)))
	elif t >= 0.58 and t < 0.95:
		p = half
	elif t >= 0.95:
		p = _blend(half, _pose("rest"), _back_out(_seg(t, 0.95, 1.12)))
	if t >= 1.0 and t < 1.22:
		p.jaw = 0.30 * sin(_seg(t, 1.0, 1.22) * PI)
	_set_pose(p, t < 0.16, t >= 0.16 and t < 0.32)
	if _crossed(t, dt, 0.16):
		_sfx("bill_inhale", -4.0)
	if _crossed(t, dt, 0.40):
		_sfx("bill_call", 0.0)
	if _crossed(t, dt, 0.95):
		_sfx("bill_clack", 0.0)
		var m := _main_director()
		if m != null and m.has_method("shake_camera"):
			m.shake_camera(2.2, 0.32)
		_dust_fall(16)
		_disturb_water(Vector2(pool_rect.position.x + 28.0, water_y), 2.6, 40.0, 0.8)
	if t >= 1.4:
		cooldown = 1.25
		_enter("idle")

func _beat_idle(dt: float) -> void:
	cooldown -= dt
	_gaze_timer -= dt
	var rest := _pose("rest")
	if _gaze_timer <= 0.0:
		_gaze_timer = 0.38
		var want := (_focus_point() - (rest.head as Vector2)) * 0.05
		_gaze_target = Vector2(clampf(want.x, -4.0, 6.0), clampf(want.y, -3.0, 5.0)).round()
	_gaze_off = _gaze_off.move_toward(_gaze_target, 90.0 * dt)
	var breathe := Vector2(0, -1) if fmod(_bob_t, 1.3) < 0.55 else Vector2.ZERO
	var p := rest
	p.shift += breathe
	p.head += breathe + _gaze_off.round()
	_blink_timer -= dt
	if _blink_timer <= 0.0:
		_blink_timer = randf_range(2.6, 4.6)
		_blink = 0.1
	_gesture_timer -= dt
	if _gesture == "" and _gesture_timer <= 0.0:
		_gesture = "shake" if randf() < 0.5 else "stretch"
		_gesture_t = 0.0
	if _gesture != "":
		_gesture_t += dt
		if _gesture == "stretch":
			var u := sin(_seg(_gesture_t, 0.0, 1.0) * PI)
			p.rot += -0.28 * u
			p.jaw = 0.32 * u
			p.pouch = 1 if u > 0.3 else 0
			p.head += Vector2(-2, -4) * u
		else:
			p.rot += sin(_gesture_t * 40.0) * 0.12 * (1.0 - _seg(_gesture_t, 0.0, 0.45))
		if _gesture_t >= (1.0 if _gesture == "stretch" else 0.45):
			_gesture = ""
			_gesture_timer = randf_range(5.0, 7.5)
	_set_pose(p)
	var fi: Variant = _find_airborne_fish()
	if fi != null or (cooldown <= 0.0 and _player_in_reach()):
		_gesture = ""
		_lunge_for_player = (fi == null)
		lunge_target = fi.pos if fi != null else _focus_point()
		_telegraph_dur = 0.30 if fi != null else WARNING[mini(fed_count, 2)]
		_sfx("bill_inhale", 0.0)
		_disturb_water(Vector2(pool_rect.position.x + 28.0, water_y), 1.6, 18.0, 0.45)
		_enter("telegraph")

func _beat_lunge(t: float) -> void:
	# 出击前段持续盯住飞鱼修正落点，避免预判滞后导致空咬
	var prey: Variant = _find_airborne_fish()
	if prey != null and t < 0.10:
		var lead := maxf(0.0, 0.12 - t)
		lunge_target = (prey.pos as Vector2) + (prey.vel as Vector2) * lead + Vector2(0, 142.0 * lead * lead)
	var u := _ease_out(_seg(t, 0.0, 0.12))
	var p := _blend(_from_pose(), _pose("strike", lunge_target), u)
	_set_pose(p, false, true)
	var sp := _scoop_point()
	for fi in fishes:
		if fi.state == "airborne" and sp.distance_to(fi.pos as Vector2) <= 34.0:
			eat_fish(fi)
			return
	var mouth_box := Rect2(sp - Vector2(22.0, 18.0), Vector2(44.0, 36.0))
	if is_instance_valid(player) and not _player_grabbed and float(player._invulnerable) <= 0.0 \
			and arena.grow(-6.0).has_point((player.call("body_rect") as Rect2).get_center()) \
			and mouth_box.intersects(player.call("body_rect") as Rect2):
		_grab_player(sp)
		return
	if t >= 0.18:
		rig.smear.clear()
		_sfx("bill_clack", 0.0)
		_sfx("puffer_water_breach", -2.0)
		_trigger_impact_show(Vector2(sp.x, minf(water_y, sp.y + 6.0)), false, fed_count + 1 >= fish_needed)
		_enter("recoil")

func _grab_player(pt: Vector2) -> void:
	_player_grabbed = true
	player.visible = false
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	var bite := _pose("strike", pt)
	bite.jaw = 0.08
	bite.pouch = 3
	_set_pose(bite, false, true)
	rig.smear.clear()
	_trigger_impact_show(pt, true, fed_count + 1 >= fish_needed)
	_sfx("bill_clack", 2.0)
	_enter("eat_player")

func _beat_eat_player(t: float, dt: float) -> void:
	var gulp := _pose("gulp")
	var cough := _pose("cough")
	var p: Dictionary
	var bulge := -1.0
	if t < 0.18:
		p = _blend(_from_pose(), gulp, _ease_out(_seg(t, 0.0, 0.18)))
	elif t < 0.70:
		p = gulp.duplicate()
		p.pouch = 3
		p.head += Vector2(randi_range(-2, 2), randi_range(-1, 2))
		if t >= 0.24:
			bulge = 1.0 - _seg(t, 0.24, 0.68)
		if fmod(t, 0.14) < dt:
			_burst_particles(_scoop_point(), 2, 0, 48.0, -70.0)
	elif t < 0.88:
		p = _blend(gulp, cough, _back_out(_seg(t, 0.70, 0.88)))
	else:
		p = _blend(cough, _pose("rest"), _ease_in_out(_seg(t, 0.88, 1.10)))
	if _crossed(t, dt, 0.24) or _crossed(t, dt, 0.50):
		_sfx("bill_swallow", -3.0)
	_set_pose(p, false, t < 0.68, bulge)
	if _player_grabbed and is_instance_valid(player):
		player.global_position = _scoop_point()
	if _crossed(t, dt, 0.74):
		var sp := _scoop_point()
		_release_grabbed_player()
		if is_instance_valid(player):
			player.global_position = Vector2(clampf(sp.x + 10.0, pool_rect.position.x + 24.0, pool_rect.end.x - 24.0), minf(water_y - 14.0, sp.y))
			player.velocity = Vector2(185.0, -140.0)
			_burst_particles(sp, 12, 5, 115.0, -140.0)
			_disturb_water(Vector2(player.global_position.x, water_y), 4.0, 32.0, 1.0)
			_sfx("bill_spit", 0.0)
			var m := _main_director()
			if m != null and m.has_method("shake_camera"):
				m.shake_camera(3.0, 0.20)
			player._hurt(2, "pelican", false)
	if t >= 1.10:
		cooldown = 1.4
		_enter("idle")

## 扑空：长喙砸进水面 → 定住 → 甩头抖水 → 慢慢收回（落空的「懊恼」比命中更显体重）
func _beat_recoil(t: float, dt: float) -> void:
	var dip := _from_pose()
	dip.head += Vector2(0, 4)
	var p: Dictionary = dip
	if t >= 0.25 and t < 0.52:
		p = dip.duplicate()
		p.rot += sin((t - 0.25) * 44.0) * 0.14
		p.jaw = 0.12
		if fmod(t, 0.06) < dt:
			_burst_particles(_scoop_point(), 2, 0, 40.0, -60.0)
	elif t >= 0.52:
		p = _blend(dip, _pose("rest"), _ease_in_out(_seg(t, 0.52, 0.78)))
	_set_pose(p)
	if t >= 0.78:
		cooldown = 0.8 if fed_count >= 2 else 1.25
		_enter("idle")

func _swallow_frame(t: float, dt: float) -> void:
	var gulp := _pose("gulp")
	var p: Dictionary
	var bulge := -1.0
	if t < 0.14:
		p = _blend(_from_pose(), gulp, _ease_out(_seg(t, 0.0, 0.14)))
	elif t < 0.75:
		p = gulp
		if t >= 0.2:
			bulge = 1.0 - _seg(t, 0.2, 0.7)
		if fmod(t, 0.22) < 0.08:
			p.head += Vector2(0, 2)
	else:
		p = _blend(gulp, _pose("rest"), _ease_in_out(_seg(t, 0.75, 0.95)))
		if t > 0.8:
			p.pouch = 0
	if t >= 0.70 and t < 0.80:
		p.scale = Vector2(1.05, 1.04)
	if _crossed(t, dt, 0.22):
		_sfx("bill_swallow", 1.0)
	if _crossed(t, dt, 0.70):
		_burst_particles(_anchor + Vector2(40, -30), 0, 2)
	_set_pose(p, false, false, bulge)

## 喂饱：最后一口吞完 → 咳出金徽章 → 颈子慢慢折回胸前闭眼入睡
func _beat_satisfied(t: float, dt: float) -> void:
	if t < 0.95:
		_swallow_frame(t, dt)
		return
	var rest := _pose("rest")
	var cough := _pose("cough")
	var p: Dictionary
	if t < 1.15:
		p = _blend(rest, cough, _back_out(_seg(t, 0.95, 1.15)))
	elif t < 1.5:
		p = _blend(cough, rest, _ease_in_out(_seg(t, 1.15, 1.5)))
	else:
		p = _blend(rest, _pose("sleep"), _ease_in_out(_seg(t, 1.5, 2.6)))
		if t > 2.6:
			p.shift += Vector2(0, -1) if fmod(_bob_t, 2.2) < 1.0 else Vector2.ZERO
	if _crossed(t, dt, 1.05) and badge_active and not badge_taken:
		_badge_spat = true
		_badge_arc_from = _scoop_point()
		_badge_arc_t = 1.0
		_burst_particles(_badge_arc_from, 4, 1, 50.0, -90.0)
		_sfx("bill_spit", -3.0)
		_sfx("boss_release", 0.0)
	_set_pose(p, t >= 2.3)

func eat_fish(fi: Dictionary) -> void:
	var catch_pt: Vector2 = fi.pos
	fi.state = "respawn"
	fi.respawn = 1.6
	fed_count += 1
	_school_side = 0 if fed_count >= fish_needed else (-1 if fi.get("launch_x", catch_pt.x) >= pool_rect.get_center().x else 1)
	# 同一波被惊起的鱼扎回水里，不在吞咽下一拍排队送入口中。
	for other in fishes:
		if other.state == "airborne":
			other.vel = Vector2(_school_side * 105.0, 155.0)
	_sfx("bill_clack", 0.0)
	_sfx("puffer_water_breach", -2.0)
	# 头骨直接定在咬合点：顿帧冻结的正是「叼住」这一帧
	var bite := _pose("strike", catch_pt)
	bite.jaw = 0.12
	bite.pouch = 3
	_set_pose(bite, false, true)
	rig.smear.clear()
	_trigger_impact_show(catch_pt, true, fed_count >= fish_needed)
	if fed_count >= fish_needed:
		if not badge_taken:
			badge_active = true
			badge_pos = _default_badge_pos()
			_badge_spat = false
		_enter("satisfied")
	else:
		_enter("swallow")

func _find_airborne_fish() -> Variant:
	for fi in fishes:
		if fi.state == "airborne":
			return fi
	return null

func set_already_won() -> void:
	fed_count = fish_needed
	badge_active = false
	badge_taken = true
	_enter("satisfied")
	state_t = 10.0
	_set_pose(_pose("sleep"), true)

func _visual_badge_pos() -> Vector2:
	if _badge_arc_t <= 0.0:
		return badge_pos
	var u := 1.0 - _badge_arc_t
	return _badge_arc_from.lerp(badge_pos, u) + Vector2(0.0, -sin(u * PI) * 44.0)

func _step_badge(_dt: float) -> void:
	if not badge_active or not _badge_spat or _badge_arc_t > 0.0 or badge_taken or not is_instance_valid(player):
		return
	if player.body_rect().intersects(Rect2(badge_pos - Vector2(13, 13), Vector2(26, 26))):
		badge_active = false
		badge_taken = true
		badge_collected.emit(channel)

func _draw() -> void:
	# 水面倒影先画（在鱼与粒子之下，且严格裁切在池边界内）
	if rig != null:
		rig.draw_reflection(self, pool_rect, _bob_t)
	var half_w := float(rig.body_tex.get_width()) * 0.5 if rig != null and rig.body_tex != null else 60.0
	var body_left := _anchor.x + _cur_body_shift.x - half_w
	var body_right := _anchor.x + _cur_body_shift.x + half_w
	# 左岸石台接触阴影（把鸟身压实在石台上，不悬空）
	var sh_x0 := maxf(arena.position.x + 16.0, body_left + 12.0)
	var sh_x1 := minf(pool_rect.position.x, body_right - 2.0)
	if sh_x1 > sh_x0:
		draw_rect(Rect2(roundf(sh_x0), water_y - 1.0, roundf(sh_x1 - sh_x0), 2.0), Color(0.02, 0.04, 0.08, 0.55))
	# 胸口压水的涟漪：两道 1px 水线严格落入池内水面
	var chest_x := body_right - 6.0
	for k in 2:
		var spread := 6.0 + float(k) * 7.0 + roundf(sin(_bob_t * 2.4 + float(k)) * 2.0)
		var rx0 := maxf(pool_rect.position.x, roundf(chest_x - 4.0))
		var rx1 := minf(pool_rect.end.x, roundf(chest_x - 4.0 + spread + 8.0))
		if rx1 > rx0:
			draw_rect(Rect2(rx0, water_y + 1.0 + float(k) * 2.0, rx1 - rx0, 1.0), Color(0.78, 0.94, 1.0, 0.30 - 0.12 * float(k)))
	var f_idx := int(_bob_t * 9.0) % 4
	var u_idx := int(_bob_t * 3.2) % 2
	for fi in fishes:
		if fi.state == "respawn":
			continue
		var flip := -1.0 if float(fi.vel.x) < 0.0 else 1.0
		var ang := atan2(float(fi.vel.y), maxf(18.0, absf(float(fi.vel.x)))) * 0.62 * flip if fi.state == "airborne" else 0.0
		draw_set_transform((fi.pos as Vector2).round(), ang, Vector2(flip, 1.0))
		draw_texture(_fish_frames[f_idx], Vector2(-10.0, -5.0))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for ur in urchins:
		if ur.respawn > 0.0:
			continue
		var primed: bool = ur.prime >= 0.0 and (ur.prime < 0.12 or int(ur.prime * 16.0) % 2 == 1)
		draw_texture(_urchin_primed[u_idx] if primed else _urchin_calm[u_idx], (ur.pos as Vector2).round() - Vector2(8, 8))
	if state == "telegraph" and _lunge_for_player:
		# 两侧水花合拢后锁定，最后一拍不再跟随玩家。
		var locked := state_t >= _telegraph_dur - LOCK_TIME
		var radius := 22 + roundi(14.0 * (1.0 - minf(1.0,state_t/(_telegraph_dur-LOCK_TIME))))
		var point := Vector2(roundf(lunge_target.x), water_y)
		var ink := Color("#ffc773") if locked else Color("#88e7e5")
		for side in [-1,1]:
			for i in 3:
				var edge := point + Vector2(side * (radius + i*4), -1-i)
				draw_rect(Rect2(edge, Vector2(3, 2)), ink)
				draw_rect(Rect2(edge + Vector2(1, -3-i), Vector2.ONE), ink)
			if locked:
				draw_rect(Rect2(point+Vector2(10*side-5,-1),Vector2(10,1)), ink)
	for pt in _particles:
		var k := int(pt.kind)
		var alpha := clampf(float(pt.life) / maxf(0.15, float(pt.max_life) * 0.45), 0.0, 1.0)
		var ppos := (pt.pos as Vector2).round()
		if k == 4:
			draw_rect(Rect2(ppos, Vector2(1, 1 + int(pt.phase) % 2)), Color(0.55, 0.66, 0.6, 0.7 * alpha))
			continue
		var ptex: Texture2D = _drop_small if k == 0 else (_drop_big if k == 1 else _feather_tex[k - 2])
		draw_texture(ptex, ppos - Vector2(2, 2), Color(1, 1, 1, alpha))
	if badge_active and not badge_taken and _badge_spat:
		var bp := _visual_badge_pos()
		var b_bob := roundf(sin(_bob_t * 4.5) * 2.0) if _badge_arc_t <= 0.0 else 0.0
		for i in 4:
			var star := bp + Vector2.from_angle(i*PI/2.0 + _bob_t)*11.0
			draw_rect(Rect2(star.round(), Vector2(2,2)), Color("#ffe699"))
		draw_texture(_badge_tex, bp.round() - Vector2(7.0, 7.0 - b_bob))
