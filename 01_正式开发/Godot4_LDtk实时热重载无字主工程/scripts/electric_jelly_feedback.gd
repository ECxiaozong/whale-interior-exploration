extends RefCounted
## A separate sensing layer lets shrimp shots see jellies without changing
## the existing solid-surface ray, recoil, or contact damage mask.
const SHOT_LAYER := 64

static func find_hit(space: PhysicsDirectSpaceState2D, from: Vector2, to: Vector2) -> Area2D:
	if from.distance_squared_to(to) <= 0.0025:
		return null
	var query := PhysicsRayQueryParameters2D.create(from, to, SHOT_LAYER)
	query.collide_with_bodies = false
	query.collide_with_areas = true
	query.hit_from_inside = true
	var hit := space.intersect_ray(query)
	var jelly := hit.get("collider") as Area2D
	if is_instance_valid(jelly) and jelly.visible and jelly.is_in_group("electric_jelly"):
		return jelly
	return null

static func flash_between(room: Node2D, from: Vector2, to: Vector2) -> void:
	var arc := Line2D.new()
	arc.name = "JellyShotCounterArc"
	arc.z_index = 8
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	arc.material = mat
	arc.width = 2.0
	arc.default_color = Color("#86d2ff")
	var side := (to - from).normalized().orthogonal()
	var pts := PackedVector2Array()
	for i in 6:
		var p := from.lerp(to, float(i) / 5.0)
		if i in [1, 2, 3, 4]:
			p += side * (3.0 if i % 2 == 0 else -3.0)
		pts.append(room.to_local(p).round())
	arc.points = pts
	var core := Line2D.new()
	core.width = 1.0
	core.default_color = Color("#fff39a")
	core.points = pts
	arc.add_child(core)
	room.add_child(arc)
	var tween := arc.create_tween()
	tween.tween_property(arc, "modulate:a", 0.0, 0.22)
	tween.tween_callback(arc.queue_free)
