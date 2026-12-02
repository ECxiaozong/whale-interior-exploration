#!/usr/bin/env python3
"""独立核验交付文件；在工程内的临时目录重建两次，逐字节比对。"""
import argparse
import hashlib
import re
import shutil
import sys
import tempfile
from collections import Counter
from itertools import combinations, pairwise
from pathlib import Path

from PIL import Image

sys.dont_write_bytecode = True
import build_tiled_world as build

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
    check({p.stem for p in (path/"tilesets").glob("*.tsj")}==set(build.SETS), "瓦片集清单有误")
    for i,(name,art) in enumerate(zip(build.SETS,build.ATLAS)):
        ts = read(path/"tilesets"/(name+".tsj"))
        image = path/"assets"/Path(art).name
        check(image.read_bytes()==(build.ART/art).read_bytes(), f"{image.name} 与权威图集不同")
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
            stamps[gid]=frame
            if i<2:
                key,labels = (("terrain_kind",build.WALL),("fluid_kind",build.FLUID))[i]
                kind=p[key][1]
                check(p[key][0]=="int" and 1<=kind<=6 and labels[kind-1]==t["class"], f"{name} 材质有误")
                materials[gid]=kind
        if i==0:
            check(len(ts["wangsets"])==6, "墙面应有六种地形笔刷")
            for kind,ws in enumerate(ts["wangsets"],1):
                subset(ws,dict(name=build.WALL[kind-1],type="mixed"),"地形笔刷")
                check(len(ws["colors"])==1 and ws["colors"][0]["name"]==ws["name"],"笔刷颜色名称有误")
                masks={r["tileRectsIds"][0][0]:[int(r["pattern"][n]==kind) for n in (1,2,5,8,7,6,3,0)]
                       for r in groups[kind-1]["rules"]}
                marked=set()
                patterns=set()
                for t in ws["wangtiles"]:
                    gid=1+t["tileid"]
                    check(gid not in marked and materials[gid]==kind,"笔刷瓦片材质有误")
                    check(t["wangid"]==masks.get(stamps[gid],[1]*8),"瓦片八方向接边掩码有误")
                    marked.add(gid)
                    patterns.add(tuple(t["wangid"]))
                expected={1+i for i,t in tiles.items() if t["class"]==ws["name"]}
                check(marked==expected and 1+ws["tile"] in marked and 1+ws["colors"][0]["tile"] in marked,
                      "笔刷覆盖或图标有误")
                if kind<=4:
                    check(len(patterns)==47,"基础墙面未覆盖全部 47 种接边")
    return materials,stamps


def validate(path, strict_open=False):
    project, levels, bp = build.source()
    materials,stamps = validate_sets(path,project)
    world=read(path/"whale_requiem.world")
    subset(world,dict(type="world",onlyShowAdjacentMaps=False),"世界")
    ids=build.IDS
    check(len(world["maps"])==31 and {e["fileName"] for e in world["maps"]}=={f"rooms/{k}.tmj" for k in ids},
          "世界索引必须恰好收录 31 个相对路径")
    check({p.stem for p in (path/"rooms").glob("*.tmj")}==set(ids),"房间文件清单有误")
    boxes={}
    cells={}
    objects=Counter()
    spawns={}
    exits=[]
    links=0
    seen=set()
    for entry in world["maps"]:
        rid=Path(entry["fileName"]).stem
        level=levels[rid]
        m=read(path/entry["fileName"])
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
            original={tuple(t["px"]):t for t in src["autoLayerTiles"]}
            for j,(raw,kind) in enumerate(zip(data,src["intGridCsv"])):
                check(type(raw) is int and 0<=raw<=0xffffffff,rid+" 全局编号格式无效")
                xy=(j%(w//16)*16,j//(w//16)*16)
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
            if key=="Terrain":
                cells[rid]=data
        group=m["layers"][2]["objects"]
        srcs=originals["Entities"]["entityInstances"]
        check(len(group)==len(srcs),rid+" 实体数量不符")
        # 通过空间、类别及字段认领源对象，允许在对象层内调整顺序。
        by_signature=default_entities(srcs)
        by_iid={}
        references=[]
        for o in group:
            oid=o["id"]
            check(type(oid) is int and oid>0 and oid not in seen and m["nextobjectid"]>oid,rid+" 对象编号不唯一")
            seen.add(oid)
            kind=o["type"]
            check(kind in build.NAMES and o.get("class")==build.NAMES[kind] and o["name"].startswith(build.NAMES[kind]),
                  rid+" 实体的中英文名有误")
            check(o.get("rotation",0)==0 and o.get("visible",True) and "gid" not in o,rid+" 对象矩形有误")
            op=props(o["properties"])
            sig=(kind,o["x"],o["y"],o["width"],o["height"],tuple(sorted((k,v) for k,v in op.items() if k!="linked_gate_id")))
            check(by_signature.get(sig),f"{rid} {o['name']} 的位置、边界或属性不符")
            original=by_signature[sig].pop()
            by_iid[original["iid"]]=o
            xy=(o["x"]+o["width"]/2,o["y"]+o["height"]/2)
            if kind=="Plate":
                check(op["linked_gate_id"][0]=="object",rid+" 压力板缺少对象线")
                references.append((op["linked_gate_id"][1], build.fields(original)["linked_gate"]["entityIid"]))
            else:
                check("linked_gate_id" not in op,"非压力板出现连线")
            if kind=="ExitDoor":
                exits.append((rid,op["target_room"][1],op["target_spawn"][1],op["direction"][1],xy))
            if kind=="Spawn":
                key=(rid,op["spawn_id"][1])
                check(key not in spawns,rid+" 出生点标识重复")
                spawns[key]=xy
            objects[kind]+=1
        for oid,iid in references:
            check(by_iid[iid]["type"]=="Gate" and by_iid[iid]["id"]==oid,rid+" 压力板所连闸门与原始引用不符")
            links+=1
    check(sum(objects.values())==224 and len(exits)==57 and links==6,"实体、出口或压力板统计不符")
    check(Counter((a,b) for a,b,*_ in exits)==Counter((k,e["to"]) for k,room in bp.items() for e in room["exits"]),"出口与策划蓝图不符")
    def intersection(a,b):
        x,y,w,h=boxes[a]
        u,v,s,t=boxes[b]
        return min(x+w,u+s)-max(x,u),min(y+h,v+t)-max(y,v)
    def touches(a,b):
        dx,dy=intersection(a,b)
        return min(dx,dy)==0 and max(dx,dy)>0
    for a,b in combinations(ids,2):
        check(min(intersection(a,b))<=0, f"{a} 和 {b} 房框重叠")
    for a,b in pairwise(ids):
        check(touches(a,b),f"主路 {a} → {b} 缺少共边")
    same_height=[]
    open_seams=[]
    contact_count=0
    for a,b,spawn,side,src in exits:
        check((b,spawn) in spawns,f"{a} → {b} 目标落点不存在")
        contact_count+=touches(a,b)
        x,y,w,h=boxes[a]
        u,v,s,t=boxes[b]
        tx,ty=spawns[b,spawn]
        right=side=="right"
        if (x+w==u if right else u+s==x) and (tx<s/2)==right and y+src[1]==v+ty:
            same_height.append((a,b))
            row_a=int(src[1]//16)
            row_b=int(ty//16)
            edge_a=(w//16-1) if right else 0
            edge_b=0 if right else (s//16-1)
            if cells[a][row_a*(w//16)+edge_a]==cells[b][row_b*(s//16)+edge_b]==0:
                open_seams.append((a,b))
    check(contact_count>=51 and len(same_height)>=48,"实测共边或对向同高出口不足")
    if strict_open:
        missed=set(pairwise(ids))-set(open_seams)
        check(not missed, f"原墙体阻断或门向不符：{len(missed)} 处主路未打通")
    with Image.open(path/build.OVERVIEW) as im:
        check(im.format=="PNG" and im.size==(2560,1440) and im.mode=="RGB","总览图格式有误")
        im.verify()
    with Image.open(path/build.OVERVIEW) as im:
        im.load()
        check(len(im.getcolors(16777216))>200,"总览图画面异常")
    return (f"31 个房间，主路 30/30 共边，零重叠；{contact_count}/57 个有向出口连接共边房间，"
            f"{len(same_height)} 个对向同高，{len(open_seams)} 个在该高度有双侧空格。\n"
            f"224 个实体，57 个出口，6 条压力板连线。")


def default_entities(srcs):
    result={}
    for e in srcs:
        w,h=e["width"],e["height"]
        x=e["px"][0]-e["__pivot"][0]*w
        y=e["px"][1]-e["__pivot"][1]*h
        sig=(e["__identifier"],x,y,w,h,tuple(sorted(typed_fields(e).items())))
        result.setdefault(sig,[]).append(e)
    return result


def manifest(folder):
    files=[folder/"whale_requiem.world", folder/build.OVERVIEW]
    for sub in ("rooms","tilesets","assets"):
        files.extend(p for p in (folder/sub).rglob("*") if p.is_file())
    return {p.relative_to(folder):hashlib.sha256(p.read_bytes()).digest() for p in files}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--要求可步行接缝",action="store_true",dest="open_only",help="额外要求主路径所有接缝的边界都已开洞")
    parser.add_argument("--证明布局上限", action="store_true", dest="prove", help="用 Z3 排除所有能增加对向同高出口数的整格布局")
    args=parser.parse_args()
    stats=validate(ROOT,args.open_only)
    delivered=manifest(ROOT)
    with tempfile.TemporaryDirectory(prefix=".核验-",dir=ROOT) as tmp:
        for i in range(2):
            stage=Path(tmp)/str(i)
            stage.mkdir()
            build.generate(stage)
            check(manifest(stage)==delivered,f"第 {i+1} 次独立重建与交付文件不一致")
    print(stats)
    if args.prove:
        from layout import certify_optimum
        binary=shutil.which("z3")
        check(binary, "证明布局上限需要安装 Z3")
        entries=read(ROOT/"whale_requiem.world")["maps"]
        boxes={Path(e["fileName"]).stem:tuple(e[k] for k in ("x","y","width","height")) for e in entries}
        maps={rid:read(ROOT/"rooms"/(rid+".tmj")) for rid in build.IDS}
        print(certify_optimum(maps,boxes,binary))
    print(f"{len(delivered)} 个生成文件经两次独立重建，逐字节一致。")
    print("TILED_WORLD_PASS")


if __name__=="__main__":
    try:
        main()
    except (ValueError,KeyError,OSError,TypeError) as err:
        sys.exit(f"校验失败：{err}")
