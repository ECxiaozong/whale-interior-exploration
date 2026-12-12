extends Area2D

const SPIRIT := preload("res://assets/npc/spirits_and_skeletons/puffer_spirit.tres")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

enum Stage { DORMANT, ERUPTING, OFFERING, ATTUNED }
var stage := Stage.DORMANT
var hero: Node2D
var room: Node2D
var extent: Vector2
var bank: String
var age := 0.0
var interact_held := false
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
	shrine.bank = str(fields.get("checkpoint_spawn", "start"))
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

func _ready() -> void:
	var fields: Dictionary = get_meta("fields")
	fields.merge({"ability": "puffer", "act": 3})

func _physics_process(delta: float) -> void:
	queue_redraw()
	if room.exiting:
		return
	var feet := to_local(hero.global_position)
	if stage == Stage.DORMANT:
		if not hero.is_on_floor() or absf(feet.x) > extent.x * 0.5 or absf(feet.y + extent.y * 0.5) > 3.0:
			return
		stage = Stage.ERUPTING
		hero._shake(3.4, 0.42)
		hero.sound("shrimp_break_rock", -5.0)
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, 0.42, 0.55, 0.32)
	age += delta
	var held := Input.is_physical_key_pressed(KEY_E)
	for device in Input.get_connected_joypads():
		held = held or Input.is_joy_button_pressed(device, JOY_BUTTON_X)
	if held and not interact_held and can_offer():
		hero.altar_spawn = room.safe_spawn(bank)
		hero.altar_touched.emit(self)
	interact_held = held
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
			stage = Stage.OFFERING
	queue_redraw()

func can_offer() -> bool:
	return stage == Stage.OFFERING and not hero.puffer_unlocked and not room.exiting and hero.body_rect().grow(14.0).has_point(spirit.global_position)

func _draw() -> void:
	_draw_chamber()
	if stage == Stage.DORMANT or stage == Stage.ATTUNED:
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
	if can_offer():
		var label := "E / X" if not Input.get_connected_joypads().is_empty() else "E"
		var p := spirit.position + Vector2(14, -15)
		draw_rect(Rect2(p, Vector2(28, 13)), Color("#102536"))
		draw_string(ThemeDB.fallback_font, p + Vector2(0, 10), label, HORIZONTAL_ALIGNMENT_CENTER, 28, 10, Color("#fff1bf"))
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


# Each mark is one glazed brick. The two eye sockets are inset over the gold.
const PUFFER_MOSAIC := [
	"       g   g   g       ",
	"       gg ggg gg       ",
	"    ggggggggggggggg    ",
	"   ggggggggggggggggg   ",
	"   ggggggggggggggggg   ",
	"pp ggggggggggggggggg pp",
	"pppgggggggmmmgggggggppp",
	" pppgggcggcccggcgggppp ",
	"  p ccccccccccccccc p  ",
	"     ccccccccccccc     ",
	"      ccccccccccc      ",
	"        ccccccc        ",
]

func _draw_puffer_mosaic() -> void:
	var corner := Vector2(166, 43)
	var palette := {"g": Color("#cc9144"), "c": Color("#c5bdae"),
		"p": Color("#b96970"), "m": Color("#a95365")}
	for row in PUFFER_MOSAIC.size():
		for col in PUFFER_MOSAIC[row].length():
			var symbol: String = PUFFER_MOSAIC[row][col]
			if not palette.has(symbol):
				continue
			var ink: Color = palette[symbol]
			var at := corner + Vector2(col*8, row*6)
			draw_rect(Rect2(at, Vector2(8,6)), ink.darkened(0.45))
			draw_rect(Rect2(at+Vector2(1,0), Vector2(7,5)), ink.darkened(0.035*((row+col)%3)))
			draw_rect(Rect2(at+Vector2(1,0), Vector2(5,1)), ink.lightened(0.23))
	draw_rect(Rect2(corner+Vector2(82,37),Vector2(20,3)),Color("#62364b"))
	var target := to_local(hero.global_position) + position
	for col in [8,14]:
		var eye := corner + Vector2(col*8+4,28)
		draw_rect(Rect2(eye-Vector2(9,9),Vector2(18,18)),Color("#806346"))
		draw_rect(Rect2(eye-Vector2(8,8),Vector2(16,16)),Color("#e8d9b9"))
		var offset := ((target-eye).limit_length(50)/16).round()
		var pupil := eye + offset
		draw_rect(Rect2(pupil-Vector2(4,5),Vector2(9,10)),Color("#233853"))
		draw_rect(Rect2(pupil-Vector2(3,4),Vector2(3,3)),Color("#faf1d6"))

func _draw_chamber() -> void:
	draw_set_transform(-position)
	_draw_puffer_mosaic()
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
		for row in carving.size():
			for col in carving[row].length():
				var glyph: String = carving[row][col]
				if glyph != " ":
					var ink := Color("#79baff") if glyph=="x" else (Color("#d9f5ff") if glyph=="e" else Color("#416fce"))
					draw_rect(Rect2(origin+Vector2(13+col*3,fish_y+row*3),Vector2(3,3)),ink)
		if panel==1:
			for wave in 12:
				draw_rect(Rect2(origin+Vector2(2+wave*4,27+wave%2),Vector2(4,2)),Color("#a5c663"))
			for bubble in 4:
				draw_rect(Rect2(origin+Vector2(5+bubble*13,36-bubble%3),Vector2(2,2)),Color("#83a556"))
		elif panel==2:
			for arrow in 3:
				var tip := origin+Vector2(10+arrow*16,26+absi(arrow-1)*3)
				draw_rect(Rect2(tip,Vector2(2,10)),jade)
				for step in 3:
					draw_rect(Rect2(tip+Vector2(-step,step),Vector2(2+step*2,1)),Color("#98c4c6"))
	draw_set_transform(Vector2.ZERO)
