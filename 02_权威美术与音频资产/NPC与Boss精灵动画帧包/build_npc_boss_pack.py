"""Build the Whale Requiem sprite atlas on integer pixel grids (Python 3 + Pillow)."""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import math
import zlib
from pathlib import Path
from shutil import copyfile

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
SPIRITS = "spirits_and_skeletons"
BOSS = "whale_ghost_boss"
AMBIENT = "ambient_creatures"
OVERVIEW = "00_NPC与Boss动画总览检视图.png"
ROAR_HASH = "6ee8f53a78b1a6ad12eb2bf9f1eade2dec37ad6a83c24824db09555d9805143e"
INK, PAPER, BLUE = "#0d1020", "#fff9ed", "#4779f3"
BONE = ["#493e49", "#71626a", "#a18a80", "#bfa68e", "#dbc6ac", "#f1dfc5"]
ICE = ["#101c38", "#172f55", "#244e80", "#3878a7", "#62bcde", "#99e6f3", "#daf8f8"]
CLEAR = (0, 0, 0, 0)

# Indexed hand-masked tracings of plates 02 / 05. Dots are fully transparent.
SHRIMP_BONES = """
...............454.........
..................332......
...................4.3.....
.....................4.....
......55445444.......4.....
....4435435544444..322.....
...55434334443.223.32......
..42432322332211113........
.45333222.222211...........
.443132.1.1133313444.......
444212.3.3.2.234544344.....
33212..2.3.3.23554433444...
34312.2..3..3.34443444444..
14322.2..4..3.334344444445.
3432..2.....2.333343444445.
.2333..........223344...444
..332...........22222....45
..31323..........23133...45
....22233..........23334...
....333244............333..
....44442..................
....45.....................
"""
PUFFER_BONES = """
...........................
...........5....4..........
...........34...4..........
......2..2.1333334..4......
.......4.344454244343......
.......33345544444.134..3..
.......344343244433..233...
...24..33121..123344.142...
.34.3322..3..33.02433443...
.324.212.53..5...32..1333..
.2322221.4...3...3...02342.
5323322..4...3...23..133214
.323222..3...3...1333333313
.223.23..3...2.43322222233.
.....22234343333.3..2322...
....4322.31.13...3..3.2....
...33..3.32..3..22.3.2222..
.......32.3..3..3..323.....
.......32222.33.3.323......
......4...223322323..3.....
..........32..22..2........
..........3....3...........
...........................
"""
OCTOPUS_BONES = """
................444.........
..............4444432.......
.............55443.332......
............55444333322.....
...........444433333322.....
...........243433333212.....
...344.....23.31.132222.....
..3..33....2322.011122......
.3....4....4421322222.......
..4...24..333311333.....4...
.......322233212......42333.
........123233222....33...3.
...4443234222332022232.....4
.332323322.3122.42112....4..
.3.....2..43..4323343.......
42.......332..34.223243.....
2.......432...32.....233....
.3.4...32......42......3....
......33.......22......2....
......3........3.......3....
......3.....4.32.....3.2....
......32....232.......3.....
.......33...................
"""
CRANIUM = """
.........................................................444.............
....................................................333311111111.........
................................................2333555532211301110......
............................................45534554433355555553445......
.......................................455444555544455555555555544455....
.....................................534555555443345555555555555544454...
............................0000234445555444333455555555555555555534440..
....................555555555555555544443444455555555555555555555534440..
.............44...34555554444433333345453455555555555555555555444444440..
............45545554443334444445455555544443355554555555555444443344554..
.........555543333344444455555555555555554444444445555544455441234445551.
......355544444554455555555555555555555555554444345454333345553445444541.
.....544444445555555555555555544555555555555555432454311..34555555444441.
...444444555555554454444333333223433334444555555445421110002545443444441.
..554555555444233332222333334433333332333344455554441211011155422223432..
.555544322223344555455444444444444443333332224445444322111115531220122...
.543223455554455555555555555444444444444433322.245544211111454412100.....
..345545554555555445544444444444444444444443332234433542224545432200.....
.455555554444444..24..34.......43....4134444333221234555555445455400.....
.45544444................................43343332212444444444455442......
..543..............................................10234431.1.4443.......
.........................................................321.............
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
"""
MANDIBLE = """
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.........................................................................
.................................................0012....3..3....3.......
.............................................111002555553455314444.......
...........................................111110245444555545244543......
.........................................21111001454444444444434442......
.......................................222111112444444444444324443.......
.....................................22111112344444444444444.244.........
...................................2221111235554444444444443.............
................................222211122355444444444444443..............
..............................2222111225554444444444444443...............
...........................33222112225554444444444444443.................
.........................3222212224555444444444444444....................
......................3322212334555444554444444444.......................
...................333221233355554444444444444...........................
........3..3334432222233345555444444444444...............................
........433342232334444555544444444444...................................
........55444444455544444444444444.......................................
........4444444444444444444444...........................................
........344234444444444442...............................................
.........0344332423313...................................................
.............33334.......................................................
"""
HERO_PALETTE = ['#0d1020', '#4779f3', '#527ee0', '#759be9', '#97b8f4', '#b5cbf5', '#f32f40', '#f384a6', '#ff9eb5', '#fff9ed']
HERO = """
................................
................................
................................
................................
.................111............
.........1111..2100011..........
........110021.1004001..........
........10440000037301..........
........10474000000001..........
........10474044444402..........
.........100444444444011111.....
.........1024400004440000011....
.........10440000904455550001...
.........10440900005555955590...
.........104409000055555555501..
.........104409990555555555501..
.......11104440005555505550501..
......100024448545555505550501..
.....1004442448845555555555501..
....10042220224445555555555201..
...10044222403332355555554501...
..100444444444000333333330001...
.10504222444444600000000021.....
.10550222444444066666001........
.10000444404444400666021........
..1000404444440444060021........
...1100044444404444000201.......
.....10044404004440022201.......
......1099900009990055501.......
......1000001100000000001.......
.......11111..1111111111........
................................
"""

def blank(size=(32, 32)):
    return Image.new("RGBA", size, CLEAR)


def indexed(grid, palette):
    rows = grid.strip().splitlines()
    image = blank((len(rows[0]), len(rows)))
    draw = ImageDraw.Draw(image)
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                draw.point((x, y), fill=palette[int(ch, 36)])
    return image


def edged(layer, color):
    """One pixel on the four cardinal neighbours. All layers have a clear gutter."""
    mask = layer.getchannel("A")
    silhouette = Image.new("L", layer.size)
    for dx, dy in ((1, 0), (-1, 0), (0, -1), (0, 1)):
        shifted = Image.new("L", layer.size)
        shifted.paste(mask, (dx, dy))
        silhouette = ImageChops.lighter(silhouette, shifted)
    out = Image.new("RGBA", layer.size, color)
    out.putalpha(silhouette)
    out.alpha_composite(layer)
    return out


def moved(image, dx, dy):
    out = blank(image.size)
    out.alpha_composite(image, (dx, dy))
    return out


# Each family uses the hero's dark contour, a stepped rim and a small warm highlight.
MINT = ["#247180", "#32a5b4", "#61d6d8", "#a6f4e8"]
SEA = ["#36589a", "#457cca", "#73b6ee", "#b9e5ff"]
IRIS = ["#564293", "#7962b7", "#aa91ed", "#dfcdff"]
PULSE = (0, -1, 0, 1)


def eye(d, x, y, wink=False):
    if wink:
        d.line([(x-1,y+1),(x,y),(x+2,y),(x+3,y+1)], INK)
        return
    d.ellipse((x-1,y-1,x+3,y+3), INK)
    d.point((x,y), PAPER)
    d.line([(x+1,y+2),(x+2,y+2)], "#b5cbf5")


def spark(d, x, y, size, tint):
    d.line((x-size,y,x+size,y), tint)
    d.line((x,y-size,x,y+size), tint)
    d.point((x,y), PAPER)


def shrimp(action, f):
    im = blank()
    d = ImageDraw.Draw(im)
    shade, mid, light, glint = MINT
    wave = PULSE[f]
    # The arched abdomen bends down into a splayed fan, opposite the pistol claw.
    d.polygon([(3,17),(5,17),(7,21),(12,22+wave),(11,25+wave),(9,24),(8,27+wave),(5,25),(3,22)],mid)
    d.line([(4,20),(6,21),(9,22+wave)],glint)
    for x,y,w,h in [(3,15,5,5),(3,12,5,5),(5,9,6,6),(8,7,7,7),(12,6,8,8)]:
        d.ellipse((x,y,x+w,y+h), mid, outline=shade)
        d.line([(x+1,y+2),(x+2,y+1),(x+w-2,y+1)],light)
    for n in range(3):
        x = 10+3*n
        d.line([(x+2,13),(x,16),(x+wave-1,19-n%2)],light)
    d.polygon([(13,7),(18,6),(21,7),(23,9),(25,9),(22,12),(18,14),(14,13)],light)
    d.line([(15,7),(17,6),(20,6)],glint)
    eye(d,19,9,action=="cheer" and f==2)
    d.line([(21,7),(24,6),(25,4),(24,3),(22+wave,3)],light)
    d.line([(22,8),(26,7),(28,5+wave)],mid)
    lift = (0,-3,-6,-2)[f] if action=="cheer" else wave
    if action=="hold_boss":
        lift = (2,0,-3,-1)[f]
    cx, cy = 19 + ((-2,0,0,-1)[f] if action=="hold_boss" else 0), 19+lift
    def claw(points):
        return [(cx+x,cy+y) for x,y in points]
    d.line([(15,13),(14,16),(cx,cy)],shade,3)
    d.polygon(claw([(-4,-3),(-1,-5),(3,-5),(7,-4),(10,-1),(10,1),(8,0),(5,-1),(3,-1),(2,1),(2,3),(6,5),(9,4),(7,7),(3,7),(-1,5),(-4,2),(-5,-1)]), shade)
    d.polygon(claw([(-4,-2),(-1,-4),(3,-4),(7,-3),(9,-1),(5,-2),(2,-2),(0,0),(1,4),(4,5),(7,6),(3,6),(-1,4),(-3,2)]),mid)
    d.line(claw([(-2,-2),(0,-3),(3,-3),(5,-2)]),glint)
    d.line(claw([(-1,2),(1,4),(3,4)]),light)
    return edged(edged(im, INK), "#459dc7")


def puffer(action, f):
    im = blank()
    d = ImageDraw.Draw(im)
    shade, mid, light, glint = SEA
    hold = action == "hold_boss"
    rx = (10,11,11,10)[f] if hold else (8,9,9,8)[f]
    ry = rx-1 + int(hold)
    cx,cy = 16,15
    d.polygon([(cx-rx+1,13),(3,10+PULSE[f]),(2,11+PULSE[f]),(3,15),(2,19),(4,20),(cx-rx+1,17)],light)
    d.line([(4,13),(7,15),(4,17)],shade)
    for dx,dy in [(-7,-7),(-3,-10),(2,-10),(7,-8),(10,-3),(9,5),(5,9),(-2,10),(-7,7),(-9,3)]:
        x=cx+round(dx*rx/10)
        y=cy+round(dy*ry/10)
        d.polygon([(x-2,y+1),(x+round(dx/4),y+round(dy/4)),(x+2,y+2)],glint if dy<0 else mid)
    d.ellipse((cx-rx,cy-ry,cx+rx,cy+ry),shade)
    d.ellipse((cx-rx,cy-ry,cx+rx-1,cy+ry-2),mid)
    d.ellipse((cx-rx+1,cy-ry+1,cx+rx-2,cy+ry-4),light)
    d.polygon([(cx-rx+1,17),(13,18),(16,17),(19,18),(cx+rx-1,16),(cx+rx-2,20),(20,cy+ry-1),(14,cy+ry-1),(10,20)],glint)
    for x,y in [(12,11),(15,9),(18,10),(10,14)]:
        d.line((x,y,x+1,y),mid)
    d.line([(12,cy-ry+2),(15,cy-ry+1),(17,cy-ry+1)],PAPER)
    d.polygon([(12,15),(9,14+PULSE[f]),(9,17+PULSE[f]),(12,18),(14,16)],mid)
    d.line((10,16,12,16),glint)
    eye(d,20,12,action=="cheer" and f in (1,2))
    d.line((20,17,22,17),"#f384a6")
    lip=cx+rx
    d.ellipse((lip-1,14,lip+2,18),glint)
    d.point((lip+1,16),INK)
    return edged(edged(im, INK), "#5284e0")


def octopus(action, f):
    im=blank()
    d=ImageDraw.Draw(im)
    shade,mid,light,glint=IRIS
    wave=PULSE[f]
    arms=[
        [(14,15),(10,17),(7,16),(5,13+wave),(3,14+wave)],
        [(15,17),(10,20),(6,20+wave),(4,22+wave),(4,24),(6,24)],
        [(16,17),(14,22),(11,25+wave),(12,27+wave),(14,27)],
        [(17,16),(17,22),(19,24-wave),(21,24-wave),(21,22-wave)],
        [(18,16),(21,19),(25,19-wave),(27,21-wave),(26,23-wave)],
        [(19,15),(22,17),(25,16+wave),(27,13+wave),(28,14+wave)]]
    if action=="hold_boss":
        arms[0]=[(14,15),(10,16),(6,12),(5,9+wave),(7,8+wave)]
        arms[3]=[(17,16),(18,22),(23,25),(27,24-wave),(28,21),(26,21)]
        arms[4]=[(18,16),(22,18),(27,17),(29,14+wave),(28,12+wave),(26,12)]
        arms[5]=[(18,14),(22,13),(23,9),(26,6+wave),(28,7+wave),(28,9+wave)]
    for i,arm in enumerate(arms):
        d.line(arm,shade,3)
        d.line(arm,light if i%2==0 else mid,2)
        d.point((arm[-2][0],arm[-2][1]-1),glint)
        d.point(arm[-1],glint)
    d.ellipse((11,4,24,17),shade)
    d.ellipse((11,4,23,15),mid)
    d.ellipse((12,4,22,13),light)
    d.line([(13,9),(14,7),(17,5),(19,5)],glint,2)
    d.line((19,7,20,7),mid)
    d.point((22,10),mid)
    d.ellipse((11,11,19,18),light)
    eye(d,14,13,action=="cheer" and f==3)
    d.line((16,17,18,17),"#f384a6")
    if action=="cheer":
        # Four different silhouettes across a cartwheel, pivoted on the mantle.
        work=blank((44,44))
        work.alpha_composite(im,(6,6))
        turned=work.rotate((0,75,177,285)[f],Image.Resampling.NEAREST)
        turned=edged(edged(turned,INK),"#8f86e1")
        crop=turned.crop(turned.getbbox())
        im=blank()
        im.alpha_composite(crop,((32-crop.width)//2,(32-crop.height)//2))
        return im
    return edged(edged(im,INK),"#8f86e1")


ARTISTS={"shrimp":shrimp,"puffer":puffer,"octopus":octopus}
BONES={"shrimp":SHRIMP_BONES,"puffer":PUFFER_BONES,"octopus":OCTOPUS_BONES}
TINT={"shrimp":"#80ebe2","puffer":"#88d9ff","octopus":"#c6b7ff"}


def skeleton(kind, f):
    im=blank()
    stamp=indexed(BONES[kind],BONE)
    left=(32-stamp.width)//2
    top=30-stamp.height
    im.alpha_composite(stamp,(left,top))
    if f:
        # A loose appendage trembles while the load-bearing bones stay put.
        boxes={"shrimp":(17,17,31,27),"puffer":(1,14,7,25),"octopus":(2,19,14,29)}
        box=boxes[kind]
        piece=im.crop(box)
        im.paste(CLEAR,box)
        im.alpha_composite(piece,(box[0],box[1]-1))
    return edged(im, "#5a505a")


def spirit(kind, action, f):
    if action=="skeleton_idle":
        return skeleton(kind,f)
    if action=="skeleton_reveal":
        start=spirit(kind,"idle",0)
        end=skeleton(kind,0)
        if f in (0,3):
            return start if f==0 else end
        # The horizontal mirror moves up the body. Its two-pixel flash follows ink only.
        cut=(20,11)[f-1]
        out=start.copy()
        out.paste(end.crop((0,cut,32,32)),(0,cut))
        for y in (cut-1,cut):
            for x in range(32):
                if out.getpixel((x,y))[3]:
                    out.putpixel((x,y),(235,244,255,255))
        return out
    body=ARTISTS[kind](action,f)
    dy=(0,-1,0,1)[f] if action!="hold_boss" else 0
    if kind=="octopus" and action=="cheer":
        dy=(0,0,-1,0)[f]
    out=moved(body,0,dy)
    d=ImageDraw.Draw(out)
    tint=TINT[kind]
    if action=="hold_boss" and kind=="puffer":
        d.arc((1,1,30,30),-80+f*5,85+f*5,tint)
        d.arc((1,1,30,30),105+f*7,228+f*7,"#4779f3")
        spark(d,26+(f%2),4+f,1,tint)
    elif action=="hold_boss" and kind=="shrimp":
        spark(d,29,16+PULSE[f],(1,1,2,1)[f],tint)
        d.line([(4,26),(7,26),(9+f,24)],"#32a5b4")
    elif action=="cheer" and kind=="puffer":
        x,y=[(28,12),(28,9),(27,6),(25,3)][f]
        d.ellipse((x-1,y-1,x+1,y+1),outline=tint)
        d.point((29,13-f),PAPER)
    else:
        x,y=[(4,8),(5,6),(7,4),(5,5)][f]
        spark(d,x,y,1 if f==2 else 0,tint)
        d.point((27-f,26+(f%2)),tint)
    return out

HEAD_POSES = {
    # Horizontal recoil, bob, jaw rotation around the occipital joint (degrees).
    "chase_glide":[(0,0,-5),(0,-1,-4),(1,-1,-3),(1,0,-2),(0,1,-3),(-1,1,-4)],
    "roar_telegraph":[(0,0,-9),(1,-1,-2),(2,-2,5),(2,-2,10)],
    "chomp_lunge":[(2,-2,8),(-3,-1,2),(-6,1,-13),(-2,0,-10)],
    "stunned_held":[(1,0,-3),(3,-2,1),(0,1,-8),(2,0,-5)],
}
HEAD_ANCHOR=(96,32)
BODY_ANCHOR=(0,32)
SKIN=(30,64,122,118)
EDGE=(66,125,198,165)
DEEP=(22,43,88,109)
RIDGE=(56,105,158,159)
RIB=(90,151,192,184)
SHINE=(130,190,215,196)


def wisp(d,x,y,height,phase,hot=False):
    sway=(-2,-1,1,2)[phase%4]
    d.polygon([(x-3,y),(x-4,y-3),(x-2,y-6),(x-1,y-height),
               (x+1,y-height+3),(x+sway+2,y-height-3),(x+3,y-5),(x+4,y-2),(x+2,y)],
              "#676ccf" if hot else "#3779b6")
    d.polygon([(x-2,y-1),(x-1,y-5),(x+sway,y-height+1),(x+2,y-4),(x+1,y-1)],
              "#bcb6ff" if hot else "#84d9ee")
    d.point((x+sway+2,y-height-5), "#b5cbf5")


def head(action,f):
    dx,dy,angle=HEAD_POSES[action][f]
    out=blank((96,64))
    d=ImageDraw.Draw(out)
    # Neck terminates exactly on the shoulder's entrance profile (y=19..47).
    d.polygon([(63+dx,22+dy),(73+dx,14+dy),(84,16),(95,19),(95,47),(81,46),
               (67+dx,43+dy),(60+dx,38+dy)],SKIN)
    d.line([(72+dx,16+dy),(80,15),(87,17),(95,19)],EDGE)
    for x in (74,81,88):
        d.line([(x,22),(x+3,26),(x+2,34),(x-1,39),(x-4,42)],RIDGE,2)
    d.line([(73,24),(84,30),(95,32)],RIB,3)
    # The open mouth is real negative space between two independently posed bones.
    joint=(10+dx+62,10+dy+22)
    jaw=blank(out.size)
    jaw.alpha_composite(indexed(MANDIBLE,ICE),(10+dx,10+dy))
    out.alpha_composite(edged(jaw.rotate(angle,Image.Resampling.NEAREST,center=joint),INK))
    skull=blank(out.size)
    skull.alpha_composite(indexed(CRANIUM,ICE),(10+dx,10+dy))
    out.alpha_composite(edged(skull,"#254975"))
    d=ImageDraw.Draw(out)
    # Glints are attached to the orbit, never to the trailing neck.
    x,y=65+dx,24+dy
    d.line((x-1,y,x+1,y), "#d3abff" if action=="roar_telegraph" else "#8beeff")
    d.point((x,y-1),PAPER)
    if action=="roar_telegraph":
        wisp(d,58+dx,16+dy,5+f,f,True)
        wisp(d,68+dx,15+dy,4+f,(f+1)%4,True)
        if f>0:
            for k in range(f):
                px=40-7*k+dx
                d.line([(px,34+dy),(px-2,33+dy),(px-4,34+dy)],"#9f99f1")
    else:
        wisp(d,58+dx,17+dy,(4,5,6,5,4,5)[f],f)
    if action=="stunned_held":
        # Mint tethers / blue pulses / violet curls trail toward the three doubles.
        for k,color in enumerate(("#67e1db","#77acff","#b295fb")):
            y=19+k*7+dy
            d.line([(74+dx,y),(79,y-3+PULSE[f]),(83,y-2),(88+f%2,y-5)],color)
            d.point((89+f%2,y-6),PAPER)
    return out


def hit_rect(action,f):
    dx,dy,_=HEAD_POSES[action][f]
    return [15+dx,23+dy,59,12]


SEGMENTS=("shoulder","ribcage","peduncle","flukes")
WAVE=(0,-2,0,2)


def joint_y(f, end=False):
    return 32+WAVE[(f+int(end))%4]


def body(kind,f):
    out=blank((64,64))
    d=ImageDraw.Draw(out)
    start,end=joint_y(f),joint_y(f, True)
    def axis(x):
        t=x/63
        return round(start+(end-start)*t + PULSE[f]*2*math.sin(math.pi*t))
    def path(points):
        return [(x,axis(x)+y) for x,y in points]
    if kind=="flukes":
        # Paired swept flukes, narrow caudal notch in the negative space.
        sw=PULSE[f]*2
        top=[(0,-6),(8,-5),(17,-8),(28,-17),(40,-23+sw),(53,-26+sw),(62,-26+sw),
             (54,-21+sw),(47,-14),(42,-6),(38,-1),(32,1)]
        bottom=[(38,2),(43,7),(49,15),(61,23-sw),(50,23-sw),(39,20),(28,14),(16,7),(8,5),(0,6)]
        d.polygon(path(top+bottom),SKIN)
        d.line(path(top[:8]),EDGE)
        d.line(path(bottom[4:]),EDGE)
        d.polygon(path([(13,-1),(26,-10),(40,-18+sw),(53,-22+sw),(39,-14),(31,-7),(20,-1)]),RIDGE)
        d.polygon(path([(17,2),(30,6),(47,17-sw),(53,20-sw),(42,17),(27,10)]),RIDGE)
        d.line(path([(0,0),(9,0),(19,-1),(28,-3),(34,-5)]),RIB,2)
        for x in (3,9,15,21):
            d.line(path([(x,-2),(x+2,1)]),SHINE)
        return out
    profile={
        "shoulder": [(0,13,15),(14,18,19),(33,22,21),(48,22,21),(63,20,20)],
        "ribcage": [(0,20,20),(16,21,21),(38,22,20),(63,20,20)],
        "peduncle": [(0,20,20),(11,18,17),(30,13,12),(49,8,7),(63,6,6)]}[kind]
    def heights(x):
        for (a,u,v),(b,s,t) in zip(profile,profile[1:]):
            if x<=b:
                k=(x-a)/(b-a)
                return round(u+(s-u)*k),round(v+(t-v)*k)
    for x in range(64):
        top,low=heights(x)
        y=axis(x)
        d.line((x,y-top,x,y+low),SKIN)
        d.line((x,y+low-5,x,y+low-1),DEEP)
        d.point((x,y-top),EDGE)
        d.point((x,y+low),RIDGE)
    # Barrel ribs sweep backwards from the neural spines and hook under the belly.
    for n,x in enumerate((6,16,27,38,49,58)):
        u,v=heights(x)
        width=round(6*u/20)
        d.line(path([(x-3,-u+5),(x,-u+2),(x+2,-u+3),(x,-u+8)]),RIDGE,2)
        rib=[(x-2,-u+6),(x+1,-u+7),(x+width,-4),(x+width+1,1),(x+width,7),
             (x+width-2,v-7),(x+1,v-4),(x-3,v-3)]
        d.line(path(rib),DEEP,4)
        d.line(path(rib),RIB,3 if u>15 else 2)
        d.line(path(rib[1:3]),SHINE,1)
    d.line(path([(0,0),(14,-1),(31,-3),(48,-1),(63,0)]),RIDGE,4)
    for x in range(2,63,7):
        offset=-2 if 20<x<43 else 0
        d.polygon(path([(x-2,offset),(x,offset-2),(x+3,offset-2),(x+3,offset+1),(x,offset+2)]),RIB)
    if kind=="shoulder":
        s=PULSE[f]*2-1
        fin=[(15,2),(22,4),(29,13),(36,18+s),(47,25+s),(54,28+s),
             (47,29+s),(35,26+s),(26,21),(19,16),(14,9)]
        d.polygon(path(fin), (36,68,119,181))
        d.line(path(fin[5:]),EDGE)
        d.line(path([(17,5),(22,10),(29,17),(39,22+s),(48,26+s)]),RIDGE,2)
    return out


def ambient(kind,f):
    im=blank((16,16))
    d=ImageDraw.Draw(im)
    wave=PULSE[f]
    if kind=="jellyfish":
        for i,x in enumerate((4,7,10,12)):
            d.line([(x,8),(x,10),(x+wave,11+i%2),(x+wave,13+i%2),(x+wave-1,14-i%2)],IRIS[2 if i%2 else 1])
        d.ellipse((2,2+int(f==1),13,11-int(f==3)),IRIS[1])
        d.ellipse((3,2+int(f==1),12,9),IRIS[2])
        d.line([(4,6),(5,4),(7,3),(9,3)],IRIS[3])
        d.line((3,9,12,9),IRIS[3])
        d.line((8,7,8+(0,1,2,1)[f],7),PAPER)
    elif kind=="bone_crab":
        for x,side in [(4,-1),(11,1)]:
            for i in (0,2,4):
                d.line([(x,8+i//2),(x+2*side,8+i),(x+3*side,10+i-(f+i//2)%2)],BONE[3])
            x+=2*side
            y=5+(wave if side==-1 else -wave)
            d.line([(x+side,y-2),(x+side,y),(x,y+1),(x-side,y),(x-side,y-1)],BONE[4])
        d.ellipse((3,5,12,11),BONE[2])
        d.polygon([(4,8),(5,5),(8,4),(11,5),(12,7),(9,9),(6,9)],BONE[4])
        d.line((6,5,8,5),PAPER)
        d.point((6+f,7),BONE[3])
        d.line([(7,7),(8,6),(9,7)],BONE[2])
        for x in (5,10):
            d.point((x,9),INK)
    elif kind=="phosphor":
        for n,(x,y) in enumerate(((6,8),(11,4),(11,11),(3,4),(4,13))):
            phase=(n+f)%4
            x+=PULSE[phase]
            y+=PULSE[(phase+1)%4]
            spark(d,x,y,(2,1,1,0,0)[n],"#52bacc" if n%2 else "#96edd9")
    else:
        for n,(x,base,r) in enumerate(((8,2,2),(5,7,1),(10,12,1),(5,14,0))):
            y=2+(base-2-f*2)%12
            x+=PULSE[(n+f)%4]
            d.ellipse((x-r,y-r,x+r,y+r),outline="#6594ce")
            d.point((x-r,y), "#c2eafa")
    return im

NPC_ROWS=[("idle",4,6,True),("cheer",4,8,True),("hold_boss",4,9,True),
          ("skeleton_reveal",4,7,False),("skeleton_idle",2,3,True)]
HEAD_ROWS=[("chase_glide",6,8,True),("roar_telegraph",4,5,False),
           ("chomp_lunge",4,12,False),("stunned_held",4,9,True)]
BODY_ROWS=[(name,4,6,True) for name in SEGMENTS]
ECO_ROWS=[(name,4,fps,True) for name,fps in
          [("jellyfish",5),("bone_crab",7),("phosphor",6),("bubble_column",6)]]


def save_png(im,path):
    im.save(path,format="PNG",optimize=False,compress_level=9)


def spriteframes(path, data):
    parts=[]
    tracks=[]
    for name,anim in data["animations"].items():
        entries=[]
        for frame in anim["frames"]:
            key="Frame_"+str(len(parts))
            rect=", ".join(map(str,frame["rect"]))
            parts.append(f'[sub_resource type="AtlasTexture" id="{key}"]\n'
                         f'atlas = ExtResource("1")\nregion = Rect2({rect})\nfilter_clip = true')
            entries.append('{"duration": 1.0, "texture": SubResource("'+key+'")}')
        loop=str(anim["loop"]).lower()
        tracks.append('{"frames": ['+", ".join(entries)+f'], "loop": {loop}, '
                      f'"name": &"{name}", "speed": {anim["fps"]}.0'+'}')
    header=(f'[gd_resource type="SpriteFrames" load_steps={len(parts)+2} format=3]\n\n'
            f'[ext_resource type="Texture2D" path="{data["image"]}" id="1"]')
    path.write_text("\n\n".join([header,*parts,"[resource]\nanimations = [\n"+
                                  ",\n".join(tracks)+"\n]"])+"\n",encoding="utf-8")


def atlas(folder, stem, filename, cell, anchor, rows, art):
    directory=ROOT/folder
    directory.mkdir(exist_ok=True)
    w,h=cell
    cols=max(n for _,n,_,_ in rows)
    sheet=blank((w*cols,h*len(rows)))
    data=dict(image=filename,size=sheet.size,cell_size=cell,columns=cols,rows=len(rows),
              origin="top_left",units="pixels",anchor_px=anchor,animations={})
    is_head=stem=="whale_ghost_head"
    is_body=stem=="whale_ghost_body"
    if is_head:
        data.update(facing="left",contact_damage_hearts=1,body_socket_px=HEAD_ANCHOR,
                    hurtbox_space="frame_local_top_left")
    if is_body:
        data.update(facing="left",solid=False,contact_damage_hearts=0,hurtbox_rect=None,
                    chain_order=["shoulder","ribcage*","peduncle","flukes"],
                    repeatable_segment="ribcage")
    for r,(name,count,fps,loop) in enumerate(rows):
        anim=dict(row=r,fps=fps,loop=loop,frames=[])
        data["animations"][name]=anim
        for f in range(count):
            image=art(name,f)
            assert image.size==cell
            xy=(w*f,h*r)
            image.paste(CLEAR,mask=image.getchannel("A").point(lambda a: 255 if a==0 else 0))
            sheet.paste(image,xy)
            frame=dict(rect=[*xy,w,h],anchor_px=anchor)
            if is_head:
                frame["hurtbox_rect"]=hit_rect(name,f)
                if name=="roar_telegraph" and f==0:
                    frame["events"]=[dict(type="audio",file="whale_ghost_roar.wav")]
            if is_body:
                frame.update(socket_in_px=[0,joint_y(f)],
                             socket_out_px=None if name=="flukes" else [64,joint_y(f,True)])
            anim["frames"].append(frame)
    save_png(sheet,directory/filename)
    (directory/(stem+".json")).write_text(json.dumps(data,indent=2,ensure_ascii=False)+"\n",encoding="utf-8")
    if not is_body:
        spriteframes(directory/(stem+".tres"),data)


def scene():
    """A camera strip in world pixels. Shared unchanged by the native and enlarged views."""
    im=Image.new("RGBA",(600,88),"#0e182c")
    d=ImageDraw.Draw(im)
    # Layered bone arches recede into the wall. Keep the face and players in open water.
    for i,(x,span) in enumerate([(8,50),(66,43),(133,50),(232,62),(327,50),(417,47),(515,62)]):
        for shift,col in [(0,"#142237"),(3,"#19283d")]:
            d.arc((x+shift,-65-i%3*5,x+span+shift,35+i%3*6),9,164,col,2)
    for i in range(84):
        x=(11+83*i)%600
        y=(13+19*i+i*i)%76
        d.point((x,y),("#233c51","#192f42","#36505c")[i%3])
    def ledge(seed,y,amp,color):
        pts=[]
        for x in range(0,611,7):
            delta=((x//7*19+seed)**2%11)*amp//11
            pts.append((x,y+delta))
        d.polygon([(0,88)]+pts+[(600,88)],color)
        return pts
    ledge(3,68,9,"#152d40")
    rim=ledge(7,73,5,"#243c4b")
    d.line(rim,"#31505b")
    ledge(14,79,7,"#101d31")
    for x in (2,9,22,32,548,572,582,594):
        h=5+(x*11)%18
        d.polygon([(x-3,81),(x-1,76-h),(x+2,73-h),(x+1,75),(x+8,83)],"#1f3645")
        d.line([(x-1,76-h),(x+2,73-h)],"#3a5360")
    # All positions below are top-lefts in a single native pixel coordinate system.
    hx,hy=167,5
    xx,yy=hx+96,hy+32
    for i,part in enumerate(SEGMENTS):
        sy=yy-joint_y(i)
        im.alpha_composite(body(part,i),(xx,sy))
        xx+=64
        yy=sy+joint_y(i,True)
    im.alpha_composite(head("stunned_held",1),(hx,hy))
    im.alpha_composite(indexed(HERO,HERO_PALETTE).transpose(Image.Transpose.FLIP_LEFT_RIGHT),(86,45))
    im.alpha_composite(spirit("puffer","hold_boss",2),(152,23))
    im.alpha_composite(spirit("shrimp","hold_boss",2),(169,47))
    im.alpha_composite(spirit("octopus","hold_boss",2),(225,0))
    return im


def overview(refresh_lettering=False):
    bg="#070b1e"
    im=Image.new("RGB",(1920,1080),bg)
    d=ImageDraw.Draw(im)
    white="#e6edff"
    grey="#a1b2cb"
    muted="#7990af"
    rule="#2b3b55"
    aqua="#91e6dd"
    sand="#dfc8ac"
    rose="#ff979f"
    font_dir=Path("/System/Library/Fonts")
    fonts={"zh":font_dir/"Hiragino Sans GB.ttc","mono":font_dir/"Menlo.ttc",
           "serif":font_dir/"Supplemental/Baskerville.ttc"}
    # Store the approved setting as small grayscale masks so the normal build
    # needs neither macOS fonts nor a locale-specific font rasterizer.
    lettering_path=ROOT/"source"/"overview_lettering.json"
    masks={} if refresh_lettering else json.loads(lettering_path.read_text(encoding="utf-8"))
    def label(x,y,string,size=19,color=grey,face="zh",anchor="lt"):
        key=f"{face}/{size}/{anchor}/{string}"
        if refresh_lettering:
            font=ImageFont.truetype(str(fonts[face]),size)
            x0,y0,x1,y1=font.getbbox(string,anchor=anchor)
            mask=Image.new("L",(x1-x0,y1-y0))
            ImageDraw.Draw(mask).text((-x0,-y0),string,font=font,fill=255,anchor=anchor)
            masks[key]=[x0,y0,*mask.size,base64.b64encode(zlib.compress(mask.tobytes(),9)).decode("ascii")]
        dx,dy,w,h,encoded=masks[key]
        mask=Image.frombytes("L",(w,h),zlib.decompress(base64.b64decode(encoded)))
        im.paste(color,(x+dx,y+dy,x+dx+w,y+dy+h),mask)
    def ruleline(x0,y0,x1,y1,col=rule):
        d.line((x0,y0,x1,y1),col,1)
    def stamp(image,x,y,scale):
        if scale!=1:
            image=image.resize((image.width*scale,image.height*scale),Image.Resampling.NEAREST)
        im.paste(image,(x,y),image)
    label(56,27,"W H A L E   R E Q U I E M    /    M O T I O N   A T L A S",16,aqua,"mono")
    label(55,65,"鲸魂曲",62,white)
    ruleline(271,60,271,120)
    label(297,66,"灵体、遗骨与鲸魂",45,white)
    label(1864,33,"CHARACTER  /  PLATE F",20,aqua,"mono","rt")
    label(1864,79,"6 图集    /    27 组动作    /    104 帧",23,grey,"zh","rt")
    ruleline(56,151,1864,151)
    ruleline(56,151,215,151,aqua)
    label(56,181,"镜像揭示",31,white)
    label(227,192,"Spirits & remains",24,muted,"serif")
    label(888,193,"32 × 32 PX",15,muted,"mono","rt")
    label(293,243,"灵体",17,aqua)
    label(490,243,"镜线消隐",17,grey)
    label(740,243,"遗骨",17,sand)
    for i,(kind,cn,en,room) in enumerate([
            ("shrimp","手枪虾","PISTOL SHRIMP","胃囊"),
            ("puffer","河豚","PUFFERFISH","肺气道"),
            ("octopus","章鱼","OCTOPUS","心脏")]):
        top=273+i*105
        ruleline(56,top,888,top)
        label(60,top+20,cn,30,white)
        label(61,top+62,en,14,muted,"mono")
        label(206,top+29,room,16,muted)
        stamp(spirit(kind,"idle",0),271,top+3,3)
        for j in (1,2):
            stamp(spirit(kind,"skeleton_reveal",j),427+(j-1)*105,top+20,2)
        ruleline(391,top+53,408,top+53)
        ruleline(647,top+53,664,top+53)
        stamp(skeleton(kind,0),711,top-1,3)
    ruleline(923,180,923,578)
    label(961,181,"鲸魂头部判伤",31,white)
    label(1194,192,"Contact anatomy",24,muted,"serif")
    label(1864,193,"96 × 64 PX",15,muted,"mono","rt")
    # Damage schematic uses the precise local rect of the frame that is drawn.
    ox,oy,s=961,239,3
    stamp(body("shoulder",0),ox+96*s,oy,s)
    stamp(head("chase_glide",0),ox,oy,s)
    bx,by,bw,bh=hit_rect("chase_glide",0)
    rect=(ox+bx*s,oy+by*s,ox+(bx+bw)*s-1,oy+(by+bh)*s-1)
    d.rectangle(rect,outline=rose,width=2)
    d.line([(rect[0],rect[3]),(rect[0],406),(969,406)],rose)
    label(970,417,"头部接触  -1 心",21,rose)
    d.line([(1350,345),(1380,406),(1473,406)],aqua)
    label(1304,417,"躯干可穿透",21,aqua)
    ruleline(1496,247,1496,442)
    label(1524,251,"判伤框  /  hurtbox_rect",20,white)
    label(1524,294,"x 15    y 23",21,rose,"mono")
    label(1524,326,"w 59    h 12",21,rose,"mono")
    label(1524,382,"追逐滑行 · 第 1 帧",18,grey)
    label(1524,414,"坐标原点在帧格左上角",17,muted)
    ruleline(961,460,1864,460)
    native=scene()
    stamp(native,961,484,1)
    label(1584,489,"原生像素   1 : 1",22,white)
    label(1584,533,"小河马 ＝ 1 格",17,grey)
    ruleline(56,607,1864,607)
    label(56,635,"三灵断后",31,white)
    label(227,646,"The last passage",24,muted,"serif")
    label(1864,645,"同一场景  /  全员等比放大 3×",19,grey,"zh","rt")
    stamp(native,60,690,3)
    ruleline(56,979,1864,979)
    label(56,1003,"深海微生态",26,white)
    label(58,1040,"16 × 16 PX",14,muted,"mono")
    for i,(name,cn,en) in enumerate([
            ("jellyfish","微光水母","JELLYFISH"),("bone_crab","骨壳小蟹","BONE CRAB"),
            ("phosphor","幽魂磷火","PHOSPHOR"),("bubble_column","沉船气泡","BUBBLE COLUMN")]):
        x=371+i*373
        stamp(ambient(name,0),x,996,3)
        label(x+69,999,cn,21,grey)
        label(x+69,1034,en,14,muted,"mono")
    if refresh_lettering:
        lettering_path.parent.mkdir(exist_ok=True)
        lettering_path.write_text(json.dumps(masks,ensure_ascii=False,sort_keys=True,indent=1)+"\n",encoding="utf-8")
    save_png(im,ROOT/OVERVIEW)


def build(refresh_lettering=False):
    for kind in ARTISTS:
        stem=kind+"_spirit"
        atlas(SPIRITS,stem,stem+"_sheet.png",(32,32),(16,31),NPC_ROWS,
              lambda action,f:spirit(kind,action,f))
    atlas(BOSS,"whale_ghost_head","whale_ghost_head_sheet.png",(96,64),HEAD_ANCHOR,HEAD_ROWS,head)
    atlas(BOSS,"whale_ghost_body","whale_ghost_body_segments.png",(64,64),BODY_ANCHOR,BODY_ROWS,body)
    atlas(AMBIENT,"ambient_creatures","ambient_creatures_sheet.png",(16,16),(8,8),ECO_ROWS,ambient)
    wav=ROOT/BOSS/"whale_ghost_roar.wav"
    if not wav.exists() or hashlib.sha256(wav.read_bytes()).hexdigest()!=ROAR_HASH:
        source=ROOT.parent/"音频与原声带包"/"sfx"/wav.name
        if not source.exists() or hashlib.sha256(source.read_bytes()).hexdigest()!=ROAR_HASH:
            raise ValueError("需要项目原声 whale_ghost_roar.wav，详见 README.md")
        copyfile(source,wav)
    overview(refresh_lettering)
    print("Built 6 atlases, 104 frames, 5 SpriteFrames, roar cue and overview.")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh-lettering",action="store_true",help="Retypeset the overview on the original macOS fonts")
    build(parser.parse_args().refresh_lettering)
