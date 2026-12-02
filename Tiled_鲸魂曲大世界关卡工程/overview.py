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
    from layout import contact, ports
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
        ox=a+(c-a-(x1-x0)*scale)/2-x0*scale
        oy=b+(d-b-(y1-y0)*scale)/2-y0*scale
        spans={}
        for k in ids:
            x,y,w,h=boxes[k]
            x,y,u,v=round(ox+x*scale),round(oy+y*scale),round(ox+(x+w)*scale),round(oy+(y+h)*scale)
            bg.paste(rooms[k].resize((u-x,v-y),NEAREST),(x,y))
            spans[k]=(x,u)
            if not world:
                draw.rectangle((x+3,y+3,x+44,y+24),fill="#0c1522",outline=ACCENTS[acts[k]],width=1)
                text(x+7,y+5,k,15,INK)
        if world:
            for act in range(1,6):
                k=next(k for k in ids if acts[k]==act)
                text(spans[k][0],b-24,ACTS[act]+"  →",20,ACCENTS[act])
            for k,label in (("R27","←  归途"),("SEA","海岸")):
                text(spans[k][0],d+7,label,20,ACCENTS[acts[k]])
        return spans

    links=ports(maps)
    aligned_count=sum(contact(boxes[a],boxes[b]) for a,b in links)
    text(60,36,"鲸魂曲",72,title=True)
    text(325,63,"鲸体关卡总览",42)
    text(2498,65,"30 间内室   /   1 处海岸",31,MUTED,anchor="rt")
    draw.line((60,137,2500,137),fill="#47616c",width=2)
    text(60,162,"世界全貌",31)
    text(2498,169,f"主路 30 处共边   ·   {aligned_count} 个出口已凿通共墙   ·   每格 16 像素",23,MUTED,anchor="rt")
    plan(list(maps),(60,243,2500,404),True)
    text(60,447,"六幕分图",34)
    text(2498,455,"分幕等比放大   ·   机关与生物按原画像素绘制",23,MUTED,anchor="rt")
    for act in range(1,7):
        col,row=(act-1)%2,(act-1)//2
        left,top=60+col*1232,504+row*282
        right=left+1208
        draw.rectangle((left,top,right,top+263),fill=PANEL)
        draw.rectangle((left,top,left+6,top+46),fill=ACCENTS[act])
        text(left+21,top+12,"第"+"一二三四五六"[act-1]+"幕   "+ACTS[act],28,ACCENTS[act])
        ids = [k for k in maps if acts[k]==act or (act==6 and k=="SEA")]
        direction = "向左折返，抵达海岸" if act==6 else "自左向右"
        text(right-18,top+18,direction,19,MUTED,anchor="rt")
        spans = plan(ids,(left+18,top+58,right-18,top+196))
        # 名录独立排版，避免细长的房间在缩略图上出现文字挤压。
        ordered=sorted(ids,key=lambda k:boxes[k][0])
        for k in ordered:
            cx=round(sum(spans[k])/2)
            text(cx,top+206,k,15,ACCENTS[acts[k]],anchor="mt")
            text(cx,top+229,names[k],20,INK,anchor="mt")
    draw.line((60,1356,2500,1356),fill="#47616c",width=2)
    text(60,1380,"读图提示",23,ACCENTS[3])
    text(190,1380,"共边门可沿地坪穿过，脑区折返处向下通行。六个高路出口跨房返回。",23,MUTED)
    bg.save(out/OVERVIEW,compress_level=9)
