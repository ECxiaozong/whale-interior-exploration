extends RefCounted
## 只读浏览，绝不把浏览中的存档应用到游戏。
const Store := preload("res://scripts/save_store.gd")
const Fruit := preload("res://scripts/special_orange_art.gd")
const MURALS := [
	preload("res://assets/ui/gallery/mural_01_swallowed_harmony.png"),
	preload("res://assets/ui/gallery/mural_02_shrimp_sacrifice.png"),
	preload("res://assets/ui/gallery/mural_03_puffer_ascent.png"),
	preload("res://assets/ui/gallery/mural_04_octopus_anchor.png"),
	preload("res://assets/ui/gallery/mural_05_mirror_truth.png")]
const CREST := preload("res://assets/ui/title_crest.png")
const TABS := [["CG 画廊","Art Gallery"],["橘子收藏","Oranges"],["音乐鉴赏","Music"]]
const SONGS := ["First Light","Sunken Garden","On the Wind","Twin Pulses","Beyond the Dream",
	"Against the Tide","Sky Garden","The Ferryman","Silent Prayer"]
const FRUITS := {1:"Tidal Pearl",2:"Coral Reef",3:"Acid Glow",4:"Crystal Salt",5:"Puffer",6:"Twin Ribs",
	7:"Ghost Candle",8:"Anchor",9:"Mirror Crystal",10:"Giant Eye",11:"Whale Fossil",12:"Dawn",
	13:"Bean Sprout",14:"Acid Bubble",15:"Folding Fan",16:"Pelican Feather",17:"Eddy",18:"Tide Song",
	19:"Valve",20:"Buoyancy",21:"Reflection",22:"Tide Watch",23:"Crate",24:"Return",25:"Hourglass",
	41:"Broken Mast",43:"Gland Valley",44:"Echo",45:"Crown",46:"Falling Bell",47:"Hook",48:"Resonance",
	49:"Mural",50:"Bone Altar",51:"Windmill",52:"Chime",53:"Offbeat",54:"Centrifuge",55:"Spirit Spring",
	56:"Star Dream",57:"Clam Pearl"}
const PER_PAGE := 45
var active := false
var tab := 0
var index := 0
var enlarged := false
var unlocked := 1
var slot := 0
var collected := {}
var ids := []
var states := []
var tracks := []

func open(menu) -> void:
	active = true
	tab = 0
	index = 0
	enlarged = false
	unlocked = 1
	states.clear()
	var game = menu.screen._main
	for i in Store.SLOT_COUNT:
		var state := Store.read_slot(game._world_path,i,game._slot_base_override)
		states.append(state)
		if Store.COMPLETED in state.get("saved_unlocked_channels",[]):
			unlocked = MURALS.size()
		for room in [state.get("checkpoint_room","")] + state.get("visited_cells",{}).keys():
			unlocked = clampi(Store.infer_act_from_room(room),unlocked,MURALS.size())
	_slot(menu, maxi(0,menu.screen.first_slot(false)))
	tracks.clear()
	var audio = menu.screen._audio()
	for id in audio.clips:
		if String(audio.clips[id].path).begins_with("bgm/"):
			tracks.append(id)
	tracks.sort()

func _slot(menu, i: int) -> void:
	slot = posmod(i,Store.SLOT_COUNT)
	collected.clear()
	for id in states[slot].get("saved_special_oranges",[]):
		collected[int(id)] = true
	ids = menu.screen._main.minimap.orange_catalog(collected)
	index = 0
	for j in ids.size():
		if collected.has(ids[j]):
			index = j
			break

func _switch(menu, next: int) -> void:
	var audio = menu.screen._audio()
	if tab == 2 and audio.music != null:
		audio.music.stream_paused = false
		audio.change_music("07_sky_garden")
	if next == -1:
		active = false
		states.clear()
		return
	tab = next
	index = 0
	if tab == 1:
		_slot(menu,slot)
	elif tab == 2:
		index = maxi(0,tracks.find(audio.current_track))

func _toggle(audio) -> void:
	if tracks.is_empty():
		return
	if audio.current_track == tracks[index] and audio.music != null:
		audio.music.stream_paused = not audio.music.stream_paused
	else:
		if audio.music != null:
			audio.music.stream_paused = false
		audio.change_music(tracks[index])

func _frame(i: int) -> Rect2:
	return Rect2((34+196*i) if i < 3 else (132+196*(i-3)),75 if i<3 else 195,180,101)

func _fruit_center(i: int) -> Vector2:
	return Vector2(52+40*(i%9),115+41*floori(float(i%PER_PAGE)/9))

func handle(menu, key: int, p: Vector2, click: bool) -> void:
	var confirm := key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_E,KEY_J]
	var prev := key in [KEY_LEFT,KEY_A]
	var next := key in [KEY_RIGHT,KEY_D]
	var step := int(key in [KEY_DOWN,KEY_S])-int(key in [KEY_UP,KEY_W])
	if enlarged:
		if click or confirm or key == KEY_ESCAPE:
			enlarged = false
		else:
			index = posmod(index+step+int(next)-int(prev),unlocked)
		return
	if key == KEY_ESCAPE or (click and p.y<58 and p.x<97):
		_switch(menu,-1)
		return
	if prev or next:
		_switch(menu,posmod(tab+int(next)-int(prev),3))
		return
	if click and p.y < 58:
		for i in 3:
			if absf(p.x-(181+i*155))<74:
				_switch(menu,i)
		return
	if tab == 0:
		index = posmod(index+step,unlocked)
		enlarged = confirm
		for i in unlocked:
			if _frame(i).has_point(p):
				index = i
				enlarged = click
		return
	if tab == 1:
		if confirm:
			_slot(menu,slot+1)
		if click and p.y > 58 and p.y < 96:
			for i in Store.SLOT_COUNT:
				if absf(p.x-(98+i*115))<54:
					_slot(menu,i)
		if ids.is_empty():
			return
		index = posmod(index+step,ids.size())
		var start := index-index%PER_PAGE
		for i in range(start,mini(start+PER_PAGE,ids.size())):
			if Rect2(_fruit_center(i)-Vector2(19,19),Vector2(38,38)).has_point(p):
				index = i
		if click and p.y > 299 and p.x < 390 and ids.size()>PER_PAGE:
			var pages := ceili(float(ids.size())/PER_PAGE)
			index = posmod(start + (PER_PAGE if p.x>211 else -PER_PAGE),pages*PER_PAGE)
		return
	if tracks.is_empty():
		return
	index = posmod(index+step,tracks.size())
	if click and p.x<325 and p.x>35:
		var row := roundi((p.y-82)/28)
		if row>=0 and row<tracks.size():
			index = row
			confirm = true
	if confirm or (click and Rect2(393,256,180,54).has_point(p)):
		_toggle(menu.screen._audio())

func paint(m) -> void:
	if enlarged:
		m.draw_texture_rect(MURALS[index],Rect2(0,0,640,360),false)
		return
	m._text(m.local("< 返回","< Back"),Vector2(55,33),14,m.INK)
	for i in 3:
		var x := 181+i*155
		m._text(TABS[i][int(m.english)],Vector2(x,33),17,m.PEARL if tab==i else m.INK)
		if i == tab:
			m.draw_rect(Rect2(x-45,55,90,1),m.ICE)
			m._glint(Vector2(x,55),1)
	match tab:
		0:
			for i in MURALS.size():
				var rect := _frame(i)
				if i == index:
					m.draw_rect(rect.grow(3),m.ICE,false,2)
				if i<unlocked:
					m.draw_texture_rect(MURALS[i],rect,false)
				else:
					m.draw_rect(rect,Color("#18355caa"))
					m._text("%02d"%[i+1],rect.get_center()-Vector2(0,10),20,m.DIM)
					m._text(m.local("未解锁","Locked"),rect.get_center()+Vector2(0,16),12,m.DIM)
			m._text(m.local("随探索进度解锁    回车查看大图","Explore to unlock art    /    Enter to view"),Vector2(320,331),13,m.INK)
		1: _paint_fruit(m)
		2: _paint_music(m,m.screen._audio())

func _paint_fruit(m) -> void:
	for i in Store.SLOT_COUNT:
		var c := Vector2(98+115*i,77)
		m._text(m.local("存档 ","Slot ")+str(i+1),c,14,m.ICE if slot==i else m.DIM)
		if i == slot:
			m._glint(c-Vector2(36,0),0.9)
	m._text("%d / %d"%[collected.size(),ids.size()],Vector2(501,83),17,m.ICE)
	if ids.is_empty():
		return
	var start := index-index%PER_PAGE
	for i in range(start,mini(start+PER_PAGE,ids.size())):
		var c := _fruit_center(i)
		var tint := Color.WHITE if collected.has(ids[i]) else Color("#364e7799")
		if i == index:
			m.draw_rect(Rect2(c-Vector2(19,19),Vector2(38,38)),Color("#64daff44"))
		m.draw_texture_rect(Fruit.texture_for(ids[i]),Rect2(c-Vector2(16,16),Vector2(32,32)),false,tint)
	var id: int = ids[index]
	var found := collected.has(id)
	m.draw_texture_rect(Fruit.texture_for(id),Rect2(453,122,96,96),false,Color.WHITE if found else Color("#34496f"))
	var title: String = m.local("未收集","Not collected")
	if found:
		title = m.local(Fruit.info(id).name,FRUITS.get(id,"Orange"))
	m._text(title,Vector2(501,249),17,m.PEARL)
	m._text("#%02d"%id,Vector2(501,283),14,m.INK)
	if ids.size()>PER_PAGE:
		m._text("<     %d / %d     >"%[1+floori(float(start)/PER_PAGE),ceili(float(ids.size())/PER_PAGE)],Vector2(211,322),15,m.ICE)
	m._text(m.local("回车切换存档","Enter to change slot"),Vector2(501,322),12,m.INK)

func _song(audio, i: int, english: bool) -> String:
	var clip: Dictionary = audio.clips[tracks[i]]
	return SONGS[i] if english and i<SONGS.size() else clip.title

func _clock(seconds: float) -> String:
	return "%02d:%02d"%[floori(seconds/60),int(seconds)%60]

func _paint_music(m, audio) -> void:
	var current := tracks.find(audio.current_track)
	for i in tracks.size():
		var y := 82+i*28
		if i == index:
			m.draw_rect(Rect2(44,y-13,257,26),Color("#29649888"))
		if i == current:
			m._glint(Vector2(39,y),0.95)
		m._text("%02d"%[i+1],Vector2(70,y),12,m.ICE)
		m._text(_song(audio,i,m.english),Vector2(165,y),14,m.PEARL if i==index else m.INK)
		m._text(_clock(audio.clips[tracks[i]].duration_s),Vector2(270,y),11,m.INK)
	if audio.music == null or current < 0:
		return
	m.draw_texture_rect(CREST,Rect2(393,87,180,91),false)
	m._text(_song(audio,current,m.english),Vector2(483,203),18,m.PEARL)
	var pos: float = audio.music.get_playback_position()
	var duration: float = audio.clips[tracks[current]].duration_s
	m.draw_rect(Rect2(385,232,196,2),m.DIM)
	m.draw_rect(Rect2(385,232,196*clampf(pos/duration,0,1),2),m.ICE)
	m._text(_clock(pos)+"  /  "+_clock(duration),Vector2(483,250),12,m.INK)
	var pause: bool = current == index and not audio.music.stream_paused
	m._text(m.local("暂停","Pause") if pause else m.local("播放","Play"),Vector2(483,287),17,m.ICE)
	m._text(m.local("上下选曲    回车播放或暂停","Up / Down to select    Enter to play or pause"),Vector2(320,333),12,m.INK)
