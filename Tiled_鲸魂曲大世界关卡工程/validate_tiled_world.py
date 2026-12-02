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


def validate_editor(path):
    from sprite_tiles import CREATURES, EFFECTS, HEROES
    project=read(path/build.PROJECT)
    subset(project,dict(folders=["rooms","templates","tilesets","assets"],extensionsPath="",automappingRulesFile=""),"Tiled 项目")
    classes={t["name"]:t for t in project["propertyTypes"]}
    check(set(classes)==set(build.NAMES.values()),"项目自定义类不完整")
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
            base=next(r["firstgid"] for r in build.REFS if r["source"]==ref["source"])
            gid=base+obj["gid"]-ref["firstgid"]
            values={p["name"]:p["value"] for p in obj["properties"]}
            check(gid in visual and gid==build.object_gid(kind,values),name+" 模板图块无效")
    return visual


def validate_terrain(rid, data, w, h, materials, stamps, rules):
    check(all(type(n) is int and (n==0 or 0<n<257 and n in materials) for n in data),rid+" 地形 GID 无效")
    grid=[materials[n] if n else 0 for n in data]
    for i,gid in enumerate(data):
        if gid:
            kind=grid[i]
            x,y=i%w,i//w
            pattern=rules[kind,stamps[gid]]
            for j,value in enumerate(pattern):
                nx,ny=x+j%3-1,y+j//3-1
                same=0<=nx<w and 0<=ny<h and grid[ny*w+nx]==kind
                check(not value or same==(value>0),f"{rid} ({x},{y}) 的接边原画与邻格不符")
    return grid


def validate_seam(a,b,door,spawn,boxes,cells,originals,allowed):
    x,y,w,h=boxes[a]
    u,v,s,t=boxes[b]
    dx,dy,dw,dh=(door[k] for k in ("x","y","width","height"))
    side=props(door["properties"])["direction"][1]
    horizontal=x+w==u or u+s==x
    side_expected=("right" if x+w==u else "left") if horizontal else ("down" if y+h==v else "up")
    label=f"{a} → {b}"
    check(side==side_expected and dx%16==dy%16==0,label+" 门向或网格有误")
    if horizontal:
        check((dw,dh)==(16,48) and dx==(w-16 if side=="right" else 0),label+" 水平门未贴边")
        cross=y+dy
        expected_x=16 if side=="right" else s-16-spawn["width"]
        expected_y=cross-v+dh
    else:
        check((dw,dh)==(48,16) and dy==(h-16 if side=="down" else 0),label+" 竖井未贴边")
        cross=x+dx
        expected_x=cross-u+(dw-spawn["width"])/2
        expected_y=16+spawn["height"] if side=="down" else t-16
    check((spawn["x"],spawn["y"])==(expected_x,expected_y),label+" 目标出生点未落在门内")
    for rid,high in ((a,side in ("right","down")),(b,side in ("left","up"))):
        bx,by,bw,bh=boxes[rid]
        cols,rows=bw//16,bh//16
        start=int(cross-(by if horizontal else bx))//16
        limit=cols if horizontal else rows
        for depth in range(limit):
            normal=limit-depth-1 if high else depth
            strip=[]
            for k in range(4 if horizontal else 3):
                col,row=(normal,start+k) if horizontal else (start+k,normal)
                check(0<=col<cols and 0<=row<rows,label+" 门口越界")
                strip.append(row*cols+col)
            check(all(cells[rid][j]==0 for j in strip[:3]),label+" 门内仍有墙体")
            if depth>=3 and all(originals[rid][j]==0 for j in strip[:3]):
                break
            allowed[rid].update(strip)
            if horizontal:
                check(cells[rid][strip[3]] in (1,3),label+" 门槛缺少硬骨或柔肉地板")
        else:
            raise ValueError(label+" 门口未通向房内")


def validate(path, strict_open=False):
    project, levels, bp = build.source()
    materials,stamps = validate_sets(path,project)
    visual=validate_editor(path)
    terrain=next(l for l in project["defs"]["layers"] if l["identifier"]=="Terrain")
    rules={(k,r["tileRectsIds"][0][0]):r["pattern"] for k,g in enumerate(terrain["autoRuleGroups"],1) for r in g["rules"]}
    world=read(path/"whale_requiem.world")
    subset(world,dict(type="world",onlyShowAdjacentMaps=False),"世界")
    ids=build.IDS
    check(len(world["maps"])==31 and {e["fileName"] for e in world["maps"]}=={f"rooms/{k}.tmj" for k in ids},
          "世界索引必须恰好收录 31 个相对路径")
    check({p.stem for p in (path/"rooms").glob("*.tmj")}==set(ids),"房间文件清单有误")
    boxes={Path(e["fileName"]).stem:tuple(e[k] for k in ("x","y","width","height")) for e in world["maps"]}
    from layout import contact
    moved_spawns={(e["to"],p["target_spawn"]) for rid,level in levels.items()
                  for obj in next(l["entityInstances"] for l in level["layerInstances"] if l["__identifier"]=="Entities")
                  if obj["__identifier"]=="ExitDoor" for p in [build.fields(obj)] for e in [{"to":p["target_room"]}]
                  if contact(boxes[rid],boxes[e["to"]])}
    original_grids={}
    allowed={rid:set() for rid in ids}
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
            if key=="Terrain":
                original_grids[rid]=src["intGridCsv"]
                cells[rid]=validate_terrain(rid,data,w//16,h//16,materials,stamps,rules)
                continue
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
        group=m["layers"][2]["objects"]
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
            moved=(kind=="ExitDoor" and contact(boxes[rid],boxes[values["target_room"]]))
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
    open_seams=set()
    for a,b,spawn,side,door in exits:
        check((b,spawn) in spawns,f"{a} → {b} 目标落点不存在")
        if touches(a,b):
            validate_seam(a,b,door,spawns[b,spawn],boxes,cells,original_grids,allowed)
            open_seams.add((a,b))
    check(len(open_seams)>=51 and set(pairwise(ids))<=open_seams,"共边或主路未全部打通")
    for rid,grid in cells.items():
        check(all(before==after or j in allowed[rid] for j,(before,after) in
                  enumerate(zip(original_grids[rid],grid))),rid+" 门口以外的地形材质发生变化")
    with Image.open(path/build.OVERVIEW) as im:
        check(im.format=="PNG" and im.size==(2560,1440) and im.mode=="RGB","总览图格式有误")
        im.verify()
    with Image.open(path/build.OVERVIEW) as im:
        im.load()
        check(len(im.getcolors(16777216))>200,"总览图画面异常")
    return (f"31 个房间零重叠，主路 30/30，{len(open_seams)}/57 个有向出口已打通双侧共墙。\n"
            f"167 个像素实体，57 个矩形出口，6 条压力板连线，17 个对象模板。")


def manifest(folder):
    files=[folder/"whale_requiem.world", folder/build.OVERVIEW, folder/build.PROJECT]
    for sub in ("rooms","tilesets","assets","templates"):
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
    print("WALKABLE_SEAMS_PASS")
    print("TILED_WORLD_PASS")


if __name__=="__main__":
    try:
        main()
    except (ValueError,KeyError,OSError,TypeError) as err:
        sys.exit(f"校验失败：{err}")
