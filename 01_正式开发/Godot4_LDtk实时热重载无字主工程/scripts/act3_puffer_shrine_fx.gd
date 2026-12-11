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
	if room.exiting:
		return
	if hero.puffer_unlocked:
		if stage != Stage.ATTUNED:
			stage = Stage.ATTUNED
			spirit.hide()
			queue_redraw()
		return
	var feet := to_local(hero.global_position)
	if stage == Stage.DORMANT:
		if absf(feet.x) > extent.x * 0.5 or feet.y < -extent.y * 0.5 - 3.0:
			return
		stage = Stage.ERUPTING
	age += delta
	if age >= 0.72:
		if not spirit.visible:
			spirit.show()
			spirit.play(&"idle")
		var rise := smoothstep(0.72, 2.42, age)
		var acid_y := extent.y * 0.5
		spirit.position = Vector2(sin(age * 2.4) * 2.5 - 4.0 * rise,
			lerpf(acid_y + 4.0, -acid_y - 8.0, rise) + sin(age * 3.0) * 2.0).round()
		glow.energy = rise * (0.50 + 0.08 * sin(age * 3.0))
		if rise >= 1.0:
			stage = Stage.OFFERING
	if stage == Stage.OFFERING and hero.body_rect().grow(4.0).has_point(spirit.global_position):
		# Use the existing altar grant so saving, flash, HUD and death/revisit
		# all agree on the unlocked ability and the dry checkpoint on the plank.
		hero.altar_spawn = room.safe_spawn(bank)
		hero.altar_touched.emit(self)
	queue_redraw()

func _draw() -> void:
	# Three back-wall reliefs: buoyancy, rising gills, backward jet.
	var tint := Color("#5c8d88") if stage == Stage.ATTUNED else Color("#34565e")
	var origin := Vector2(-77, -extent.y * 0.5 - 45)
	for i in 3:
		var p := origin + Vector2(i * 29, -4 if i == 1 else 0)
		draw_rect(Rect2(p + Vector2(1, -3), Vector2(7, 7)), tint)
		draw_rect(Rect2(p + Vector2(-1, -1), Vector2(11, 3)), tint)
		for spine: Vector2 in [Vector2(2,-5), Vector2(6,-5), Vector2(3,4), Vector2(-3,-2)]:
			draw_rect(Rect2(p + spine, Vector2(1, 2)), tint)
		draw_rect(Rect2(p + Vector2(7, -2), Vector2.ONE), Color("#b7c6a0"))
		if i == 0:
			for j in 12:
				draw_rect(Rect2(p + Vector2(j * 2 - 6, 8 + (j / 2) % 2), Vector2(2, 1)), Color("#669458"))
		elif i == 1:
			for j in 3:
				draw_rect(Rect2(p + Vector2(j * 4, 8), Vector2(1, 5)), tint)
				draw_rect(Rect2(p + Vector2(j * 4 - 1, 9), Vector2(3, 1)), tint)
		else:
			for j in 3:
				draw_rect(Rect2(p + Vector2(-4 - j * 3, (j % 2) - 1), Vector2(2, 1)), Color("#d0a775"))
			draw_rect(Rect2(p + Vector2(12, 0), Vector2(7, 1)), tint)
			draw_rect(Rect2(p + Vector2(16, -1), Vector2(2, 3)), tint)
	if stage not in [Stage.ERUPTING, Stage.OFFERING]:
		return
	var wave := fposmod(age * 1.6, 1.0)
	for side: int in [-1, 1]:
		for k in range(3):
			var ripple := Vector2(side * (4.0 + wave * extent.x * 0.38 + k * 2.0), extent.y * 0.5 + k % 2)
			draw_rect(Rect2(ripple.round(), Vector2(3, 1)), Color(0.55, 0.79, 0.35, (1.0 - wave) * 0.7))
	for i in 17:
		var rise := fposmod(age * (18.0 + i % 4) + i * 7.0, extent.y + 8.0)
		var x := sin(i * 18.7 + rise * 0.07) * extent.x * 0.35
		var at := Vector2(x, extent.y * 0.5 - rise).round()
		var ink := Color("#28403b").lerp(Color("#91ce70"), 0.4 + 0.35 * sin(age * 7.0 + i))
		draw_rect(Rect2(at, Vector2(3, 1)), ink)
		draw_rect(Rect2(at + Vector2(-1, 1), Vector2(1, 2)), ink)
		draw_rect(Rect2(at + Vector2(3, 1), Vector2.ONE), ink)
		draw_rect(Rect2(at + Vector2(0, 3), Vector2(3, 1)), ink)
