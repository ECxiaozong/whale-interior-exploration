extends RefCounted
## A separate sensing layer lets shrimp shots see jellies without changing
## the existing solid-surface ray, recoil, or contact damage mask.
const SHOT_LAYER := 64
const CYAN := Color("#66f2ff")
const CORE := Color("#fff39a")
const ICE := Color("#9ef7ff")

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

# Store the six original control points on the line. Rasterize their segments
# as square texels so diagonal strokes keep their steps even at camera zoom.
class Pixels:
	static func stroke(canvas: CanvasItem, a: Vector2, b: Vector2, color: Color, size := 1) -> void:
		var delta := (b - a).abs()
		var steps := maxi(1, ceili(maxf(delta.x, delta.y)))
		for i in range(steps + 1):
			var pixel := a.lerp(b, float(i) / steps).round()
			canvas.draw_rect(Rect2(pixel, Vector2(size, size)), color)

	static func bolt(a: Vector2, b: Vector2, frame: int, spread: float) -> PackedVector2Array:
		var side := (b - a).normalized().orthogonal()
		var path := PackedVector2Array([a.round()])
		for i in range(1, 5):
			var sign_y := 1 if (i + frame) % 2 == 0 else -1
			var bend := sign_y * spread * (0.5 + 0.25 * ((i * 2 + frame) % 3))
			path.append((a.lerp(b, i / 5.0) + side * bend).round())
		path.append(b.round())
		return path

	static func trace(canvas: CanvasItem, path: PackedVector2Array, color: Color, size := 1) -> void:
		for i in range(1, path.size()):
			stroke(canvas, path[i - 1], path[i], color, size)

static func unshaded() -> CanvasItemMaterial:
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return mat

class CounterArc extends Line2D:
	var age := 0.0
	var frame := 0

	func _physics_process(dt: float) -> void:
		age += dt
		if age >= 0.24:
			queue_free()
			return
		var next := floori(age * 30.0)
		if next != frame:
			frame = next
			points = Pixels.bolt(points[0], points[5], frame, 4.0)
			modulate.a = (0.62 if frame % 2 else 1.0) * (1.0 - 0.55 * age / 0.24)
			queue_redraw()

	func _draw() -> void:
		var side := (points[5] - points[0]).normalized().orthogonal()
		var tip := points[4] + side * (6 if frame % 2 else -6)
		Pixels.trace(self, Pixels.bolt(points[2], tip, frame + 1, 2.0), CYAN)
		Pixels.trace(self, points, CYAN, 2)
		Pixels.trace(self, points, CORE)

static func flash_between(room: Node2D, from: Vector2, to: Vector2) -> void:
	var arc := CounterArc.new()
	arc.name = "JellyShotCounterArc"
	arc.z_index = 8
	arc.material = unshaded()
	arc.width = 0.0 # The custom draw pass supplies both pixel widths.
	arc.points = Pixels.bolt(room.to_local(from), room.to_local(to), 0, 4.0)
	room.add_child(arc)

class TimedPixels extends Node2D:
	var age := 0.0
	var duration := 0.32

	func _physics_process(dt: float) -> void:
		age += dt
		if age >= duration:
			queue_free()
		else:
			queue_redraw()

class ShockBurst extends TimedPixels:
	var target := Vector2.ZERO
	var strong := false

	func _draw() -> void:
		var t := age / duration
		var frame := floori(age * 30.0)
		var radius := roundi(4.0 + (23 if strong else 15) * (1.0 - (1.0 - t) ** 2))
		# Reflect one octant of integer samples into a stepped circumference.
		# Break it into receding dashes as the charge dissipates.
		for x in range(floori(radius / sqrt(2.0)) + 1):
			if t > 0.5 and (x + frame) % 4 < floori(t * 3.0):
				continue
			var y := roundi(sqrt(float(radius * radius - x * x)))
			var size := Vector2(2, 2) if strong and t < 0.25 else Vector2.ONE
			var color := CORE if (x + frame) % 6 < 2 else CYAN
			for sx in [-1, 1]:
				for sy in [-1, 1]:
					draw_rect(Rect2(Vector2(x * sx, y * sy), size), color)
					draw_rect(Rect2(Vector2(y * sx, x * sy), size), color)

		if t < 0.58:
			for strand in (3 if strong else 2):
				var path := Pixels.bolt(Vector2.ZERO, target, frame + strand, 3.0 + 2.0 * strand)
				Pixels.trace(self, path, CORE if strand == 0 else CYAN)

		var count := 12 if strong else 8
		for i in count:
			var ray := Vector2.from_angle(TAU * i / count + PI / 8.0)
			var reach := radius + 2.0 + t * (4.0 + (i * 5) % 9)
			var tip := (ray * reach).round()
			if t < 0.55 and i % 2 == 0:
				var elbow := (ray * reach * 0.65 + ray.orthogonal() * (2 - frame % 4)).round()
				Pixels.stroke(self, ray * 4.0, elbow, CYAN)
				Pixels.stroke(self, elbow, tip, CORE)
				Pixels.stroke(self, elbow, tip - ray * 2.0 + ray.orthogonal() * 3.0, CYAN)
			var size := Vector2(2, 2) if t < 0.6 and i % 3 == 0 else Vector2.ONE
			draw_rect(Rect2(tip, size), CORE if i % 3 == 0 else ICE)

static func shock_burst(room: Node2D, jelly_pos: Vector2, hero_pos: Vector2, strong: bool) -> void:
	var burst := ShockBurst.new()
	burst.name = "JellyShockBurst"
	burst.position = room.to_local(jelly_pos).round()
	burst.target = room.to_local(hero_pos).round() - burst.position
	burst.strong = strong
	burst.duration = 0.35 if strong else 0.30
	burst.z_index = 9
	burst.material = unshaded()
	room.add_child(burst)

class BodySparks extends TimedPixels:
	func _draw() -> void:
		var frame := floori(age * 24.0)
		var radius := maxf(7.0, absf(position.y))
		for i in 3:
			var radial := Vector2.from_angle(TAU * (i / 3.0 + frame / 8.0))
			var tangent := radial.orthogonal()
			var corner := radial * radius
			Pixels.stroke(self, corner - tangent * 4.0, corner + radial * 2.0, ICE)
			Pixels.stroke(self, corner + radial * 2.0, corner + tangent, CORE)
			Pixels.stroke(self, corner + tangent, corner + tangent * 4.0 + radial * 2.0, ICE)
			draw_rect(Rect2((corner + radial * (4 + frame % 3)).round(), Vector2.ONE), CORE)

static func attach_body_sparks(hero: Node2D, duration: float = 0.36) -> void:
	var sparks := hero.get_node_or_null("HeroShockArcs") as BodySparks
	if sparks == null or sparks.is_queued_for_deletion():
		if sparks != null:
			hero.remove_child(sparks)
		sparks = BodySparks.new()
		sparks.name = "HeroShockArcs"
		sparks.z_index = 10
		sparks.material = unshaded()
		hero.add_child(sparks)
	var hull := hero.get_node_or_null("Hull") as CollisionShape2D
	if hull != null:
		sparks.position = hull.position.round()
	sparks.age = 0.0
	sparks.duration = duration
	sparks.queue_redraw()
