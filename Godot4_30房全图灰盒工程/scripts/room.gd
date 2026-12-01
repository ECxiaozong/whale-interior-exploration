extends Node2D

@export var room_id: String
@export var room_size: Vector2i
var data: Dictionary
var reversed := false
var sky := Color("#182833")
var ghost: GHOST
const GHOST := preload("res://scripts/whale_ghost.gd")
const COLORS := ["#36424e", "#473449", "#284751", "#523244", "#393453", "#382c42"]

func _ready() -> void:
	$Sketch.modulate = Color(0.6, 0.55, 0.58, 0.6)
	$Sketch.z_index = -3
	if get_parent() == get_tree().root:
		_open_standalone.call_deferred()
	var cam: Camera2D = $Player/Camera
	var view := get_viewport_rect().size
	var k := maxf(2.25, maxf(view.x/(room_size.x*16), view.y/(room_size.y*16)))
	cam.zoom = Vector2(k,k)

func _open_standalone() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.initial_room = room_id
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	queue_free()

func phase(value: bool) -> void:
	reversed = value
	sky = Color("#412b44") if value else Color(COLORS[int(data.act)-1])
	$Backdrop.color = sky
	if room_id == "R26":
		$SideSection.scale.y = -1 if value else 1
		$SideSection.position.y = room_size.y*16 if value else 0
		$Sketch.scale.y = $SideSection.scale.y
		$Sketch.position.y = $SideSection.position.y
	$SideSection.modulate = Color("#cc809599") if value else Color("#78809e99")
	if value and room_id != "R30" and not is_instance_valid(ghost):
		ghost = GHOST.new()
		ghost.chase_sign = 1 if room_id == "R26" else -1
		ghost.z_index = 4
		add_child(ghost)
	elif not value and is_instance_valid(ghost):
		ghost.free()
		ghost = null
	queue_redraw()

func _draw() -> void:
	if data.is_empty():
		return
	# Mirror seams and airflow arrows from the side-section remain legible behind the course.
	var rows: Array = data.ascii
	var cols := 0
	for row: String in rows:
		cols = maxi(cols,row.length())
	for y in rows.size():
		for x in str(rows[y]).length():
			var glyph: String = str(rows[y])[x]
			var point := Vector2((1+(x+0.5)*(room_size.x-2)/cols)*16,
					(1+(y+0.5)*(room_size.y-6)/rows.size())*16)
			if glyph == "m":
				draw_line(point-Vector2(14,0),point+Vector2(14,0),Color("#9091bf"),1)
			elif glyph in ["u", ">", "<"]:
				var dir := Vector2.UP if glyph == "u" else (Vector2.RIGHT if glyph == ">" else Vector2.LEFT)
				draw_line(point-dir*5, point+dir*5, Color("#79b8b4"), 1)
				draw_line(point+dir*5, point+dir+dir.orthogonal()*3, Color("#79b8b4"),1)
	for bay in $Bays.get_children():
		var pos: Vector2 = bay.position
		var feet := (room_size.y-1)*16
		draw_dashed_line(Vector2(pos.x, feet-5), pos, Color(0.6,0.86,0.91,0.42), 1, 3)
		draw_string(preload("res://assets/fonts/LXGWWenKaiLite-Medium.ttf"), Vector2(pos.x-3, feet-3), "↑",
				HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("#a6d1d3"))
	for area in $Volumes.get_children():
		if area.is_in_group("wind"):
			var rect: Vector2 = area.get_node("Shape").shape.size
			draw_rect(Rect2(area.position-rect/2,rect),Color(0.45,0.9,0.9,0.19))
			var direction: Vector2 = area.get_meta("wind_velocity")
			for i in range(0,int(rect.y),16):
				var p: Vector2 = area.position + Vector2(0,i-rect.y/2+8)
				draw_line(p, p-direction.normalized()*5+direction.normalized().orthogonal()*3,Color("#94cdc8"))
				draw_line(p, p-direction.normalized()*5-direction.normalized().orthogonal()*3,Color("#94cdc8"))
