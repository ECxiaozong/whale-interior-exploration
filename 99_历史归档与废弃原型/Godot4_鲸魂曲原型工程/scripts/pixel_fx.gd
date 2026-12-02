extends RefCounted

const COMBAT := preload("res://assets/vfx/vfx_combat_impact.tres")
const WORLD := preload("res://assets/vfx/vfx_world_magic.tres")

static func play(parent: Node2D, anim: StringName, point: Vector2) -> AnimatedSprite2D:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = COMBAT if COMBAT.has_animation(anim) else WORLD
	sprite.position = point
	sprite.z_index = 16
	if anim == &"mirror_ripple":
		sprite.offset.y = -6
	elif anim in [&"altar_white_cleanse", &"altar_purple_corrupt"]:
		sprite.offset.y = -10
	parent.add_child(sprite)
	if not sprite.sprite_frames.get_animation_loop(anim):
		sprite.animation_finished.connect(sprite.queue_free)
	sprite.play(anim)
	return sprite
