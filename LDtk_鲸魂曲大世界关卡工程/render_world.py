"""Render the atlas from exported LDtk tiles, instances and directed doors."""
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OVERVIEW="00_LDtk_30房大世界总览图.png"
PAPER="#101A25"
INK="#F0EDE2"
MUTED="#A3B3BF"
ACCENTS=("#ACD8DC","#D6C99F","#EDAB93","#97D3BE","#E5A1AC","#BCAEE3","#E3BA88")


def font(size, latin=False):
    candidates=(["/System/Library/Fonts/Supplemental/Arial Bold.ttf",
                 "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"] if latin else [])+[
        "/System/Library/Fonts/STHeiti Medium.ttc",
        "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc","C:/Windows/Fonts/msyh.ttc",
        "/System/Library/Fonts/Supplemental/Arial Unicode.ttf"]
    for path in candidates:
        if Path(path).is_file():
            return ImageFont.truetype(path,size)
    raise RuntimeError("总览图需要中文字体。请安装 Noto Sans CJK 或使用 macOS。")


def values(entity):
    return {f["__identifier"]:f["__value"] for f in entity["fieldInstances"]}


def room_image(level,sheets):
    im=Image.new("RGBA",(level["pxWid"],level["pxHei"]),level["__bgColor"])
    draw=ImageDraw.Draw(im)
    for layer in reversed(level["layerInstances"]):
        sheet=sheets.get(layer["__tilesetDefUid"])
        for tile in layer["autoLayerTiles"]:
            x,y=tile["src"]
            block=sheet.crop((x,y,x+16,y+16))
            for mask,flip in ((1,Image.Transpose.FLIP_LEFT_RIGHT),(2,Image.Transpose.FLIP_TOP_BOTTOM)):
                if tile["f"]&mask:
                    block=block.transpose(flip)
            im.alpha_composite(block,tuple(tile["px"]))
        entities=layer["entityInstances"]
        coords={e["iid"]:tuple(e["px"]) for e in entities}
        for e in entities:
            ref=values(e).get("linked_gate")
            if ref:
                x,y=e["px"]
                gx,gy=coords[ref["entityIid"]]
                draw.line([(x,y),(x,y-19),(gx,y-19),(gx,gy)],fill="#EDB87B",width=2)
        for e in entities:
            x,y=e["px"]
            rect=e["__tile"]
            if rect:
                a,b,w,h=(rect[k] for k in ("x","y","w","h"))
                icon=sheets[rect["tilesetUid"]].crop((a,b,a+w,b+h))
                im.alpha_composite(icon.resize((16,16),Image.Resampling.NEAREST),(x-8,y-8))
            else:
                draw.polygon([(x,y-7),(x+7,y),(x,y+7),(x-7,y)],fill=e["__smartColor"])
    return im.convert("RGB")


def arrow(draw,a,b,color,head=8,both=False):
    draw.line((a,b),fill=color,width=3)
    for tip,start in [(b,a)]+([(a,b)] if both else []):
        angle=math.atan2(start[1]-tip[1],start[0]-tip[0])
        draw.polygon([tip]+[(tip[0]+head*math.cos(angle+t),tip[1]+head*math.sin(angle+t))
                            for t in (-0.5,0.5)],fill=color)


def render(project,bp,folder):
    sheets={s["uid"]:Image.open(folder/s["relPath"]).convert("RGBA") for s in project["defs"]["tilesets"]}
    levels=project["levels"]
    if project["externalLevels"]:
        levels = [json.loads((folder / level["externalRelPath"]).read_text(encoding="utf-8"))
                  for level in levels]
    rooms={l["identifier"]:room_image(l,sheets) for l in levels}
    titles={r["id"]:r["name"] for r in bp["rooms"]}
    titles["SEA"]="海岸"
    im=Image.new("RGB",(2560,1440),PAPER)
    d=ImageDraw.Draw(im)
    def label(x,y,s,size,color=INK,latin=False):
        d.text((x,y),s,font=font(size,latin),fill=color,anchor="lt")
    label(56,38,"WHALE REQUIEM   /   LEVEL DESIGN ATLAS",22,"#9AD3CA",True)
    label(52,83,"鲸魂曲",64)
    label(286,104,"大世界关卡总览",37)
    label(2025,51,"30  ROOMS   +   SEA",31,INK,True)
    label(2026,107,"自由布局   /   每格 16 像素",24,MUTED)
    d.line((56,169,2504,169),fill="#435664",width=2)
    # Uniform scaling preserves physical proportions and the LDtk world coordinates.
    s=0.304
    boxes={}
    for l in levels:
        x=64+round(l["worldX"]*s)
        y=234+round(l["worldY"]*s)
        w=round(l["pxWid"]*s)
        h=round(l["pxHei"]*s)
        boxes[l["identifier"]]=(x,y-24,x+w,y+h)
    def port(src,dst):
        x,y,r,b=boxes[src]
        tx,ty,tr,tb=boxes[dst]
        cx,cy=(x+r)/2,(y+b)/2
        dx,dy=(tx+tr)/2-cx,(ty+tb)/2-cy
        t=min((r-x+6)/(2*abs(dx)) if dx else math.inf,(b-y+6)/(2*abs(dy)) if dy else math.inf)
        return cx+t*dx,cy+t*dy
    edges={(l["identifier"],values(e)["target_room"]) for l in levels
           for e in l["layerInstances"][0]["entityInstances"] if e["__identifier"]=="ExitDoor"}
    for a,b in sorted(edges):
        double=(b,a) in edges
        if double and a>b:
            continue
        returning=a>="R27" or (b>="R27" and b!="R27")
        arrow(d,port(a,b),port(b,a),"#E6B783" if returning else "#7EB5B2",10,double)
    for l in levels:
        rid=l["identifier"]
        x,y,r,b=boxes[rid]
        act=values(l)["act"]
        color=ACCENTS[act]
        im.paste(rooms[rid].resize((r-x,b-y-24),Image.Resampling.NEAREST),(x,y+24))
        d.rectangle((x,y+24,r,b),outline=color,width=1)
        label(x,y,rid,17,color,True)
        label(x+43,y,titles[rid],17)
    for x,c,title in [(62,"#7EB5B2","去程与回访"),(315,"#E6B783","归途与高路合流")]:
        arrow(d,(x,961),(x+48,961),c,11)
        label(x+64,949,title,21,MUTED)
    for i,name in enumerate(("口腔","胃","肺","心室","大脑","归途"),1):
        x=1100+(i-1)*229
        d.rectangle((x,950,x+11,968),fill=ACCENTS[i])
        label(x+22,948,f"{i:02}  {name}",23)
    d.line((56,994,2504,994),fill="#435664",width=2)
    details=[("R08","双板回声","两块压力板共用一道闸门，金线标出引用。"),
             ("R14","救生圈与白布","水面、深槽与上方的单向骨台。"),
             ("R26","梦的系带","镜桥、三只灵体与触发追逐的脆核。")]
    for i,(rid,title,caption) in enumerate(details):
        x=56+i*828
        label(x,1023,rid,28,ACCENTS[values(next(l for l in levels if l["identifier"]==rid))["act"]],True)
        label(x+82,1021,title,28)
        source=rooms[rid]
        # Crop to gameplay (floor, platforms and stations). The map above shows full extents.
        height=round(230*source.width/774)
        crop=source.crop((0,source.height-height,source.width,source.height))
        im.paste(crop.resize((774,230),Image.Resampling.NEAREST),(x,1075))
        d.rectangle((x,1075,x+774,1305),outline="#425765",width=1)
        label(x,1331,caption,22,MUTED)
    d.line((56,1391,2504,1391),fill="#344754")
    label(56,1406,"WHALE REQUIEM",15,"#96ABA9",True)
    label(2175,1406,"WORLD ATLAS    /    LDtk 1.5.3",15,"#96ABA9",True)
    im.save(folder/OVERVIEW)
