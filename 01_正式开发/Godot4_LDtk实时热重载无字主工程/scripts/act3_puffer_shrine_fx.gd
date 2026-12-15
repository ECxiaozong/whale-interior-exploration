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

static func configure(_pos: Vector2, size: Vector2, fields: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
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
	_draw_chamber()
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


func _draw_chamber() -> void:
	draw_set_transform(-position)
	var slate := Color("#254454")
	var jade := Color("#537873")
	# Stepped mineral seams suggest a folded tail against the native cave tiles.
	for side: int in [-1,1]:
		for step in 8:
			draw_rect(Rect2(28+step*4,142+side*(8-step)*3,5,3),slate)
	# Three stone panels share a silhouette and a left-to-right reading order.
	for panel in 3:
		var origin := Vector2(147 + panel*69, 113)
		var fish_y := 17 if panel==1 else (4 if panel==2 else 12)
		var carving := ["   x x   ", "  xxxxx  ", "x xoooex ", "xxxooooxx", "  xxxxx  ", "   x x   "]
		if panel == 1:
			draw_rect(Rect2(origin + Vector2(2, 26), Vector2(50, 18)), Color("#426724"))
			draw_rect(Rect2(origin + Vector2(2, 40), Vector2(50, 4)), Color("#36571e"))
		for row in carving.size():
			for col in carving[row].length():
				var glyph: String = carving[row][col]
				if glyph != " ":
					var ink := Color("#79baff") if glyph=="x" else (Color("#d9f5ff") if glyph=="e" else Color("#416fce"))
					if panel == 1 and row >= 3:
						ink = Color("#74a852") if glyph == "x" else Color("#649347")
					draw_rect(Rect2(origin+Vector2(13+col*3,fish_y+row*3),Vector2(3,3)),ink)
		if panel==0:
			# 左侧喷流与右指箭头同时出现，表明反冲方向与射向相反。
			for step in 5:
				draw_rect(Rect2(origin+Vector2(1+step*2,20),Vector2(2,2)),Color("#ffcf75"))
				draw_rect(Rect2(origin+Vector2(1+step*2,15+step),Vector2(2,1)),Color("#ff975d"))
				draw_rect(Rect2(origin+Vector2(1+step*2,26-step),Vector2(2,1)),Color("#ff975d"))
			draw_rect(Rect2(origin+Vector2(41,19),Vector2(16,3)),jade)
			for step in 5:
				draw_rect(Rect2(origin+Vector2(51+step*2,14+step),Vector2(2,13-step*2)),jade)
		elif panel==1:
			# A stepped meniscus crosses the belly; the green silhouette continues below it.
			for strip in 5:
				var surface_y := 26 if strip % 2 == 0 else 25
				draw_rect(Rect2(origin + Vector2(2 + 10 * strip, surface_y), Vector2(10, 2)), Color("#b7ed62"))
			for bubble in [Vector2(5, 22), Vector2(9, 18), Vector2(43, 21), Vector2(47, 16)]:
				draw_rect(Rect2(origin + bubble, Vector2(2, 2)), Color("#c8f580"))
			for fleck in [Vector2(7, 37), Vector2(30, 40), Vector2(46, 34)]:
				draw_rect(Rect2(origin + fleck, Vector2(2, 2)), Color("#8eb953"))
		elif panel==2:
			for arrow in 3:
				var tip := origin+Vector2(10+arrow*16,26+absi(arrow-1)*3)
				draw_rect(Rect2(tip,Vector2(2,10)),jade)
				for step in 3:
					draw_rect(Rect2(tip+Vector2(-step,step),Vector2(2+step*2,1)),Color("#98c4c6"))
	draw_set_transform(Vector2.ZERO)
