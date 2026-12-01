extends Node2D

const INKS := {"blocked": Color("#9badbb"), "jump": Color("#eaf4f3"), "shot": Color("#53ede1"), "breach": Color("#ffc66a"), "puff": Color("#ffc66a"), "hurt": Color("#ff686e")}
var points: Array[Dictionary] = []
var active := false
var kind := ""
var origin := Vector2.ZERO
var apex := Vector2.ZERO
var farthest := Vector2.ZERO
var peak := 0.0
var span := 0.0
var rest_ticks := 0
var landed := false
var interrupted := false
var breach_height := 0.0
var waterline := 0.0
var measuring_breach := false

func begin(event: String, feet: Vector2) -> void:
	if event == "hurt":
		_point(feet - Vector2(0, 6), INKS.hurt)
		queue_redraw()
		return
	kind = event
	origin = feet
	apex = feet
	farthest = feet
	peak = 0.0
	span = 0.0
	landed = false
	interrupted = false
	rest_ticks = 0
	active = true
	if event == "breach":
		measuring_breach = true
		waterline = feet.y
		breach_height = 0.0
	_point(feet, INKS[event])

func _point(at: Vector2, ink: Color) -> void:
	points.append({"p": at, "color": ink})
	if points.size() > 720:
		points.pop_front()

func sample(p) -> void:
	var feet: Vector2 = p.position
	if measuring_breach:
		breach_height = maxf(breach_height, (waterline - feet.y) / p.tile)
		if p.velocity.y >= 0.0 and feet.y < waterline or p.is_on_floor():
			measuring_breach = false
	if not active:
		return
	if landed:
		rest_ticks = rest_ticks + 1 if p.is_on_floor() and p.velocity.length() < 1.0 else 0
		if rest_ticks >= 3:
			active = false
		return
	if feet.y < apex.y:
		apex = feet
	if absf(feet.x - origin.x) > absf(farthest.x - origin.x):
		farthest = feet
	peak = (origin.y - apex.y) / p.tile
	span = absf(origin.x - farthest.x) / p.tile
	if points.is_empty() or feet.distance_to(points.back().p) >= 2.0:
		var ink: Color = INKS.puff if p.inflated and kind != "shot" else INKS[kind]
		_point(feet, ink)
	landed = p.is_on_floor() and p._pulse_left == 0 and not p.frozen_this_tick
	queue_redraw()

func interrupt() -> void:
	interrupted = true
	active = false
	measuring_breach = false
	queue_redraw()

func _draw() -> void:
	for sample_point in points:
		draw_rect(Rect2(Vector2(sample_point.p).round(), Vector2(2, 2)), sample_point.color)
	if kind.is_empty():
		return
	var ink: Color = INKS[kind]
	if origin.y != apex.y:
		draw_dashed_line(origin, Vector2(origin.x, apex.y), Color(ink, 0.65), 1, 2)
	if apex.x != origin.x:
		draw_dashed_line(Vector2(origin.x, apex.y), apex, Color(ink, 0.65), 1, 2)
	draw_line(apex + Vector2(-3, 0), apex + Vector2(3, 0), ink)
	draw_line(farthest + Vector2(0, -3), farthest + Vector2(0, 2), ink)
