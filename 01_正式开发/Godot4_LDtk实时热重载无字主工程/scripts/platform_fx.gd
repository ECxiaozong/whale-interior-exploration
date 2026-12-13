extends Node2D
## 局部原点在碰撞面中心。普通台保留原图集，在两端添短骨托。台体与骨托一起受房间光照。
const C := [Color("061221"), Color("103143"), Color("185169"), Color("2487a0"),
	Color("5bcac9"), Color("acf6e3"), Color("fffcd9")]
const HINT_DELAY := 1.0
const HINT_DURATION := 2.5
const HINT_COOLDOWN := 30.0
var hero
var leaf := false
var half := 0
var age := 0.0
var weight := 0.0
var opening := 0.0
var elapsed := 0.0
var spring := 0.0
var confirm := false
var wrong_arrow := false
var hint := false
var offered := false
var player_x := 0.0
var prev_y := 0.0
var last := false

func setup(width: int, can_drop: bool, low: bool, player) -> void:
	name = "PlatformFX"
	hero = player
	leaf = can_drop
	half = width * 8
	position.y = 1 if low else -8
	z_index = 5 if leaf else 2
	set_physics_process(leaf and is_instance_valid(hero))

func dropped() -> void:
	opening = 1.0
	hint = false
	queue_redraw()

func _physics_process(dt: float) -> void:
	if not is_instance_valid(hero):
		return
	age += dt
	var feet := to_local(hero.global_position)
	player_x = roundf(feet.x)
	var inside := absf(player_x) < half
	var here: bool = inside and absf(feet.y) < 2.0 and get_parent() in hero.drop_supports()
	var down: bool = here and hero._read_move_vec().y > 0
	wrong_arrow = here and not down and Input.is_physical_key_pressed(KEY_DOWN)
	if here and not last:
		spring = 1.0
		offered = hero.membrane_hint_cooldown > 0.0
	spring = maxf(0, spring-dt*3.8)
	if inside and prev_y >= 0 and feet.y < 0 and hero.velocity.y < 0:
		opening = -1.0
	elapsed = elapsed+dt if here and absf(hero.velocity.x) < 15 else 0.0
	confirm = down
	# 同一次站台只演示一轮，走动再停下或等到冷却结束都不重播。
	if hero.learned_membrane or elapsed < HINT_DELAY or elapsed >= HINT_DELAY + HINT_DURATION:
		hint = false
	elif not offered:
		offered = true
		if hero.membrane_hint_cooldown <= 0.0:
			hint = true
			hero.membrane_hint_cooldown = HINT_COOLDOWN
	weight = move_toward(weight, (1.0 if down else .5) if here else 0.0, dt*6.0)
	opening = move_toward(opening, 0.0, dt*2.6)
	prev_y = feet.y
	last = here
	queue_redraw()

func px(x, y, w, h, k, a := 1.0) -> void:
	var c: Color = C[k]
	c.a = a
	draw_rect(Rect2(roundf(x), roundf(y), w, h), c)

func rib_ends() -> void:
	# The thin underside belongs to the plank, including on a single-tile span.
	# On lower stamps only three rows remain below the walkable edge.
	var max_depth := 3 if position.y > 0 else 6
	const Y := 4
	for side in [-1, 1]:
		for i in range(mini(half - 1, 8)):
			var x := -half + 1 + i if side < 0 else half - 2 - i
			var depth := mini(max_depth, 1 + ((7 - i) * (7 - i)) / 8)
			px(x, Y, 1, depth, 0)
			if depth > 1:
				px(x, Y, 1, depth - 1, 1)
				px(x, Y + depth - 2, 1, 1, 2)

func clasp(s) -> void:
	for i in 7:
		var x = (half-1-i)*s
		px(x, -2+int(i/4), 1, 12-i, 0)
		px(x, -1+int(i/4), 1, 9-i, 2 if i%4 != 0 else 1)
		px(x, -1+int(i/4), 1, 2, 5 if i%3 != 2 else 3)
		px(x, 4-int(i/2), 1, 1, 4)
	px((half-3)*s, 2, 2, 2, 5)

func membrane() -> void:
	var open = absf(opening)
	var pivot = clampf(player_x, -half+8, half-8) if open > 0 else 0.0
	var beat = sin(age*2.8)
	var gap = 2+roundi(weight*2+open*10)
	if open < .01:
		px(-half+4, 0, 2*half-8, 1, 4, .48+weight*.5)
	for s in [-1, 1]:
		var n = half-s*pivot
		for j in range(0, int(n)-gap):
			var x = s*(half-j)-(1 if s > 0 else 0)
			var t = j/float(n)
			var deep = pow(t, 2.45)
			var edge = roundi(deep*(4+beat*.8-weight*2.3+opening*24)+spring*sin(t*PI)*1.8)
			var thick = roundi(3+3*sin(t*PI))
			px(x, edge-1, 1, thick+2, 0)
			px(x, edge, 1, thick, 3 if j%8 < 2 else 2)
			px(x, edge, 1, 1, 6)
			px(x, edge+thick-1, 1, 1, 4)
			if j%8 == 2: px(x, edge+1, 1, thick-1, 4)
			if j == int(n)-gap-1: px(x-1, edge, 3, thick+1, 5)

# Icons on the four physical keycaps, in keyboard order.
const W_CAP = [0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001]
const A_CAP = [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001]
const S_CAP = [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110]
const D_CAP = [0b11110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b11110]


func keycap(x: int, y: int, icon: Array, focus: bool, pressed: bool) -> void:
	var bar := icon.is_empty()
	var w := 33 if bar else 13
	var base := y+(2 if pressed else 0)
	var rim := 6 if focus else 3
	px(x-1, base-1, w+2, 17 if not pressed else 15, 0)
	px(x, base, w, 15 if not pressed else 13, 2)
	px(x, base, w, 13, rim)
	px(x+1, base+1, w-2, 11, (5 if confirm else 4) if pressed else 1)
	var ink_id := 0 if pressed else (6 if focus else 4)
	if bar:
		px(x+6, base+8, w-12, 1, ink_id)
		for edge in [6, w-7]: px(x+edge, base+5, 1, 3, ink_id)
		return
	for row in 7:
		for col in 5:
			if int(icon[row]) & (16 >> col):
				px(x+4+col, base+3+row, 1, 1, ink_id)


func teach() -> void:
	var tick := elapsed - HINT_DELAY
	var hold := confirm or (not wrong_arrow and tick > .40 and tick < 2.15)
	var jump := not wrong_arrow and tick > 1.28 and tick < 1.93
	var screen_x := get_global_transform_with_canvas().origin.x
	var zoom_x := get_global_transform_with_canvas().x.length()
	var x := roundi(clampf(player_x, (4-screen_x)/zoom_x+48, (get_viewport_rect().size.x-4-screen_x)/zoom_x-48))-48
	var y := -36
	keycap(x+16, y-18, W_CAP, false, false)
	keycap(x, y, A_CAP, false, false)
	keycap(x+16, y, S_CAP, true, hold)
	keycap(x+32, y, D_CAP, false, false)
	px(x+53, y+4, 2, 8, 5)
	px(x+50, y+7, 8, 2, 5)
	keycap(x+63, y, [], hold, jump)
	if wrong_arrow:
		# Emphasise the movement key, never depress the wrong key in response.
		var a := .55+.45*sin(age*14)
		for edge in [y-2, y+16]: px(x+15, edge, 15, 1, 6, a)

func _draw() -> void:
	if not leaf:
		rib_ends()
		return
	membrane()
	clasp(-1)
	clasp(1)
	if hint:
		teach()
