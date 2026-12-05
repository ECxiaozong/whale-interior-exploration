extends RefCounted
var room: Node2D
var base_cfg: Dictionary

func setup(owner_room: Node2D) -> void:
	room = owner_room
	base_cfg = room.player.cfg
	room.player.cfg = base_cfg.duplicate(true)
	room.player.cfg.movement.size_tiles = .88
	room.player.cfg.movement.walk_speed = 5.7
	room.player.cfg.movement.jump_speed = 10.0
	room.player.cfg.movement.gravity = 27.0
	room.player.cfg.shrimp.reach_tiles = 2.8
	room.player._set_size(false)

func restore() -> void:
	room.player.cfg = base_cfg
	room.player._set_size(false)

func recover_player() -> void:
	room.player._respawn_at(Vector2(16.44*16,19.5*16))


func step() -> void:
	for box in room.by_kind.get("Crate", []):
		var size: Vector2 = box.get_meta("size")
		var bounds := Rect2(box.position-size*0.5,size)
		for acid: Rect2 in room.grid.acid_bounds:
			if bounds.intersects(acid):
				box.position = box.get_meta("last_safe",box.get_meta("origin"))
				box.velocity = Vector2.ZERO
				room.player._box_slides.erase(box)
				room.player._box_fall[box] = 0.0
				break
