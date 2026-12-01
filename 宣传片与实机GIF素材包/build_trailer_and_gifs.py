"""Render the Whale Requiem teaser at 320 x 180. All times are on the output clock."""
import base64
import bisect
import json
import math
import os
import re
import struct
import subprocess
import tempfile
import sys
import wave
from functools import lru_cache
from pathlib import Path

try:
    import numpy as np
except ModuleNotFoundError:
    # The Homebrew Python on the authoring Mac ships Pillow separately.
    runtime=(Path.home()/".cache/codex-runtimes/codex-primary-runtime/dependencies/python/bin/python3")
    if __name__=="__main__" and runtime.is_file() and Path(sys.executable).resolve()!=runtime.resolve():
        os.execv(runtime,[str(runtime),"-B",*sys.argv])
    raise
from PIL import Image, ImageChops, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parent
ROOT = OUT.parent
ART = ROOT / "美术精灵动画帧包"
ENV = ROOT / "场景瓦片与视差背景包"
NPC = ROOT / "NPC与Boss精灵动画帧包"
UI = ROOT / "特效粒子与UI像素资产包"
GAME = ROOT / "Godot4_鲸魂曲原型工程"
AUDIO = ROOT / "音频与原声带包"
MOVIE = "01_WhaleRequiem_60s_Teaser_Trailer_1080p.mp4"
CONTACT = "00_宣传片分帧预览接触表.png"
TIMES = (2, 8, 15, 20, 25, 31, 36, 39, 43, 48, 54, 58)
GIFS = (
    "01_mouth_contrast_and_shrimp_recoil.gif",
    "02_wall_2x2_material_matrix_demo.gif",
    "03_puffer_acid_immunity_and_breach.gif",
    "04_octopus_ceiling_and_k17_anchor.gif",
    "05_brain_mirror_spirits_to_skeletons.gif",
    "06_whale_ghost_boss_chase_escape.gif",
)
COUNTS = (60, 48, 54, 54, 60, 54)
NEAR = Image.Resampling.NEAREST
FLIP = Image.Transpose.FLIP_LEFT_RIGHT
INVERT = Image.Transpose.FLIP_TOP_BOTTOM
SIZE = (320, 180)
TAU = math.tau
SR = 44100
SPIRITS = ("shrimp", "puffer", "octopus")
FF = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-nostdin", "-filter_threads", "1", "-y"]


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


@lru_cache(None)
def art(path):
    with Image.open(path) as source:
        return source.convert("RGBA")


def region(im, rect):
    x, y, w, h = rect
    return im.crop((x, y, x+w, y+h))


def at(im, sprite, x, y):
    if im.mode == "RGBA":
        im.alpha_composite(sprite,(round(x),round(y)))
    else:
        im.paste(sprite, (round(x), round(y)), sprite.getchannel("A"))


def sat(x):
    return max(0, min(1, x))


def ease(x):
    u = sat(x)
    return u*u*(3-2*u)


def mix(a, b, p):
    return a+(b-a)*p


SHEETS = {p.stem: p for folder in [ART, NPC/"ambient_creatures", NPC/"whale_ghost_boss",
          NPC/"spirits_and_skeletons", UI/"vfx"] for p in folder.glob("*.json")}
BASE, PUFF, HAT, CLAW = ("hippo_base_sheet", "hippo_puffer_sheet", "octopus_hat_cling_sheet", "shrimp_claw_vfx_sheet")
MAGIC, HIT = "vfx_world_magic", "vfx_combat_impact"
PHYS = read(GAME/"assets/data/physics_calibrated.json")


@lru_cache(None)
def clip(sheet, name):
    path = SHEETS[sheet]
    data = read(path)
    track = data["animations"][name]
    atlas = art(path.parent/data["image"])
    cells = tuple(region(atlas, f["rect"]) for f in track["frames"])
    ends = np.cumsum([f.get("duration", 1) for f in track["frames"]]).tolist()
    return cells, ends, track["fps"], track["loop"]


def sprite(sheet, name, time, index=None):
    cells, ends, fps, loop = clip(sheet, name)
    if index is None:
        tick = max(0, math.floor(time*fps+1e-7))
        tick = tick % ends[-1] if loop else min(tick, ends[-1]-1)
        index = bisect.bisect_right(ends, tick)
    return cells[index]


def actor(im, x, foot, time, pose="walk", sheet=BASE, index=None, flip=False, sunlit=False):
    cell = sprite(sheet, pose, time, index)
    if sunlit:
        cell = sun_grade(cell.tobytes(),cell.size)
    if flip:
        cell = cell.transpose(FLIP)
    at(im, cell, x-cell.width//2, foot-cell.height+1)


@lru_cache(maxsize=64)
def sun_grade(rgba,size):
    # Only the blue fur ramp catches the near-white entrance light. Preserve
    # eyes, contour, scarf and all sprite transparency exactly.
    tones={(151,184,244):(242,227,206),(181,203,245):(255,246,220),
           (71,121,243):(159,162,181),(82,126,224):(181,177,184),
           (117,155,233):(207,198,192)}
    cell=np.frombuffer(rgba,"uint8").reshape(size[1],size[0],4)
    tinted=cell.copy()
    for src,dest in tones.items():
        tinted[:,:,:3][(cell[:,:,:3]==src).all(axis=2)]=dest
    return Image.fromarray(tinted)


def fx(im, name, x, y, age, sheet=MAGIC):
    cells, ends, fps, _ = clip(sheet, name)
    if 0 <= age < ends[-1]/fps:
        cell = sprite(sheet, name, age)
        at(im, cell, x-cell.width//2, y-cell.height//2)


def spirit(im, who, x, foot, t, pose="idle"):
    actor(im, x, foot, t, pose, who+"_spirit")


@lru_cache(None)
def prop(name, index=0):
    path = ENV/"props/props_sheet.json"
    d = read(path)
    return region(art(path.parent/d["image"]), d["sprites"][name]["frames"][index]["rect"])


def thing(im, name, x, foot, i=0):
    a = prop(name, i)
    at(im, a, x-a.width//2, foot-a.height)


ACTS = sorted((ENV/"parallax").glob("act*"))
MURALS = sorted((ROOT/"叙事壁画与宣发资产包/murals").glob("*.png"))


def stage(act, cam=0):
    folder = ACTS[act-1]
    layers = [ImageChops.offset(art(folder/f"bg_{name}.png"), -round(cam*speed), 0)
              for name, speed in (("far", .14), ("mid", .36), ("near", .70))]
    im = layers[0].convert("RGB")
    for layer in layers[1:]:
        at(im, layer, 0, 0)
    return im


@lru_cache(None)
def tile(mat, col, row):
    return region(art(ENV/"tilesets/wall_2x2_autotile_sheet.png"),
                  [(mat%2*10+col)*16, (mat//2*5+row)*16, 16, 16])


@lru_cache(maxsize=96)
def platform(mat, cols, rows):
    im = Image.new("RGBA", (cols*16, rows*16))
    for y in range(rows):
        for x in range(cols):
            cx = 0 if x == 0 else 2 if x == cols-1 else 1
            cy = 0 if y == 0 else 2 if y == rows-1 else 1
            im.paste(tile(mat,cx,cy), (x*16,y*16))
    return im


@lru_cache(None)
def room_terrain(act):
    # Godot 4 TileMapLayer serialization: format header then 12-byte cell records.
    path = next((GAME/"scenes/rooms").glob(f"room_{act:02d}_*.tscn"))
    block = re.search(r'\[node name="Terrain"[^\]]+\]([^\[]+)', path.read_text())[1]
    raw = base64.b64decode(re.search(r'PackedByteArray\("([^"]+)"\)', block)[1])
    cells = list(struct.iter_unpack("<6h", raw[2:]))
    im = Image.new("RGBA", ((max(c[0] for c in cells)+1)*16, 192))
    atlas = art(ENV/"tilesets/wall_2x2_autotile_sheet.png")
    for x,y,source,col,row,alt in cells:
        if source != 0 or alt: raise ValueError("Unsupported terrain cell")
        im.paste(region(atlas,(col*16,row*16,16,16)), (x*16,y*16))
    return im


def dust(im, t, color, count=12, period=4):
    d = ImageDraw.Draw(im)
    for i in range(count):
        x = (i*47+9 + round(2*math.sin(TAU*(t/period+i*.13))))%320
        y = (i*23 + round(4*math.cos(TAU*(t/period+i*.31))))%131
        d.point((x,y),color)


@lru_cache(None)
def fluid(acid, frame):
    tiles = art(ENV/"tilesets/fluid_water_acid_sheet.png")
    im = Image.new("RGBA",(336,180))
    for row in range(12):
        cell = region(tiles, (16*(frame if row == 0 else 4), 16*int(acid),16,16))
        for x in range(0,336,16):
            im.paste(cell,(x,row*16))
    return im


def water(im, line, t, acid=False):
    at(im, fluid(acid, int(t*(5 if acid else 6))%4), 0, line-3)


def hud(im, full=3):
    atlas = art(UI/"ui/hud_icons_sheet.png")
    for i in range(3):
        at(im, region(atlas, (0 if i<full else 32,0,16,16)), 8+14*i, 7)


def claw(im, x, y, angle, age):
    if 0 <= age < .26:
        s = sprite(CLAW,"claw_flash",age).rotate(-angle,NEAR)
        at(im,s,x-24,y-24)


def aperture(im, x, y, zoom=2):
    w,h = 320//zoom,180//zoom
    left = max(0,min(320-w, round(x-w/2)))
    top = max(0,min(180-h, round(y-h/2)))
    return im.crop((left,top,left+w,top+h)).resize(SIZE,NEAR)


def mouth(t):
    # The opening uses the actual serialized mouth floor. Its teeth and water gap
    # are fixed world geometry; the camera and three background layers track separately.
    if t < 6.2:
        travel = ease((t-1.1)/3.25)
        cam = 75*travel
        im = stage(1,cam)
        beam=Image.new("RGBA",SIZE)
        bd=ImageDraw.Draw(beam)
        bx=round(12-cam*.24)
        bd.polygon([(bx-10,0),(bx+12,0),(bx+60,139),(bx+25,139)],fill=(255,221,159,31))
        bd.polygon([(bx-3,0),(bx+3,0),(bx+46,139),(bx+37,139)],fill=(255,233,185,40))
        at(im,beam,0,0)
        at(im,room_terrain(1),-cam,0)
        x = 26+97*travel-cam
        # The establishing take leads into a close insert of the consumable.
        if t < 4.4:
            thing(im,"orange",123-cam,127,int(t*3)%2)
        thing(im,"altar_white",141-cam,128,int(t*2)%2)
        spirit(im,"shrimp",148-cam,94+2*math.sin(t*3),t)
        at(im,sprite("ambient_creatures","jellyfish",t),188-cam*.6,64+3*math.sin(t*2))
        actor(im,x,128,t if t<4.4 else t-4.4,
              "idle" if t<1.1 or t>5.25 else "walk" if t<4.4 else "eat_orange",sunlit=True)
        fx(im,"orange_heal_sparkle",x+4,106,t-4.4)
        dust(im,t,"#638ba4")
        if t>=4.1: im = aperture(im,80,108)
        return im
    impact_frame=round(t*30)-225
    age=impact_frame/30
    if impact_frame in (0,1):
        t,age=7.5,0
    im=stage(1,23+7*(t-6.2))
    at(im,platform(0,24,3),-12,146)
    thing(im,"altar_white",58,146,int(t*2)%2)
    spirit(im,"shrimp",59,114+2*math.sin(t*4),t,"cheer")
    thing(im,"bone_platform",137,151,0 if age<0 else 1 if age<.17 else 2)
    # The release uses the controller's discrete-gravity launch correction.
    g=PHYS["movement"]["gravity"]*PHYS["tile_px"]
    dt=1/PHYS["simulation_hz"]
    h=PHYS["shrimp"]["hard_tiles"]*PHYS["tile_px"]
    speed=g*dt/2+math.sqrt(2*g*h+(g*dt/2)**2)
    air=max(0,(impact_frame-1)/30)
    lift=max(0,speed*air-.5*g*air*(air+dt))
    x=137+45*ease(air/1.15)+75*ease((t-9.4)/4.5)
    foot=146-lift
    if t>9.5:
        # A side-on tracking take carries the character toward the stomach cut.
        cam=(t-9.5)*33
        im=stage(1,60+cam)
        at(im,platform(0,24,3),-round(cam)%16-24,144)
        foot=144
        at(im,sprite("ambient_creatures","bone_crab",t),286-cam,128)
        thing(im,"candle",230-cam,foot,int(t*6)%3+1)
    actor(im,x,foot,t,"jump_fall_land" if lift>0 else "walk" if t>9.5 else "idle",
          index=(0 if air<.13 else 1 if air<.5 else 2) if lift>0 else None)
    claw(im,137,129,90,age)
    fx(im,"shrimp_hard_hitstop",137,146,age,HIT)
    fx(im,"rock_shatter",137,145,age-.07,HIT)
    if 7.05<=t<7.82: im=aperture(im,136,117)
    return im


def eight_way(p):
    # Eight bone faces form a firing range around the muzzle; each recoil goes
    # directly away from the struck surface and settles for the next aim.
    shot=int(p*8)%8
    age=(p*8)%1*.5
    if .065<=age<.199:
        # Hold the entire scene, including the camera and target, at impact.
        age=.067
        p=(shot+age/.5)/8
    angle=shot*45
    c,s=math.cos(math.radians(angle)),math.sin(math.radians(angle))
    im=stage(1,12*math.sin(TAU*p))
    at(im,platform(0,22,2),-8,167)
    thing(im,"altar_white",44,167,int(p*8)%2)
    for j in range(8):
        a=j*math.pi/4
        thing(im,"bone_platform",160+62*math.cos(a),94+62*math.sin(a)+8)
    d=max(0,math.sin(math.pi*sat((age-.134)/.366)))*19
    x,y=160-c*d,94-s*d
    actor(im,x,y+15,p*4,"idle",flip=c<-.01,sunlit=True)
    q=age-.0666667
    if -.000001<=q<.067: q=0
    claw(im,x+c*14,y+s*14,angle,q)
    fx(im,"shrimp_hard_hitstop",160+57*c,94+57*s,q,HIT)
    return im


def matrix(t, period):
    # Each quadrant runs the same two probes: shrimp, then octopus. Failure
    # is legible as absorbed recoil or lost height, independent of color.
    phase=(t/period)%1
    out=Image.new("RGB",SIZE,"#192034")
    for mat in range(4):
        w,h=158,88
        bg=stage((1,2,3,2)[mat],7*math.sin(TAU*phase)+mat*47).crop((40,48,40+w,48+h))
        at(bg,platform(mat,4,6),110,-2)
        at(bg,platform(mat,13,2),-20,76)
        hard,rough=mat in (0,2),mat<2
        when=(.20 if hard else .47)
        age=(phase-when)*period
        kick=math.sin(math.pi*sat((age-.068)/.62))*40 if hard and 0<=age<.7 else 0
        if phase < .61:
            actor(bg,81-kick,76,t,"idle")
            claw(bg,94-kick,64,0,age)
            fx(bg,"shrimp_hard_hitstop" if hard else "shrimp_soft_muffle",110,62,age,HIT)
        else:
            grip=sat((phase-.61)/.15)
            slide=sat((phase-.76)/.16)
            x=81+14*grip-14*ease((phase-.94)/.06)
            y=76-28*grip+28*(ease((phase-.91)/.09) if rough else ease(slide))
            actor(bg,x,y,t,"wall_cling_climb" if grip>.45 else "hat_pop",HAT)
            if not rough and .77<phase<.9:
                ImageDraw.Draw(bg).line((108,40,105,round(y-13)), fill="#98d5bd")
        out.paste(bg,(1+160*(mat%2),1+90*(mat//2)))
    return out


@lru_cache(None)
def float_path():
    # Feet depth is the same variable used by the production breach controller.
    cfg=PHYS["water"]
    hz,unit=PHYS["simulation_hz"],PHYS["tile_px"]
    depth=42
    y,v=depth,0.0
    path=[]
    dry=None
    g=PHYS["movement"]["gravity"]
    for i in range(150):
        if y>0 and dry is None:
            v=(v-cfg["buoyancy"]*unit/hz)*math.exp(-cfg["vertical_drag_per_s"]/hz)
            y+=v/hz
            if y<=0:
                y=0
                dry=i
                height=min(cfg["surface_height_cap_tiles"],depth/unit*cfg["exit_height_per_depth"])
                k=g/(2*hz)
                v=-(k+math.sqrt(2*g*height+k*k))*unit
        else:
            gravity=g if v<0 else PHYS["puffer"]["fall_gravity"]
            v=min(PHYS["puffer"]["fall_speed"]*unit,v+gravity*unit/hz)
            y+=v/hz
        path.append(y)
    return path,dry/hz


def puffer(t, loop=False):
    # In the loop, the water and acid pools share a cut on the same waterline.
    # The closing drift returns the body to its opening position under cover of acid.
    if loop:
        t=t%3.6
        acid=t<1.15 or t>=2.95
        start=1.18
    else:
        acid=t<1.35
        start=1.40
    line=104
    phase=t/3.6
    im=stage(2 if acid else 3, 14*math.sin(TAU*phase))
    x=146+15*math.sin(TAU*phase)
    local=t-start
    path,breach=float_path()
    y=143 if local<0 else line+path[min(round(local*60),len(path)-1)]
    if loop and t>=2.65:
        y=mix(y,143,ease((t-2.65)/.52))
    if not loop and local>1.4:
        x+=37*sat((local-1.4)/.9)
    inflate=.32 if loop else .40
    # Enter acid in the already-inflated form, at the edge of a dry shelf.
    exit_shelf=99
    if t<start:
        plunge=ease((t-inflate-.30)/.44)
        x=mix(83,146,plunge)
        y=mix(line-2,143,plunge)
    if loop and t>2.7:
        back=ease((t-2.7)/.54)
        x=mix(x,83,back)
        y=mix(y,line-2,back)
    if acid:
        at(im,platform(1,8,5),exit_shelf-128,line-1)
    if loop and t>=3.23:
        img=sprite(PUFF,"inflate",0,index=max(0,2-int((t-3.23)*8)))
        at(im,img,x-24,y-47)
    elif t<inflate:
        actor(im,x,y,t,"idle")
    else:
        age=t-inflate
        actor(im,x,y,age,"inflate" if age<.34 else "float_glide",PUFF)
    water(im,line,t,acid)
    for k in range(3):
        at(im,sprite("ambient_creatures","bubble_column",t+k/3),40+100*k,141+5*math.sin(TAU*phase+k))
    if acid:
        fx(im,"acid_splash_bubble",x+16,line+7,(t+.2)%.65)
    else:
        fx(im,"water_breach_spray",x,line,local-breach)
        if local>breach: fx(im,"wind_streak",x+20,y-14,local-breach-.35)
    hud(im)
    return im


def anchor(t, loop=False):
    # Camera follows the hat from the underside of the beam to the socket.
    # In the store loop the foreground rib masks the reset to the ceiling.
    p=t/3.6
    cam=22*ease(t/1.8)
    release=2.4
    im=stage(4,cam)
    at(im,platform(0,12,2),-15-cam,10)
    at(im,platform(1,23,3),-14,151)
    for i in range(5):
        thing(im,"fishbone",53+16*i-cam,151)
    x=90+78*ease((t-.22)/1.05)
    ring_x,ring_y=218,130
    age=t-release
    if t<.35:
        actor(im,x,mix(151,72,ease(t/.35)),t,"hat_pop",HAT)
    elif t<1.48:
        body=sprite(BASE,"walk",t).copy()
        hat=region(art(ART/"octopus_hat_cling_sheet.png"),read_hat())
        body.alpha_composite(hat,(11,0))
        at(im,body.transpose(INVERT),x-16,41)
    elif t<1.94:
        fall=ease((t-1.48)/.46)
        actor(im,mix(x,192,fall),mix(71,151,fall),t,"hat_pop",HAT,index=2)
    else:
        x=192-58*ease(age/.32)
        actor(im,x,151,t,"pull_box",HAT)
    ax=ring_x-30*ease(age/.48)
    ay=ring_y-27*math.sin(math.pi*sat(age/.86))
    d=ImageDraw.Draw(im)
    d.ellipse((ring_x-11,142,ring_x+13,152),fill="#1d172b",outline="#93645a",width=2)
    if 1.91<=t<2.81:
        d.line((round(x+10),139,round(ax-4),round(ay+1)),fill="#24132c",width=4)
        d.line((round(x+10),138,round(ax-4),round(ay)),fill="#de93b7",width=2)
    thing(im,"rust_anchor",ax,ay+18,int(t>=release))
    for i in range(3):
        thing(im,"teeth_gate",258+16*i,151-50*ease(age/.45),0)
    claw(im,202,136,0,age)
    fx(im,"k17_anchor_spark",ring_x,137,age)
    fx(im,"rock_shatter",ax,143,age-.16,HIT)
    if loop and t>=3.0:
        # Wipe to the beginning behind an actual foreground bone silhouette.
        start=anchor(0,False)
        edge=round(350*ease((t-3.0)/.6))-15
        if edge>0: im.paste(start.crop((0,0,min(edge,320),180)),(0,0))
        d=ImageDraw.Draw(im)
        d.polygon([(edge-6,0),(edge+10,0),(edge-1,65),(edge+9,180),(edge-3,180),(edge-12,66)],fill="#2c1d30")
    return im


@lru_cache(None)
def read_hat():
    return read(ART/"octopus_hat_cling_sheet.json")["hat_overlay"]["rect"]


def gaze(im, x, y, target_x, target_y):
    a=ACTS[4]
    at(im,art(a/"abyss_eye_socket.png"),x-32,y-20)
    dx,dy=target_x-x,target_y-y
    length=max(64,math.hypot(dx,dy))
    at(im,art(a/"abyss_eye_pupil.png"),x-8+round(dx/length*8),y-8+round(dy/length*2))


def mural(t):
    # The 4x plates have wide frames. Tight cuts alternate the stone reliefs
    # with their central figures while holding the inscriptions off-screen.
    cuts=(0,1.12,1.94,2.76,3.54)
    k=bisect.bisect_right(cuts,t)-1
    a=art(MURALS[k])
    span=[1160,890,900,950,1024][k]
    h=round(span*9/16)
    x=round((1280-span)*(.26+.40*ease((t-cuts[k])/.95)))
    y=(720-h)//2
    return a.crop((x,y,x+span,y+h)).resize(SIZE,NEAR).convert("RGB")


def bridge(t):
    cam=42*ease(t/7.4)
    im=stage(5,cam)
    x=46+218*ease(t/6.5)
    gaze(im,169-cam*.35,48,x,113)
    at(im,platform(0,4,2),-5,116)
    at(im,platform(0,4,2),265,116)
    water(im,150,t)
    d=ImageDraw.Draw(im)
    for i in range(10):
        px=62+i*21
        if abs(px-x)<25:
            d.line((px,116,px+12,115),fill="#d7d6e8")
        d.line((px,167,px+13,167),fill="#8498b7")
    for i in range(2):
        age=(t+i*.29)%.58
        fx(im,"mirror_ripple",x-8-12*i,116,age)
    actor(im,x,116,t,"walk")
    dust(im,t,"#ded0df",17)
    return im


def mirror(t,loop=False):
    p=t/4 if loop else t/2
    im=stage(5,4*math.sin(TAU*p))
    # Reflection is rendered into its own buffer. The ripple displaces only
    # scanlines below the contact line; the upper three silhouettes stay still.
    line=105
    watcher=160+126*math.sin(TAU*p) if loop else 29+15*ease(p)
    gaze(im,157,34,watcher,88)
    perch=60 if loop else 105
    if loop:
        d=ImageDraw.Draw(im)
        d.line((round(watcher-12),perch,round(watcher+12),perch),fill="#d3bde2")
    if loop:
        h=sprite(BASE,"walk",t).resize((16,16),NEAR)
        at(im,h if math.cos(TAU*p)>0 else h.transpose(FLIP),watcher-8,perch-16)
    else:
        actor(im,watcher,perch,t,"idle")
    if loop: reveal=ease((p-.13)/.21)*(1-ease((p-.76)/.20))
    else: reveal=1
    water(im,line,t)
    reflected=im.crop((0,line,320,180))
    for i,who in enumerate(SPIRITS):
        x=79+i*81
        bob=round(2*math.sin(TAU*p*2+i))
        foot=line-3+bob
        living=sprite(who+"_spirit","cheer",t).resize((64,64),NEAR)
        at(im,living,x-32,foot-62)
        sheet=who+"_spirit"
        if reveal<.01:
            cell=sprite(sheet,"cheer",t)
        elif reveal<.99:
            cell=sprite(sheet,"skeleton_reveal",0,index=round(reveal*3))
        else:
            cell=sprite(sheet,"skeleton_idle",t)
        at(reflected,cell.transpose(INVERT).resize((64,64),NEAR),x-32,line-foot+1)
    for y in range(reflected.height):
        offset=round(2*math.sin(y*.29+TAU*p*2))
        im.paste(ImageChops.offset(reflected.crop((0,y,320,y+1)),offset,0),(0,line+y))
    d=ImageDraw.Draw(im)
    for i in range(16):
        x=(i*41+round(5*math.sin(TAU*p+i)))%320
        d.line((x,line+(i%3),x+4+i%6,line+(i%3)),fill="#a9b9d3")
    return im


def whale(im, snout, cy, t, pose):
    head=sprite("whale_ghost_head",pose,t).transpose(FLIP)
    socket_x=snout-head.width
    sy=cy
    chain=("shoulder","ribcage","ribcage","peduncle","flukes")
    for i,part in enumerate(chain):
        frames,_,fps,_=clip("whale_ghost_body",part)
        index=(int(t*fps)+i)%len(frames)
        data=body_data()[part]["frames"][index]
        sy+=round(2*math.sin(t*3.5-i*.8))
        inlet=data["socket_in_px"]
        x=socket_x-(64-inlet[0])
        y=sy-inlet[1]
        cell=frames[index].transpose(FLIP)
        # The chain retains the alpha levels drawn into the original bones.
        at(im,cell,x,y)
        outlet=data["socket_out_px"]
        if outlet is not None:
            socket_x,sy=x+64-outlet[0],y+outlet[1]
    at(im,head,snout-head.width,cy-head.height//2)


@lru_cache(None)
def body_data():
    return read(SHEETS["whale_ghost_body"])["animations"]


BAR=3*60/145
HOLDS=[round(n*BAR*30)/30 for n in (5,6,7)]


def chase(t, loop=False):
    period=3.6
    p=t/period
    ground=146
    if loop:
        cam=17*math.sin(TAU*p)
        scroll=round(192*p)
        idx=int(p*3)%3
        beat=(p*3)%1
        holding=.24<=beat<.87
        snout=186+15*math.cos(TAU*p*3)
        x=216+27*math.sin(TAU*p)
        cy=103+7*math.sin(TAU*p)
        clock=p*4
    else:
        cam=32*t
        scroll=round(t*103)
        idx=max(0,bisect.bisect_right(HOLDS,t)-1)
        beat=(t-HOLDS[idx])/BAR
        holding=0<=beat<.85
        snout=154+22*math.sin(t*2.5)-42*(math.sin(math.pi*sat(beat)) if holding else 0)
        x=230+9*math.sin(t*2)
        cy=105+6*math.sin(t*3)
        clock=t
    im=stage(6,cam)
    for j in range(-1,8):
        at(im,platform(0,3,2),j*48-scroll%48,ground)
    # Put ribs between the player and the background. The only solid pursuit
    # hitbox in the game is at the front of the head.
    pose="stunned_held" if holding else "chomp_lunge" if math.sin(clock*3)>.55 else "chase_glide"
    if not loop and t<.85: pose="roar_telegraph"
    wide=loop or BAR<=t<2*BAR
    if wide:
        boss=Image.new("RGBA",(420,84))
        whale(boss,418,43,clock,pose)
        if loop:
            snout=240+8*math.cos(TAU*p*3)
            # The runner emerges through the translucent, non-solid rib trail.
            x=211+70*math.sin(TAU*p-.8)
            cy=130-7*math.sin(TAU*p)
            hop=55*ease(1-abs(x-(snout-28))/40)
            actor(im,x,ground-hop,clock,"jump_fall_land" if hop>8 else "walk",
                  index=1 if hop>8 else None)
        else:
            snout=204
        bw,bh=(315,63) if loop else (210,42)
        at(im,boss.resize((bw,bh),NEAR),snout-bw+1,cy-bh//2)
    else:
        whale(im,snout,cy,clock,pose)
    if loop or t>=HOLDS[0]-.23:
        if holding or -.23<beat<0:
            approach=ease((beat+.20)/.44)
            spirit(im,SPIRITS[idx],snout+mix(40,0,approach),cy+18,t,"hold_boss" if holding else "cheer")
            fx(im,"mirror_ripple",snout,cy+18,max(0,beat)*BAR)
    if loop:
        pass  # Drawn behind the translucent ribs in the wide shot.
    elif 3.15<t<4.9:
        actor(im,x,ground-20*math.sin(math.pi*(t-3.15)/1.75),t,"float_glide",PUFF)
    elif 10.8<t<11.9:
        actor(im,x,ground,t,"pull_box",HAT)
        thing(im,"rust_anchor",x+26-32*ease((t-11.1667)/.4),ground-20*math.sin(math.pi*sat((t-11.1667)/.6)),int(t>=11.1667))
        fx(im,"k17_anchor_spark",x+21,ground-13,t-11.1667)
    else:
        jump=26*max(0,math.sin((t-2.1)*3)) if 2.1<t<3.15 else 0
        if t>12.36: x+=90*ease((t-12.36)/.65)
        actor(im,x,ground-jump,t,"walk" if jump<1 else "jump_fall_land",index=1 if jump>1 else None)
    if not loop and t>11.72:
        age=t-12.3666667
        for i in range(4):
            if age<.55:
                disp=78*ease(age/.32)
                thing(im,"teeth_gate",276+14*i,113-disp)
                thing(im,"teeth_gate",276+14*i,142+disp,1)
        claw(im,245,131,0,age)
        fx(im,"rock_shatter",277,130,age,HIT)
    dust(im,clock,"#c0adbd",12,4)
    if not loop and (t<BAR or HOLDS[0]<=t<HOLDS[0]+.50):
        im=aperture(im,snout-12,cy)
    return im


@lru_cache(None)
def sunrise():
    im=Image.new("RGB",SIZE)
    d=ImageDraw.Draw(im)
    sky=["#4e4868","#75617a","#9b7886","#bf9390","#dbac95","#edc99d","#ffe6ad"]
    for i,c in enumerate(sky):
        d.rectangle((0,round(101*i/7),319,102),fill=c)
    d.ellipse((205,77,241,113),fill="#fff1be")
    for j in range(7):
        x=(j*73+24)%320
        y=21+(j*19)%48
        d.line((x,y,x+13+j*2,y),fill=sky[min(6,y*7//101+1)])
    for i,c in enumerate(("#ae8788","#947d86","#807782","#6d707e","#586576","#43576c","#31475d")):
        y=101+i*9
        d.rectangle((0,y,319,179),fill=c)
    for j in range(90):
        y=104+(j*17)%72
        x=(j*73+(y%7)*11)%320
        c="#e3bd99" if abs(x-223)<(y-88)*.8 else "#8a8e99"
        d.line((x,y,x+2+(j*7)%14,y),fill=c)
    return im


def lettering(im, text, y, size, color):
    font=ImageFont.load_default(size=size)
    layer=ImageDraw.Draw(im)
    layer.fontmode="1"
    layer.text((160,y),text,font=font,fill=color,anchor="mt")


def dawn(t):
    im=sunrise().copy()
    d=ImageDraw.Draw(im)
    # The jaw opens onto an entirely new horizon. Foreground teeth recede on
    # opposing diagonals, keeping the side-scroller's left-to-right direction.
    shift=round(88*ease(t/2.75))
    d.polygon([(0,0),(187-shift,0),(136-shift,18),(97-shift,24),(39-shift,65),(0,76)],fill="#29253c")
    for i in range(6):
        x=10+22*i-shift
        y=64-i*9
        d.polygon([(x,y-10),(x+13,y-14),(x+7,y+2),(x+3,y+11)],fill="#67586c")
    d.polygon([(0,139),(59,135),(106,141),(153,153),(199,160),(238,164),(274,180),(0,180)],fill="#272b43")
    d.line([(0,138),(59,134),(106,140),(153,152),(199,159),(238,163)],fill="#c19791",width=2)
    x=35+167*ease(t/2.5)
    feet=135+24*ease((x-62)/139)
    actor(im,x,feet,t,"walk" if t<2.4 else "idle",sunlit=True)
    if t>.97:
        alpha=ease((t-.97)/1.7)
        im=Image.blend(im,Image.new("RGB",SIZE,"#101827"),.91*alpha)
        logo=art(UI/"ui/whale_requiem_title_logo.png")
        layer=im.copy()
        at(layer,logo,0,22)
        im=Image.blend(im,layer,alpha)
    if t>=2.58:
        card=im.copy()
        lettering(card,"Cute hippo. Haunted whale. No words.",124,13,"#f6e9d2")
        lettering(card,"Wishlist on Steam · Play Demo on itch.io",150,12,"#a9d9d4")
        im=Image.blend(im,card,ease((t-2.58)/.28))
    return im


def frame(n):
    t=n/30
    if t<14: return mouth(t)
    if t<18: return matrix(t-14,4)
    if t<22.4: return puffer(t-18)
    if t<26: return anchor(t-22.4)
    if t<31.5: return mural(t-26)
    if t<38: return bridge(t-31.5)
    if t<40: return mirror(t-38)
    if t<53: return chase(t-40)
    return dawn(t-53)


def gif_frame(i,n):
    p=n/COUNTS[i]
    t=n/15
    if i==0: return eight_way(p)
    if i==1: return matrix(t,COUNTS[i]/15)
    if i==2: return puffer(t,True)
    if i==3: return anchor(t,True)
    if i==4: return mirror(t,True)
    return chase(t,True)


def soundtrack(dest):
    manifest={Path(a["path"]).stem:a for a in read(AUDIO/"audio_manifest.json")["assets"]}
    def source(key):
        item=manifest[key]
        with wave.open(str(AUDIO/item["path"]),"rb") as f:
            if (f.getsampwidth(),f.getframerate())!=(2,SR):
                raise ValueError(item["path"])
            samples=np.frombuffer(f.readframes(f.getnframes()),"<i2").reshape(-1,f.getnchannels())
        return samples.astype("float32")*(10**(item["recommended_gain_db"]/20)/32768)

    tracks=sorted(k for k in manifest if k[:2].isdigit())
    music=np.zeros((60*SR,2),"float32")
    effects=np.zeros_like(music)
    duck=np.ones(len(music),"float32")
    def bed(index,begin,end,offset=0,attack=.065,tail=.11,gain=1):
        a,b=round(begin*SR),round(end*SR)
        data=source(tracks[index-1])
        samples=data[(np.arange(b-a)+round(offset*SR))%len(data)].copy()*gain
        for count,reverse in [(round(attack*SR),False),(round(tail*SR),True)]:
            if count:
                ramp=np.linspace(0,1,count,dtype="float32")[:,None]
                if reverse: samples[-count:]*=ramp[::-1]
                else: samples[:count]*=ramp
        music[a:b]+=samples

    bed(1,0,14.10)
    bed(2,14,19.45)
    bed(3,19.35,22.51)
    bed(4,22.4,26.12)
    bed(5,26,37.959,tail=.12)
    # Keep AAC filter-bank overlap inside the first 30-fps chase frame.
    onset=40+.025
    bed(6,onset,53.55,16*BAR,attack=.006,tail=.55,gain=1.52)
    bed(1,53.03,60,offset=20,attack=.68,tail=1.65,gain=.72)
    cues=[
        (3,"hippo_step_flesh",-0.3),(3.5,"hippo_step_flesh",-.2),
        (4.4,"hippo_eat_orange",-.3),(7.5,"shrimp_shoot_hard",-.1),
        (8.5,"hippo_land",.1),(10.35,"hippo_step_bone",.1),(11.05,"hippo_step_bone",.2),
        (14.8,"shrimp_shoot_hard",-.4),(15.88,"shrimp_shoot_soft_muffled",.4),
        (17.04,"octo_suction_attach",-.4),(17.2,"octo_slip_mucus",.4),
        (18.4,"puffer_inflate",-.35),(19.4+float_path()[1],"puffer_water_breach",0),
        (20.25,"puffer_wind_float",.15),(22.4,"octo_hat_pop",-.25),
        (22.75,"octo_suction_attach",-.3),(23.31,"octo_suction_climb",0),
        (24.8,"octo_k17_heavy_yank",.3),(25.0,"gate_open",.5),
        (32.34,"hippo_step_bone",-.38),(34.74,"hippo_step_bone",0),
        (onset,"whale_ghost_roar",-.2),(43.15,"puffer_inflate",.3),
        (40+HOLDS[0],"shrimp_shoot_hard",-.2),(40+HOLDS[1],"puffer_inflate",-.3),
        (40+HOLDS[2],"octo_suction_attach",-.35),(51+5/30,"octo_k17_heavy_yank",.45),
        (52+11/30,"teeth_snap",.55),(52+13/30,"shrimp_break_rock",.55),
    ]
    for sec,key,pan in cues:
        a=round(sec*SR)
        data=source(key)
        bal=np.sqrt([1-pan,1+pan])
        effects[a:a+len(data)]+=data*bal
        # Post-production duck with a short lookahead. Overlapping cues take the
        # smaller envelope instead of multiplying their attenuation.
        lo=max(0,a-round(.022*SR))
        hi=min(len(duck),a+round(.32*SR))
        envelope=np.interp(np.arange(lo,hi),[lo,a,a+.085*SR,hi],[1,.69,.69,1])
        duck[lo:hi]=np.minimum(duck[lo:hi],envelope)
    mixdown=music*duck[:,None]+effects
    mixdown*=10**(-2.35/20)/np.abs(mixdown).max()
    pcm=np.rint(mixdown*32767).astype("<i2")
    with wave.open(str(dest),"wb") as f:
        f.setparams((2,2,SR,0,"NONE","not compressed"))
        f.writeframes(pcm.tobytes())


def run(args, **kw):
    return subprocess.run(args,check=True,**kw)


def raw_input(path, fps):
    return ["-f","rawvideo","-pix_fmt","rgb24","-s","320x180","-r",str(fps),"-i",str(path)]


def encode_movie(work):
    raw=work/"native.rgb"
    with raw.open("wb") as f:
        hit=None
        for n in range(1800):
            pixels=frame(n).tobytes()
            if n==225: hit=pixels
            if (n==226 and pixels!=hit) or (n==227 and pixels==hit):
                raise ValueError("Hard contact must hold exactly two native frames")
            f.write(pixels)
    soundtrack(work/"mix.wav")
    inputs=raw_input(raw,30)
    video=["-vf","scale=1920:1080:flags=neighbor:out_color_matrix=bt709,format=yuv420p",
           "-c:v","libx264","-preset","medium","-profile:v","high","-level:v","4.0",
           "-threads:v","1","-x264-params","threads=1:lookahead-threads=1:sync-lookahead=0",
           "-b:v","2100k","-maxrate","3900k","-bufsize","6500k",
           "-colorspace","bt709","-color_trc","bt709","-color_primaries","bt709",
           "-color_range","tv","-passlogfile",str(work/"rate")]
    run(FF+inputs+video+["-pass","1","-an","-f","null","-"])
    run(FF+inputs+["-i",str(work/"mix.wav"),"-map","0:v","-map","1:a"]+video+
        ["-pass","2","-c:a","aac","-aac_coder","twoloop","-b:a","160k","-ar","44100","-ac","2",
         "-movflags","+faststart","-metadata","title=Whale Requiem",str(work/MOVIE)])


def encode_gif(i,work):
    raw=work/"loop.rgb"
    with raw.open("wb") as f:
        for n in range(COUNTS[i]):
            f.write(gif_frame(i,n).tobytes())
    # Apply the shared palette last, preserving indices through GIF encoding.
    graph=("[0:v]scale=640:360:flags=neighbor,format=rgb24,split[a][b];"
           "[a]palettegen=stats_mode=full:reserve_transparent=1[p];"
           "[b][p]paletteuse=dither=none:diff_mode=rectangle")
    run(FF+raw_input(raw,15)+["-filter_complex_threads","1","-filter_complex",graph,
        "-loop","0","-final_delay","7","-gifflags","+transdiff+offsetting",str(work/GIFS[i])])


LABELS=("Toothlight","Hard recoil","Four surfaces","Breach","Anchor release","The fifth mural",
        "Hidden bridge","The reflection","Pursuit","The second spirit","Daybreak","Whale Requiem")


def extracts(movie):
    expr="+".join(f"eq(n\\,{s*30})" for s in TIMES)
    filt=f"select='{expr}',scale=448:252:flags=neighbor"
    data=run(FF+["-i",str(movie),"-an","-vf",filt,"-fps_mode","passthrough",
                "-pix_fmt","rgb24","-f","rawvideo","pipe:1"],stdout=subprocess.PIPE).stdout
    length=448*252*3
    if len(data)!=length*12: raise ValueError("Unexpected contact-sheet frame count")
    return [Image.frombytes("RGB",(448,252),data[i:i+length]) for i in range(0,len(data),length)]


def contact(work):
    board=Image.new("RGB",(1920,1080),"#101827")
    d=ImageDraw.Draw(board)
    f=ImageFont.load_default
    d.text((32,21),"WHALE REQUIEM",font=f(size=31),fill="#f3e5ce")
    d.text((1888,28),"FIRST REVEAL   /   60 SECONDS",font=f(size=19),anchor="rt",fill="#a5c6c9")
    for i,(thumb,sec,label) in enumerate(zip(extracts(work/MOVIE),TIMES,LABELS)):
        x=16+480*(i%4)
        y=82+326*(i//4)
        board.paste(thumb,(x,y))
        d.rectangle((x,y+266,x+3,y+287),fill="#79b7b8")
        d.text((x+13,y+266),f"00:{sec:02d}",font=f(size=18),fill="#94c7ca")
        d.text((x+81,y+264),label,font=f(size=22),fill="#efdec7")
    d.line((16,1048,1904,1048),fill="#425768")
    board.save(work/CONTACT)


def main():
    with tempfile.TemporaryDirectory(prefix=".render-",dir=OUT) as folder:
        work=Path(folder)
        print("Rendering 1,800 native frames and encoding H.264…", flush=True)
        encode_movie(work)
        for i,name in enumerate(GIFS):
            print(name,flush=True)
            encode_gif(i,work)
        contact(work)
        for name,limit in [(MOVIE,18_000_000),*((g,2_500_000) for g in GIFS)]:
            if (work/name).stat().st_size>limit:
                raise ValueError(f"{name} exceeds {limit:,} bytes")
        (OUT/"gifs").mkdir(exist_ok=True)
        for name in (MOVIE,CONTACT,*GIFS):
            dest=(OUT/"gifs" if name in GIFS else OUT)/name
            os.replace(work/name,dest)


if __name__=="__main__":
    main()
