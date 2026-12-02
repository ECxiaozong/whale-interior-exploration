#!/usr/bin/env python3
"""Offline LDtk 1.5.3 schema, atlas, gameplay-contract and graph checks. Needs Pillow."""
import hashlib
import json
import re
import sys
from collections import Counter, defaultdict
from itertools import combinations
from pathlib import Path
from uuid import UUID

from PIL import Image

ROOT=Path(__file__).resolve().parent
TRACKS=("","01_act1_mouth","02_act2_stomach","03_act3_lung","04_act4_heart","05_act5_brain","06_act6_requiem")
NAMES={"Terrain":"HardBone BrittleRock SoftFlesh Mucus OneWayBone ExitTeeth".split(),
       "Fluids":"Water Acid WindUp WindLeft WindRight MirrorWater".split()}
LAYERS=["Entities","Fluids","Terrain"]
ASSETS={"Terrain":"wall_2x2_autotile_sheet.png","Fluids":"fluid_water_acid_sheet.png","Props":"props_sheet.png"}
ART_HASHES={"Terrain":"c6c41f4fbaa1c137a9e92ab72697f5d6074a14a66e2c5e7f43fa8dd5665a1678",
            "Fluids":"932feacf6a6e7580bbdc3da3d69dd338b7572fd10e06c26c37cf93147b68449d",
            "Props":"b7bf3937e05c67a973fb872bf0243a3423658ed8f42cc7e2b5039ec8558e1c61"}
LEVEL_FIELDS={"act":"Int","bgm_track":"String","shader_id":"Int","mirror_y":"Int"}
ENTITY_FIELDS={
    "Spawn":"spawn_id", "ExitDoor":"target_room target_spawn direction", "Crate":"channel",
    "Plate":"channel linked_gate", "Gate":"channel requires_plates", "Salt":"channel",
    "AcidRaft":"channel range_px", "Orange":"orange_id", "Altar":"ability act", "Spike":"direction",
    "HeavyAnchor":"channel is_final", "Spirit":"animal is_mirror_reveal","AbyssalEye":"radius_px",
    "WhaleGhostTrigger":"speed", "HoldoutGate":"animal","MirrorBridge":"width_tiles","PurpleCandle":"channel"}
TYPES={"linked_gate":"EntityRef","requires_plates":"Int","range_px":"Int","act":"Int","is_final":"Bool",
       "is_mirror_reveal":"Bool","radius_px":"Int","speed":"Float","width_tiles":"Int"}
JSON_TYPES={"array":(list,), "object":(dict,), "number":(float,int), "boolean":(bool,),
            "integer":(int,), "string":(str,), "null":(type(None),)}


def check(condition, message):
    if not condition:
        raise ValueError(message)


def schema_check(value,node,schema,path="$"):
    """Evaluate every validation keyword used by the pinned official Draft 7 schema."""
    if "$ref" in node:
        target=schema
        for part in node["$ref"].split("/")[1:]:
            target=target[part]
        return schema_check(value,target,schema,path)
    if "oneOf" in node:
        hits=0
        for variant in node["oneOf"]:
            try:
                schema_check(value,variant,schema,path)
                hits+=1
            except ValueError:
                pass
        check(hits==1,f"{path}: oneOf")
    if "type" in node:
        kinds=node["type"]
        check(any(type(value) in JSON_TYPES[t] for t in kinds),f"{path}: expected {kinds}")
    if "enum" in node:
        check(value in node["enum"],f"{path}: invalid enum value")
    if isinstance(value,list) and node.get("items"):
        for i,v in enumerate(value):
            schema_check(v,node["items"],schema,f"{path}[{i}]")
    if isinstance(value,dict):
        props=node.get("properties",{})
        missing=set(node.get("required",[]))-value.keys()
        check(not missing,f"{path}: missing {missing}")
        if node.get("additionalProperties") is False:
            check(value.keys()<=props.keys(),f"{path}: unexpected {value.keys()-props.keys()}")
        for key in value.keys()&props.keys():
            schema_check(value[key],props[key],schema,path+"."+key)


def walk(obj):
    if isinstance(obj,dict):
        yield obj
        for v in obj.values():
            yield from walk(v)
    if isinstance(obj,list):
        for v in obj:
            yield from walk(v)


def unique(items,label):
    counts=Counter(items)
    check(all(n==1 for n in counts.values()),f"Duplicate {label}: {[k for k,n in counts.items() if n>1][:4]}")
    return set(counts)


def field_defs(defs,wanted):
    unique((f["identifier"] for f in defs),"field name")
    check({f["identifier"]:f["__type"] for f in defs}==wanted,f"Field contract: expected {wanted}")
    for f in defs:
        check(f["type"]=="F_"+f["__type"] and not f["isArray"],f["identifier"]+" editor type")
    return {f["identifier"]:f for f in defs}


def instance_fields(inst,definitions,where):
    vals={}
    for f in inst["fieldInstances"]:
        k=f["__identifier"]
        check(k in definitions and k not in vals,where+": unexpected or duplicate "+k)
        t=definitions[k]["__type"]
        v=f["__value"]
        check((f["__type"],f["defUid"])==(t,definitions[k]["uid"]),where+" field definition: "+k)
        types={"String":(str,),"Int":(int,),"Float":(float,int),"Bool":(bool,),"EntityRef":(dict,type(None))}
        check(type(v) in types[t],where+" field type: "+k)
        if isinstance(v,str):
            check(re.fullmatch(r"[A-Za-z0-9_-]*",v) and not re.search(r"sudoku|nonogram|dialog|narrat|pipe.?puzzle",v,re.I),
                  where+" expects a machine identifier: "+k)
        # LDtk reconstructs values from realEditorValues when opening the file.
        raw=f["realEditorValues"]
        check(len(raw)<=1,where+" scalar editor value "+k)
        raw=(raw or [None])[0] or definitions[k].get("defaultOverride")
        if raw:
            kind="String" if t=="EntityRef" else t
            expected=v.get("entityIid") if t=="EntityRef" and v else v
            check(raw==dict(id="V_"+kind,params=[expected]),where+" editor/export mismatch "+k)
        else:
            check(v in (False,0,"",None),where+" missing editor value "+k)
        vals[k]=v
    check(vals.keys()==definitions.keys(),where+" missing field(s)")
    return vals


def png(path,size=None):
    with Image.open(path) as im:
        check(im.format=="PNG" and (not size or im.size==size),f"{path.name}: PNG dimensions")
        im.verify()  # Check chunk CRCs as well as header.
    with Image.open(path) as im:
        im.load()
        check(im.getbbox() and len(im.convert("RGB").resize((128,72)).getcolors(128*72))>8,
              path.name+": empty image")
        return im.size


def inside(rect,atlas):
    return (rect["tilesetUid"]==atlas["uid"] and all(type(rect[k]) is int for k in ("x","y","w","h"))
            and min(rect["x"],rect["y"])>=0 and min(rect["w"],rect["h"])>0
            and rect["x"]+rect["w"]<=atlas["pxWid"] and rect["y"]+rect["h"]<=atlas["pxHei"])


def grid_layer(layer,definition,atlas,where):
    w,h=layer["__cWid"],layer["__cHei"]
    csv=layer["intGridCsv"]
    check(len(csv)==w*h and all(type(v) is int and 0<=v<=6 for v in csv),where+" IntGrid CSV")
    check((layer["__tilesetDefUid"],layer["__tilesetRelPath"])==(atlas["uid"],atlas["relPath"]),where+" atlas")
    rules={r["uid"]:r for g in definition["autoRuleGroups"] if g["active"] for r in g["rules"] if r["active"]}
    painted={i for i,v in enumerate(csv) if v}
    seen=set()
    for tile in layer["autoLayerTiles"]:
        x,y=tile["px"]
        sx,sy=tile["src"]
        check(0<=x<w*16 and 0<=y<h*16 and x%16==y%16==0,where+" tile destination")
        check(0<=sx<=atlas["pxWid"]-16 and 0<=sy<=atlas["pxHei"]-16 and sx%16==sy%16==0,
              where+" tile source")
        check(tile["t"]==sx//16+sy//16*atlas["__cWid"] and 0<=tile["f"]<=3 and 0<tile["a"]<=1,
              where+" tile index/flags/alpha")
        rid,idx=tile["d"]
        check(idx==x//16+y//16*w and idx in painted and idx not in seen and rid in rules,where+" tile provenance")
        seen.add(idx)
        r=rules[rid]
        check([tile["t"]] in r["tileRectsIds"],where+" wrong rule tile")
        for i,expected in enumerate(r["pattern"]):
            dx=i%r["size"]-r["size"]//2
            dy=i//r["size"]-r["size"]//2
            ax=x//16+(-dx if tile["f"]&1 else dx)
            ay=y//16+(-dy if tile["f"]&2 else dy)
            actual=csv[ax+ay*w] if 0<=ax<w and 0<=ay<h else r["outOfBoundsValue"]
            ok=(expected==0 or (expected>0 and actual==expected) or (expected<0 and actual!=-expected))
            check(ok,where+f" stale rule {rid} at {x},{y}")
    check(seen==painted and seen,where+" missing auto tiles or empty IntGrid")


def external_levels(index, root, schema):
    room_ids = {f"R{i:02}" for i in range(1, 31)} | {"SEA"}
    check(len(index) == len(room_ids) and {level["identifier"] for level in index} == room_ids,
          "Expected R01 through R30 and SEA in the world index")
    expected = set()
    levels = []
    for entry in index:
        rid = entry["identifier"]
        rel = f"whale_requiem/{rid}.ldtkl"
        check(entry["externalRelPath"] == rel and entry["layerInstances"] is None, rid + " index storage")
        expected.add(root / rel)
        level = json.loads((root / rel).read_text(encoding="utf-8"))
        schema_check(level, {"$ref": "#/otherTypes/Level"}, schema, rel)
        check(level["externalRelPath"] is None and isinstance(level["layerInstances"], list), rel + " storage")
        check(dict(level, externalRelPath=rel, layerInstances=None) == entry, rel + " metadata differs from index")
        levels.append(level)
    files = {path for path in (root / "whale_requiem").rglob("*.ldtkl") if path.is_file()}
    check(files == expected, f"Orphan external levels: {sorted(files - expected)}")
    return levels


def validate(root=ROOT):
    p=json.loads((root/"whale_requiem.ldtk").read_text())
    schema=json.loads((root/"schema/JSON_SCHEMA.json").read_text())
    check(schema["version"]=="1.5.3","Schema version")
    schema_check(p,{"$ref":"#/LdtkJsonRoot"},schema)
    check(not p.get("tutorialDesc") and set(p)<=schema["LdtkJsonRoot"]["properties"].keys()|{"__header__"},
          "Unexpected project text or extension")
    for k,v in dict(jsonVersion="1.5.3",worldLayout="Free",defaultGridSize=16,externalLevels=True,
                    simplifiedExport=False,worlds=[]).items():
        check(p[k]==v,k)
    p["levels"] = external_levels(p["levels"], root, schema)
    nodes=list(walk(p))
    check(not any(obj.get("doc") for obj in nodes if obj is not p.get("__header__")), "Unexpected text in project data")
    check(not re.search(r"sudoku|nonogram|pipe.?puzzle|dialogue|数独|数织|管道谜题|对白",
                        json.dumps(p,ensure_ascii=False),re.I),"Unexpected puzzle or dialogue content")
    uids=unique((obj["uid"] for obj in nodes if "uid" in obj),"uid")
    check(min(uids)>=0 and max(uids)<p["nextUid"],"nextUid")
    iids=unique([p["dummyWorldIid"]]+[obj["iid"] for obj in nodes if "iid" in obj],"iid")
    for key in iids:
        check(str(UUID(key))==key,"Invalid iid "+key)
    defs=p["defs"]
    check(not defs["enums"] and not defs["externalEnums"] and not p["customCommands"],"Unexpected schema extensions")
    tilesets={s["relPath"]:s for s in defs["tilesets"]}
    check(len(defs["tilesets"])==3 and tilesets.keys()=={"assets/"+v for v in ASSETS.values()},"Local art paths")
    sheets={k:tilesets["assets/"+v] for k,v in ASSETS.items()}
    for name,atlas in sheets.items():
        file=(root/atlas["relPath"]).resolve()
        check(file.parent==(root/"assets").resolve() and file.is_relative_to(root.resolve()),"Asset outside project")
        w,h=png(file,(atlas["pxWid"],atlas["pxHei"]))
        check(hashlib.sha256(file.read_bytes()).hexdigest()==ART_HASHES[name],name+" artwork differs from original")
        check((atlas["tileGridSize"],atlas["spacing"],atlas["padding"],atlas["__cWid"],atlas["__cHei"])==
              (16,0,0,w//16,h//16) and w%16==h%16==0,"Atlas grid dimensions")
    check([l["identifier"] for l in defs["layers"]]==LAYERS,"Layer definition order")
    for d in defs["layers"]:
        name=d["identifier"]
        kind="Entities" if name=="Entities" else "IntGrid"
        check(d["__type"]==d["type"]==kind and d["gridSize"]==16,name+" definition")
        if name in NAMES:
            check([(v["value"],v["identifier"]) for v in d["intGridValues"]]==list(enumerate(NAMES[name],1)),
                  name+" value definitions")
            atlas=sheets[name]
            check(d["tilesetDefUid"]==atlas["uid"],name+" wrong sheet")
            centers=set()
            for g in d["autoRuleGroups"]:
                check(g["active"] and not g["isOptional"] and g["rules"],name+" inactive rule group")
                for r in g["rules"]:
                    n=r["size"]
                    check(r["active"] and n in (1,3,5,7,9) and len(r["pattern"])==n*n and r["tileRectsIds"],
                          name+" invalid rule")
                    centers.add(r["pattern"][n*n//2])
                    for rect in r["tileRectsIds"]:
                        check(rect and all(0<=t<atlas["__cWid"]*atlas["__cHei"] for t in rect),name+" rule atlas bounds")
            check(centers==set(range(1,7)),name+" missing paint rules")
    entity_defs={e["identifier"]:e for e in defs["entities"]}
    check(len(defs["entities"])==len(ENTITY_FIELDS) and entity_defs.keys()==ENTITY_FIELDS.keys(),"Entity palette")
    ef={}
    for name,e in entity_defs.items():
        ef[name]=field_defs(e["fieldDefs"],{k:TYPES.get(k,"String") for k in ENTITY_FIELDS[name].split()})
        for rect in (e["tileRect"],e["uiTileRect"]):
            check(rect is None or inside(rect,sheets["Props"]),name+" icon bounds")
    link=ef["Plate"]["linked_gate"]
    check(link["canBeNull"] and not link["allowOutOfLevelRef"] and link["allowedRefs"]=="OnlySpecificEntity"
          and link["allowedRefsEntityUid"]==entity_defs["Gate"]["uid"],"Plate picker must select local Gate")
    lf=field_defs(defs["levelFields"],LEVEL_FIELDS)
    levels={l["identifier"]:l for l in p["levels"]}
    for a,b in combinations(levels.values(),2):
        check(any(a[k]+a[size]<=b[k] or b[k]+b[size]<=a[k] for k,size in (("worldX","pxWid"),("worldY","pxHei"))),
              f"Overlap {a['identifier']} / {b['identifier']}")
    gates={}
    plates=[]
    spawns=defaultdict(set)
    doors=[]
    counts=Counter()
    tile_count = 0
    animals={"shrimp","puffer","octopus"}
    for rid,l in levels.items():
        w,h=l["pxWid"],l["pxHei"]
        check(UUID(l["iid"]).version==4 and l.get("externalRelPath") is None,rid+" level IID/storage")
        check(min(w,h)>0 and w%16==h%16==0,rid+" room dimensions")
        f=instance_fields(l,lf,rid)
        act=f["act"]
        expected_act=0 if rid=="SEA" else 1+sum(int(rid[1:])>end for end in (4,10,16,21,26))
        check(act==expected_act and f["bgm_track"]==TRACKS[act],rid+" act/music")
        check(1<=f["shader_id"]<=8 and -1<=f["mirror_y"]<h,rid+" shader/mirror")
        check([a["__identifier"] for a in l["layerInstances"]]==LAYERS,rid+" layer order")
        door_locations=set()
        for layer,d in zip(l["layerInstances"],defs["layers"]):
            name=d["identifier"]
            check((layer["layerDefUid"],layer["levelId"],layer["__type"],layer["__gridSize"],layer["__cWid"],layer["__cHei"])
                  ==(d["uid"],l["uid"],d["type"],16,w//16,h//16),rid+"/"+name+" layer dimensions or definition")
            if name!="Entities":
                check(not layer["entityInstances"],rid+" entities outside Entities layer")
                grid_layer(layer,d,sheets[name],rid+"/"+name)
                tile_count += len(layer["autoLayerTiles"])
                continue
            check(not layer["intGridCsv"] and not layer["autoLayerTiles"],rid+" Entities layer data")
            for e in layer["entityInstances"]:
                kind=e["__identifier"]
                check(kind in ef and e["defUid"]==entity_defs[kind]["uid"],rid+" entity definition")
                x,y=e["px"]
                check(0<=x<w and 0<=y<h and len(e["__grid"])==2,rid+"/"+kind+" position")
                f=instance_fields(e,ef[kind],rid+"/"+kind)
                counts[kind]+=1
                if kind=="Spawn":
                    sid=f["spawn_id"]
                    check(sid and sid not in spawns[rid],rid+" duplicate or empty spawn")
                    spawns[rid].add(sid)
                if kind=="ExitDoor":
                    check(f["direction"] in {"left","right","up","down"},rid+" door direction")
                    check((x,y) not in door_locations,rid+" coincident exits")
                    door_locations.add((x,y))
                    doors.append((rid,f["target_room"],f["target_spawn"]))
                if kind=="Gate":
                    check(f["requires_plates"]>=1,rid+" gate threshold")
                    gates[e["iid"]]=(layer["iid"],l["iid"],p["dummyWorldIid"],f["channel"])
                if kind=="Plate":
                    plates.append((rid,f["linked_gate"],f["channel"],layer["iid"],l["iid"]))
                if kind in ("Spirit","HoldoutGate"):
                    check(f["animal"] in animals,rid+" unknown spirit")
                if kind=="Altar":
                    check(f["ability"] in animals|{""} and f["act"]==act,rid+" altar")
    check(set(counts)==set(ENTITY_FIELDS),"Missing physical mechanism")
    for rid,ref,channel,layer,level in plates:
        check(isinstance(ref,dict) and set(ref)=={"entityIid","layerIid","levelIid","worldIid"},rid+" plate reference")
        check((ref["layerIid"],ref["levelIid"],ref["worldIid"],channel)==
              (layer,level,p["dummyWorldIid"],channel)==gates.get(ref["entityIid"]),rid+" wrong gate scope or channel")
    edges=set()
    for src,dst,spawn in doors:
        check(dst in levels and spawn in spawns[dst],f"{src} -> {dst}/{spawn}: unresolved arrival")
        edges.add((src,dst))
    # Independently verify the authored directed topology, including one-way act boundaries.
    short={(f"R{i:02}",f"R{i+1:02}") for i in range(1,30)}
    short.update((f"R{i:02}",f"R{i-1:02}") for i in range(2,27) if i not in (5,11,17,22))
    short.update({("R27","R20"),("R20","R28"),("R28","R15"),("R15","R29"),("R29","R09"),
                  ("R09","R30"),("R30","SEA")})
    check(short<=edges and not any(a=="SEA" for a,b in edges),f"Missing blueprint connections: {short-edges}")
    check(all(spawns[rid] for rid in levels),"Every room needs an arrival point")
    entity_count = sum(counts.values())
    for label, actual, expected in (("exits", len(doors), 57), ("entities", entity_count, 224),
                                    ("linked plates", len(plates), 6), ("auto-layer tiles", tile_count, 4916)):
        check(actual == expected, f"Expected {expected} {label}, found {actual}")
    png(root/"00_LDtk_30房大世界总览图.png",(2560,1440))
    print(f"{len(levels)} levels | {len(doors)} exits | {entity_count} entities | {len(plates)} linked plates"
          f" | {tile_count} auto-layer tiles | 0 room overlaps")


if __name__=="__main__":
    try:
        validate()
    except (OSError,ValueError,KeyError,IndexError,TypeError) as exc:
        sys.exit(f"LDTK_WORLD_FAIL {exc}")
    print("LDTK_EXTERNAL_LEVELS_PASS")
    print("LDTK_WORLD_PASS")
