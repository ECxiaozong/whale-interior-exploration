"""以世界坐标绘制全图，并将六幕分别等比放大以便查阅。"""
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

PAPER = "#0d1b23"
PANEL = "#152732"
INK = "#f2eee1"
MUTED = "#b1c4c8"
ACCENTS = ("#90dce2","#e6cc93","#e6a68d","#97cdbe","#e49da5","#b6a8db","#e4af77")
ACTS = ("海岸","口腔","胃囊","肺气道","心室","大脑","归途")
NEAREST = Image.Resampling.NEAREST


@lru_cache(None)
def font(size, title=False):
    candidates = ["/System/Library/Fonts/Supplemental/Songti.ttc"] if title else []
    candidates += ["/System/Library/Fonts/STHeiti Medium.ttc","/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
                   "C:/Windows/Fonts/msyh.ttc"]
    for path in candidates:
        if Path(path).is_file():
            return ImageFont.truetype(path,size)
    raise ValueError("绘制总览图需要中文字体（黑体或思源黑体）。")


def render(out,maps,blueprint,boxes,sets):
    from build_tiled_world import OVERVIEW, FIRST
    from layout import contact, properties
    bg = Image.new("RGB",(2560,1440),PAPER)
    draw = ImageDraw.Draw(bg)

    def text(x,y,s,size,color=INK,title=False,anchor="lt"):
        draw.text((x,y),s,font=font(size,title),fill=color,anchor=anchor)

    stamps = {}
    for first,sheet in zip(FIRST,sets[:5]):
        if sheet["columns"]:
            with Image.open(out/"tilesets"/sheet["image"]) as source:
                rgba = source.convert("RGBA")
            w,h = sheet["tilewidth"],sheet["tileheight"]
            for t in sheet["tiles"]:
                art = t.get("animation",[{"tileid":t["id"]}])[0]["tileid"]
                x,y = art%sheet["columns"]*w,art//sheet["columns"]*h
                stamps[first+t["id"]] = rgba.crop((x,y,x+w,y+h))
        else:
            for t in sheet["tiles"]:
                x,y = t["x"],t["y"]
                with Image.open(out/"tilesets"/t["image"]) as source:
                    stamps[first+t["id"]] = source.convert("RGBA").crop((x,y,x+t["width"],y+t["height"]))
    rooms = {}
    for rid,m in maps.items():
        img = Image.new("RGBA",(m["width"]*16,m["height"]*16),m["backgroundcolor"])
        for layer in m["layers"][:2]:
            for i,gid in enumerate(layer["data"]):
                if gid:
                    stamp = stamps[gid & 0x0fffffff]
                    if gid & 0x80000000:
                        stamp = stamp.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                    if gid & 0x40000000:
                        stamp = stamp.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
                    img.alpha_composite(stamp,(i%m["width"]*16,i//m["width"]*16))
        for obj in sorted(m["layers"][2]["objects"],key=lambda o:o["y"]):
            if "gid" in obj:
                stamp = stamps[obj["gid"]].resize((obj["width"],obj["height"]),NEAREST)
                img.alpha_composite(stamp,(int(obj["x"]),int(obj["y"])-obj["height"]))
        rooms[rid] = img.convert("RGB")
    acts = {rid:blueprint[rid]["act"] if rid in blueprint else 0 for rid in maps}
    names = {rid:blueprint[rid]["name"] if rid in blueprint else "海岸" for rid in maps}

    def plan(ids,frame,world=False):
        a,b,c,d = frame
        x0=min(boxes[k][0] for k in ids)
        y0=min(boxes[k][1] for k in ids)
        x1=max(boxes[k][0]+boxes[k][2] for k in ids)
        y1=max(boxes[k][1]+boxes[k][3] for k in ids)
        scale=min((c-a)/(x1-x0),(d-b)/(y1-y0))
        ox=(a+c-(x1+x0)*scale)/2
        oy=(b+d-(y1+y0)*scale)/2
        spans={}
        for k in ids:
            x,y,w,h=boxes[k]
            x,y,u,v=round(ox+x*scale),round(oy+y*scale),round(ox+(x+w)*scale),round(oy+(y+h)*scale)
            bg.paste(rooms[k].resize((u-x,v-y),NEAREST),(x,y))
            draw.rectangle((x,y,u-1,v-1),outline=ACCENTS[acts[k]])
            spans[k]=(x,y,u,v)
        for k,(x,y,u,v) in spans.items():
            draw.rectangle((x+3,y+3,x+44,y+24),fill="#0c1522",outline=ACCENTS[acts[k]],width=1)
            text(x+7,y+5,k,15,INK)
        if world:
            for rid,dst in zip(ids,ids[1:]):
                door=next(o for o in maps[rid]["layers"][2]["objects"] if o["type"]=="ExitDoor"
                          and properties(o)["target_room"]==dst)
                side=properties(door)["direction"]
                dx,dy={"left":(-1,0),"right":(1,0),"up":(0,-1),"down":(0,1)}[side]
                x=ox+(boxes[rid][0]+door["x"]+door["width"]*(dx+1)/2)*scale
                y=oy+(boxes[rid][1]+door["y"]+door["height"]*(dy+1)/2)*scale
                arrow(x,y,dx,dy)

    def arrow(x,y,dx,dy):
        color="#97f5ed" if dy else "#ffe4a3"
        draw.ellipse((x-8,y-8,x+8,y+8),fill="#10212b",outline=color)
        draw.polygon([(x+5*dx,y+5*dy),(x-3*dx-4*dy,y-3*dy+4*dx),
                      (x-3*dx+4*dy,y-3*dy-4*dx)],fill=color)

    def curve(start,segments):
        points=[start]
        for a,b,end in segments:
            x,y=points[-1]
            for i in range(1,33):
                t=i/32
                u=1-t
                points.append((u**3*x+3*u*u*t*a[0]+3*u*t*t*b[0]+t**3*end[0],
                               u**3*y+3*u*u*t*a[1]+3*u*t*t*b[1]+t**3*end[1]))
        return points

    # 外轮廓位于实际房框之后，尾鳍、胸鳍及腹褶均不参与地图坐标变换。
    contour=curve((154,365),[
        ((237,299),(613,251),(907,236)), ((1080,225),(1242,224),(1310,218)),
        ((1363,214),(1424,178),(1468,179)), ((1458,203),(1475,219),(1520,220)),
        ((1770,215),(2074,191),(2164,260)), ((2212,291),(2249,340),(2287,338)),
        ((2320,296),(2380,242),(2490,222)), ((2455,272),(2424,341),(2342,378)),
        ((2432,392),(2473,451),(2504,508)), ((2412,491),(2336,454),(2284,409)),
        ((2232,421),(2201,528),(2107,587)), ((1944,709),(1564,716),(1332,700)),
        ((1212,700),(1127,730),(1032,746)), ((1073,712),(1105,693),(1118,677)),
        ((819,677),(467,626),(255,553)), ((173,526),(119,498),(110,456)),
        ((100,418),(114,391),(154,365))])
    draw.polygon(contour,fill="#172f39")
    draw.line(contour,fill="#527782",width=3)
    for offset in (0,13,26):
        draw.line(curve((124+offset,467+offset),[
            ((240,513+offset),(430,550+offset),(598,553+offset))]),fill="#345460",width=2)
    draw.ellipse((160,381,172,393),fill="#8baeb2")
    draw.ellipse((164,384,170,390),fill=PAPER)

    text(60,30,"鲸魂曲",70,title=True)
    text(328,56,"鲸体纵剖图",42)
    text(2498,58,"30 间内室   /   1 处海岸",31,MUTED,anchor="rt")
    draw.line((60,124,2500,124),fill="#47616c",width=2)
    text(60,148,"四层主路",30)
    links=[(rid,properties(o)["target_room"]) for rid,m in maps.items()
           for o in m["layers"][2]["objects"] if o["type"]=="ExitDoor"]
    carved=sum(contact(boxes[a],boxes[b]) for a,b in links)
    shafts=sum(boxes[a][1]+boxes[a][3]==boxes[b][1] or boxes[b][1]+boxes[b][3]==boxes[a][1]
               for a,b in zip(maps,list(maps)[1:]))
    arrow(1853,165,0, -1)
    text(1875,152,f"{shafts} 处竖井",23)
    arrow(2070,165,1,0)
    text(2092,152,f"{len(maps)-1-shafts} 处侧门",23)
    text(2498,152,"1 格 / 16 px",23,MUTED,anchor="rt")
    plan(list(maps),(189,243,2149,676),True)
    draw.line((60,767,2500,767),fill="#47616c",width=2)
    text(60,786,"六幕分图",33)
    text(2498,795,f"{carved} 个出口穿过共墙   ·   {len(links)-carved} 个捷径出口跨房切换",23,MUTED,anchor="rt")

    for act in range(1,7):
        col,row=(act-1)%3,(act-1)//3
        left,top=60+col*819,850+row*267
        right=left+801
        draw.rectangle((left,top,right,top+249),fill=PANEL)
        draw.rectangle((left,top,left+6,top+44),fill=ACCENTS[act])
        text(left+20,top+10,"第"+"一二三四五六"[act-1]+"幕   "+ACTS[act],27,ACCENTS[act])
        ids=[k for k in maps if acts[k]==act or (act==6 and k=="SEA")]
        plan(ids,(left+16,top+55,left+545,top+237))
        draw.line((left+563,top+55,left+563,top+231),fill="#35505a")
        for i,k in enumerate(ids):
            y=top+56+i*30
            text(left+579,y,k,17,ACCENTS[acts[k]])
            text(left+631,y,names[k],19)
    text(60,1394,"沿箭头从齿隙进入鲸体。归途从右向左，经断后门抵达海岸。",21,MUTED)
    bg.save(out/OVERVIEW,compress_level=9)
