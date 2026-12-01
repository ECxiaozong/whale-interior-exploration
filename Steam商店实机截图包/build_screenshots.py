"""Reconstruct ten art-directed stills from the game's room data and sprite atlases."""
import base64
import argparse
import csv
import hashlib
import json
import math
import os
import re
import struct
import sys
import tempfile
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

sys.dont_write_bytecode = True
OUT = Path(__file__).resolve().parent
ROOT = OUT.parent
try:
    import numpy as np
except ImportError:
    runtime = Path.home() / ".cache/codex-runtimes/codex-primary-runtime/dependencies/python/bin/python3"
    if __name__ == "__main__" and runtime.exists() and runtime.resolve() != Path(sys.executable).resolve():
        os.execv(runtime, [str(runtime), "-B", *sys.argv])
    raise

from PIL import Image, ImageChops, ImageDraw, ImageFont
from PIL.PngImagePlugin import PngInfo

sys.path.insert(0, str(ROOT / "宣传片与实机GIF素材包"))
import build_trailer_and_gifs as art

NATIVE = (320, 180)
FULL = (1920, 1080)
NEAR = Image.Resampling.NEAREST
CONTACT = "00_Steam商店十图预览接触表.png"
MANIFEST = "screenshots_manifest.json"
VERSIONS = ("with_hud", "clean_no_hud")
FONT = art.GAME / "assets/fonts/LXGWWenKaiLite-Medium.ttf"
ICON_SPEC = art.read(art.UI / "ui/hud_icons.json")
with (art.GAME / "assets/data/whale_requiem_translations.csv").open(encoding="utf-8-sig", newline="") as file:
    EN = {row[0]: row[1] for row in csv.reader(file)}


@dataclass(frozen=True)
class Shot:
    name: str
    title: str
    line: str
    act: int
    camera_x: int
    abilities: tuple
    oranges: int
    note: str

    @property
    def spoiler(self):
        return self.act >= 5


L, R, A = "locked", "ready", "active"
SHOTS = (
    Shot("01_mouth_first_contrast", "Between the teeth", "An orange in the entrance light.", 1, 127, (L,L,L), 0,
         "口腔橘子与水沟原位。齿隙光束照亮主角毛色。"),
    Shot("02_shrimp_recoil_hitstop", "Hard contact", "A diagonal shot kicks the hippo back.", 1, 160, (A,L,L), 1,
         "在脆骨边缘取八向射击中的右下方向，截取硬击后反冲的第一个空中姿势。"),
    Shot("03_stomach_2x2_material_puzzle", "Four surfaces", "Bone and flesh above the acid sump.", 2, 40, (R,L,L), 1,
         "四种实墙样本编为二行二列，压板移至骨箱旁，酸池使用原房间范围。"),
    Shot("04_puffer_acid_glide", "Across the acid", "Inflation shields all three hearts.", 2, 66, (R,A,L), 1,
         "展示已解锁能力返回酸池的状态。24 像素河豚静帧采用月牙眼，整景二倍近摄。"),
    Shot("05_lung_deep_water_breach", "Breaking surface", "Deep water gives way to an updraft.", 3, 62, (R,A,L), 2,
         "肺部水域与上升风场沿用房间坐标，破水位置取水池右缘。"),
    Shot("06_heart_octopus_ceiling", "Under the beam", "The octopus hat holds above slick fins.", 4, 42, (R,R,A), 2,
         "步行动画叠加帽子图块后翻转，倒挂于心脏房骨梁，粘液鳍与尖刺使用房间坐标。"),
    Shot("07_k17_heavy_anchor_yank", "Pull against the tide", "Suction and recoil unseat the anchor.", 4, 192, (A,R,A), 2,
         "锚槽与闸门原位，刻画两种能力同时生效的拔锚瞬间。"),
    Shot("08_ancient_mural_and_altar", "The white altar", "Jellyfish drift beside an ancient relief.", 1, 160, (R,L,L), 1,
         "口腔白坛脉冲态，仅嵌入第一幅入鲸壁画，避开后续剧情。"),
    Shot("09_SPOILER_brain_mirror_truth", "Beneath the mirror", "The reflected bridge carries the truth.", 5, 0, (R,R,R), 3,
         "镜线、桥体、三组灵体和遗骨均读取第五幕坐标，瞳孔朝向主角。"),
    Shot("10_SPOILER_whale_ghost_chase", "The closing jaws", "Three spirits surround the pursuer.", 6, 304, (R,R,R), 4,
         "使用鲸魂接口连接五段躯干，三灵牵制姿态为同帧合围编排。"),
)


@lru_cache(None)
def room(act):
    path, = (art.GAME / "scenes/rooms").glob(f"room_{act:02d}_*.tscn")
    source = path.read_text(encoding="utf-8")
    nodes = {}
    for header, body in re.findall(r'^\[node ([^\n]+)\]\n([^\[]*)', source, flags=re.M):
        name = re.search(r'^name="([^"]+)"', header)[1]
        parent = re.search(r'parent="([^"]+)"', header)
        key = f"{parent[1]}/{name}" if parent and parent[1] != "." else name
        nodes[key] = body
    return path, nodes


def position(act, name):
    coords = re.search(r"position = Vector2\(([^,]+),\s*([^)]+)\)", room(act)[1][name])
    return tuple(round(float(v)) for v in coords.groups())


@lru_cache(None)
def tile_layer(act, name, cam, surface_frame=1):
    raw = re.search(r'PackedByteArray\("([^"]+)"\)', room(act)[1][name])[1]
    layer = Image.new("RGBA", NATIVE)
    cells = list(struct.iter_unpack("<6h", base64.b64decode(raw)[2:]))
    atlas_dir = art.ENV / "tilesets"
    for x,y,source,col,row,alt in cells:
        if alt or source not in (0,1):
            raise ValueError(f"Unsupported tile transform/source {act}/{name}")
        atlas = "fluid_water_acid_sheet.png" if source else "wall_2x2_autotile_sheet.png"
        if source and col == 0:
            col = surface_frame
        layer.paste(art.region(art.art(atlas_dir/atlas), (col*16,row*16,16,16)), (16*x-cam,16*y))
    return layer


def ink(im, sprite, x, y):
    """Center an atlas frame at an integer point."""
    art.at(im, sprite, x-sprite.width//2, y-sprite.height//2)


def cell(sheet, name, index):
    return art.sprite(sheet, name, 0, index=index)


def effect(im, name, x, y, index, sheet=art.MAGIC):
    ink(im, cell(sheet, name, index), x, y)


class RoomView:
    def __init__(self, shot):
        self.act = shot.act
        self.cam = shot.camera_x
        self.im = art.stage(self.act, self.cam)

    def xy(self, node):
        x,y = position(self.act, node)
        return x-self.cam, y

    def layer(self, name, frame=1):
        art.at(self.im, tile_layer(self.act, name, self.cam, frame), 0, 0)

    def terrain(self):
        # Retain the complete tile silhouettes. Recesses fall into stepped shadow.
        layer = tile_layer(self.act, "Terrain", self.cam).copy()
        pixels = np.array(layer)
        mask = pixels[:,:,3] > 0
        depth = np.zeros(layer.width, dtype=int)
        for y,row in enumerate(mask):
            depth = (depth+1)*row
            shade = np.clip(depth//5, 0, 8)[:,None]
            pixels[y,:,:3] = (pixels[y,:,:3].astype(int)*(16-shade) + np.array([13,19,35])*shade)//16
        art.at(self.im, Image.fromarray(pixels), 0, 0)

    def prop(self, node, name, frame=0):
        ink(self.im, art.prop(name,frame), *self.xy(node))

    def ambient(self, node, animation, frame=1):
        ink(self.im, cell("ambient_creatures", animation, frame), *self.xy(node))


def lens(im, box):
    return im.crop(box).resize(NATIVE, NEAR)


def sunbeam(im, x, floor):
    rays = Image.new("RGBA", NATIVE)
    d = ImageDraw.Draw(rays)
    for a,b,width,alpha in [(-28,24,56,30),(-17,13,33,41),(-9,-2,11,69),(11,15,6,41)]:
        d.polygon([(x+a,0),(x+b,0),(x+47+b,floor),(x+47+b-width,floor)],fill=(255,229,167,alpha))
    art.at(im, rays, 0, 0)


def mouth(v):
    x,y = v.xy("Orange")
    sunbeam(v.im, x-18, 128)
    # Near teeth frame the same daylight slit even with the top HUD visible.
    arch=ImageDraw.Draw(v.im)
    tooth=art.prop("teeth_gate").resize((40,40),NEAR)
    tooth_data=np.array(tooth)
    tooth_data[:,:,:3]=(tooth_data[:,:,:3].astype(int)*7+np.array([37,61,79])*5)//12
    tooth=Image.fromarray(tooth_data)
    for tx,ty in [(-11,0),(25,-6),(134,-7),(168,1),(203,-5)]:
        arch.polygon([(tx,0),(tx+40,0),(tx+40,ty+11),(tx+19,ty+8),(tx,ty+12)],fill="#263b4b")
        art.at(v.im,tooth,tx,ty)
    d=ImageDraw.Draw(v.im)
    for i in range(17):
        y_mote=21+(i*37)%98
        x_mote=x-18+y_mote//3+(i*11)%29-13
        d.point((x_mote,y_mote),fill=("#c9bfa2","#8c9da0","#f0dbac")[i%3])
    v.terrain()
    v.layer("WaterTiles")
    v.prop("Orange", "orange", 1)
    v.prop("Candle", "candle", 2)
    v.ambient("BubbleColumn","bubble_column")
    for dx in (-8,8):
        sx,sy = v.xy("Spikes")
        ink(v.im,art.prop("fishbone"),sx+dx,sy-5)
    art.actor(v.im,x+27,128,0,sunlit=True,pose="idle",flip=True)
    art.dust(v.im,1.4,"#93adba",16)
    return v.im


def recoil(v):
    v.terrain()
    v.layer("WaterTiles")
    bx,by = v.xy("Brittle")
    x,y = bx-10,by+8
    v.prop("Brittle","bone_platform",1)
    v.prop("Altar","altar_white")
    v.ambient("Phosphor","phosphor")
    # A short path of displaced droplets follows the launch parabola.
    d = ImageDraw.Draw(v.im)
    for k in range(3,21,3):
        dx = k
        dy = round(k*1.15-k*k*.012)
        d.line((x-dx-3,y-dy-2,x-dx,y-dy),fill="#8bbfc9")
    art.actor(v.im,x-34,y-18,0,"jump_fall_land",index=0)
    flash = cell(art.CLAW,"claw_flash",1).rotate(-45,NEAR)
    ink(v.im,flash,x-17,y-17)
    ink(v.im,cell(art.CLAW,"muzzle_ring",3),x+1,y)
    effect(v.im,"shrimp_hard_hitstop",x,y,2,art.HIT)
    effect(v.im,"rock_shatter",x+5,y+4,1,art.HIT)
    return lens(v.im,(71,39,279,156))


def stomach(v):
    v.terrain()
    v.layer("AcidTiles",2)
    # The room contains four narrow sample pillars. Restage their exact atlas
    # faces as a single two-by-two demonstration wall in the same chamber.
    top = art.stage(2,v.cam)
    v.im.paste(top.crop((18,60,172,96)),(18,60))
    for mat in range(4):
        art.at(v.im,art.platform(mat,2,2),55+32*(mat%2),64+32*(mat//2))
    v.ambient("Jellyfish","jellyfish")
    v.ambient("BubbleColumn","bubble_column")
    x,y = v.xy("Crate")
    px,py = x+1,position(2,"Plate")[1]
    d = ImageDraw.Draw(v.im)
    d.rectangle((px-12,py-2,px+11,py), fill="#172134")
    d.rectangle((px-11,py-3,px+10,py-2), fill="#87e7d5")
    ink(v.im,art.prop("bone_crate"),px,py-11)
    art.actor(v.im,px-22,py,0,"push",index=2)
    for dx in (-8,8):
        bx,by=v.xy("Brittle")
        ink(v.im,art.prop("bone_platform"),bx+dx,by)
    for x,y,i in [(153,129,3),(188,135,1),(209,128,2)]:
        effect(v.im,"acid_splash_bubble",x,y,i)
    return v.im


def puffer_frame(resting=False):
    body=cell(art.PUFF,"float_glide",0).copy()
    if resting:
        # Retain cheek, snout and outline. Close the visible eye on this still.
        d=ImageDraw.Draw(body)
        d.polygon([(19,15),(29,15),(29,21),(26,24),(21,23),(19,21)],fill="#97b8f4")
        d.line([(20,19),(22,21),(25,21),(28,18)],fill="#0d1020",width=2)
    size=round(art.PHYS["puffer"]["size_tiles"]*art.PHYS["tile_px"])
    return body.resize((size,size),NEAR)


def acid(v):
    v.terrain()
    v.layer("AcidTiles",3)
    cx,cy=v.xy("Acid")
    line=128
    ink(v.im,puffer_frame(True),cx-2,line-8)
    d=ImageDraw.Draw(v.im)
    d.line((cx-24,line+2,cx-12,line+2),fill="#c3dd76")
    d.line((cx-31,line+4,cx-18,line+4),fill="#90a854")
    v.ambient("BubbleColumn","bubble_column")
    for dx,dy,phase in [(-29,3,2),(25,-2,1),(35,8,3)]:
        effect(v.im,"acid_splash_bubble",cx+dx,line+dy,phase)
    art.thing(v.im,"salt",163-v.cam,128,1)
    return lens(v.im,(cx-68,76,cx+92,166))


def breach(v):
    v.terrain()
    v.layer("WaterTiles",2)
    cx,cy = v.xy("Water")
    x=cx+42
    line=cy-40
    path,exit_time=art.float_path()
    tick=round(exit_time*60)+3
    foot=round(line+path[tick])
    ink(v.im,puffer_frame(),x,foot-12)
    effect(v.im,"water_breach_spray",x,line+1,3)
    v.ambient("BubbleColumn","bubble_column",2)
    for node,frame in [("Wind0",2),("Wind1",0),("Wind2",1),("Wind3",2)]:
        wx,wy=v.xy(node)
        effect(v.im,"wind_streak",wx,wy,frame)
    wx,wy=v.xy("Updraft")
    d=ImageDraw.Draw(v.im)
    for j in range(12):
        px=wx+round(math.sin(j*7+1)*13)
        py=wy+34-(j*11+13)%83
        d.line((px,py,px+1,py-5),fill="#b9e9df")
    for j in range(6):
        px=wx-26+j*8
        py=30+(j*29)%64
        d.line([(px-2,py+17),(px,py+9),(px,py+3),(px+1,py)],
               fill=("#70b5c0","#b0e1dc")[j%2])
    bx,by=v.xy("Brittle")
    for dx in (-8,8):
        ink(v.im,art.prop("bone_platform"),bx+dx,by)
    # Several thin droplets remain above the pool after the crown has opened.
    for dx,dy in [(-9,12),(-5,17),(1,12),(8,9),(5,21)]:
        d.line((x+dx,line-dy,x+dx,line-dy+2),fill="#d1f5ff")
    return lens(v.im,(44,16,300,160))


def ceiling(v):
    v.terrain()
    v.layer("SlickFins")
    sx,sy = v.xy("Slime")
    for i in range(8):
        dx,dy=position(4,f"Slime/Spine{i}")
        ink(v.im,art.prop("fishbone"),sx+dx,sy+dy)
    x0,y0=v.xy("PulseVeins")
    d=ImageDraw.Draw(v.im)
    for x in range(0,230,2):
        y=y0+round(2*math.sin(x*.13)+math.sin(x*.3))
        pulse=max(0,1-((.45-x/230)%1)*7)
        color=tuple(round(a+(b-a)*pulse) for a,b in zip((111,55,79),(255,157,145)))
        d.rectangle((x0+x,y,x0+x+1,y+1),fill=color)
        if x%26==0:
            d.line((x0+x,y+1,x0+x+5,y+6),fill=color)
    body=cell(art.BASE,"walk",2).copy()
    hat=art.region(art.art(art.ART/"octopus_hat_cling_sheet.png"), art.read_hat())
    body.alpha_composite(hat,(11,0))
    inverted=body.transpose(art.INVERT)
    art.at(v.im,inverted,sx-20,64-inverted.getbbox()[1])
    v.prop("Orange","orange",1)
    return v.im


def anchor(v):
    v.terrain()
    x,y=v.xy("Anchor")
    gx,gy=v.xy("Gate")
    for i in range(4):
        dx,dy=position(4,f"Gate/Rib{i}")
        ink(v.im,art.prop("heavy_hatch",1),gx+dx,gy+dy-16)
    d=ImageDraw.Draw(v.im)
    d.ellipse((x-11,y+6,x+12,y+14),fill="#2d2027",outline="#a78467",width=2)
    # The shaft lifts out of its seat. Keep the contact, tether and recoil
    # on separate sides of the character so they read in a single still.
    ax,ay=x-2,y-23
    px,py=ax-52,y+11
    d.line([(px+6,py-12),(px+20,py-13),(ax-13,ay+8)],fill="#321930",width=4)
    d.line([(px+6,py-13),(px+20,py-14),(ax-13,ay+7)],fill="#ef94b7",width=2)
    art.actor(v.im,px,py,0,"pull_box",art.HAT,index=2)
    metal=art.prop("rust_anchor",1).resize((52,52),NEAR)
    rgba=np.array(metal)
    for old,new in [((194,125,80),(248,184,107)),((155,89,69),(201,121,78)),
                    ((119,139,149),(159,176,177))]:
        rgba[:,:,:3][(rgba[:,:,:3]==old).all(axis=2)] = new
    ink(v.im,Image.fromarray(rgba),ax,ay)
    effect(v.im,"k17_anchor_spark",x+4,y+6,3)
    ink(v.im,cell(art.CLAW,"claw_flash",1),px+26,py-5)
    return lens(v.im,(75,40,251,139))


def altar(v):
    x,y=v.xy("Altar")
    panel=art.art(art.MURALS[0]).resize((128,72),NEAR).convert("RGB")
    # Preserve the carving's own frame; give its recessed stone the room tint.
    panel=Image.blend(panel,Image.new("RGB",panel.size,"#172c3b"),.37)
    mx,my=x-188,39
    d=ImageDraw.Draw(v.im)
    d.polygon([(mx-4,my+5),(mx+3,my-4),(mx+120,my-4),(mx+132,my+3),
               (mx+132,my+72),(mx+125,my+77),(mx-4,my+76)],fill="#162332")
    d.line([(mx-3,my+4),(mx+3,my-2),(mx+121,my-2),(mx+129,my+1)],fill="#697780")
    for xx in (mx+5,mx+116):
        d.polygon([(xx,my+72),(xx+7,my+72),(xx+8,128),(xx-2,128)],fill="#2c3d4a")
    v.im.paste(panel,(mx,my))
    v.terrain()
    v.layer("WaterTiles",1)
    v.prop("Brittle","bone_platform")
    ink(v.im,cell("ambient_creatures","jellyfish",2),35,67)
    ink(v.im,cell("ambient_creatures","jellyfish",0),202,56)
    art.actor(v.im,x-24,128,0,"idle",flip=False)
    v.prop("Altar","altar_white",1)
    effect(v.im,"altar_white_cleanse",x,y-17,2)
    art.dust(v.im,1.6,"#7896a6",11)
    return v.im


def mirror(v):
    target=81
    art.gaze(v.im,164,48,target,80)
    v.terrain()
    v.prop("Altar","altar_white",1)
    art.actor(v.im,target,80,0,"walk",index=2)
    line=112
    # Reflect the scenery before drawing the spirit actors, exactly as the
    # shader separates the reflected background and the Remains nodes.
    sky=v.im.crop((0,44,320,line)).transpose(art.INVERT)
    colors=np.array(sky,dtype=float)
    colors=colors*np.array([.71,.72,1.05])*.83+np.array([2,5,14])*.17
    below=Image.fromarray(np.uint8(np.clip(colors,0,255)))
    for y in range(below.height):
        row=ImageChops.offset(below.crop((0,y,320,y+1)),round(math.sin(y*.34+1.2)),0)
        v.im.paste(row,(0,line+y))
    bridge=tile_layer(5,"ReflectedBone",0)
    dx,dy=v.xy("ReflectedBone")
    flipped=bridge.transpose(art.INVERT)
    pixels=np.array(flipped)
    colors=pixels[:,:,:3].astype(int)
    pixels[:,:,:3]=(colors*np.array([7,9,9])+np.array([42,52,62])*4)//12
    tinted=Image.fromarray(pixels)
    art.at(v.im,tinted,dx,dy-180)
    d=ImageDraw.Draw(v.im)
    d.line((0,line,319,line),fill="#97d1e8")
    d.line((96,144,159,144),fill="#bee9ff")
    d.line((160,160,175,160),fill="#bee9ff")
    d.line((176,144,207,144),fill="#bee9ff")
    effect(v.im,"mirror_ripple",100,80,3)
    for i,who in enumerate(art.SPIRITS):
        sheet=who+"_spirit"
        ink(v.im,cell(sheet,"cheer",1),*v.xy(f"Spirit{i}"))
        bones=cell(sheet,"skeleton_idle",1).transpose(art.INVERT)
        ink(v.im,bones,*v.xy(f"Remains{i}"))
    return v.im


def chase(v):
    # Pull the distant fossil silhouette into shadow behind the live, moving
    # skeleton. Keep all three original layers and their parallax offsets.
    folder=art.ACTS[5]
    for name,speed in (("far",.14),("mid",.36),("near",.70)):
        layer=ImageChops.offset(art.art(folder/f"bg_{name}.png"),-round(v.cam*speed),0)
        if name=="far":
            v.im=layer.convert("RGB")
        else:
            if name=="mid":
                layer.putalpha(layer.getchannel("A").point(lambda a: a//4))
            art.at(v.im,layer,0,0)
    v.terrain()
    v.layer("AcidTiles",2)
    # Keep the source alpha and mating sockets. Bend the joined ribbon before
    # reducing it to the viewport so adjacent vertebrae always stay joined.
    chain=Image.new("RGBA",(432,104))
    art.whale(chain,429,51,1.45,"roar_telegraph")
    silhouette=chain.getbbox()
    chain=chain.crop(silhouette)
    spine=Image.new("RGBA",(chain.width,chain.height+36))
    for x in range(chain.width):
        bend=round(17*math.sin(x*.028+.2)*max(0,1-x/chain.width))
        spine.paste(chain.crop((x,0,x+1,chain.height)),(x,18+bend))
    pixels=np.array(spine)
    # Cold ivory at the lit jaw, a blue transparent wake along the flukes.
    colors=pixels[:,:,:3].astype(int)
    light=(colors[:,:,2]>94)&(colors[:,:,1]>90)
    colors[:,:,0][light]+=(colors[:,:,2][light]-colors[:,:,0][light])*3//4
    colors[:,:,1][light]+=(colors[:,:,2][light]-colors[:,:,1][light])//2
    pixels[:,:,:3]=colors
    width=281
    boss=Image.fromarray(pixels).resize((width,round(spine.height*width/spine.width)),NEAR)
    art.at(v.im,boss,-3,83-boss.height//2)
    for who,x,y,frame in [("octopus",98,57,2),("shrimp",242,55,1),("puffer",209,115,3)]:
        ink(v.im,cell(who+"_spirit","hold_boss",frame),x,y)
    art.actor(v.im,286,120,0,"jump_fall_land",index=1)
    return v.im


RENDER = (mouth,recoil,stomach,acid,breach,ceiling,anchor,altar,mirror,chase)


@lru_cache(None)
def font(size):
    return ImageFont.truetype(str(FONT), size)


def button(im, rect, label):
    source=art.region(art.art(art.UI/"ui/ui_panels_ninepatch.png"),(0,24,24,24))
    x,y,w,h=rect
    xs,ys=[0,8,w-8,w],[0,8,h-8,h]
    for j in range(3):
        for i in range(3):
            part=source.crop((8*i,8*j,8*i+8,8*j+8))
            part=part.resize((xs[i+1]-xs[i],ys[j+1]-ys[j]),NEAR)
            art.at(im,part,x+xs[i],y+ys[j])
    d=ImageDraw.Draw(im)
    d.fontmode="1"
    d.text((x+w//2,y+h//2),label,font=font(10),fill="#fff1d2",anchor="mm")


def icon(im, group, state, x):
    rect=ICON_SPEC["groups"][group]["frames"][state]["rect"]
    art.at(im,art.region(art.art(art.UI/"ui"/ICON_SPEC["image"]),rect),x,2)


def hud(world, shot):
    im=world.copy()
    # Positions, nine-patch borders, modulation and copy follow interface.gd.
    for y,h,alpha in [(0,20,238),(161,19,242)]:
        art.at(im,Image.new("RGBA",(320,h),(16,26,43,alpha)),0,y)
    health="shield_full" if shot.abilities[1]==A else "full"
    for i in range(3):
        icon(im,"health",health,2+i*16)
    for i,(group,state) in enumerate(zip(art.SPIRITS,shot.abilities)):
        icon(im,group,state,51+i*16)
    icon(im,"orange","idle",99)
    d=ImageDraw.Draw(im)
    d.fontmode="1"
    d.text((115,10),str(shot.oranges),font=font(10),fill="#ffc17b",anchor="lm")
    d.text((136,10),EN[f"slice.room{shot.act}"],font=font(10),fill="#fff1d2",anchor="lm")
    d.text((4,171),EN["slice.controls"],font=font(9),fill="#fff1d2",anchor="lm")
    button(im,(273,1,46,18),EN["slice.language_hud"])
    button(im,(279,161,40,18),EN["slice.hints"])
    return im


THUMB = (352,198)
def thumb_xy(index):
    return 32+376*(index%5), 201+421*(index//5)


def contact(frames):
    board=Image.new("RGB",FULL,"#0e1723")
    d=ImageDraw.Draw(board)
    cream,teal,muted,gold="#f6ecda","#9edacf","#a4b6c0","#ffc780"
    d.text((32,24),"WHALE REQUIEM",font=font(66),fill=cream)
    d.text((1888,35),"SCREENSHOT COLLECTION",font=font(29),fill=teal,anchor="rt")
    d.text((1888,84),"REVIEW COPY  /  CONTAINS SPOILERS",font=font(20),fill=gold,anchor="rt")
    d.line((32,125,1888,125),fill="#49636b",width=2)
    d.text((32,148),"鲸魂曲  /  十景",font=font(28),fill=cream)
    d.text((1888,158),"320 × 180 NATIVE     /     6× NEAREST     /     1920 × 1080 RGB",font=font(20),fill=muted,anchor="rt")
    for i,(shot,frame) in enumerate(zip(SHOTS,frames)):
        x,y=thumb_xy(i)
        board.paste(frame.resize(THUMB,NEAR),(x,y))
        accent=gold if shot.spoiler else teal
        d.rectangle((x,y+210,x+39,y+212),fill=accent)
        d.text((x,y+225),f"{i+1:02d}   /   ACT {shot.act:02d}",font=font(19),fill=accent)
        if shot.spoiler:
            d.text((x+THUMB[0],y+225),"[SPOILER]",font=font(19),fill=gold,anchor="rt")
        d.text((x,y+259),shot.title,font=font(30),fill=cream)
        d.text((x,y+310),shot.line,font=font(16),fill=muted)
    d.line((32,1004,1888,1004),fill="#49636b",width=2)
    d.text((32,1027),"01–08   PUBLIC SELECTION",font=font(20),fill=teal)
    d.text((1888,1027),"09–10   JURY / POST-RELEASE",font=font(20),fill=gold,anchor="rt")
    return board


def save_png(im,path,title,spoiler):
    tags=PngInfo()
    tags.add_text("Title",("[SPOILER] " if spoiler else "")+"Whale Requiem / "+title)
    tags.add_text("Description","Art-directed gameplay reconstruction from room data and game atlases.")
    tags.add_text("Usage","Jury / post-release" if spoiler else "Public selection")
    im.save(path,format="PNG",compress_level=9,pnginfo=tags)
    return {"path":path.parent.name+"/"+path.name if path.parent.name in VERSIONS else path.name,
            "bytes":path.stat().st_size,"sha256":hashlib.sha256(path.read_bytes()).hexdigest()}


def render(dest):
    for folder in VERSIONS:
        (dest/folder).mkdir(exist_ok=True)
    entries=[]
    thumbnails=[]
    for shot,compose in zip(SHOTS,RENDER,strict=True):
        world=compose(RoomView(shot))
        if world.mode!="RGB" or world.size!=NATIVE:
            raise ValueError(shot.name)
        with_hud=hud(world,shot)
        thumbnails.append(with_hud)
        files={folder:save_png(im.resize(FULL,NEAR),dest/folder/(shot.name+".png"),shot.title,shot.spoiler)
               for folder,im in zip(VERSIONS,(with_hud,world))}
        entries.append(dict(filename=shot.name+".png",title=shot.title,act=shot.act,
                            room=room(shot.act)[0].relative_to(ROOT).as_posix(), camera_left_px=shot.camera_x,
                            spoiler=shot.spoiler,publication="[SPOILER] jury / post-release" if shot.spoiler else "public selection",
                            composition=shot.note,hearts=3,shield=shot.abilities[1]==A,
                            abilities=dict(zip(art.SPIRITS,shot.abilities)),oranges=shot.oranges,files=files))
    preview=save_png(contact(thumbnails),dest/CONTACT,"Ten-shot contact sheet",True)
    manifest=dict(game="Whale Requiem",provenance="Art-directed offline reconstruction from Godot room data and game atlases",
                  native=[320,180],output=[1920,1080],scale=6,resample="nearest",format="PNG RGB8",
                  hud_rectangles_native_xywh=[[0,0,320,20],[0,161,320,19]],
                  scenes=entries,contact_sheet={**preview,"layout":[5,2],"spoiler":True,"publication":"[SPOILER] jury / post-release"})
    (dest/MANIFEST).write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compare",action="store_true",help="Re-render inside this pack and compare artifact bytes.")
    args=parser.parse_args()
    with tempfile.TemporaryDirectory(prefix=".build-",dir=OUT) as tmp:
        work=Path(tmp)
        render(work)
        if args.compare:
            for file in sorted(work.rglob("*")):
                if file.is_file() and file.read_bytes()!=(OUT/file.relative_to(work)).read_bytes():
                    raise SystemExit(f"Rebuild mismatch: {file.relative_to(work)}")
            print("Independent rebuild matches 21 PNG files and the manifest byte for byte.")
            return
        for folder in VERSIONS:
            (OUT/folder).mkdir(exist_ok=True)
            for shot in SHOTS:
                rel=Path(folder)/(shot.name+".png")
                os.replace(work/rel,OUT/rel)
        for file in (CONTACT,MANIFEST):
            os.replace(work/file,OUT/file)
    print("20 paired screenshots, review contact sheet and manifest written.")


if __name__=="__main__":
    main()
