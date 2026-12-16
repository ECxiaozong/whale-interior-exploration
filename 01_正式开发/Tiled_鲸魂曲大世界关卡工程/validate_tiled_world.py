#!/usr/bin/env python3
"""独立核验交付文件；在工程内的临时目录重建两次，逐字节比对。"""
import argparse
import hashlib
import re
import math
import os
import subprocess
import sys
import tempfile
from collections import Counter
from itertools import combinations, pairwise
from pathlib import Path

from PIL import Image

sys.dont_write_bytecode = True
import build_tiled_world as build
from tiled_object_geometry import body_geometry, map_bindings, properties, resolve_object

ROOT = build.HERE
read = build.read


def check(test, message):
    if not test:
        raise ValueError(message)


def subset(obj, values, label):
    for key,want in values.items():
        got = obj.get(key)
        check(type(got) is type(want) and got==want, f"{label} 的 {key} 应为 {want!r}，读到 {got!r}")


def props(items):
    types = {"string":str,"int":int,"float":float,"bool":bool,"object":int}
    result = {}
    for item in items:
        name,kind,value = (item[k] for k in ("name","type","value"))
        check(name not in result and kind in types and type(value) is types[kind], f"属性重复或类型错误：{item}")
        result[name] = (kind,value)
    return result


def typed_fields(src):
    types = {"String":"string","Int":"int","Float":"float","Bool":"bool"}
    return {f["__identifier"]:(types[f["__type"]], f["__value"]) for f in src["fieldInstances"] if f["__type"]!="EntityRef"}


def validate_sets(path, project):
    materials, stamps = {}, {}
    groups = next(l["autoRuleGroups"] for l in project["defs"]["layers"] if l["identifier"]=="Terrain")
    check(set(build.SETS) <= {p.stem for p in (path/"tilesets").glob("*.tsj")}, "缺少公共瓦片集")
    for i,(name,art) in enumerate(zip(build.SETS,build.ATLAS)):
        ts = read(path/"tilesets"/(name+".tsj"))
        original = path/"assets"/Path(art).name
        check(original.read_bytes()==(build.ART/art).read_bytes(), f"{original.name} 与权威图集不同")
        image = path/"assets"/build.PREVIEW_ATLAS[i] if i<2 else original
        with Image.open(image) as im:
            w,h = im.size
            im.verify()
        subset(ts, dict(name=name,type="tileset",tilewidth=16,tileheight=16,imagewidth=w,imageheight=h,
                        image="../assets/"+image.name,columns=w//16,tilecount=w*h//256), name)
        tiles = {t["id"]:t for t in ts["tiles"]}
        check(set(tiles)==set(range(ts["tilecount"])) and len(tiles)==len(ts["tiles"]), f"{name} 局部编号有误")
        for slot,t in tiles.items():
            p = props(t["properties"])
            check(p["说明"][0]=="string" and re.search("[一-鿿]",p["说明"][1]),f"{name} 缺少中文说明")
            check(t["type"]==t["class"] and re.fullmatch("[一-鿿]+",t["class"]),f"{name} 缺少中文类别")
            gid = build.FIRST[i]+slot
            frame = slot
            if "animation" in t:
                anim=t["animation"]
                check(len(anim)==1 and anim[0]["tileid"] in tiles and anim[0]["duration"]>0, "单帧引用有误")
                frame=anim[0]["tileid"]
                check(frame!=slot and "animation" not in tiles[frame], "画面引用出现嵌套或循环")
            stamps[gid]=build.FLUID_SLOTS[slot][2] if i==1 else frame
            if i<2:
                key,labels = (("terrain_kind",build.WALL),("fluid_kind",build.FLUID))[i]
                kind=p[key][1]
                check(p[key][0]=="int" and 1<=kind<=len(labels) and labels[kind-1]==t["class"], f"{name} 材质有误")
                materials[gid]=kind
        if i==0:
            check([ws["name"] for ws in ts["wangsets"]]==[*build.WALL[:6],build.WALL[7],build.WALL[6]],
                  "墙面地形笔刷清单有误")
            for ws in ts["wangsets"]:
                kind = build.WALL.index(ws["name"]) + 1
                subset(ws,dict(name=build.WALL[kind-1],type="mixed"),"地形笔刷")
                check(len(ws["colors"])==1 and ws["colors"][0]["name"]==ws["name"],"笔刷颜色名称有误")
                if kind<=4:
                    masks={r["tileRectsIds"][0][0]:[int(r["pattern"][n]==kind) for n in build.OFFSETS]
                           for r in groups[kind-1]["rules"]}
                marked=set()
                patterns=set()
                for t in ws["wangtiles"]:
                    gid=1+t["tileid"]
                    check(gid not in marked and materials[gid]==kind,"笔刷瓦片材质有误")
                    if kind>4:
                        check(stamps[gid]==t["tileid"],"特殊材质必须直接显示自己的预览图块")
                    else:
                        check(t["wangid"]==masks.get(stamps[gid]),"瓦片八方向接边掩码有误")
                    marked.add(gid)
                    patterns.add(tuple(t["wangid"]))
                expected={1+i for i,t in tiles.items()
                          if t["class"]==ws["name"] and (kind>4 or stamps[1+i] in masks)}
                check(marked==expected and 1+ws["tile"] in marked and 1+ws["colors"][0]["tile"] in marked,
                      "笔刷覆盖或图标有误")
                if kind<=4:
                    check(len(marked)==len(patterns)==47,"基础墙面应为每种接边保留一块砖")
                if kind==5:
                    check(patterns=={(1,)*8,(0,0,1,0,0,0,0,0),(0,0,0,0,0,0,1,0),(0,0,1,0,0,0,1,0)},
                          "上沿单向骨台缺少水平接边形态")
                if kind in (6,7,8):
                    check((1,)*8 in patterns, "特殊材质笔刷缺少完整图块")
                    check(len(patterns)==(5 if kind==6 else 1), "特殊材质接边形态数量有误")
            with Image.open(image) as atlas:
                def plank_stamp(slot):
                    x, y = slot % ts["columns"] * 16, slot // ts["columns"] * 16
                    return atlas.crop((x, y, x+16, y+16))
                upper = plank_stamp(ts["wangsets"][4]["tile"])
                lower = plank_stamp(build.LOW_PLANK_SLOT)
                check(upper.getbbox()==(0,0,16,7) and lower.getbbox()==(0,9,16,16)
                      and upper.crop((0,0,16,7)).tobytes()==lower.crop((0,9,16,16)).tobytes(),
                      "上沿和下沿单向骨台应使用同一段像素，垂直相差 9px")
                check(all(plank_stamp(slot).tobytes()==upper.tobytes() for slot,t in tiles.items()
                          if t["class"]==build.WALL[4]), "上沿单向骨台接边图块的像素不一致")
        if i==1:
            check([ws["name"] for ws in ts["wangsets"]]==list(build.FLUID),"流体笔刷清单有误")
            samples = set()
            with Image.open(image) as atlas:
                for kind, ws in enumerate(ts["wangsets"],1):
                    slot = ws["tile"]
                    check(materials[build.FIRST[i]+slot]==kind and "animation" not in tiles[slot]
                          and ws["wangtiles"]==[dict(tileid=slot,wangid=[1]*8)],
                          "流体笔刷必须显示自己的完整图块")
                    x,y = slot % ts["columns"] * 16,slot // ts["columns"] * 16
                    samples.add(atlas.crop((x,y,x+16,y+16)).tobytes())
            check(len(samples)==len(build.FLUID),"不同流体共用了同一张预览图")
    return materials,stamps


def validate_editor(path):
    from sprite_tiles import CREATURES, EFFECTS, HEROES
    project=read(path/build.PROJECT)
    normalized_project={**project,"folders":[f for f in project.get("folders",[]) if f!="参考_动物井"]}
    subset(normalized_project,dict(folders=build.PROJECT_FOLDERS,extensionsPath=build.EXTENSIONS,automappingRulesFile=""),"Tiled 项目")
    classes={t["name"]:t for t in project["propertyTypes"] if t["type"] == "class"}
    enums=[t for t in project["propertyTypes"] if t["type"] == "enum"]
    check(len(enums)==1,"闸门行为枚举缺失或重复")
    subset(enums[0],build.GATE_ENUM,"闸门行为")
    for label in ("Gate","闸门"):
        mode = next(member for member in classes[label]["members"] if member["name"]=="gate_mode")
        check(mode["propertyType"]=="闸门行为" and mode["value"]==build.GATE_MODES[0],"闸门下拉选项缺失")
    expected = set(build.OBJECT_LABELS) | set(build.OBJECT_LABELS.values()) | set(build.OBJECT_NAME_ALIASES)
    check(set(classes)==expected and len(project["propertyTypes"])==len(expected)+len(enums),"项目机关类型配色不完整")
    for kind, label in build.OBJECT_LABELS.items():
        color = build.OBJECT_COLORS.get(kind,"#94cfc4")
        check(classes[kind]["color"]==classes[label]["color"]==color, kind+"中英文类型配色不同")
    for _,src,_ in (*HEROES,*CREATURES,*EFFECTS):
        check((path/"assets"/src.name).read_bytes()==(build.ROOT/src).read_bytes(),f"{src} 与源文件不同")
    visual=set()
    for first,name in zip(build.FIRST[2:],build.SETS[2:]):
        ts=read(path/"tilesets"/(name+".tsj"))
        check(len(ts["tiles"])==ts["tilecount"] and ts["objectalignment"]=="bottomleft",name+" 锚点或数量有误")
        for t in ts["tiles"]:
            image=(path/"tilesets"/(ts["image"] if ts["columns"] else t["image"])).resolve()
            check(image.parent==(path/"assets").resolve(),name+" 图片超出工程")
            with Image.open(image) as im:
                if ts["columns"]:
                    w,h=ts["tilewidth"],ts["tileheight"]
                    x,y=t["id"]%ts["columns"]*w,t["id"]//ts["columns"]*h
                else:
                    x,y,w,h=(t[k] for k in ("x","y","width","height"))
                check(0<=x<x+w<=im.width and 0<=y<y+h<=im.height,name+" 图块裁切越界")
                if im.convert("RGBA").crop((x,y,x+w,y+h)).getchannel("A").getbbox():
                    gid=first+t["id"]
                    check(gid not in visual,name+" 图块编号重叠")
                    visual.add(gid)
    templates=list((path/"templates").glob("*.tj"))
    check(len(templates)==17,"应包含 17 个拖放模板")
    for kind,label in build.NAMES.items():
        name="房间出口" if kind=="ExitDoor" else label
        doc=read(path/"templates"/(name+".tj"))
        obj=doc["object"]
        subset(doc,dict(type="template"),name)
        subset(obj,dict(name=label,type=label),name)
        check(props(obj["properties"])==props(classes[label]["members"]),name+" 模板字段有误")
        if kind=="ExitDoor":
            check("gid" not in obj and "tileset" not in doc,"出口模板必须是矩形")
        else:
            ref=doc["tileset"]
            base=next(r["firstgid"] for r in build.REFS if Path(r["source"]).name==Path(ref["source"]).name)
            gid=base+obj["gid"]-ref["firstgid"]
            values={p["name"]:p["value"] for p in obj["properties"]}
            check(gid in visual and gid==build.object_gid(kind,values),name+" 模板图块无效")
    return visual


def validate_terrain(rid, data, w, h, materials, rules_by_gid):
    check(all(type(n) is int and (n==0 or 0<n<257 and n in materials) for n in data),rid+" 地形 GID 无效")
    grid=[materials[n] if n else 0 for n in data]
    for i,gid in enumerate(data):
        if gid:
            kind=grid[i]
            x,y=i%w,i//w
            pattern=rules_by_gid[gid]
            for j,value in enumerate(pattern):
                nx,ny=x+j%3-1,y+j//3-1
                same=0<=nx<w and 0<=ny<h and grid[ny*w+nx]==kind
                check(not value or same==(value>0),f"{rid} ({x},{y}) 的接边原画与邻格不符")
    return grid


def validate_seam(a,b,door,spawn,boxes,cells,originals,allowed,winds,wells,entities):
    x,y,w,h=boxes[a]
    u,v,s,t=boxes[b]
    dx,dy,dw,dh=(door[k] for k in ("x","y","width","height"))
    side=props(door["properties"])["direction"][1]
    horizontal=x+w==u or u+s==x
    expected=("right" if x+w==u else "left") if horizontal else ("down" if y+h==v else "up")
    label=f"{a} → {b}"
    check(side==expected and dx%16==dy%16==0,label+" 门向或网格有误")
    if horizontal:
        check((dw,dh)==(16,48) and dx==(w-16 if side=="right" else 0),label+" 水平门未贴边")
        cross=y+dy
        expected_x=(0,16) if side=="right" else (s-spawn["width"],s-16-spawn["width"])
        expected_y=cross-v+dh
    else:
        check((dw,dh)==(48,16) and dy==(h-16 if side=="down" else 0),label+" 竖井未贴边")
        cross=x+dx
        expected_x=(cross-u+(dw-spawn["width"])/2,)
        expected_y=spawn["height"]+2 if side=="down" else t-16
    check(spawn["x"] in expected_x and spawn["y"]==expected_y,label+" 目标出生点未落在门内")
    sx,sy,sw,sh=spawn["x"],spawn["y"],spawn["width"],spawn["height"]
    for obj in entities[b]:
        if obj["type"] in ("Gate","Crate","HeavyAnchor","MirrorBridge","PurpleCandle","Salt","AcidRaft"):
            left,bottom=obj["x"],obj["y"]
            check(sx+sw<=left or left+obj["width"]<=sx or sy<=bottom-obj["height"] or bottom<=sy-sh,
                  label+" 目标出生点与机关相交")

    for rid,high in ((a,side in ("right","down")),(b,side in ("left","up"))):
        bx,by,bw,bh=boxes[rid]
        cols,rows=bw//16,bh//16
        start=int(cross-(by if horizontal else bx))//16
        grid=cells[rid]
        orig=originals[rid]
        changes=allowed[rid]
        if horizontal:
            check(1<=start<=rows-4,label+" 水平门框越界")
            edge=cols-1 if high else 0
            lintel=(start-1)*cols+edge
            check(grid[lintel] in (1,3),label+" 缺少门楣")
            changes.add(lintel)
            for depth in range(cols):
                col=cols-1-depth if high else depth
                floor=min(rows-1,start+3+max(0,(depth-1)//2))
                strip=[j*cols+col for j in range(floor-3,floor)]
                check(all(grid[i]==0 for i in strip),label+" 水平门被堵")
                if depth>=3 and rows-1-floor<=2 and all(orig[i]==0 for i in strip):
                    break
                check(grid[floor*cols+col] in (1,3),label+" 门内缺少连续地坪")
                changes.update([*strip,floor*cols+col])
            else:
                raise ValueError(label+" 水平门没有接入房内")
            continue

        check(1<=start<=cols-4,label+" 井框越界")
        frame_row=rows-1 if high else 0
        for col in (start-1,start+3):
            idx=frame_row*cols+col
            check(grid[idx] in (1,3),label+" 井口缺少实体边框")
            changes.add(idx)
        if high:
            for j in (rows-2,rows-3):
                for col in (start-1,start+3):
                    idx=j*cols+col
                    check(grid[idx]==0,label+" 井唇上方无法站立")
                    changes.add(idx)
            for depth in range(rows):
                strip=[(rows-1-depth)*cols+c for c in range(start,start+3)]
                check(all(grid[i]==0 for i in strip),label+" 上层井口被堵")
                if depth>=3 and all(orig[i]==0 for i in strip):
                    break
                changes.update(strip)
            else:
                raise ValueError(label+" 上层井口没有接入房内")
        else:
            shaft={j*cols+i for j in range(rows-1) for i in range(start,start+3)}
            check(all(grid[i]==0 for i in shaft) and shaft<=winds[rid],label+" 三格宽风井未贯通")
            check(all(grid[(rows-1)*cols+i] in (1,2,3,4) for i in range(start,start+3)),label+" 井底无落脚处")
            changes.update(shaft)
            wells[rid].update(shaft)
            # 从成品反查交错相位。每一级须有两格支承、两格站立净空，且与实体分离。
            occupied=set()
            for o in entities[rid]:
                if "gid" in o:
                    occupied.update(j*cols+i for j in range(floor_px(o["y"]-o["height"]),ceil_px(o["y"]))
                                    for i in range(floor_px(o["x"]),ceil_px(o["x"]+o["width"])))
            for phase in (0,1):
                flight=set()
                for n,row in enumerate(range(3,rows-1,3)):
                    col=start-2 if (n+phase)%2==0 else start+3
                    feet={row*cols+col,row*cols+col+1}
                    head={i-d*cols for i in feet for d in (1,2)}
                    if (not 0<=col<cols-1 or (feet|head)&occupied or any(grid[i] for i in head)
                        or any(grid[i]!=(orig[i] or 1) or grid[i] not in (1,2,3,4) for i in feet)):
                        break
                    flight.update(feet|head)
                else:
                    changes.update(flight)
                    break
            else:
                raise ValueError(label+" 井内缺少可站立的交错骨台")
    return side


def floor_px(v):
    return math.floor(v/16)


def ceil_px(v):
    return math.ceil(v/16)


def validate(path, strict_open=False):
    project, levels, bp = build.source()
    materials,stamps = validate_sets(path,project)
    visual=validate_editor(path)
    terrain=next(l for l in project["defs"]["layers"] if l["identifier"]=="Terrain")
    groups = terrain["autoRuleGroups"]
    rules={(k,r["tileRectsIds"][0][0]):r["pattern"] for k,g in enumerate(groups,1) for r in g["rules"]}
    # 旧关卡仍按旧邻格规则重建，骨台贴图可以独立换成正片。
    _, legacy_slots = build.wall_set(groups, levels)
    rules_by_gid = {build.FIRST[0]+slot: rules[key] for key,slot in legacy_slots.items()}
    world_path = path / build.WORLD_REL
    world = read(world_path)
    subset(world,dict(type="world",onlyShowAdjacentMaps=False),"世界")
    ids=build.IDS
    check(len(world["maps"])==31 and {e["fileName"] for e in world["maps"]}=={build.world_room_rel(k) for k in ids},
          "世界索引必须恰好收录 31 个相对路径")
    check({p.stem for p in (path/"示例/01_30房大世界参考").rglob("*.tmj")}==set(ids),"房间文件清单有误")
    boxes={Path(e["fileName"]).stem:tuple(e[k] for k in ("x","y","width","height")) for e in world["maps"]}
    def intersection(a,b):
        x,y,w,h=boxes[a]
        u,v,s,t=boxes[b]
        return min(x+w,u+s)-max(x,u),min(y+h,v+t)-max(y,v)
    def touches(a,b):
        dx,dy=intersection(a,b)
        return min(dx,dy)==0 and max(dx,dy)>0
    for a,b in combinations(ids,2):
        dx,dy=intersection(a,b)
        check(min(dx,dy)<=0, f"{a} 和 {b} 房框重叠")
        if touches(a,b):
            check(max(dx,dy)>=80,f"{a} 和 {b} 的共边不足五格")
    for a,b in pairwise(ids):
        check(touches(a,b),f"主路 {a} → {b} 缺少共边")
    width=max(x+w for x,y,w,h in boxes.values())-min(x for x,y,w,h in boxes.values())
    height=max(y+h for x,y,w,h in boxes.values())-min(y for x,y,w,h in boxes.values())
    check(width<=10500 and height>=1400,"世界长宽不符合多层布局")
    decks=max(sum(x<=cut<x+w for x,y,w,h in boxes.values()) for cut,_,_,_ in boxes.values())
    check(4<=decks<=5,"鲸体纵剖面应有四到五层房间")

    moved_spawns={(e["to"],p["target_spawn"]) for rid,level in levels.items()
                  for obj in next(l["entityInstances"] for l in level["layerInstances"] if l["__identifier"]=="Entities")
                  if obj["__identifier"]=="ExitDoor" for p in [build.fields(obj)] for e in [{"to":p["target_room"]}]
                  if touches(rid,e["to"])}
    original_grids={}
    allowed={rid:set() for rid in ids}
    cells={}
    winds={rid:set() for rid in ids}
    wells={rid:set() for rid in ids}
    fluid_changes={rid:set() for rid in ids}
    entities={}
    objects=Counter()
    spawns={}
    exits=[]
    links=0
    seen=set()
    for entry in world["maps"]:
        rid=Path(entry["fileName"]).stem
        level=levels[rid]
        m=read(world_path.parent/entry["fileName"])
        x,y,w,h=(entry[k] for k in ("x","y","width","height"))
        check(all(type(n) is int and n%16==0 for n in (x,y,w,h)) and (w,h)==(level["pxWid"],level["pxHei"]),rid+" 世界坐标有误")
        boxes[rid]=(x,y,w,h)
        subset(m,dict(type="map",version="1.10",tiledversion="1.12.2",orientation="orthogonal",renderorder="right-down",
                      tilewidth=16,tileheight=16,infinite=False,compressionlevel=-1,width=w//16,height=h//16),rid)
        check(m["tilesets"]==build.REFS,rid+" 全局起始编号或路径有误")
        p=props(m["properties"])
        check(p=={"id":("string",rid),**typed_fields(level)},rid+" 房间属性与关卡源不符")
        if rid in bp:
            check(bp[rid]["size"]==[w//16,h//16] and p["act"][1]==bp[rid]["act"],rid+" 房间尺寸或幕号与蓝图不符")
        check(1<=p["shader_id"][1]<=8 and (rid!="SEA" or p["bgm_track"][1]==""),rid+" 着色器或音乐标识有误")
        check(len(m["layers"])==3 and [l["id"] for l in m["layers"]]==[1,2,3] and m["nextlayerid"]>3,"图层数量或编号有误")
        originals={l["__identifier"]:l for l in level["layerInstances"]}
        for i,(key,label) in enumerate(zip(("Terrain","Fluids","Entities"),("地形墙体","流体与风道","机关与实体"))):
            layer=m["layers"][i]
            subset(layer,{"class":key,"name":label,"type":"objectgroup" if i==2 else "tilelayer",
                          "visible":True,"x":0,"y":0},rid)
            check(not layer.get("offsetx") and not layer.get("offsety"),rid+" 图层出现位移")
            if i==2:
                continue
            src=originals[key]
            data=layer["data"]
            subset(layer,dict(width=w//16,height=h//16),rid)
            check(len(data)==len(src["intGridCsv"])==w*h//256,rid+" 格子数不符")
            if key=="Terrain":
                original_grids[rid]=src["intGridCsv"]
                cells[rid]=validate_terrain(rid,data,w//16,h//16,materials,rules_by_gid)
                continue
            original={tuple(t["px"]):t for t in src["autoLayerTiles"]}
            for j,(raw,kind) in enumerate(zip(data,src["intGridCsv"])):
                check(type(raw) is int and 0<=raw<=0xffffffff,rid+" 全局编号格式无效")
                xy=(j%(w//16)*16,j//(w//16)*16)
                if materials.get(raw)==3 and raw>=build.FIRST[1]:
                    winds[rid].add(j)
                    t=original.get(xy)
                    if kind!=3 or not t or t["f"] or stamps[raw]!=t["t"]:
                        fluid_changes[rid].add(j)
                        continue
                if not kind:
                    check(raw==0 and xy not in original,rid+" 空格被占用")
                    continue
                t=original[xy]
                gid=raw&0x0fffffff
                check(build.FIRST[i]<=gid<build.FIRST[i+1] and materials.get(gid)==kind,f"{rid} {xy} 材质不符")
                cols=(20,5)[i]
                art=stamps[gid]
                check(t["src"]==[art%cols*16,art//cols*16] and art==t["t"], f"{rid} {xy} 原画裁切不符")
                check(raw>>28==((t["f"]&1)*8+(t["f"]&2)*2),rid+" 原画翻转不符")
        group=m["layers"][2]["objects"]
        entities[rid]=group
        srcs=originals["Entities"]["entityInstances"]
        check(len(group)==len(srcs),rid+" 实体数量不符")
        by_id={(ids.index(rid)+1)*1000+i:e for i,e in enumerate(srcs,1)}
        by_iid={}
        references=[]
        for o in group:
            oid=o["id"]
            check(type(oid) is int and oid>0 and oid not in seen and m["nextobjectid"]>oid,rid+" 对象编号不唯一")
            seen.add(oid)
            kind=o["type"]
            check(kind in build.NAMES and o.get("class")==build.NAMES[kind] and o["name"].startswith(build.NAMES[kind]),
                  rid+" 实体的中英文名有误")
            original=by_id[oid]
            check(kind==original["__identifier"] and o["rotation"]==0 and o["visible"],rid+" 实体类型或显示状态异常")
            by_iid[original["iid"]]=o
            op=props(o["properties"])
            values=build.fields(original)
            expected_fields=typed_fields(original)
            moved=(kind=="ExitDoor" and touches(rid,values["target_room"]))
            if moved:
                expected_fields["direction"]=op["direction"]
            check({k:v for k,v in op.items() if k!="linked_gate_id"}==expected_fields,rid+" 实体字段不符")
            if kind=="ExitDoor":
                check("gid" not in o,rid+" 出口必须是矩形")
            else:
                check(o.get("gid") in visual and o["gid"]==build.object_gid(kind,values),rid+" 实体图块不符")
            if not moved:
                ow,oh=original["width"],original["height"]
                check((o["width"],o["height"])==(ow,oh),rid+" 对象尺寸有误")
                if kind!="Spawn" or (rid,values["spawn_id"]) not in moved_spawns:
                    px,py=original["px"]
                    ax,ay=original["__pivot"]
                    expected=(px-ax*ow,py-ay*oh+(oh if "gid" in o else 0))
                    check((o["x"],o["y"])==expected,rid+" 对象锚点有误")
            if kind=="Plate":
                check(op["linked_gate_id"][0]=="object",rid+" 压力板缺少对象线")
                references.append((op["linked_gate_id"][1], build.fields(original)["linked_gate"]["entityIid"]))
            else:
                check("linked_gate_id" not in op,"非压力板出现连线")
            if kind=="ExitDoor":
                exits.append((rid,op["target_room"][1],op["target_spawn"][1],op["direction"][1],o))
            if kind=="Spawn":
                key=(rid,op["spawn_id"][1])
                check(key not in spawns,rid+" 出生点标识重复")
                spawns[key]=o
            objects[kind]+=1
        for oid,iid in references:
            check(by_iid[iid]["type"]=="Gate" and by_iid[iid]["id"]==oid,rid+" 压力板所连闸门与原始引用不符")
            links+=1
    check(sum(objects.values())==224 and len(exits)==57 and links==6,"实体、出口或压力板统计不符")
    check(Counter((a,b) for a,b,*_ in exits)==Counter((k,e["to"]) for k,room in bp.items() for e in room["exits"]),"出口与策划蓝图不符")
    open_seams={}
    physical={}

    for a,b,spawn,side,door in exits:
        check((b,spawn) in spawns,f"{a} → {b} 目标落点不存在")
        if touches(a,b):
            direction=validate_seam(a,b,door,spawns[b,spawn],boxes,cells,original_grids,allowed,winds,wells,entities)
            open_seams[a,b]=direction
            x,y,_,_=boxes[a]
            axis="vertical" if direction in ("up","down") else "horizontal"
            cross=(x+door["x"]) if axis=="vertical" else (y+door["y"])
            check(physical.setdefault(tuple(sorted((a,b))), (axis,cross))==(axis,cross),f"{a} / {b} 往返门错位")
        if a in ("R27","R28","R29","R30"):
            check(side=="left",a+" 追逐出口必须全部朝左")
    check(len(open_seams)>=51 and set(pairwise(ids))<=open_seams.keys(),"共边或主路未全部打通")
    count=Counter(axis for axis,cross in physical.values())
    check(count["vertical"]>=8 and count["horizontal"]>0,"独立竖井或侧门不足")
    check(open_seams["R01","R02"]=="right","起点必须可向右穿门")
    drops={4,7,15,16,24,25,26}
    climbs={9,10,13,19,21}
    for n,pair in enumerate(pairwise(ids),1):
        expected="down" if n in drops else "up" if n in climbs else "left" if n>=27 else "right"
        check(open_seams[pair]==expected,f"{pair} 主路方向错误")
    for rid,grid in cells.items():
        check(fluid_changes[rid]<=wells[rid],rid+" 竖井以外的流体发生变化")
        check(all(before==after or j in allowed[rid] for j,(before,after) in
                  enumerate(zip(original_grids[rid],grid))),rid+" 门口以外的地形材质发生变化")
    with Image.open(path/build.OVERVIEW) as im:
        check(im.format=="PNG" and im.size==(2560,1440) and im.mode=="RGB","总览图格式有误")
        im.verify()
    with Image.open(path/build.OVERVIEW) as im:
        im.load()
        check(len(im.getcolors(16777216))>200,"总览图画面异常")
    return (f"{decks} 层鲸体 {width} × {height} px，{count['vertical']} 处独立竖井，{count['horizontal']} 处水平门。\n"
            f"31 个房间零重叠，主路 30/30，{len(open_seams)}/57 个有向出口已打通双侧共墙。\n"
            f"167 个像素实体，57 个矩形出口，6 条压力板连线，17 个对象模板。")


def manifest(folder):
    files=[folder/build.WORLD_REL, folder/build.OVERVIEW, folder/build.PROJECT]
    for sub in ("示例/01_30房大世界参考","tilesets","assets","templates"):
        files.extend(p for p in (folder/sub).rglob("*") if p.is_file() and p != folder/build.WORLD_REL)
    return {p.relative_to(folder):hashlib.sha256(p.read_bytes()).digest() for p in files}


def membrane_cells(sets, terrain, width, x, y):
    # 与 TiledWorldLoader.material_ids 相同，普通单向台不能主动下穿。
    drop = set()
    for first, sheet in sets.items():
        for tile in sheet.get("tiles", []):
            fields = properties(tile)
            if fields.get("terrain_kind") == 5 and fields.get("drop_through") is True:
                drop.add(first + tile["id"])
    return {(x + i % width * 16, y + i // width * 16)
            for i, gid in enumerate(terrain) if (gid & 0x0fffffff) in drop}


def check_open_seam(src, dst, door, direction, label, src_membranes=(), dst_membranes=()):
    """共墙上至少有一个整格的空隙与出口相交。机关锁、单向回程不要求反向出口。"""
    axes = {"right": (0, 1), "left": (0, -1), "down": (1, 1), "up": (1, -1)}
    check(direction in axes, f"{label} 出口方向未知 {direction}")
    axis, sign = axes[direction]
    cross = 1 - axis
    origin, size, air = src
    other, extent, target_air = dst
    seam = origin[axis] + (size[axis] if sign > 0 else 0)
    check(seam == other[axis] + (0 if sign > 0 else extent[axis]), f"{label} 无相邻共墙")
    x, y, w, h = door
    start = (origin[0] + x, origin[1] + y)
    end = (start[0] + w, start[1] + h)
    check(start[axis] <= seam <= end[axis], f"{label} 出口未贴共墙")
    for pos in range(origin[cross], origin[cross] + size[cross], 16):
        if pos >= end[cross] or pos + 16 <= start[cross]:
            continue
        a = [0, 0]
        a[axis], a[cross] = seam - (16 if sign > 0 else 0), pos
        b = a.copy()
        b[axis] += sign * 16
        # 只放行竖井的双向瓣膜。接缝判几何，按键下穿和门锁由实走覆盖。
        if ((tuple(a) in air or (axis == 1 and tuple(a) in src_membranes)) and
                (tuple(b) in target_air or (axis == 1 and tuple(b) in dst_membranes))):
            return
    raise ValueError(f"{label} 出口两侧地形未打通或开口错位")


def interaction_notes(rid, room_path, room, objects):
    """仅提醒可能冲突的交互距离，镜面朝向、遮挡和可站立性仍需实走。"""
    bindings = map_bindings(room_path, room)
    targets = []
    default_keys = Counter()
    for obj in objects:
        merged, fields, tile = resolve_object(room_path, obj, bindings)
        kind = merged.get("type") or merged.get("class")
        if kind in ("KeyChest", "钥匙宝箱", "宝箱", "KeyDoor", "钥匙门", "钥匙锁门"):
            channel = fields.get("channel")
            if channel in ("key1", "key_1"):
                default_keys[channel, kind in ("KeyChest", "钥匙宝箱", "宝箱")] += 1
        if kind in ("Altar", "祭坛"):
            if "act" in properties(obj) and fields["act"] != properties(room)["act"]:
                yield f"{rid} 祭坛 #{obj['id']} 的幕号和房间不同"
            radius = 24
        elif kind in ("Orange", "橘子"):
            radius = 22
        elif kind in ("ToggleSwitch", "交替开关", "鲸脑翻面拉杆") and fields.get("lever_mode"):
            radius = 18
        else:
            continue
        rect = body_geometry(merged, tile)
        targets.append((obj["id"], (rect["x"] + rect["width"]/2, rect["y"] + rect["height"]/2), radius))
    for (a, pos_a, ra), (b, pos_b, rb) in combinations(targets, 2):
        if math.dist(pos_a, pos_b) <= ra + rb:
            yield f"{rid} #{a} 与 #{b} 的 E 范围可能交叠，请确认能分别选中"
    for (channel, chest), count in default_keys.items():
        if count > 1:
            yield f"{rid} 有 {count} 个{'宝箱' if chest else '锁'}共用默认频道 {channel}，独立谜题请分组"


def legacy_marker_notes(settings, markers, niches):
    # 与 jelly_phase_niche、stomach_route_rules 的实际索引范围一致。
    for rid in sorted(niches):
        for field, count in (("jelly_phase", 2), ("countdown_index", 4)):
            indices = Counter(f[field] for f in markers[rid] if field in f)
            if indices != Counter(range(count)):
                yield f"{rid} 水母机关需要 {field} 便签 0 至 {count-1} 各一处，请检查缺失或重复"
    for target in sorted({s["mirror_shard_room"] for s in settings.values() if s.get("mirror_shard_room")}):
        if not any(f.get("preview_mirror") for f in markers.get(target, [])):
            yield f"{target} 缺少镜面便签 preview_mirror"
        shards = Counter(f["mirror_shard"] for rid, notes in markers.items()
                         if settings[rid].get("mirror_shard_room") == target
                         for f in notes if "mirror_shard" in f)
        if shards != Counter(range(1, 6)):
            yield f"{target} 需要镜片便签 1 至 5 各一处，请检查缺失或重复"


def validate_current(path, strict_open):
    engine = ROOT.parent / "Godot4_LDtk实时热重载无字主工程"
    sys.path.insert(0, str(engine))
    try:
        import validate_ldtk_godot as runtime
    finally:
        sys.path.pop(0)
    runtime.check_tiled_world(path)
    rooms, exits, cache = {}, [], {}
    membranes = {}
    settings = {}
    markers, niches = {}, set()
    for e in read(path)["maps"]:
        p = path.parent / e["fileName"]
        room = read(p)
        props = runtime.tiled_properties(room)
        rid = props["id"]
        settings[rid] = props
        markers[rid] = []
        x, y, w, h = (e[k] for k in ("x", "y", "width", "height"))
        for name, ((ox, oy), (ow, oh), _) in rooms.items():
            check(x >= ox+ow or ox >= x+w or y >= oy+oh or oy >= y+h, f"{rid} 和 {name} 重叠")
        sets = {r["firstgid"]: runtime.cached_json(cache, (p.parent/r["source"]).resolve())
                for r in room["tilesets"]}
        terrain = next(l for l in room["layers"] if l["name"] in ("地形墙体", "Terrain"))
        air = {(x + i % room["width"] * 16, y + i // room["width"] * 16)
               for i, gid in enumerate(terrain["data"]) if not gid}
        rooms[rid] = ((x, y), (w, h), air)
        if strict_open:
            membranes[rid] = membrane_cells(sets, terrain["data"], room["width"], x, y)
        for layer in room["layers"]:
            if layer["name"] not in ("机关与实体", "Entities"):
                continue
            for note in interaction_notes(rid, p, room, layer["objects"]):
                print("搭图提示", note)
            for instance in layer["objects"]:
                obj, fields = runtime.tiled_object(instance, p, sets, cache)
                kind = obj.get("type") or obj.get("class")
                if kind in ("DesignNote", "设计备注", "设计便签", "备注占位"):
                    markers[rid].append(fields)
                if fields.get("jelly_niche_channel"):
                    niches.add(rid)
                if kind not in ("ExitDoor", "出口"):
                    continue
                rect = (obj["x"] + layer.get("offsetx", 0),
                        obj["y"] + layer.get("offsety", 0) - (obj["height"] if obj.get("gid") else 0),
                        obj["width"], obj["height"])
                exits.append((rid, fields["target_room"], rect, fields))
    for note in legacy_marker_notes(settings, markers, niches):
        print("搭图提示", note)
    if strict_open:
        pending = portals = 0
        problems = []
        for rid, dest, rect, fields in exits:
            a, b = settings[rid], settings[dest]
            if a["act"] != b["act"] and (a.get("defer_cross_act") or b.get("defer_cross_act")):
                pending += 1
                continue
            # 指定落点的传送口由 check_tiled_world 校验目标和落点，不计作步行接缝。
            if fields.get("use_authored_spawn") is True:
                portals += 1
                continue
            try:
                check_open_seam(rooms[rid], rooms[dest], rect, fields["direction"].lower(), f"{rid} → {dest}",
                                membranes[rid], membranes[dest])
            except ValueError as exc:
                problems.append(str(exc))
        print(f"{path.stem} 已检查 {len(exits)-pending-portals} 个步行出口，另有 {portals} 个指定落点出口，{pending} 个暂封跨幕口")
        check(not problems, "\n".join(problems))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--要求可步行接缝",action="store_true",dest="open_only",help="额外要求主路径所有接缝的边界都已开洞")
    args=parser.parse_args()
    validate_current(ROOT / "正式关卡/正式大世界.world", args.open_only)
    validate_current(ROOT / "示例/01_14房精选示范大世界/14房精选示范大世界.world", args.open_only)
    validate_sets(ROOT, build.source()[0])
    validate_editor(ROOT)
    # 旧版原图不再随项目分发。保持双次独立重建和旧版接缝检查，不写入示例目录。
    delivered = manifest(ROOT) if (ROOT/build.WORLD_REL).exists() else None
    with tempfile.TemporaryDirectory(prefix=".核验-",dir=ROOT) as tmp:
        for i in range(2):
            stage=Path(tmp)/str(i)
            stage.mkdir()
            subprocess.run([sys.executable,"-B","-c",
                            "import sys; from pathlib import Path; from build_tiled_world import generate; "
                            "generate(Path(sys.argv[1]))",str(stage)],
                           cwd=ROOT,env={**os.environ,"PYTHONHASHSEED":str(i+1)},check=True)
            stats = validate(stage, args.open_only)
            generated = manifest(stage)
            if delivered is None:
                delivered = generated
                for rel in generated:
                    if rel.parts[0] in ("tilesets", "templates"):
                        check((stage/rel).read_bytes() == (ROOT/rel).read_bytes(), f"共享文件重建不一致 {rel}")
            check(generated == delivered, f"第 {i+1} 次独立重建不一致")
    print("旧版参考世界（临时重建）")
    print(stats)
    print(f"{len(delivered)} 个生成文件经两次独立重建，逐字节一致。")
    print("MULTI_DECK_WHALE_PASS")
    print("WALKABLE_SEAMS_PASS")
    print("TILED_WORLD_PASS")


if __name__=="__main__":
    try:
        main()
    except (ValueError,KeyError,OSError,TypeError,subprocess.CalledProcessError) as err:
        sys.exit(f"校验失败：{err}")
