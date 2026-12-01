"""Authoring source for the six-act Whale Requiem map. Distances are in tiles."""
import json
from requiem_instruments import SONGS
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
rooms = []
by_id = {}
W, H, F = 38, 24, 16


def room(key, name, act, hint, *, floor=F, width=W, start=None, end=None):
    global r, grid
    r = dict(id=key, name=name, act=act, hint=hint, cols=width, rows=H, entities=[], decos=[])
    grid = [list('.' * width) for _ in range(H)]
    rooms.append(r)
    by_id[key] = r
    r['terrain'] = grid
    rect(0, floor, width, H-floor, 'S' if act in (1, 2, 4) else 'H')
    rect(0, 0, width, 1, 'S')
    spawn('in', 2, floor-1 if start is None else start)
    spawn('out', width-4, floor-1 if end is None else end)
    return r


def rect(x, y, w, h, tile):
    for row in grid[y:y+h]:
        row[x:x+w] = [tile] * w


def pit(x, width):
    rect(x, F, width, H-F, '.')


def ledge(x, y, w):
    rect(x, y, w, 1, '-')


def entity(kind, x, y, w=1, h=1, key=None, **props):
    item = dict(id=key or f'{kind}_{len(r["entities"])}', type=kind, x=x,y=y,w=w,h=h,props=props)
    r['entities'].append(item)
    return item


def spawn(key,x,y):
    entity('spawn',x,y,key=key)


def gate(x, channel, count=1, flag=None):
    return entity('gate',x,1,1,F-1,channel=channel,requireCount=count,latch=True,
                  **({'flag':flag} if flag else {}))


def plate(x,ch,delay=1.5):
    entity('pressure_plate',x,F-1,2,1,channel=ch,delay=delay)


def altar(x, ability):
    entity('checkpoint',x,F-3,2,3,ability=ability)


def candle(x,y,ch):
    entity('candle',x,y,1,1,channel=ch)


def wind(x,y,w,h,d,s,**opts):
    entity('wind',x,y,w,h,dir=d,strength=s,**opts)


def lever(x,y,ch):
    entity('lever',x,y,1,2,channel=ch)


def lore(x,y,text):
    entity('lore',x,y,2,2,text=text)


def door(source, target, x, y, spawn_id='in', h=4, **props):
    src, dst = by_id[source], by_id[target]
    src['entities'].append(dict(id='to_'+target,type='exit',x=x,y=y,w=1,h=h,
        props=dict(toRoom=target,toSpawnId=spawn_id,label=dst['name'],**props)))


room('daybreak','一线天光',1,'海水退下以后，白布还在风里动。沿着光往里走。')
lore(9,14,'白布的一角系在门牙上。外头是海，里面也听得见浪。')
ledge(14,14,5); ledge(21,12,4); ledge(27,10,5)
room('ivory','象牙钟摆',1,'牙根相合时，等它吐出一口气。牙间有落脚的小骨台。')
entity('teeth',12,9,2,7,period=4.8)
ledge(10,15,6)
entity('teeth',24,8,3,8,period=5.4,phase=.45)
ledge(22,15,7)
room('skylight','仰望颅窗',1,'壁上那扇高窗里，有一团光在睡觉。')
ledge(6,14,4); ledge(11,12,4); ledge(16,10,5); ledge(23,8,5)
rect(21,3,13,1,'H'); lore(24,6,'玻璃背面有一只合拢的眼睛。它在做谁的梦？')
room('tongue','退潮的舌脊',1,'退路在蠕动。把骨箱留在凹下去的齿印上。')
entity('tongue',3,14,7,2); entity('bone_box',13,15); plate(20,'bite'); gate(29,'bite')
room('votive','献鲸行列',1,'壁上每一双手都向上托着什么。')
pit(15,3); pit(24,4); ledge(22,14,3); lore(10,14,'第一排的人举起灯。第二排的人把鲸推离了水。')

room('ballast','搁浅的救生艇',1,'漂下来的骨箱能固定船闸。船腹里的两段断桥高度不同。',width=64)
entity('bone_box',10,15); plate(16,'boat'); gate(25,'boat')
pit(32,4); ledge(29,14,4); pit(43,8); ledge(43,15,3); ledge(48,14,3)
lore(53,14,'救生艇底刻着两个名字。一个被海水泡开，一个被小刀刮掉。')

room('carapace','第一祭坛 · 空壳',2,'靠近熄灭的祭坛。虾光会被硬骨送回来。')
altar(10,'shrimp'); rect(18,16,7,1,'H'); rect(24,11,1,5,'B'); candle(23,15,'first')
room('wicks','双芯灯窟',2,'两根灯芯连向同一扇门。虾光可以穿过灯火。')
candle(11,15,'wick'); candle(24,13,'wick'); ledge(20,14,7); gate(31,'wick',2)
room('gunwale','留枪断崖',2,'救生圈比崖沿低。让身体先落下，再向来路射击。',end=17)
ledge(7,14,4); ledge(10,12,6); pit(13,10); rect(23,16,15,2,'.'); rect(9,16,4,1,'H'); ledge(21,17,6)
room('brine','盐的重量',2,'把盐送进酸池。留意被液面托起的木板。卡住时按 R 复位。')
pit(14,10); rect(13,16,1,2,'H'); entity('salt_block',11,15,1,1,channel='brine')
entity('acid',14,20,10,4,channel='brine',risePerSalt=4)
entity('float_platform',18,19,5,1,channel='brine'); gate(28,'brine')
room('duet','一枪双响',2,'两枚踏印只为彼此保留一拍。贝壳上有一处擦亮的枪痕。')
plate(10,'duet'); plate(19,'duet'); entity('bone_box',16,15); gate(29,'duet',2)['props']['impactWindow']=1.5
room('umbra','熄灯人的暗廊',2,'墙缝里漏出一线橘色。循着烛烟找路。')
entity('fake_wall',13,11,3,5); candle(18,15,'dark'); gate(29,'dark')
ledge(7,14,4); ledge(11,12,4); lore(26,14,'守灯人把橘核藏在舌下，等一个永远不会来的春天。')
room('sluice','胃底分洪堰',2,'下层是酸，上层的肋骨能把你送过断口。')
pit(16,6); entity('acid',16,19,6,5); rect(10,14,6,2,'H'); ledge(19,13,3); ledge(24,12,5)
entity('spike',16,21,6,2)
entity('acid_rain',28,6,2,10,period=5,phase=.35,duty=.28)

room('ossuary','搁骨潮仓',2,'两座仓各有一根灯芯。断桅的背光侧还有一道裂缝。',width=70)
candle(10,15,'ballast'); rect(14,13,1,3,'B'); entity('acid_rain',22,7,3,9,period=5,duty=.3)
rect(27,16,8,1,'H'); pit(35,8); ledge(40,15,4)
rect(46,16,6,1,'H'); ledge(49,12,9); candle(55,11,'ballast')
gate(61,'ballast',2); lore(63,14,'第二根灯芯照亮了一排鲸肋，每一根上都拴着船缆。')

room('bellows','第二祭坛 · 风铃',3,'按 E 鼓起或收身。圆滚滚的身体会把风接住。')
altar(10,'puffer'); wind(16,5,5,11,'up',1); ledge(21,9,8); lore(23,7,'没有风时，肋骨也在轻轻响。')
room('inbreath','一吸一呼',3,'跟风抬升，到了横向支流再向右。',end=7)
wind(10,4,5,12,'up',1.15); wind(14,3,17,6,'right',.8)
ledge(16,11,5); rect(25,8,13,8,'H')
room('isthmus','一格咽峡',3,'鼓起可以撑开瓣膜。走进一格高的骨环，要收身。')
entity('valve',12,10,1,6,channel='valve'); gate(31,'valve')
rect(17,3,8,12,'H'); rect(14,1,14,2,'S')
room('stillair','无风之渊',3,'深处没有风。起跳后鼓起，越过最高点再向后开钳。',end=19)
pit(12,16); rect(28,16,10,4,'.'); rect(7,14,5,2,'H'); ledge(25,19,3); entity('spike',16,22,10,2)
room('cistern','清水双槽井',3,'白布挂在深槽上。先收身沉底，等气泡超过头顶再鼓起。',end=9)
pit(8,7); rect(8,18,7,6,'H'); entity('water',8,15,7,3)
pit(19,9); rect(19,22,9,2,'H'); entity('water',19,13,9,9)
rect(28,10,10,6,'H'); ledge(14,15,4)
room('trachea','三通旁路',3,'膨起的身体正好堵住侧孔。看另一支气流怎样托起骨箱。')
entity('vent',11,14,2,2,channel='fork',latch=True)
wind(15,12,11,4,'right',.4,channel='fork'); entity('bone_box',17,15)
plate(24,'cargo',3); gate(31,'cargo')
room('reed','逆风簧片',3,'顺风时张开，逆风时收拢。窄台是两次呼吸的间隔。')
pit(13,7); wind(10,8,12,8,'right',1); wind(24,10,9,6,'left',1.15)
ledge(18,15,4); rect(23,14,4,2,'H')

room('airlocks','呼吸交换室',3,'浅囊的风要经过两片肉瓣，最后才抵达深水槽。',width=74,end=8)
entity('valve',10,10,1,6,channel='septa'); rect(13,3,8,12,'H')
entity('vent',26,14,2,2,channel='septa',latch=True); gate(32,'septa',2)
pit(37,11); rect(37,22,11,2,'H'); entity('water',37,14,11,8)
rect(48,11,8,5,'H'); pit(56,7); wind(54,6,9,7,'right',.85); ledge(60,12,5)
rect(66,9,8,7,'H')

room('diastole','第三祭坛 · 余脉',4,'按住 Shift 贴住粗糙面，W/S 攀爬。天花上仍可横移。')
altar(9,'octopus'); rect(20,9,2,7,'S'); rect(20,8,8,1,'S')
room('histology','四壁切片',4,'白骨弹响，软肉吞光。覆着湿膜的两面都握不牢。')
rect(10,13,2,3,'H'); rect(16,11,2,5,'S'); rect(20,16,5,1,'H'); rect(23,12,2,4,'H'); rect(29,10,2,6,'S')
entity('slick',23,12,2,4,hard=True); entity('slick',29,10,2,6,hard=False)
wind(25,6,4,10,'up',1.2)
room('systole','收缩期',4,'听两次心跳，再踏上外移的心壁。浅色血痂只能踩一次。')
pit(11,16); entity('moving_platform',10,16,5,1,axis='x',distance=6,period=4)
entity('crumble_platform',19,14,4,1,delay=1.4); entity('moving_platform',24,13,4,1,axis='y',distance=2,period=3)
ledge(13,19,4); ledge(18,18,4); ledge(23,16,4)
entity('teeth',31,7,2,9,period=4,duty=.35); ledge(30,15,5)
room('hatch','钉死的舱底',4,'铁环只会晃动。吸住它，在不松手时借一次后坐力。',end=19)
rect(13,16,5,8,'.'); entity('trapdoor',13,16,5,1,channel='hatch',flag='hatch')
rect(13,20,25,4,'H'); rect(18,17,20,3,'.'); rect(24,16,14,1,'S')
room('foreign','锚塞气道',4,'锈锚后面压着整整一肺风。它与那块门板有相同的铁环。',end=6)
entity('heavy_anchor',13,13,3,3,channel='anchor',flag='anchor')
wind(15,3,6,13,'up',1.25,active=False,channel='anchor')
rect(23,7,15,9,'H')
room('socket','凹槽里的骨栓',4,'骨箱右边是死角。用吸盘贴住，朝后走三步。')
entity('bone_box',19,15); rect(20,13,2,3,'S')
plate(14,'drag'); gate(29,'drag'); rect(16,11,4,1,'S')
room('rafters','倒悬的钟舌',4,'拉杆生在横梁底下。贴上去，沿天花找到它。')
rect(12,9,16,1,'S'); rect(12,10,1,6,'S')
rect(18,16,10,1,'H'); entity('spike',15,15,4,1); lever(21,10,'bell'); gate(30,'bell')

room('counterweight','送葬船的配重',4,'浅沟里的箱子必须留在手边。贴住它，向来路开钳。',width=70)
entity('bone_box',16,15); pit(18,3); plate(23,'ferry',3); gate(30,'ferry')
rect(37,16,10,1,'H'); entity('bone_plug',43,14,1,2,channel='flue')
wind(45,4,7,12,'up',1.1,channel='flue',active=False)
rect(54,16,10,1,'H'); rect(53,8,2,8,'S'); rect(53,7,9,1,'S'); lever(58,8,'endbell'); gate(65,'endbell')

room('lookingglass','镜湖初照',5,'',floor=12,start=11,end=11)
rect(9,12,20,12,'.'); entity('mirror_platform',9,12,20,1)
room('afterimage','镜背的火种',5,'水下的灯芯还冷着。抬起枪，对准它在空气里的位置。',floor=12)
rect(8,16,18,8,'.'); entity('mirror_line',8,15,18,1); candle(18,19,'violet'); gate(30,'violet')
rect(10,12,14,2,'H')
room('countercurrent','反写的呼吸',5,'下层白骨吹出的风，正托住上层的梦。',floor=12,end=5)
rect(9,14,12,10,'.'); entity('mirror_line',9,13,12,1); wind(10,15,8,9,'down',1.3)
rect(24,6,14,6,'H'); ledge(18,8,5)
room('palimpsest','三灵校音',5,'堵住镜口，攀上软梁，点亮悬灯。三条脉络在闸门相遇。',floor=14)
entity('vent',8,12,2,2,channel='choir',latch=True)
rect(18,14,8,1,'H'); rect(15,7,2,7,'S'); rect(15,6,10,1,'S'); lever(19,7,'choir')
rect(24,16,6,8,'.'); entity('mirror_line',24,15,6,1); candle(26,17,'choir'); gate(32,'choir',3)
room('negative','骨的负形',5,'发亮的是镜下的骨缝。试着在它的倒影上借力，再回到上层。',width=68,floor=12,end=8)
rect(10,12,18,12,'.'); entity('mirror_platform',10,12,8,1)
entity('mirror_wall',21,6,1,10); ledge(25,11,5)
rect(35,12,8,1,'H'); rect(42,4,2,8,'S'); lever(43,2,'nerve')
rect(48,9,20,3,'H'); gate(58,'nerve')

room('somnus','沉梦之核',5,'神像没有眼睛。整条鲸替它做了一个梦。')
ledge(12,14,4); ledge(18,12,4); entity('brain',24,12,3,4,flag='awakened',requires=['memory_5'])
lore(11,14,'最后一排的人松开了手。鲸从来没有回到海里。')

# The flight follows physical landmarks in reverse. East is now behind the player.
return_route = [
 ('unwrite','剥落的颅窗','skylight','光从裂纹里向内倾倒。',None),
 ('lastbeat','最后一次收缩','systole','章鱼在你背后握紧了心壁。','octopus'),
 ('brokenreed','肋骨风暴','reed','河豚迎着气流鼓起，拦住了那颗头颅。','puffer'),
 ('drydock','干涸的盐坞','brine','酸海退尽，盐粒像雪一样往上飞。',None),
 ('lastshot','空壳的回音','carapace','一声熟悉的钳响从背后传来。','shrimp'),
 ('outlight','鲸口以外','daybreak','对着系白布的门牙，打出最后一发光。',None)]
for key,name,origin,hint,echo in return_route:
    src=by_id[origin]
    room(key,name,6,hint)
    r['origin']=origin
    # Re-use the outbound tile map, then fracture it for the westbound route.
    r['terrain']=grid=[row.copy() for row in src['terrain']]
    r['entities'][0]['x']=34
    r['entities'][1]['x']=2
    if key=='unwrite':
        rect(15,10,7,1,'.'); pit(16,3)
    if key=='lastbeat':
        entity('crumble_platform',22,15,6,1,delay=1.8)
        entity('moving_platform',16,15,5,1,axis='y',distance=2,period=4)
        ledge(10,16,5)
    if key=='brokenreed':
        wind(10,9,15,8,'left',1.3); ledge(14,16,6)
    if key=='drydock':
        rect(14,19,10,5,'H'); ledge(14,17,4); ledge(21,17,3)
    if key=='lastshot':
        rect(24,11,1,5,'.'); entity('crumble_platform',14,14,6,1,delay=1)
    if echo: entity('spirit_echo',19,4,2,15,ability=echo)
    if key=='outlight': entity('final_tooth',2,10,2,6,requires=['echo_octopus','echo_puffer','echo_shrimp'])
    entity('whale_head',31,7,3,2,dir='left',speed=3.25)

main=rooms.copy()
# Optional gallery rooms have two entrances on the main route. The mural solves a
# local circuit and opens its second doorway; the first door always leads home.
galleries=[
 ('orchard','鲸腹橘圃','umbra','gunwale',2,'曾有人在这里种过橘树。','orange'),
 ('knuckle','齿冠密室','skylight','tongue',1,'在硬骨井里能听见隔壁的浪。','tooth'),
 ('lantern','引魂灯舱','brine','sluice',2,'盐渍剥落处露出点灯人的手印。','lantern'),
 ('gill','消失的鳃弓','reed','bellows',3,'鲸没有鳃。是谁给它刻了这扇门？','fish'),
 ('plumb','测深人之井','cistern','trachea',3,'麻绳上的结记着当年的水深。','anchor'),
 ('mooring','无人系泊地','foreign','rafters',4,'钉孔连成一张没有归期的船票。','boat'),
 ('coil','螺旋耳蜗','histology','diastole',4,'沿着螺线，第一次心跳仍困在中央。','shell'),
 ('regalia','无面神座','afterimage','countercurrent',5,'神像跪在鲸的影子面前。','crown'),
 ('observatory','潮汐观测所','palimpsest','lookingglass',5,'水手替合眼的鲸记下月相。','moon'),
 ]
for n,(key,name,a,b,act,hint,pattern) in enumerate(galleries):
    room(key,name,act,hint)
    r['optional']=True
    entity('mural',25,12,3,4,pattern=pattern,flag='rubbing_'+key)
    lore(27,14,hint)
    if key=='orchard':
        entity('fake_wall',10,9,3,7); entity('orange',16,14,1,2)
    elif key=='knuckle':
        rect(10,15,3,1,'H'); ledge(14,13,3); ledge(18,11,5)
        rect(16,2,1,7,'H'); rect(21,2,1,7,'H'); ledge(13,4,3); lore(13,2,'从井顶望出去，骨头的另一面也有日出。')
    elif key=='lantern':
        candle(13,15,'lamp'); candle(20,13,'lamp'); ledge(18,14,5); gate(24,'lamp',2)
    elif key=='gill':
        pit(13,10); wind(12,10,12,7,'right',.75); ledge(12,18,5); ledge(18,19,3)
    elif key=='plumb':
        pit(10,9); rect(10,21,9,3,'H'); entity('water',10,14,9,7); ledge(17,12,5)
    elif key=='mooring':
        entity('bone_box',11,15); pit(15,3); plate(20,'weight'); gate(24,'weight')
    elif key=='coil':
        rect(14,7,1,9,'S'); rect(14,7,7,1,'S'); rect(16,16,7,1,'H'); ledge(20,13,3); ledge(21,10,2); lever(17,8,'coil'); gate(23,'coil')
    elif key=='regalia':
        pit(11,12); entity('mirror_platform',11,16,12,1)
    else:
        rect(11,12,1,4,'B'); entity('valve',18,12,1,4,channel='breath')
    # The entry is a deliberate Up/F interaction so it never interrupts a jump.
    source=by_id[a]; dest=by_id[b]
    for src,side,port in [(source,'in',14 if key=='orchard' else 5),(dest,'out',7)]:
        floor=next(i for i,row in enumerate(src['terrain'][1:],1) if row[port] in 'SH') 
        src['entities'].append(dict(id='return_'+key,type='spawn',x=port+1,y=floor-1,w=1,h=1,props={}))
        door(src['id'],key,port,floor-3,side,3,manual=True,secret=True,
             requires=[] if side=='in' else ['rubbing_'+key])
    door(key,a,0,10,'return_'+key,7)
    door(key,b,37,10,'return_'+key,7,requires=['rubbing_'+key])

requires={'airlocks':['memory_3'],'counterweight':['memory_4'],'carapace':['shrimp'],'bellows':['puffer'],'diastole':['octopus'],
          'hatch':['hatch'],'foreign':['anchor'],'somnus':['awakened'],
          'lastbeat':['echo_octopus'],'brokenreed':['echo_puffer'],'lastshot':['echo_shrimp']}
for i,src in enumerate(main):
    key=src['id']; returning=src['act']==6
    if i+1<len(main):
        target=main[i+1]['id']
        y=next(e['y'] for e in src['entities'] if e['id']=='out')
        door(key,target,0 if returning else src['cols']-1,max(1,y-4),'in',5,
             requires=requires.get(key,[]))
    if i and not returning:
        y=src['entities'][0]['y']
        door(key,main[i-1]['id'],0,max(1,y-3),'out',4)

for upstream,downstream,ability in [('knuckle','diastole','octopus'),('orchard','bellows','puffer')]:
    distant=by_id[downstream]
    distant['entities'].append(dict(id='shaft_return',type='spawn',x=24,y=14,w=1,h=1,props={}))
    door(downstream,upstream,24,12,'out',4,manual=True,secret=True,requires=[ability])
    door(upstream,downstream,31,12,'shaft_return',4,manual=True,secret=True,requires=[ability])

for key, destinations in {
    'airlocks':'消失的鳃弓或测深人之井', 'counterweight':'螺旋耳蜗或无人系泊地',
    'somnus':'无面神座或潮汐观测所'}.items():
    by_id[key]['memoryHint']='还缺一段鲸歌。去'+destinations+'修复遗迹，任选其一。'

# Regional routes are drawn as continuous runs, with the gallery shortcuts below.
for act in range(1,7):
    group=[room for room in rooms if room['act']==act and not room.get('optional')]
    for j,entry in enumerate(group):
        entry.update(worldX=sum(item['cols'] for item in (group[:j] if act!=6 else group[j+1:])),worldY=(act-1)*H*2)
    for j,entry in enumerate(room for room in rooms if room['act']==act and room.get('optional')):
        entry.update(worldX=j*W,worldY=(act-1)*H*2+H)
for r in rooms:
    song=SONGS.get(r['id'])
    if song:
        r['instrument']=song
        flag='rubbing_'+r['id']
        if not r.get('optional'):
            port=next(e for e in r['entities'] if e['type']=='exit' and not e['props'].get('manual') and e['x']==r['cols']-1)
            port['props'].setdefault('requires',[]).append(flag)
            y=next(e['y'] for e in r['entities'] if e['id']=='out')
            r['entities'].append(dict(type='mural',id='instrument',x=r['cols']-6,y=y-2,w=3,h=3,
                                      props=dict(flag=flag)))
    r['terrain']=[''.join(row) for row in r['terrain']]
project=dict(format='whaleforge',version=1,tileSize=16,name='鲸魂曲 · Whale Requiem',
    campaign=dict(id='whale-requiem-full',startRoom='daybreak',acts=['口腔','胃囊','肺与气道','心脏','大脑','倒放归途']),rooms=rooms)
(ROOT/'samples/whale-requiem-full.whaleforge.json').write_text(json.dumps(project,ensure_ascii=False,indent=2)+'\n')
