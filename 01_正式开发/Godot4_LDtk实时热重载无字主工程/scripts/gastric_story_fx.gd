extends Node2D
## Tiled's marks decorate existing collisions and never own saves or lock state.
const Art = preload("res://scripts/pelican_boss_art.gd")
var hero
var rhythm
var fish := []
var sprites := []
var troughs: Array[Rect2] = []
var lines := []
var elapsed := 0.0
var bridge
var pivot := Vector2.ZERO
var falling := false
var breaches := 0
var releases := 0

static func mount(grid, map: Dictionary, player, animator) -> void:
	var fx = new()
	fx.hero = player
	fx.rhythm = animator
	fx.name = "GastricStory"
	fx.z_index = 5
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	fx.material = unlit
	var room = grid.get_parent()
	for layer in map.layers:
		if layer.name != "生理节律": continue
		for item in layer.get("objects", []):
			var kind = item.get("type", item.get("class",""))
			if kind not in ["Mast","SilverShoal","Nerve"]: continue
			var p := Vector2(item.x, item.y)
			var fields := {}
			for prop in item.get("properties", []): fields[prop.name] = prop.value
			var channel := str(fields.get("channel",""))
			match kind:
				"Mast":
					for block in room.by_kind.get("ToggleBlock", []):
						if block.channel == channel:
							if block.active_phase==1 and player.get_meta("fallen_mast","")==channel:
								fx.bridge = block
								fx.pivot = p
								fx.falling = true
								player.remove_meta("fallen_mast")
							block.paint_override = paint_mast
							block.queue_redraw()
				"SilverShoal":
					var span := clampi(int(fields.get("span",48)),32,512)
					fx.add_pool(p,span)
					if fields.get("trough",false): fx.troughs.append(Rect2(p,Vector2(span,16)))
				"Nerve":
					for candle in room.by_kind.get("PurpleCandle", []):
						var spec: Dictionary = candle.get_meta("fields")
						if spec.channel == channel:
							fx.add_line(p,item.get("polyline",[]),candle,spec.get("indicator_only",false))
							break
	if fx.lines.is_empty() and fx.fish.is_empty() and not fx.falling:
		fx.free()
		return
	grid.add_child(fx)
	if not fx.fish.is_empty():
		for i in 4: fx.sprites.append(Art.fish_tex(i))
		player.shot_impact.connect(fx.scatter)

func add_pool(p: Vector2, span: int) -> void:
	for i in (2 if span < 80 else 3):
		var home := p + Vector2(span*.5, 6+i*2)
		fish.append({"home":home,"p":home,"radius":span*.5-10,"offset":i*2.5,"air":0.0,"dir":1})

func scatter(_target: Object, impact: Vector2) -> void:
	var middle: Vector2 = (hero.body_rect().get_center()+impact)*.5
	var splashed := false
	for f in fish:
		if f.air > 0: continue
		var p: Vector2 = f.p
		if p.distance_to(impact)>48 and p.distance_to(middle)>48 and p.distance_to(hero.global_position)>50: continue
		f.air = .61
		f.launch = p.x
		f.dir = 1 if p.x < f.home.x else -1
		breaches += 1
		splashed = true
	if splashed: hero.sound("puffer_water_breach")

func add_line(origin: Vector2, path: Array, candle, receiver: bool) -> void:
	var points := PackedVector2Array()
	var last := origin
	for point in path:
		var next := origin + Vector2(point.x,point.y)
		var count := ceili(maxf(absf(next.x-last.x),absf(next.y-last.y)))
		for i in count: points.append(last.lerp(next,float(i)/count).round())
		last = next
	if not points.is_empty():
		lines.append({"points":points,"candle":candle,"receiver":receiver,"lit":false,"age":-1.0})

func _physics_process(dt: float) -> void:
	elapsed += dt
	if falling:
		if not is_instance_valid(bridge) or not bridge.is_solid or elapsed>=1.12:
			falling = false
			if is_instance_valid(bridge):
				bridge.visible = true
				if is_instance_valid(rhythm) and bridge.is_solid:
					rhythm.play("wood",.73)
					for side in [-1,1]: rhythm.flake(bridge.position+Vector2(side*bridge.box_size.x*.45,5))
		else:
			bridge.visible = false
	for f in fish:
		if f.air>0:
			f.air = maxf(0.0,f.air-dt)
			var t: float = 1.0-f.air/.61
			f.p = Vector2(lerpf(f.launch,f.home.x,t),f.home.y-148*t*(1-t))
		else:
			var angle: float = elapsed*1.15+f.offset
			f.p = f.home+Vector2(f.radius*sin(angle),sin(angle*4.0))
			f.dir = signf(cos(angle))
	for line in lines:
		if not is_instance_valid(line.candle): continue
		var lit: bool = line.candle.get_meta("lit",false)
		if lit and not line.lit and not line.receiver and elapsed>dt and is_instance_valid(rhythm):
			line.age = 0.0
			releases += 1
			rhythm.stimulate()
			hero.set_meta("fallen_mast",line.candle.get_meta("fields").channel)
		line.lit = lit
		if line.age >= 0:
			var previous: float = line.age
			line.age += dt
			if previous<1.22 and line.age>=1.22 and is_instance_valid(rhythm):
				rhythm.play("timber",.74)
				rhythm.play("wood",.81)
	queue_redraw()

func _draw() -> void:
	if falling and is_instance_valid(bridge):
		# Move only the broken spar. Physics stays exactly as restored at the doorway.
		var t := clampf((elapsed-.28)/.84,0,1)
		var length := int(bridge.box_size.x)
		var root := pivot.lerp(bridge.position-Vector2(length*.5,0),t*t)
		var step := Vector2.UP.rotated(PI*.5*t*t)
		for i in length:
			var p := root+step*i
			var band := i%37<4
			for j in range(-5,5):
				var col := Color("755035") if band else Color("532e23")
				if j==-4 or j==2: col = Color("e5aa59") if band else Color("a26131")
				draw_rect(Rect2((p+step.orthogonal()*j).round(),Vector2(2,2)),col)

	for pool in troughs:
		# Raised ends of the split wooden trough frame the shallow water.
		for side in [-1,1]:
			var edge := pool.get_center()+Vector2(side*pool.size.x*.5,-8)
			for j in 16:
				var p := edge+Vector2(-side*floorf(j*.38),j)
				draw_rect(Rect2(p-Vector2(2,0),Vector2(5,1)),Color("422623"))
				draw_rect(Rect2(p,Vector2(1,1)),Color("ac7b3b") if j%6<5 else Color("eaae58"))
		draw_rect(Rect2(pool.position+Vector2(4,13),pool.size-Vector2(8,13)),Color("4f3125"))
		draw_rect(Rect2(pool.position+Vector2(5,13),Vector2(pool.size.x-10,1)),Color("956533"))
	for f in fish:
		draw_set_transform(f.p.round(),0,Vector2(f.dir,1))
		draw_texture(sprites[int(elapsed*9)%4],Vector2(-10,-5),Color.WHITE if f.air>0 else Color(.60,.93,1,.82))
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		if f.air>.42:
			for i in 5:
				var t: float = (.61-f.air)/.19
				draw_rect(Rect2(Vector2(f.launch+(i-2)*10*t,f.home.y-6-28*t*(1-t)).round(),Vector2(2,2)),Color("91e2eb"))
	for line in lines:
		var pts: PackedVector2Array = line.points
		var pulse := fposmod(elapsed*.34,1.0)
		if not line.receiver: pulse = 1.0-pulse
		if line.lit:
			pulse = 1.0-pulse if line.receiver else line.age/1.22
		var base := Color("477279") if line.lit else Color("9d485b")
		for p in pts:
			draw_rect(Rect2(p-Vector2.ONE,Vector2(3,3)),Color("37172a"))
		for i in pts.size():
			var t := float(i)/pts.size()
			var glow := maxf(0,1.0-absf(t-pulse)*14.0)
			var p := pts[i]
			var col := base.lerp(Color("ffd391"),glow)
			draw_rect(Rect2(p,Vector2.ONE),col)
			if i%31==0 or glow>.85:
				draw_rect(Rect2(p,Vector2(2,2)),Color("d791f8").lerp(Color("fff8d5"),glow))
		var anchor: Vector2 = line.candle.position
		var beat := .5+.5*cos(elapsed*4)
		for j in 3:
			var r := 8+j*3
			draw_rect(Rect2(anchor.round()-Vector2(r,r),Vector2(r*2,r*2)),Color(.74,.35,.92,.023+.025*beat))
		if not line.lit:
			for side in [-1,1]:
				for j in 5:
					var p := anchor+Vector2(side*(9-j),-j-1)
					draw_rect(Rect2(p.round(),Vector2(2,2)),Color("915273").lerp(Color("ffc8db"),beat))
			draw_rect(Rect2(anchor.round()+Vector2(-1,-3),Vector2(3,3)),Color("ecadff"))

# Match the solid face exactly. A loose binding remains at each end after release.
static func paint_mast(block, size: Vector2, phase: int, solid: bool, _pending: bool, _flash: float) -> void:
	var horizontal := phase==1
	var span := int(size.x if horizontal else size.y)
	var base := -size*.5
	if not solid:
		if not horizontal:
			for i in 4:
				block.draw_rect(Rect2(base+Vector2(2+i*3,0),Vector2(2,3+(i*7)%8)),Color("975b33"))
		return
	var along := Vector2.RIGHT if horizontal else Vector2.DOWN
	var across := Vector2.DOWN if horizontal else Vector2.RIGHT
	var wood := ["241921","c38a43","81502e","88502c","643826","522a20","6f4023","422225","251920","171322"]
	for j in wood.size():
		block.draw_rect(Rect2(base+across*(j+2),along*span+across),Color(wood[j]))
	for i in range(4,span-1,7):
		var p := base + along*i + across*(4+(i*7)%6)
		block.draw_rect(Rect2(p,along*mini(5,span-i)+across),Color("ac6930"))
	for i: int in [2,span/2,span-6]:
		for j in 5:
			var p := base+along*(i+j)+across
			var color := Color(["201722","795d3b","cab075","806545","322126"][j])
			block.draw_rect(Rect2(p,across*13+along),color)
	if not horizontal:
		for i in span:
			var p := base+along*i+across*roundf(6+5*sin(i*.20))
			block.draw_rect(Rect2(p,Vector2(4,2)),Color("782a43"))
			block.draw_rect(Rect2(p,Vector2(2,1)),Color("e17577"))
