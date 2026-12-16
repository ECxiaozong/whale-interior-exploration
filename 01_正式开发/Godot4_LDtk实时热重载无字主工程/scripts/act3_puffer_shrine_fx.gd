extends Area2D

const SPIRIT := preload("res://assets/npc/spirits_and_skeletons/puffer_spirit.tres")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

enum Stage { DORMANT, ERUPTING, FLOATING }
var stage := Stage.DORMANT
var hero: Node2D
var room: Node2D
var extent: Vector2
var age := 0.0
var spirit := AnimatedSprite2D.new()
var glow := PointLight2D.new()

# The trial uses the same puffer/acid interaction on a painted pool. Keep the
# grid's water volume, surface height, buoyancy and rendering intact.
class AcidSurface extends Node2D:
	var hero: Node2D
	var room: Node2D
	var extent: Vector2
	var lethal: bool
	var pools: Array[Rect2] = []

	func _ready() -> void:
		var bounds := Rect2(position - extent * 0.5, extent)
		for pool: Rect2 in room.grid.acid_bounds:
			if bounds.grow(0.01).encloses(pool):
				pools.append(pool)
		if lethal:
			# This pool resolves a single fatal immersion after the actor moves.
			# Other acid pools continue to use the player's normal damage response.
			for zone in room.grid.get_children():
				if zone is Area2D and zone.is_in_group("acid") and bounds.has_point(zone.position):
					zone.remove_from_group("acid")

	func _physics_process(_delta: float) -> void:
		if room.exiting or not hero.is_physics_processing():
			return
		var body: Rect2 = hero.body_rect()
		for pool in pools:
			if hero.inflated:
				if body.grow(1.0).intersects(pool):
					hero.air_shot_ready = true
			elif lethal and body.intersects(pool):
				hero._change_health(0, "acid")
				hero._die()
				return

static func configure(pos: Vector2, size: Vector2, fields: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
	if fields.get("mode", "shrine") == "acid_surface":
		var surface := AcidSurface.new()
		surface.hero = player
		surface.room = owner_room
		surface.extent = size
		surface.lethal = fields.get("lethal", false)
		return surface
	var shrine := new()
	shrine.hero = player
	shrine.room = owner_room
	shrine.extent = size
	shrine.monitoring = false
	shrine.z_index = -1
	var pigment := CanvasItemMaterial.new()
	pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	shrine.material = pigment
	var frieze := Frieze.new()
	frieze.position = -pos + Vector2(0, 5)
	frieze.use_parent_material = true
	shrine.add_child(frieze)
	shrine.spirit.sprite_frames = SPIRIT
	shrine.spirit.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shrine.spirit.visible = false
	shrine.add_child(shrine.spirit)
	shrine.glow.texture = Atmosphere.light_texture()
	shrine.glow.texture_scale = 0.66
	shrine.glow.color = Color("#99f5b5")
	shrine.glow.energy = 0.0
	shrine.spirit.add_child(shrine.glow)
	return shrine

func _physics_process(delta: float) -> void:
	queue_redraw()
	if room.exiting:
		return
	if stage == Stage.DORMANT:
		var body: Rect2 = hero.body_rect()
		var feet := to_local(Vector2(body.get_center().x, body.end.y))
		var arrival_zone := Rect2(-extent * 0.5, extent).grow(3.0)
		if not arrival_zone.has_point(feet):
			return
		stage = Stage.ERUPTING
		hero._shake(3.4, 0.42)
		hero.sound("shrimp_break_rock", -5.0)
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, 0.42, 0.55, 0.32)
	age += delta
	if age >= 1.35:
		if not spirit.visible:
			hero.sound("puffer_water_breach", -4.0)
			spirit.show()
			spirit.play(&"idle")
		var rise := smoothstep(1.35, 2.65, age)
		var acid_y := extent.y * 0.5
		spirit.position = Vector2(sin(age * 2.4) * 2.5 - 4.0 * rise,
			lerpf(acid_y + 14.0, -acid_y - 15.0, rise) + sin(age * 3.0) * 2.0).round()
		glow.energy = rise * (0.50 + 0.08 * sin(age * 3.0))
		if rise >= 1.0:
			stage = Stage.FLOATING
	queue_redraw()

func _draw() -> void:
	if stage == Stage.DORMANT:
		return
	if age < 1.6:
		for i in 23:
			var t := age - (i % 7) * 0.075
			var x := 151 + i * 37 % 230
			var y := 34 + int(absf(x - 272) * 0.29) + int(225 * t * t)
			if t < 0 or y > 239:
				continue
			var p := Vector2(x + int(t * (i % 5 - 2) * 9), y) - position
			var w := 2 + i % 4
			draw_rect(Rect2(p, Vector2(w, w)), Color("#344e99"))
			draw_rect(Rect2(p, Vector2(w - 1, 1)), Color("#88ceff"))
	var wave := fposmod(age * 1.6, 1.0)
	for side: int in [-1, 1]:
		for k in range(3):
			var ripple := Vector2(side * (4.0 + wave * extent.x * 0.38 + k * 2.0), extent.y * 0.5 + k % 2)
			draw_rect(Rect2(ripple.round(), Vector2(3, 1)), Color(0.55, 0.79, 0.35, (1.0 - wave) * 0.7))
	for i in (18 if stage == Stage.ERUPTING else 0):
		var rise := fposmod(age * (18.0 + i % 4) + i * 7.0, 14.0)
		var x := sin(i * 18.7 + rise * 0.07) * extent.x * 0.35
		var at := Vector2(x, extent.y * 0.5 + 11.0 - rise).round()
		var ink := Color("#477552").lerp(Color("#c5ee88"), 0.55 + 0.30 * sin(age * 7.0 + i))
		draw_rect(Rect2(at, Vector2(3, 1)), ink)
		draw_rect(Rect2(at + Vector2(-1, 1), Vector2(1, 2)), ink)
		draw_rect(Rect2(at + Vector2(3, 1), Vector2.ONE), ink)
		draw_rect(Rect2(at + Vector2(0, 3), Vector2(3, 1)), ink)

# 常驻石刻单独绘制一次，浮灵演出刷新时无需重画每颗镶片。
class Frieze extends Node2D:
	const JADE := Color("#5caaae")
	const BRASS := Color("#d4a162")
	const RIM := Color("#f2da95")
	const SHADE := Color("#152638")
	const FISH := [
		"............b......b........",
		"............bh....bh........",
		".........gbbhhbbbbhhbg..g...",
		".......gbhhwwwwwwwwhhhbgh...",
		"......bhwwhhccccccchhhhhh...",
		"...g.bhwhccchhhcccccchhhcb..",
		".gbgbhwhccchcccchhcbbbbhcb..",
		"bhcbbhcccccccchcccbwwbbhccb.",
		".bhcbbccbbcccccchcbwgbbhccb.",
		"..bhcbcbhhbccccccchbbbbhhbbb",
		".bhcbbbhwbhcccccchhccccggggb",
		"bhcbbccbgbhchhhhwwwwwwwbbb..",
		".gbgbcschhwwwwwwwwwwwwwwb...",
		"....bssshwwwwggwwwwwgwwhb...",
		".....bbsshwwwwwwwwwwwhhb....",
		".....ghbbshhhhhhhhhhhbbhg...",
		"........gbbbhhbbbhbbb.......",
		"...........bhb...bhb........",
		"...........gb.....bg........",
	]
	const INKS := {"b": Color("#112334"),"h": Color("#79dce8"),"c": Color("#3483b2"),
		"w": Color("#d4f8e2"),"g": RIM,"s": Color("#32517a")}

	func cut(x: int, y: int, w: int, h: int, ink: Color) -> void:
		draw_rect(Rect2(x,y,w,h), ink)

	func _draw() -> void:
		# 三道拱龛共用一条基座。相邻纹样依次提示冲出、浮在酸面、上升。
		for panel in 3:
			var cx := 173 + panel * 69
			for x in range(-31,32):
				var arch := roundi(12 * sqrt(maxf(0,1.0 - pow(x/31.0,2))))
				var top := 122 - arch
				var dark := SHADE.darkened(.28 if absi(x) > 24 else .12)
				cut(cx+x,top,1,160-top,dark)
				cut(cx+x,top,1,1,JADE if x%9 else SHADE)
				cut(cx+x,top+1,1,2,Color("#315269"))
				cut(cx+x,top+4,1,1,BRASS.darkened(.27))
				if x%5 == 0:
					cut(cx+x,top+6,1,2,Color("#305260"))
			for side in [-1,1]:
				var end: int = cx + side*30
				cut(end-1,123,3,36,Color("#305260"))
				cut(end-1,123,1,34,JADE)
				for y in [122,124,154,157]:
					cut(end-2,y,5,1,BRASS)
				for i in 4:
					cut(end-side*(4+i),153-i*i/2,1,1+i*i/2,Color("#325669"))
			cut(cx-31,158,63,2,Color("#365068"))
			cut(cx-31,157,63,1,JADE)
			for i in range(-2,3):
				cut(cx-3+absi(i),112+i,7-2*absi(i),1,BRASS if i>0 else RIM)
			cut(cx-1,111,3,2,SHADE)
			var top_y: int = [126,131,119][panel]
			if panel==1:
				for i in range(-24,25):
					cut(cx+i,141,1,14,Color("#395630"))
					cut(cx+i,146+i%2,1,3,Color("#527534"))
			for y in FISH.size():
				for x in FISH[y].length():
					var glyph: String = FISH[y][x]
					if glyph==".":
						continue
					var ink: Color = INKS[glyph]
					if panel==1 and y>=10:
						ink = ink.lerp(Color("#699a41"),.63)
					cut(cx+x-14,top_y+y,1,1,ink)
			if panel==0:
				for i in 8:
					cut(cx-24+i,135,1,1,RIM)
					for s in [-1,1]:
						cut(cx-24+i,135+s*(5-i/2),1,1,BRASS)
			elif panel==1:
				for i in range(-24,25):
					var y := 141+roundi(sin(i*.42))
					cut(cx+i,y,1,1,Color("#d5fb8a"))
					if i%5==0:
						cut(cx+i,y+2,3,1,Color("#95c453"))
				for i in [-21,-17,17,20]:
					cut(cx+i,130+absi(i)%7,3,3,Color("#b5df6a"))
					cut(cx+i+1,131+absi(i)%7,1,1,SHADE)
			else:
				for i in [-1,0,1]:
					var px: int = cx+i*13
					var py := 141+absi(i)*3
					cut(px,py,1,9,JADE)
					for d in 4:
						cut(px-d,py+d,2,1,RIM)
						cut(px+d,py+d,2,1,RIM)
		for panel in 2:
			var cx := 207+panel*69
			cut(cx-8,133,17,6,SHADE)
			cut(cx-7,135,14,2,RIM)
			for i in 5:
				cut(cx+2+i,131+i,2,1,BRASS)
				cut(cx+2+i,140-i,2,1,BRASS)
