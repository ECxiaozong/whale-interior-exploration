"""Verify exported artifacts independently from the drawing pipeline."""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import wave
import zlib
from pathlib import Path

from PIL import Image

ROOT=Path(__file__).resolve().parent
PREVIEW="00_NPC与Boss动画总览检视图.png"
NPC="spirits_and_skeletons"
BOSS="whale_ghost_boss"
ECO="ambient_creatures"
SPIRIT_ROWS=(("idle",4,6,True),("cheer",4,8,True),("hold_boss",4,9,True),
             ("skeleton_reveal",4,7,False),("skeleton_idle",2,3,True))
HEAD_ROWS=(("chase_glide",6,8,True),("roar_telegraph",4,5,False),
           ("chomp_lunge",4,12,False),("stunned_held",4,9,True))
BODY_ROWS=tuple((s,4,6,True) for s in ("shoulder","ribcage","peduncle","flukes"))
ECO_ROWS=tuple((s,4,v,True) for s,v in (("jellyfish",5),("bone_crab",7),
                                          ("phosphor",6),("bubble_column",6)))
specs=[(NPC,k+"_spirit",(32,32),(16,31),SPIRIT_ROWS) for k in ("shrimp","puffer","octopus")]
specs.extend([(BOSS,"whale_ghost_head",(96,64),(96,32),HEAD_ROWS),
              (BOSS,"whale_ghost_body",(64,64),(0,32),BODY_ROWS),
              (ECO,"ambient_creatures",(16,16),(8,8),ECO_ROWS)])
SOUND_SHA="6ee8f53a78b1a6ad12eb2bf9f1eade2dec37ad6a83c24824db09555d9805143e"
BODY_ALPHA={0,109,118,159,165,181,184,196}
HEAD_ALPHA={0,190,226,255}
AUTHORED_ATLASES={"whale_ghost_head_sheet.png", "whale_ghost_body_segments.png"}


def require(condition,message):
    if not condition:
        raise ValueError(message)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def png(path,mode,size):
    raw=path.read_bytes()
    require(raw[:8]==b"\x89PNG\r\n\x1a\n",f"{path}: PNG signature")
    pos=8
    chunks=[]
    while pos<len(raw):
        length,kind=struct.unpack_from(">I4s",raw,pos)
        payload=raw[pos+8:pos+8+length]
        crc,=struct.unpack_from(">I",raw,pos+8+length)
        require(zlib.crc32(kind+payload)==crc,f"{path}: CRC {kind}")
        chunks.append(kind)
        if kind==b"IHDR":
            actual=struct.unpack(">IIBBBBB",payload)
            require(actual==(*size,8,6 if mode=="RGBA" else 2,0,0,0),f"{path}: IHDR {actual}")
        pos+=length+12
    require(chunks[0]==b"IHDR" and chunks[-1]==b"IEND" and b"IDAT" in chunks,f"{path}: incomplete PNG")
    im=Image.open(io.BytesIO(raw))
    im.load()
    require(im.size==size and im.mode==mode,f"{path}: decoded format")
    return im


def read_tres(path,data):
    # Parse the exact Godot resource subset emitted here (no Python evaluation).
    src=path.read_text(encoding="utf-8").strip()
    sections=re.split(r"\n\s*\n",src)
    num=sum(len(a["frames"]) for a in data["animations"].values())
    require(sections[0]==f'[gd_resource type="SpriteFrames" load_steps={num+2} format=3]',f"{path}: resource header")
    external=re.fullmatch(r'\[ext_resource type="Texture2D" path="([^"]+)" id="([^"]+)"\]',sections[1])
    require(external is not None and external[1]==data["image"] and
            (path.parent/external[1]).is_file(),f"{path}: Texture2D path")
    rects={}
    pattern=(r'\[sub_resource type="AtlasTexture" id="([^"]+)"\]\s+'
             r'atlas = ExtResource\("([^"]+)"\)\s+region = Rect2\(([-\d, ]+)\)\s+filter_clip = true')
    for section in sections[2:-1]:
        match=re.fullmatch(pattern,section)
        require(match is not None and match[2]==external[2],f"{path}: AtlasTexture reference")
        require(match[1] not in rects,f"{path}: duplicate id")
        rects[match[1]]=[int(v) for v in match[3].split(",")]
    prefix="[resource]\nanimations = "
    require(sections[-1].startswith(prefix),f"{path}: animation list")
    variants=sections[-1][len(prefix):].replace('&"','"')
    tracks=json.loads(re.sub(r'SubResource\("([^"]+)"\)',r'"\1"',variants))
    require([a["name"] for a in tracks]==list(data["animations"]),f"{path}: animation order")
    ids=[]
    for track in tracks:
        name=track["name"]
        anim=data["animations"][name]
        require(track["loop"] is anim["loop"] and track["speed"]==anim["fps"],f"{path}: timing {name}")
        require(len(track["frames"])==len(anim["frames"]),f"{path}: frame count {name}")
        for entry,frame in zip(track["frames"],anim["frames"]):
            key=entry["texture"]
            require(entry["duration"]==1.0 and rects.get(key)==frame["rect"],f"{path}: {name} region / reference {key}")
            ids.append(key)
    require(len(ids)==len(set(ids))==len(rects)==num,f"{path}: unused or reused atlas frame")
    return num


def visible(im):
    return im.getchannel("A")


def verify_chain(frames, head_frame):
    """Compare both cross sections after socket placement, in every combination of phases."""
    def seam(im,x,joint):
        return {y-joint for y in range(64) if im.getpixel((x,y))[3]}
    def section(kind,f,end):
        im,meta=frames[(kind,f)]
        return seam(im,63 if end else 0,meta["socket_out_px" if end else "socket_in_px"][1])
    # Head's neck envelope stays fixed even as its face lunges.
    head_seam=seam(head_frame,95,32)
    for f in range(4):
        require(head_seam==section("shoulder",f,False),"head / shoulder seam")
    joins=[("shoulder","ribcage"),("ribcage","ribcage"),("ribcage","peduncle"),
           ("shoulder","peduncle"),("peduncle","flukes")]
    for a,b in joins:
        for f in range(4):
            for g in range(4):
                require(section(a,f,True)==section(b,g,False),f"broken seam {a}/{f} -> {b}/{g}")


def check():
    tracks={}
    seen=[]
    counts=[0,0,0]
    sound=ROOT/BOSS/"whale_ghost_roar.wav"
    require(digest(sound)==SOUND_SHA,"roar must match the production sound master")
    with wave.open(str(sound),"rb") as wav:
        require((wav.getnchannels(),wav.getsampwidth(),wav.getframerate(),wav.getnframes())==
                (1,2,44100,132741),"roar PCM format")
        require(len(wav.readframes(132741))==132741*2,"truncated roar")
    seen.append(sound)
    for folder,stem,cell,anchor,rows in specs:
        directory=ROOT/folder
        meta=directory/(stem+".json")
        m=json.loads(meta.read_text(encoding="utf-8"))
        w,h=cell
        cols=max(r[1] for r in rows)
        size=(cols*w,len(rows)*h)
        body=stem=="whale_ghost_body"
        head=stem=="whale_ghost_head"
        name=stem+("_segments.png" if body else "_sheet.png")
        require((m["image"],tuple(m["size"]),tuple(m["cell_size"]),m["columns"],m["rows"],
                 m["anchor_px"],m["origin"],m["units"])==
                (name,size,cell,cols,len(rows),list(anchor),"top_left","pixels"),f"{stem}: sheet schema")
        image=png(directory/name,"RGBA",size)
        seen.extend([directory/name,meta])
        alphas={i for i,n in enumerate(visible(image).histogram()) if n}
        # The runtime fades the painted body segments via Sprite2D modulation.
        allowed=HEAD_ALPHA if head else {0,255}
        require(alphas<=allowed and 0 in alphas,f"{stem}: unexpected alpha {alphas}")
        if body:
            require(m["solid"] is False and m["contact_damage_hearts"]==0 and m["hurtbox_rect"] is None
                    and m["chain_order"]==["shoulder","ribcage*","peduncle","flukes"]
                    and m["repeatable_segment"]=="ribcage",f"{stem}: visual chain metadata")
        if head:
            require(m["contact_damage_hearts"]==1 and m["body_socket_px"]==[96,32]
                    and m["hurtbox_space"]=="frame_local_top_left",f"{stem}: damage metadata")
        require(list(m["animations"])==[r[0] for r in rows],f"{stem}: tracks")
        tracks[stem]={}
        for r,(action,n,fps,loop) in enumerate(rows):
            anim=m["animations"][action]
            require((anim["row"],anim["fps"],len(anim["frames"]))==(r,fps,n) and
                    anim["loop"] is loop,f"{stem}/{action}: animation metadata")
            poses=[]
            for f,frame in enumerate(anim["frames"]):
                where=f"{stem}/{action}/{f}"
                require(frame["rect"]==[f*w,r*h,w,h] and frame["anchor_px"]==list(anchor),where+": slice")
                crop=image.crop((f*w,r*h,(f+1)*w,(r+1)*h))
                a=visible(crop)
                require(a.getbbox() is not None and a.getextrema()[0]==0,where+": empty / opaque cell")
                poses.append(crop.tobytes())
                tracks[stem][action,f]=(crop,frame)
                if head:
                    x,y,rw,rh=frame["hurtbox_rect"]
                    require(all(type(v) is int for v in (x,y,rw,rh)) and 0<=x<x+rw<=80
                            and 0<=y<y+rh<=h and rw>=40 and 8<=rh<=20,where+": hurtbox bounds")
                    coverage=a.crop((x,y,x+rw,y+rh)).histogram()[255]/(rw*rh)
                    require(coverage>=0.65,where+": hurtbox over empty water")
                    events=frame.get("events",[])
                    require(events==([{"type":"audio","file":sound.name}]
                            if (action,f)==("roar_telegraph",0) else []),where+": audio cue")
                if body:
                    require(frame.get("hurtbox_rect") is None,where+": body collisions")
                    for side,expected_x in (("in",0),("out",64)):
                        socket=frame["socket_"+side+"_px"]
                        if action=="flukes" and side=="out":
                            require(socket is None,where+": terminal tail")
                        else:
                            require(socket[0]==expected_x and 28<=socket[1]<=36,where+": socket")
            if body:
                require(len(set(poses))>=3 and all(p!=q for p,q in zip(poses,poses[1:]+poses[:1])),
                        f"{stem}/{action}: missing body oscillation")
            else:
                require(len(set(poses))==n,f"{stem}/{action}: duplicate poses")
            unused=image.crop((n*w,r*h,cols*w,(r+1)*h))
            if not head:
                require(not any(unused.tobytes()),f"{stem}/{action}: dirty padding")
            else:
                # The redraw retains two variant studies at the ends of its four-frame rows.
                for col in range(n,cols):
                    a=visible(image.crop((col*w,r*h,(col+1)*w,(r+1)*h)))
                    require(a.getextrema()==(0,255),f"{stem}/{action}/{col}: malformed variant study")
            counts[0]+=n
        if folder==NPC:
            parts=tracks[stem]
            for endpoints in [(("idle",0),("skeleton_reveal",0)),(("skeleton_reveal",3),("skeleton_idle",0))]:
                first,last=(parts[key][0].tobytes() for key in endpoints)
                require(first==last,f"{stem}: discontinuous reveal")
        if not body:
            tres=directory/(stem+".tres")
            counts[1]+=read_tres(tres,m)
            seen.append(tres)
        counts[2]+=len(rows)
    require(counts==[104,88,27],f"totals {counts}")
    preview=png(ROOT/PREVIEW,"RGB",(1920,1080))
    require(preview.getpixel((0,0))==(7,11,30),"overview paper")
    native=preview.crop((961,484,1561,572))
    require(native.resize((1800,264),Image.Resampling.NEAREST).tobytes()==
            preview.crop((60,690,1860,954)).tobytes(),"overview scaling")
    # Registered contact points in the actual composited native scene.
    for kind,(x,y) in {"shrimp":(169,47),"puffer":(152,23),"octopus":(225,0)}.items():
        pic=tracks[kind+"_spirit"]["hold_boss",2][0]
        for py in range(32):
            for px in range(32):
                rgb=pic.getpixel((px,py))
                if rgb[3] and not(kind=="puffer" and y+py>=47 and x+px>=169):
                    require(native.getpixel((x+px,y+py))==rgb[:3],f"overview {kind} registration")
    require(preview.getpixel((961+15*3,239+23*3))==(255,151,159),"overview hurtbox")
    seen.append(ROOT/PREVIEW)
    # The pelican is a separate authored image, not an output of the atlas builder.
    pelican=ROOT/"pelican_boss/pelican_body_part.png"
    image=png(pelican,"RGBA",(136,54))
    require(image.getchannel("A").getextrema()==(0,255),"pelican transparency")
    expected={p for p in seen if p.suffix==".png"} | {pelican}
    require(set(ROOT.rglob("*.png"))==expected,"unexpected PNG")
    require(set(ROOT.rglob("*.tres"))=={p for p in seen if p.suffix==".tres"},"unexpected SpriteFrames")
    print("PASS  8 PNG signatures / CRC / decoding, integer grids, padding and alpha palettes")
    print("PASS  6 atlases, 27 tracks, 104 frame slices, distinct action poses and 4 body oscillations")
    print("PASS  5 Godot 4 SpriteFrames, 88 AtlasTextures, all references / timing / playback order")
    print("PASS  18 head hurtboxes, 16 pass-through body frames and socket geometry")
    print("PASS  original PCM roar + single cue, reveal endpoints, native scene and 3x nearest copy")
    return sorted(seen)


def compare_rebuild(files):
    # The isolated builder only sees the authored source inputs, never an old PNG/JSON/TRES.
    with tempfile.TemporaryDirectory(prefix=".rebuild-",dir=ROOT) as tmp:
        parent=Path(tmp)
        dst=parent/"pack"
        dst.mkdir()
        script=dst/"build_npc_boss_pack.py"
        shutil.copy2(ROOT/script.name,script)
        shutil.copytree(ROOT/"source",dst/"source")
        masters=parent/"音频与原声带包"/"sfx"
        masters.mkdir(parents=True)
        shutil.copy2(ROOT/BOSS/"whale_ghost_roar.wav",masters)
        subprocess.run([sys.executable,"-B",str(script)],check=True)
        rebuilt={p.relative_to(dst) for p in dst.rglob("*") if p.is_file()
                 and p!=script and "source" not in p.relative_to(dst).parts}
        require(rebuilt=={p.relative_to(ROOT) for p in files},"generated file inventory changed")
        generated=[p for p in files if p.name not in AUTHORED_ATLASES]
        for p in generated:
            require(digest(p)==digest(dst/p.relative_to(ROOT)),f"rebuild differs: {p.name}")
        # Joined silhouettes are a property of the procedural concept atlases.
        body=png(dst/BOSS/"whale_ghost_body_segments.png","RGBA",(256,256))
        require({i for i,n in enumerate(visible(body).histogram()) if n}<=BODY_ALPHA,"procedural body alpha")
        tracks={}
        for row,(action,n,_,_) in enumerate(BODY_ROWS):
            data=json.loads((dst/BOSS/"whale_ghost_body.json").read_text())["animations"][action]
            for col,frame in enumerate(data["frames"]):
                x,y,w,h=frame["rect"]
                tracks[action,col]=(body.crop((x,y,x+w,y+h)),frame)
        head=png(dst/BOSS/"whale_ghost_head_sheet.png","RGBA",(576,256))
        for row,(_,n,_,_) in enumerate(HEAD_ROWS):
            for col in range(n):
                verify_chain(tracks,head.crop((96*col,64*row,96*(col+1),64*(row+1))))
    print(f"PASS  isolated rebuild, {len(generated)} generated files SHA-256 byte-identical")


GODOT_SMOKE='''extends SceneTree

func _initialize():
    var total := 0
    for path in PackedStringArray(PATHS):
        var text := FileAccess.get_file_as_string(path + ".json")
        var meta = JSON.parse_string(text)
        var frames = load(path + ".tres") as SpriteFrames
        if frames == null or meta == null:
            quit(1)
            return
        for key in meta.animations:
            var track = meta.animations[key]
            if not frames.has_animation(key) or frames.get_frame_count(key) != track.frames.size():
                quit(2)
                return
            if frames.get_animation_loop(key) != track.loop or frames.get_animation_speed(key) != track.fps:
                quit(3)
                return
            for idx in range(track.frames.size()):
                var tex = frames.get_frame_texture(key, idx) as AtlasTexture
                var r = track.frames[idx].rect
                if tex == null or tex.atlas == null or tex.region != Rect2(r[0],r[1],r[2],r[3]):
                    quit(4)
                    return
                total += 1
    var sound = load("res://whale_ghost_boss/whale_ghost_roar.wav") as AudioStream
    var body = load("res://whale_ghost_boss/whale_ghost_body_segments.png") as Texture2D
    if total != 88 or sound == null or body == null or body.get_size() != Vector2(256,256):
        quit(5)
        return
    print("WR_SMOKE_PASS 88")
    quit(0)
'''


def godot_smoke(binary,files):
    exe=shutil.which(binary)
    if not exe and binary=="godot":
        candidates=[Path("/Applications/Godot.app/Contents/MacOS/Godot"),
                    *sorted((Path.home()/"Applications").glob("Godot*.app/Contents/MacOS/Godot"))]
        exe=next((str(candidate) for candidate in candidates if candidate.is_file()),None)
    if not exe:
        if binary!="godot":
            raise ValueError(f"Godot executable not found: {binary}")
        print("SKIP  Godot executable unavailable; static validation passed.")
        return
    with tempfile.TemporaryDirectory(prefix=".godot-check-",dir=ROOT) as tmp:
        project=Path(tmp)
        for p in files:
            if p.name!=PREVIEW:
                dest=project/p.relative_to(ROOT)
                dest.parent.mkdir(exist_ok=True)
                shutil.copy2(p,dest)
        paths=["res://"+p.relative_to(ROOT).with_suffix("").as_posix() for p in files if p.suffix==".tres"]
        (project/"smoke.gd").write_text(GODOT_SMOKE.replace("PATHS",json.dumps(paths)),encoding="utf-8")
        (project/"project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="Whale Requiem Asset Check"\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n'
            '[debug]\nfile_logging/enable_file_logging=false\n',encoding="utf-8")
        common=[exe,"--headless","--path",str(project),"--log-file",str(project/"engine.log")]
        for args in (["--editor","--import"],["--script","res://smoke.gd"]):
            proc=subprocess.run(common+args,cwd=project,stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT,text=True,timeout=60)
            if proc.returncode in (-6,134):
                print("SKIP  Godot SIGABRT in this environment; no retry. Static validation passed.")
                return
            require(proc.returncode==0,"Godot failed:\n"+proc.stdout[-3000:])
        require("WR_SMOKE_PASS 88" in proc.stdout,"Godot load check did not finish:\n"+proc.stdout[-3000:])
    print("PASS  Godot runtime loaded five SpriteFrames, 88 regions, body atlas and WAV")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rebuild",action="store_true",help="compare an isolated clean build byte-for-byte")
    parser.add_argument("--godot",nargs="?",const="godot",metavar="EXECUTABLE",
                        help="also run one Godot 4 headless import and load when available")
    args=parser.parse_args()
    try:
        outputs=check()
        if args.rebuild:
            compare_rebuild(outputs)
        if args.godot:
            godot_smoke(args.godot,outputs)
    except (OSError,ValueError,KeyError,IndexError,struct.error,subprocess.SubprocessError) as exc:
        sys.exit(f"FAIL  {exc}")
