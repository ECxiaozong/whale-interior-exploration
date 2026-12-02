#!/usr/bin/env python3
"""Build the single-world LDtk project from the live blueprint and in-memory graybox compiler."""
import hashlib
import itertools
import json
import re
import runpy
import shutil
import tempfile
import uuid
from collections import defaultdict
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
ART = ROOT / "场景瓦片与视差背景包"
BLUEPRINT = ROOT / "完整关卡策划蓝图/rooms_blueprint.json"
COMPILER = ROOT / "Godot4_30房全图灰盒工程/tools/compile_30_rooms.py"
ATLAS = ("tilesets/wall_2x2_autotile_sheet.png", "tilesets/fluid_water_acid_sheet.png",
         "props/props_sheet.png")
NAMES = {"Terrain": ("HardBone", "BrittleRock", "SoftFlesh", "Mucus", "OneWayBone", "ExitTeeth"),
         "Fluids": ("Water", "Acid", "WindUp", "WindLeft", "WindRight", "MirrorWater")}
COLORS = {"Terrain": ("#DFDCC0","#89B9DC","#D37987","#8FA576","#D1B788","#F1BAAC"),
          "Fluids": ("#55B9CC","#ACCB5F","#9AE8D2","#7FBDCB","#80A7DB","#BFABE6")}
# Field defaults also apply to objects dragged from the LDtk palette.
SPECS = {
    "Spawn": ("#84DFBF", None, {"spawn_id":"start"}),
    "ExitDoor": ("#FFCF87", "teeth_gate", {"target_room":"R01","target_spawn":"start","direction":"right"}),
    "Crate": ("#CDBC98", "bone_crate", {"channel":"plates"}),
    "Plate": ("#F0AD77", "bone_platform", {"channel":"plates","linked_gate":None}),
    "Gate": ("#C79C85", "heavy_hatch", {"channel":"plates","requires_plates":2}),
    "Salt": ("#9FD7E6", "salt", {"channel":"acid"}),
    "AcidRaft": ("#C2D58F", "bone_platform", {"channel":"acid","range_px":48}),
    "Orange": ("#FF9A48", "orange", {"orange_id":"orange"}),
    "Altar": ("#D1CAE8", "altar_white", {"ability":"","act":1}),
    "Spike": ("#D29B9F", "fishbone", {"direction":"up"}),
    "HeavyAnchor": ("#C29181", "rust_anchor", {"channel":"anchor","is_final":False}),
    "Spirit": ("#92D3D2", None, {"animal":"shrimp","is_mirror_reveal":False}),
    "AbyssalEye": ("#B5A4D6", None, {"radius_px":64}),
    "WhaleGhostTrigger": ("#98CAEB", None, {"speed":48.0}),
    "HoldoutGate": ("#EAB084", "teeth_gate", {"animal":"octopus"}),
    "MirrorBridge": ("#BCA9DC", "bone_platform", {"width_tiles":6}),
    "PurpleCandle": ("#D9A3DC", "candle", {"channel":"candles"}),
}
LEVEL_DEFAULTS = {"act":1,"bgm_track":"","shader_id":1,"mirror_y":-1}
SLOTS = [(0,1),(0,0),(1,0),(1,1),(2,1),(2,0),(3,0),(3,1),(3,2),(4,2),
         (4,1),(4,0),(5,0),(5,1),(5,2),(6,1),(6,0),(7,0),(7,1),(7,2),
         (8,2),(8,1),(8,0),(9,0),(9,1),(9,2),(8,3),(6,3),(4,3),(2,3),(1,3)]
# Per-act room fill doubles as the room index color on the stitched atlas.
BACKS = ("#244658","#303A45","#392C3D","#213F46","#393040","#302D48","#382E41")
OFFSETS = ((0,-1),(1,-1),(1,0),(1,1),(0,1),(-1,1),(-1,0),(-1,-1))
TILE = 16


def iid(key):
    return str(uuid.UUID(bytes=hashlib.sha256(("whale-requiem/"+key).encode()).digest()[:16], version=4))


def editor_value(kind, value):
    if value is None:
        return None
    if kind == "EntityRef":
        return {"id":"V_String", "params":[value["entityIid"]]}
    return {"id":"V_"+kind, "params":[value]}


def field_def(name, default, uid, gate_uid=None):
    kind = {str:"String", int:"Int", float:"Float", bool:"Bool", type(None):"EntityRef"}[type(default)]
    ref = kind == "EntityRef"
    return dict(identifier=name, uid=uid, __type=kind, type="F_"+kind, doc=None, isArray=False,
                canBeNull=ref, arrayMinLength=None, arrayMaxLength=None,
                editorDisplayMode="RefLinkBetweenPivots" if ref else "Hidden",
                editorDisplayScale=1, editorDisplayPos="Above", editorLinkStyle="CurvedArrow",
                editorDisplayColor=None, editorAlwaysShow=ref, editorShowInWorld=False,
                editorCutLongValues=True, editorTextSuffix=None, editorTextPrefix=None,
                useForSmartColor=False, exportToToc=False, searchable=False,
                min=None, max=None, regex=None, acceptFileTypes=None, textLanguageMode=None,
                defaultOverride=editor_value(kind, default), symmetricalRef=False, autoChainRef=False,
                allowOutOfLevelRef=False, allowedRefs="OnlySpecificEntity" if ref else "Any",
                allowedRefsEntityUid=gate_uid if ref else None, allowedRefTags=[], tilesetUid=None)


def fields(definitions, values):
    return [dict(__identifier=f["identifier"], __type=f["__type"], __value=values[f["identifier"]],
                 __tile=None, defUid=f["uid"],
                 realEditorValues=[editor_value(f["__type"],values[f["identifier"]])]) for f in definitions]


def rule(uid, pattern, tile):
    return dict(uid=uid, active=True, size=1 if len(pattern)==1 else 3, tileRectsIds=[[tile]],
                alpha=1, chance=1, breakOnMatch=True, pattern=pattern, flipX=False, flipY=False,
                xModulo=1, yModulo=1, xOffset=0, yOffset=0, tileXOffset=0, tileYOffset=0,
                tileRandomXMin=0,tileRandomXMax=0,tileRandomYMin=0,tileRandomYMax=0,
                checker="None",tileMode="Single",pivotX=0,pivotY=0,outOfBoundsValue=0,
                invalidated=False, perlinActive=False,perlinSeed=0,perlinScale=0.2,perlinOctaves=2)


def canonical(mask):
    for k in (1,3,5,7):
        if not (mask & 1<<(k-1) and mask & 1<<((k+1)%8)):
            mask &= ~(1<<k)
    return mask


def autotiles(layer, next_uid):
    # Read the actual 47 peering masks from the supplied Godot tileset.
    table = defaultdict(dict)
    if layer == "Terrain":
        source = (ART/"tilesets/wall_2x2_tileset.tres").read_text().split('id="Fluid"')[0]
        bits = ("top_side","top_right_corner","right_side","bottom_right_corner",
                "bottom_side","bottom_left_corner","left_side","top_left_corner")
        for x,y,block in re.findall(r"(?m)^(\d+):(\d+)/0 = 0\n((?:(?!^\d+:\d+/0 = 0)[\s\S])*)", source):
            x,y = int(x),int(y)
            mask = sum(1<<n for n,b in enumerate(bits) if "/terrains_peering_bit/"+b+" = 0" in block)
            table[x//10+2*(y//5)].setdefault(mask, x+20*y)
    groups, lookup = [], {}
    for value,name in enumerate(NAMES[layer],1):
        group = dict(uid=next_uid(),name=name,active=True,isOptional=False,usesWizard=False,
                     color=COLORS[layer][value-1],icon=None,requiredBiomeValues=[],biomeRequirementMode=0,rules=[])
        groups.append(group)
        if layer=="Terrain":
            panel = (0,2,1,3,0,0)[value-1]
            if len(table[panel]) != 47:
                raise ValueError("Incomplete wall atlas")
            for mask,tile in sorted(table[panel].items()):
                pattern=[0]*9
                pattern[4]=value
                for k,(dx,dy) in enumerate(OFFSETS):
                    if k%2 and not (mask & 1<<(k-1) and mask & 1<<((k+1)%8)):
                        continue
                    pattern[(dy+1)*3+dx+1] = value if mask & 1<<k else -value
                r=rule(next_uid(),pattern,tile)
                group["rules"].append(r)
                lookup[value,mask]=r
        else:
            row = int(value==2)
            surface = {1:0,2:0,3:1,4:2,5:3,6:3}[value]
            for covered in (True, False):
                pattern=[0,value if covered else -value,0,0,value,0,0,0,0]
                r=rule(next_uid(),pattern,row*5+(4 if covered else surface))
                group["rules"].append(r)
                lookup[value,covered]=r
    return groups,lookup


def definitions(next_uid, output):
    sets=[]
    for path in ATLAS:
        src=ART/path
        dest=output/"assets"/src.name
        shutil.copyfile(src,dest)
        with Image.open(dest) as im:
            w,h=im.size
        sets.append(dict(__cWid=w//16,__cHei=h//16,identifier=src.stem,uid=next_uid(),
                         relPath="assets/"+src.name,embedAtlas=None,pxWid=w,pxHei=h,tileGridSize=16,
                         spacing=0,padding=0,tags=[],tagsSourceEnumUid=None,enumTags=[],customData=[],
                         savedSelections=[],cachedPixelData=None))
    prop_frames=json.loads((ART/"props/props_sheet.json").read_text())["sprites"]
    entity_ids={name:next_uid() for name in SPECS}
    entities=[]
    for name,(color,icon,defaults) in SPECS.items():
        rect=None
        if icon:
            x,y,w,h=prop_frames[icon]["frames"][0]["rect"]
            rect=dict(tilesetUid=sets[2]["uid"],x=x,y=y,w=w,h=h)
        entities.append(dict(identifier=name,uid=entity_ids[name],tags=[],exportToToc=False,
            allowOutOfBounds=False,doc=None,width=16,height=16,resizableX=name in ("Plate","Gate"),resizableY=name in ("Plate","Gate"),
            minWidth=None,maxWidth=None,minHeight=None,maxHeight=None,keepAspectRatio=False,
            tileOpacity=1,fillOpacity=0.85,lineOpacity=1,hollow=False,color=color,
            renderMode="Tile" if rect else "Ellipse",showName=False,
            tilesetId=sets[2]["uid"] if rect else None,tileRenderMode="FitInside",
            tileRect=rect,uiTileRect=rect,nineSliceBorders=[],maxCount=0,limitScope="PerLevel",
            limitBehavior="PreventAdding",pivotX=0.5,pivotY=0.5,
            fieldDefs=[field_def(k,v,next_uid(),entity_ids["Gate"]) for k,v in defaults.items()]))
    layers,lookups=[],{}
    for name,atlas in (("Entities",None),("Fluids",sets[1]),("Terrain",sets[0])):
        kind="IntGrid" if atlas else "Entities"
        groups,lookups[name]=autotiles(name,next_uid) if atlas else ([],{})
        layers.append(dict(__type=kind,type=kind,identifier=name,uid=next_uid(),doc=None,
            uiColor=None,gridSize=16,guideGridWid=0,guideGridHei=0,displayOpacity=1,inactiveOpacity=0.65,
            hideInList=False,hideFieldsWhenInactive=False,canSelectWhenInactive=True,renderInWorldView=True,
            pxOffsetX=0,pxOffsetY=0,parallaxFactorX=0,parallaxFactorY=0,parallaxScaling=True,
            requiredTags=[],excludedTags=[],autoTilesKilledByOtherLayerUid=None,uiFilterTags=[],
            useAsyncRender=False,intGridValues=[dict(value=i,identifier=n,color=COLORS[name][i-1],
            tile=None,groupUid=0) for i,n in enumerate(NAMES.get(name,()),1)],intGridValuesGroups=[],
            autoRuleGroups=groups,autoSourceLayerDefUid=None,tilesetDefUid=atlas["uid"] if atlas else None,
            tilePivotX=0,tilePivotY=0,biomeFieldUid=None))
    return dict(layers=layers,entities=entities,tilesets=sets,enums=[],externalEnums=[],
                levelFields=[field_def(k,v,next_uid()) for k,v in LEVEL_DEFAULTS.items()]),lookups


def read_compiler():
    # Invoke the original functions without running their CLI or writing .tscn / bytecode there.
    compile_room=runpy.run_path(str(COMPILER))["make_room"]
    env=compile_room.__globals__
    original=env["Scene"]

    class Capture(original):
        def __init__(self):
            super().__init__()
            self.objects={}
            self.grids={}

        def node(self,name,node_type,parent=".",**props):
            self.objects[(parent,name)]=props
            super().node(name,node_type,parent,**props)

        def render(self):
            return ""  # make_room normally serializes to a scene; data is already captured.

    def capture_layer(scene,name,cells,solid=True):
        scene.grids[name]=dict(cells)
        scene.nodes.append("")

    def read(room):
        sc=Capture()
        env["Scene"]=lambda:sc
        compile_room(room)
        return sc

    env["terrain_layer"]=capture_layer
    return read,env["ACTS"],env["SPIRITS"]


def position(props,key="position"):
    return tuple(map(float,props[key].removeprefix("Vector2(").removesuffix(")").split(",")))


def room_content(room, sc, spirits):
    rid=room["id"]
    w,h=room["size"]
    terrain={p:{"#":1,"=":2,":":3,"%":4}[v] for p,v in sc.grids["Terrain"].items()}
    fluid={p:(2 if v=="~" else 1) for p,v in sc.grids.get("Liquid",{}).items()}
    objects=[]
    def add(kind,key,xy,**data):
        objects.append((kind,key,tuple(round(v) for v in xy),data))
    gates={}
    mirror=-1
    for (parent,name),props in sc.objects.items():
        if "position" not in props:
            continue
        x,y=position(props)
        if parent=="Volumes" and "wind" in props["groups"]:
            shape=sc.objects["Volumes/"+name,"Shape"]["shape"]
            width,height=next(size for size,label in sc.shapes.items() if '"'+label+'"' in shape)
            dx,dy=position(props,"metadata/wind_velocity")
            for col in range(int(x-width/2)//16,int(x+width/2)//16):
                for row in range(int(y-height/2)//16,int(y+height/2)//16):
                    fluid[col,row]=3 if dy<0 else 4 if dx<0 else 5
        elif parent=="Entries":
            if rid=="R25" and name=="From_R26":
                x=(w-7.5)*16  # Arrive inside the candle room, clear of the latched corridor.
            add("Spawn",name,(x,y-8),spawn_id="start" if name=="Start" else name.lower())
        elif parent=="Doors":
            edge=json.loads(props["edge"])
            target=edge["to"]
            # In graybox scenes phase filters distinguish coincident doors. The LDtk
            # loader uses physical overlap, so give the return-only exit its own lip.
            if edge["route"]=="高路合流":
                y-=32
                for col in (1,2,3):
                    terrain[col,h-3]=5
            add("ExitDoor",name,(x,y),target_room=target,target_spawn="from_"+rid.lower(),
                direction="left" if x<w*8 else "right")
        elif parent=="Mechanisms":
            if name.startswith(("Breach","BrittleBone")):
                terrain[int(x//16),int(y//16)]=5
            elif name.startswith("Raft"):
                add("AcidRaft",name,(x,y),channel=rid+"_acid",range_px=48)
            elif name=="Salt":
                add("Salt",name,(x,y),channel=rid+"_acid")
            elif name.startswith("Box"):
                add("Crate",name,(x,y),channel=rid+"_plates")
            elif name.startswith("Plate"):
                add("Plate",name,(x,y),channel=rid+"_plates",linked_gate="Gate")
                gates[name]=(x,y)
        elif parent=="Stations":
            if name=="Orange":
                add("Orange",name,(x,y),orange_id=rid+"_orange")
            elif name=="Altar":
                add("Altar",name,(x,y),ability={"虾":"shrimp","河豚":"puffer","章鱼":"octopus"}.get(room["grant"],""),act=room["act"])
            elif name=="Gift":
                add("Spirit",name,(x,y),animal={"虾":"shrimp","河豚":"puffer","章鱼":"octopus"}[room["grant"]],is_mirror_reveal=False)
            elif name=="Anchor":
                add("HeavyAnchor",name,(x,y),channel=rid+"_anchor",is_final=rid=="R30")
            elif name=="Target":
                terrain[int(x//16),int(y//16)]=6 if rid=="R30" else 2
                if rid=="R26":
                    add("WhaleGhostTrigger",name,(x,y),speed=48.0)
            elif props.get("metadata/flag")=='"断后"':
                animal=spirits[int(rid[1:])-27]
                add("HoldoutGate",name,(x,y),animal=animal)
                add("Spirit",animal,(x+24,y-16),animal=animal,is_mirror_reveal=False)
        elif parent=="Interior/Gaze" and name=="AbyssEye":
            add("AbyssalEye",name,(x,y),radius_px=64)
        elif parent=="Sketch" and json.loads(sc.objects["Sketch/"+name,"Art"]["kind"])=="fishbone":
            add("Spike",name,(x,y),direction="up")
    if gates:
        # The exit sensor is the graybox gate. Put its editable body on the same exit lip.
        primary=next(e for e in objects if e[0]=="ExitDoor")
        x,y=primary[2]
        add("Gate","Gate",(x+(2 if x<w*8 else -2),y),channel=rid+"_plates",requires_plates=len(gates))
    if rid in ("R10","R29"):
        # The combined plate/acid lesson specifies salt even though only R09's
        # graybox carries a Salt scene node. Use the dry lip of the measured pool.
        acid=[p for p,v in fluid.items() if v==2]
        lip=(max(x for x,y in acid)+1 if room["act"]==6 else min(x for x,y in acid)-1)
        add("Salt","Salt",(lip*16+8,min(y for x,y in acid)*16-8),channel=rid+"_acid")
    if room["act"]==6:
        # Chase state belongs to the live room. Catch both the upper and lower entry.
        for key in ("Start","From_R20","From_R15","From_R09"):
            if ("Entries",key) in sc.objects:
                x,y=position(sc.objects["Entries",key])
                add("WhaleGhostTrigger","Chase_"+key,(x,y-8),speed=48.0)
    if rid=="R30":
        # Seal the SEA sensor on the inside of the teeth until the final anchor releases.
        for col in (1,2):
            for row in (h-3,h-2):
                terrain[col,row]=6
    if room["act"]==5:
        line=next(i for i,s in enumerate(room["ascii"]) if "m" in s)
        span=room["ascii"][line]
        cols=max(map(len,room["ascii"]))
        row=h-6 if rid=="R26" else 1+line*(h-6)//len(room["ascii"])
        mirror=row*16
        for col in range(1+span.index("m")*(w-2)//cols,1+(span.rindex("m")+1)*(w-2)//cols):
            if (col,row) not in terrain:
                fluid[col,row]=6
        if rid in ("R22","R26"):
            add("MirrorBridge","Bridge",(w*8,mirror-8),width_tiles=6)
        if rid=="R25":
            for i in range(3):
                channel=rid+"_candle"+str(i+1)
                add("PurpleCandle","Candle"+str(i),((i+1)*w*4,(h-2)*16+8),channel=channel)
                add("Gate","CandleGate"+str(i),((w-6+i)*16+8,(h-2)*16+8),channel=channel,requires_plates=1)
            # Three individually latched gates in series under the last lip.
            for col in range(w-6,w-1):
                terrain[col,h-3]=1
        if rid=="R26":
            mx,my=position(sc.objects[".","Mirror"])
            for i,animal in enumerate(spirits):
                add("Spirit",animal,(mx+(i-1)*48,my-22),animal=animal,is_mirror_reveal=True)
    if not fluid:
        # The contract requires actual liquid paint in every room. An enclosed two-cell
        # condensation pocket occupies the upper wall, away from the measured play course.
        for col in (1,2):
            fluid[col,2]=1
        for p in ((1,1),(2,1),(3,1),(3,2),(3,3),(2,3),(1,3)):
            terrain[p]=terrain[0,0]
    objects.sort(key=lambda item: item[:2] != ("Spawn","Start"))
    return terrain,fluid,objects,mirror


def sea():
    w,h=20,12
    terrain,fluid={},{}
    for x in range(w):
        surface=min(h-1,6+max(0,x-4)//2)
        for y in range(surface,h):
            terrain[x,y]=1
        for y in range(7,surface):
            fluid[x,y]=1
    return terrain,fluid,[("Spawn","From_R30",(56,88),{"spawn_id":"from_r30"}),
                          ("Spawn","Start",(40,88),{"spawn_id":"start"})],-1


def bake(grid,lookup,layer,cols,rows,atlas):
    csv=[0]*(cols*rows)
    tiles=[]
    for (x,y),v in sorted(grid.items(),key=lambda item:item[0][::-1]):
        if not (0<=x<cols and 0<=y<rows):
            raise ValueError(f"{layer} cell outside level: {(x,y)}")
        index=x+y*cols
        csv[index]=v
        if layer=="Terrain":
            mask=canonical(sum(1<<k for k,(dx,dy) in enumerate(OFFSETS) if grid.get((x+dx,y+dy))==v))
        else:
            mask=grid.get((x,y-1))==v
        r=lookup[v,mask]
        tid=r["tileRectsIds"][0][0]
        tiles.append(dict(px=[x*16,y*16],src=[tid%atlas["__cWid"]*16,tid//atlas["__cWid"]*16],
                          f=0,t=tid,d=[r["uid"],index],a=1))
    return csv,tiles


def make_level(room, slot, content, defs, lookups, act_names, uid):
    rid,act=room["id"],room["act"]
    cols,rows=room["size"]
    w,h=cols*16,rows*16
    wx=slot[0]*800+(800-w)//32*16
    wy=slot[1]*576+(576-h)//32*16
    terrain,fluid,objects,mirror=content
    level=dict(identifier=rid,iid=iid(rid),uid=uid,worldX=wx,worldY=wy,worldDepth=0,
        pxWid=w,pxHei=h,__bgColor=BACKS[act],bgColor=BACKS[act],useAutoIdentifier=False,
        bgRelPath=None,bgPos=None,bgPivotX=0.5,bgPivotY=0.5,__smartColor=BACKS[act],
        __bgPos=None,externalRelPath=None,__neighbours=[],layerInstances=[],
        fieldInstances=fields(defs["levelFields"],dict(act=act,bgm_track=f"{act:02}_{act_names[act-1]}" if act else "",
                              shader_id=act or 8,mirror_y=mirror)))
    by_name={e["identifier"]:e for e in defs["entities"]}
    for d in defs["layers"]:
        name=d["identifier"]
        atlas=next((t for t in defs["tilesets"] if t["uid"]==d["tilesetDefUid"]),None)
        layer=dict(__identifier=name,__type=d["type"],__cWid=cols,__cHei=rows,__gridSize=16,
            __opacity=1,__pxTotalOffsetX=0,__pxTotalOffsetY=0,__tilesetDefUid=d["tilesetDefUid"],
            __tilesetRelPath=atlas["relPath"] if atlas else None,iid=iid(rid+"/"+name),levelId=uid,
            layerDefUid=d["uid"],pxOffsetX=0,pxOffsetY=0,visible=True,optionalRules=[],seed=uid,
            overrideTilesetUid=None,intGridCsv=[],autoLayerTiles=[],gridTiles=[],entityInstances=[])
        level["layerInstances"].append(layer)
        if atlas:
            layer["intGridCsv"],layer["autoLayerTiles"]=bake(terrain if name=="Terrain" else fluid,
                lookups[name],name,cols,rows,atlas)
        else:
            for kind,key,(x,y),values in objects:
                e=by_name[kind]
                width,height=16,16
                if kind=="Plate":
                    width,height=(46 if key.endswith("A") else 14),4
                elif kind=="Gate" and key=="Gate":
                    width,height=24,24
                if kind=="Plate":
                    values=dict(values,linked_gate=dict(entityIid=iid(rid+"/Gate/"+values["linked_gate"]),
                        layerIid=layer["iid"],levelIid=level["iid"],worldIid=iid("world")))
                layer["entityInstances"].append(dict(__identifier=kind,__grid=[x//16,y//16],
                    __pivot=[0.5,0.5],__tags=[],__tile=e["tileRect"],__smartColor=e["color"],
                    iid=iid(rid+"/"+kind+"/"+key),width=width,height=height,defUid=e["uid"],px=[x,y],
                    __worldX=wx+x,__worldY=wy+y,fieldInstances=fields(e["fieldDefs"],values)))
    return level


def write_json(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def build(output):
    from render_world import render
    bp=json.loads(BLUEPRINT.read_text())
    if bp["tile_px"]!=16 or [r["id"] for r in bp["rooms"]]!=[f"R{i:02}" for i in range(1,31)]:
        raise ValueError("Expected 30 blueprint rooms on the 16 px grid")
    next_uid=itertools.count(1).__next__
    (output/"assets").mkdir()
    defs,lookups=definitions(next_uid,output)
    read,acts,spirits=read_compiler()
    levels=[]
    for r,slot in zip([*bp["rooms"],dict(id="SEA",act=0,size=[20,12])],SLOTS):
        content=sea() if r["id"]=="SEA" else room_content(r,read(r),spirits)
        levels.append(make_level(r,slot,content,defs,lookups,acts,next_uid()))
    project=dict(iid=iid("project"),jsonVersion="1.5.3",appBuildId=473703,nextUid=next_uid(),
        identifierStyle="Free",worldLayout="Free",worldGridWidth=16,worldGridHeight=16,
        defaultLevelWidth=640,defaultLevelHeight=384,defaultPivotX=0.5,defaultPivotY=0.5,
        defaultGridSize=16,defaultEntityWidth=16,defaultEntityHeight=16,bgColor="#131C27",
        defaultLevelBgColor=BACKS[1],minifyJson=False,externalLevels=True,exportTiled=False,
        simplifiedExport=False,imageExportMode="None",exportLevelBg=True,pngFilePattern=None,
        backupOnSave=True,backupLimit=5,backupRelPath=None,levelNamePattern="Room_%idx",
        tutorialDesc=None,customCommands=[],flags=[],defs=defs,levels=[],worlds=[],
        dummyWorldIid=iid("world"),toc=[])
    level_dir = output / "whale_requiem"
    level_dir.mkdir()
    for level in levels:
        path = level_dir / (level["identifier"] + ".ldtkl")
        write_json(path, level)
        project["levels"].append(dict(level, externalRelPath=path.relative_to(output).as_posix(),
                                      layerInstances=None))
    write_json(output / "whale_requiem.ldtk", project)
    render(project,bp,output)


def main():
    # Publish the watched file last. A failed build leaves the editable project intact.
    with tempfile.TemporaryDirectory(prefix=".build-",dir=HERE) as folder:
        output=Path(folder)
        build(output)
        rooms = sorted((output / "whale_requiem").glob("*.ldtkl"))
        for path in [*sorted((output/"assets").glob("*.png")), *rooms, *output.glob("*.png"), output/"whale_requiem.ldtk"]:
            dest=HERE/path.relative_to(output)
            dest.parent.mkdir(exist_ok=True)
            if not dest.exists() or dest.read_bytes()!=path.read_bytes():
                path.replace(dest)
        expected = {HERE / path.relative_to(output) for path in rooms}
        for stale in (HERE / "whale_requiem").rglob("*.ldtkl"):
            if stale.is_file() and stale not in expected:
                stale.unlink()
    print(f"Built 31 levels from {BLUEPRINT.name} and {COMPILER.name}")


if __name__=="__main__":
    main()
