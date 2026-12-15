## @playthrough_test
extends "res://scripts/test_act3_mid_puzzles.gd"
## Use a dry, flat test lane in a disposable copy of the teaching room.
const TOOLBOX := "../Tiled_鲸魂曲大世界关卡工程/搭图工具箱/03_搭互动机关/肺腔换向风/"
var objects := []
var clicks := 0

func count_clicks(id: String) -> void:
	if id == "switch_latch":
		clicks += 1

func has_solid(at: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = at
	query.collision_mask = 1
	for hit in hero.get_world_2d().direct_space_state.intersect_point(query):
		if hit.collider == gate("lung_dock"):
			return true
	return false

func place(template: String, x: float, y: float, fields := {}) -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://"+TOOLBOX+template+".tj"))
	var obj: Dictionary = doc.object
	obj.merge({"id":objects.size()+1, "x":x*16, "y":y*16}, true)
	for prop in obj.properties:
		if fields.has(prop.name):
			prop.value = fields[prop.name]
	objects.append(obj)

func fixture(x: float, y: float) -> bool:
	if game:
		game.free()
		await process_frame
	if not await start_act3("A3_15","start",Rect2i(512,864,512,288)):
		return false
	objects.append({"type":"Spawn","id":100,"x":x*16-8,"y":y*16-8,"width":16,"height":16,
		"properties":[{"name":"spawn_id","value":"trial"}]})
	var converted := Tiled.new().convert_entities(objects,{})
	objects.clear()
	if not check(not converted.is_empty() and converted.all(Tiled.valid_entity),"template conversion"):
		return false
	for layer in game.rooms.A3_15.layerInstances:
		if layer.__identifier == "Terrain":
			# 隔离双缸的实墙，让通用双位台和风扇只受本测试安排的障碍影响。
			for row in range(4, 18):
				for col in range(2, 10):
					layer.intGridCsv[row * 32 + col] = int(row == 17)
		if layer.__identifier=="Entities":
			layer.entityInstances = converted
	game.enter("A3_15","trial")
	await ticks(30)
	return check(hero.is_on_floor(),"stable spawn")

func fan_case(mode: String) -> void:
	place(mode,5,16)
	place("可控风口",3,5)
	place("可控风口",6,5,{"default_on":true})
	if not await fixture(5.5,15):
		return
	var sw = game.room.by_kind.ToggleSwitch[0]
	var fans: Array = game.room.by_kind.Act3LungFan
	var states := [false,true]
	# ANTI_CHEESE: standing on a command does not operate it.
	check(sw._in_range and not fans[0].enabled and fans[1].enabled,"prompt, no step trigger")
	for press in 2:
		var before := clicks
		key(KEY_E,true)
		await ticks(2)
		check((sw.flash>0) == (press==0 or sw.mode=="TOGGLE"),"command feedback "+mode)
		await ticks(40)
		key(KEY_E,false)
		await ticks(6)
		check(clicks-before==int(press==0 or sw.mode=="TOGGLE"),"one sound per change "+mode)
		for i in 2:
			states[i] = not states[i] if sw.mode=="TOGGLE" else sw.mode=="ON"
			var flow := Vector2(0,-8) if states[i] else Vector2.ZERO
			check(fans[i].enabled==states[i] and fans[i].is_in_group("wind")==states[i] and fans[i].get_meta("wind_velocity")==flow,"one press per hold "+mode)
	await walk(8.0)
	check(not sw._in_range and hero.interaction_target()==null,"leave prompt")

func ride(vertical: bool, obstruction: bool) -> void:
	var ceiling := vertical and obstruction
	place("垂直双位台" if vertical else "水平双位台",4,12,{"initial_state":"B" if ceiling else "A"})
	place("双位台拉杆",4.5 if vertical else 5.5,11)
	if vertical:
		place("双位台拉杆",4.5,12)
	if ceiling:
		objects.append({"id":80,"type":"GlassWall","width":32,"height":16,"x":4*16,"y":10.55*16})
	elif obstruction:
		objects.append({"id":80,"type":"GlassWall","width":16,"height":16,"x":7*16,"y":12*16})
	if not await fixture(5,12.95 if ceiling else 11.5):
		return
	var platform := gate("lung_dock")
	var start: Vector2 = hero.position
	var origin := platform.position
	var trip := Vector2(0,16) if vertical else Vector2(32,0)
	check(platform.travel==trip and platform.can_depart() and hero.interaction_target()!=null,"adjacent A/B")
	for i in 4:
		await interact()
		check(not platform.can_depart() and platform.progress>0 and platform.progress<1,"in transit")
		await interact()
		await ticks(55)
		var offset := trip if i%2==0 and not obstruction else Vector2.ZERO
		check(platform.position==origin+offset and platform.can_depart(),"exact stop")
		var ghost := platform.position + trip*(1.0-2.0*platform.progress)
		check(has_solid(platform.position) and not has_solid(ghost),"only real stop collides")
		check(hero.position.distance_to(start+offset)<1.5 and hero.is_on_floor(),"rider "+str(vertical)+" "+str(obstruction)+" "+str(i)+" delta="+str(hero.position-start))
		if obstruction:
			break

func run() -> void:
	root.get_node("AudioManager").effect_played.connect(count_clicks)
	for mode in ["仅开风扇","仅关风扇","切换风扇"]:
		await fan_case(mode)
	await ride(false,false)
	await ride(true,false)
	await ride(false,true)
	await ride(true,true)
	await finish_act3("LUNG_CONTROLS")
