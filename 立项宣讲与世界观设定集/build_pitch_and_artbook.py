#!/usr/bin/env python3
"""Build two review copies from the project's original artwork and offline campaign."""
import argparse
import io
import re
import tempfile
from pathlib import Path

from PIL import Image
from pypdf import PdfReader, PdfWriter
from pypdf.generic import (ArrayObject, DictionaryObject, FloatObject, NameObject,
                           TextStringObject)
from reportlab import rl_config
from reportlab.lib.colors import HexColor
from reportlab.lib.utils import ImageReader
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas
import reportlab

import offline_demo

OUT = Path(__file__).resolve().parent
ROOT = OUT.parent
EN = "01_WhaleRequiem_PitchDeck_EN_16x9.pdf"
ZH = "02_鲸魂曲_立项路演与美术设定画册_ZH_16x9.pdf"
SITE = ROOT / "官网与宣发展示页"
SHOTS = "Steam商店实机截图包"
W, H = 960, 540
NAVY, BONE, MINT, GOLD = "#070b1e", "#f3eddf", "#84ded7", "#e9c488"
DIM, RULE, PANEL = "#c1cbd9", "#34435a", "#111b31"
rl_config.useA85 = 0


def source(pattern):
    matches = sorted(ROOT.glob(pattern))
    if len(matches) != 1:
        raise ValueError(f"Expected one match for {pattern}: {matches}")
    return matches[0]


def board(n):
    return source(f"美术参考资产包/{n:02}_*")


def meeting(n):
    return source(f"会议可视化图/{n}_*")


def overview(folder):
    return source(f"{folder}/00_*.png")


SPR = "美术精灵动画帧包"
NPC = "NPC与Boss精灵动画帧包"
TILES = "场景瓦片与视差背景包"
VFX = "特效粒子与UI像素资产包"
AUDIT = "手柄无障碍与成就套件/colorblind_audit"
TRAILER = "宣传片与实机GIF素材包"
CAP = "叙事壁画与宣发资产包/store_capsules/"
MURALS = sorted(ROOT.glob("叙事壁画与宣发资产包/murals/mural_*.png"))
ROMANS = ["I", "II", "III", "IV", "V", "VI"]
TINTS = ["#8acbdb", "#dac089", "#a1d3bc", "#e9a59f", "#c3b0ee", "#edc98e"]
ROOMS = ["01–04", "05–10", "11–16", "17–21", "22–26", "27–30"]


def register_fonts():
    vera = Path(reportlab.__file__).parent / "fonts"
    georgia = Path("/System/Library/Fonts/Supplemental/Georgia.ttf")
    for name, file in [("Text", vera / "Vera.ttf"), ("Bold", vera / "VeraBd.ttf"),
                       ("Display", georgia if georgia.is_file() else vera / "Vera.ttf"),
                       ("Wen", ROOT / "Godot4_鲸魂曲原型工程/assets/fonts/LXGWWenKaiLite-Medium.ttf")]:
        pdfmetrics.registerFont(TTFont(name, str(file)))


def illustration(path, box=None):
    """Optional editorial detail crop in 800 × 450 reference-board coordinates."""
    with Image.open(path) as im:
        image = im.convert("RGB")
    if box:
        a, b = image.size
        image = image.crop(tuple(round(v * (a / 800 if i % 2 == 0 else b / 450))
                                 for i, v in enumerate(box)))
    return image


def thumbnail_asset(page, image, x, y, w, h, fill=False):
    iw, ih = image.size
    if fill:
        scale = max(w / iw, h / ih)
        bw, bh = w / scale, h / scale
        image = image.crop(((iw-bw)/2, (ih-bh)/2, (iw+bw)/2, (ih+bh)/2))
        dw, dh = w, h
    else:
        scale = min(w/iw, h/ih)
        dw, dh = iw*scale, ih*scale
    # Keep native mural dimensions. Other illustrations never need more than 2x.
    if image.width > max(1280, dw*2.0):
        image.thumbnail((round(max(1280, dw*2)), round(max(720, dh*2))), Image.Resampling.LANCZOS)
    data = io.BytesIO()
    image.save(data, format="JPEG", quality=87, subsampling=0, optimize=True)
    data.seek(0)
    page.c.drawImage(ImageReader(data), x+(w-dw)/2, H-y-(h+dh)/2, dw, dh)


class Page:
    def __init__(self, canvas, zh):
        self.c, self.zh = canvas, zh
        self.n = 0
        self.body = "Wen" if zh else "Text"
        self.display = "Wen" if zh else "Display"

    def box(self, x, y, w, h, color):
        self.c.setFillColor(HexColor(color))
        self.c.rect(x, H-y-h, w, h, fill=1, stroke=0)

    def line(self, x1, y1, x2, y2, color=RULE, width=.8):
        self.c.setStrokeColor(HexColor(color))
        self.c.setLineWidth(width)
        self.c.line(x1, H-y1, x2, H-y2)

    def text(self, x, y, s, size, font=None, color=BONE, limit=None):
        font = font or self.body
        face = pdfmetrics.getFont(font).face
        missing = [c for c in s if not face.charToGlyph.get(ord(c))]
        if missing:
            raise ValueError(f"Missing glyph in {font}: {missing!r}")
        length = pdfmetrics.stringWidth(s, font, size)
        if x < 0 or x+length > W+.2 or (limit is not None and length > limit+.2):
            raise ValueError(f"p{self.n} width {length:.1f} at {x}: {s}")
        if y < 0 or y+size > H:
            raise ValueError(f"p{self.n} vertical overflow: {s}")
        self.c.setFont(font, size)
        self.c.setFillColor(HexColor(color))
        self.c.drawString(x, H-y-size*.80, s)

    def para(self, x, y, width, value, size=15, lead=21, color=DIM, bottom=None, font=None):
        font = font or self.body
        # Keep Latin words, numeric units and closing Chinese punctuation together.
        for raw in value.split("\n"):
            tokens = (re.findall(r"[A-Za-z0-9_×.%/+-]+| +|.", raw) if self.zh
                      else re.findall(r"\S+| +", raw))
            lines, line = [], ""
            for token in tokens:
                trial = (line+token).lstrip()
                if line and pdfmetrics.stringWidth(trial, font, size) > width and token not in "。！？，、；）：」”》":
                    lines.append(line.rstrip())
                    line = token.lstrip()
                else:
                    line = trial
            if line.strip():
                lines.append(line.rstrip())
            for s in lines:
                if bottom and y+size > bottom:
                    raise ValueError(f"p{self.n} text passes {bottom}: {s} at {y}")
                self.text(x, y, s, size, font, color, width+size)
                y += lead
        return y

    def art(self, path, x, y, w, h, box=None, fill=False):
        thumbnail_asset(self, illustration(path, box), x, y, w, h, fill)

    def start(self, title, section, accent=MINT):
        self.n += 1
        self.c.bookmarkPage(f"p{self.n}")
        self.c.addOutlineEntry(title, f"p{self.n}")
        self.box(0, 0, W, H, NAVY)
        self.text(35, 21, section, 10, "Bold", accent)
        self.text(885, 20, f"{self.n:02} / 12", 10, "Text", DIM)
        self.line(35, 42, 925, 42)
        self.text(35, 57, title, 35, self.display, BONE, 890)

    def note(self, x, y, header, copy, width, bottom, size=15):
        self.text(x, y, header, 18, self.display, BONE, width)
        self.para(x, y+30, width, copy, size, size+5, DIM, bottom)

    def label(self, x, y, s, color=MINT):
        self.text(x, y, s, 10, "Bold", color)

    def end(self):
        self.c.showPage()


def cover(p):
    p.n = 1
    name = "鲸魂曲" if p.zh else "WHALE REQUIEM"
    p.c.bookmarkPage("p1")
    p.c.addOutlineEntry(name, "p1")
    poster = illustration(board(6))
    # Replace the baked left-hand logotype with selectable typography.
    mask = Image.new("L",(poster.width,1))
    mask.putdata([round(255*max(0,min(1,(.49-x/poster.width)/.13))) for x in range(poster.width)])
    poster.paste(Image.new("RGB",poster.size,NAVY),(0,0),mask.resize(poster.size))
    thumbnail_asset(p, poster, 0, 0, W, H)
    p.text(38, 35, "WHALE REQUIEM    /    ART & WORLD" if p.zh else "INDEPENDENT GAME    /    PUBLISHER & JURY EDITION", 10, "Bold", MINT)
    if p.zh:
        p.text(32, 176, "鲸魂曲", 90, "Wen")
        p.text(39, 283, "立项路演与世界观美术设定集", 22, "Wen")
        p.text(40, 328, "小河马抬起头，鲸腹里的眼睛也望向它。", 15, "Wen", GOLD)
    else:
        p.text(32, 139, "WHALE", 65, "Display")
        p.text(32, 203, "REQUIEM", 65, "Display")
        p.text(37, 304, "Cute hippo. Haunted whale. No words.", 17, "Text", GOLD)
    p.box(0, 490, W, 50, NAVY)
    if p.zh:
        p.text(36, 507, "单人横版像素解谜冒险", 16)
        p.text(650, 509, "六幕壁画全收录 · 内含剧情揭示", 13, "Wen", DIM)
    else:
        p.text(36, 508, "2D Pixel Metroidvania", 15, "Bold")
        p.text(552, 510, "TARGET PLATFORMS    Steam / Itch.io / Steam Deck", 12, "Text", DIM)
    p.end()


def hook(p):
    p.start("红领巾走进鲸腹" if p.zh else "The way home is through the whale", "CONCEPT   /   WORLD & PREMISE" if p.zh else "CONCEPT   /   WORDLESS EXPLORATION")
    p.art(meeting(17), 35, 116, 572, 319)
    p.label(35, 449, "FIRST ROOM   /   CONCEPT ART")
    x = 632
    if p.zh:
        p.note(x,119,"一口吞下的世界","小河马从齿缝里看见最后一线天光。它转过身，借三位伙伴的本领，在一头鲸的身体里找回家的路。",286,239)
        p.note(x,252,"让玩家自己发现那只眼","浅蓝宽吻、粉腮和红领巾先吸引目光。暖骨台托住幼小的身影，再往深处看，肉壁上的巨眼正跟着它转。",286,376)
        p.note(x,388,"谁会想走下去","面向喜欢《Animal Well》式探索、《Celeste》精密跳跃与《Hollow Knight》遗迹叙事的玩家。",286,510,14)
    else:
        p.note(x,119,"Last light","A little hippo watches daylight disappear between two teeth. To reach the sea, it must borrow three animals’ gifts and travel deeper inside.",287,252)
        p.note(x,267,"Something is watching","A red scarf catches the eye first. Then the enormous pupil in the far wall turns to follow it.",287,375)
        p.note(x,389,"No dialogue","A hard crack gives away a bone ledge. A dull thud tells you the shot sank into flesh. The room teaches the next jump by ear.",287,525,14)
    p.end()


def forms(p):
    p.start("四个轮廓，三份借来的本领" if p.zh else "Three borrowed ways to move", "CHARACTER DESIGN   /   COMPANION MECHANICS")
    details = [(24,84,139,209),(66,273,302,417),(508,77,690,226),(515,283,656,406)]
    names = ["小河马本体","手枪虾 · 反冲","河豚 · 起浮","章鱼冠 · 吸拔"] if p.zh else ["Little hippo","Pistol shrimp","Pufferfish","Octopus crown"]
    texts = (["约 1×1 格，可钻窄缝、推骨箱。红领巾和月牙眼在四态中都能认出来。","能量螯八向开火。硬面命中顿两帧，把身体推向反方向。","鼓起至 1.5×1.5 格，免胃酸，碰骨刺扣半心。深水起浮能冲出水面。","触腕扣住粗糙顶棚，河马翻身倒挂。先吸牢重物，再借虾的反冲把它拔出。"] if p.zh else
             ["One tile tall. Walk, jump and push a bone crate into place.","Aim the energy claw in eight directions. A hard hit holds for two frames, then kicks the hippo back.","Inflate to 1.5 × 1.5 tiles. Acid deals no damage, spikes cost half a heart, and a deep rise breaches the surface.","Grip a rough ceiling to hang upside down. Latch onto a heavy object and fire the claw to wrench it free."])
    for i in range(4):
        x = 35+i*227
        p.box(x,116,210,139,"#070b1c")
        p.art(meeting(21), x+4,120,202,131,details[i])
        p.line(x,272,x+210,272)
        p.text(x,286,names[i],21,p.display,BONE,215)
        p.para(x,321,209,texts[i],14,19,DIM,428)
    p.box(0,441,W,99,PANEL)
    p.art(overview(SPR),35,453,228,66,(531,93,726,149))
    if p.zh:
        p.text(281,457,"组合闭环",17)
        p.para(281,484,631,"读墙，试一次，再换搭档。河豚慢落时可叠虾横移；收身后换章鱼，吸住锚再开火。",14.5,21,DIM,531)
    else:
        p.label(282,455,"THE ROOM LOOP")
        p.para(282,478,632,"Read a surface, try a gift, then combine it with the claw. Fire while inflated to cross a gap. Deflate to grip the next anchor.",15.5,21,BONE,535)
    p.end()


def matrix(p):
    p.start("一面墙，同时回答两个问题" if p.zh else "Every wall answers two questions", "SYSTEM DESIGN   /   ORTHOGONAL MATERIAL MATRIX")
    xcols = [156,357]
    rowlabels = ["硬质","软质"] if p.zh else ["Hard","Soft"]
    cols = ["粗糙 · 可吸","光滑 · 滑脱"] if p.zh else ["Rough / grips","Slick / slips"]
    names = ["硬骨","光滑硬壁","软肉","黏液软壁"] if p.zh else ["Pitted bone","Polished bone","Rough flesh","Mucus wall"]
    samples = [142,346,244,448]
    for i,x in enumerate(xcols):
        p.text(x,131,cols[i],16,p.display)
    for r in range(2):
        y = 177+r*116
        p.text(35,y+29,rowlabels[r],19,p.display)
        p.text(35,y+59,(["强反冲","吸收虾光"] if p.zh else ["Recoil","Absorbs shot"])[r],12,p.body,MINT)
        for col,x in enumerate(xcols):
            i=2*r+col
            p.art(overview(AUDIT),x,y,62,62,(samples[i],76,samples[i]+57,133))
            p.text(x,y+74,names[i],15,p.body)
        p.line(35,y+101,537,y+101)
    p.line(559,124,559,472)
    p.label(583,133,"K17   /   R20, R25, R30",GOLD)
    p.text(583,161,"重锚为何只晃不动？" if p.zh else "The anchor that only rattles",22,p.display)
    s=("章鱼独拉，重锚只晃一下。先用吸盘咬紧锚环，再开虾螯，反冲沿触腕传到锚身，闸门才开。归途旧机关再次出现，玩家已经知道怎么做。" if p.zh else "Tug with the octopus alone and the anchor rattles. Hold the ring fast, then fire. Recoil travels through the grip and wrenches the gate open. The same pull frees the final anchor on the way home.")
    p.para(583,201,328,s,15,22,DIM,365)
    p.art(overview(TILES),591,365,199,72,(399,385,468,413))
    p.label(585,447,"ANCHOR   /   LOCKED & RELEASED")
    p.para(35,445,500,("纹样复核覆盖红盲、绿盲、蓝盲与灰度。色相消失后，凹点、斜纹与沟槽仍能提示材质。" if p.zh else "The art audit tests all four materials in three color-vision simulations and grayscale. Optional patterns reinforce the surface cues."),13,18,DIM,525)
    p.end()


def arc(p):
    p.start("Six acts inside one body", "WORLD DESIGN   /   SPOILER-SAFE ROUTE")
    p.para(36,112,882,"The first 26 rooms lead into the brain. Four return encounters send the hippo back through familiar organs.",16,22,DIM,161)
    crops = [(20,94,265,207),(278,94,522,207),(536,94,781,207),(20,270,265,383),(278,270,522,383),(536,270,781,383)]
    names = ["Mouth","Stomach","Airways","Heart","Mirror brain","Whale chase"]
    moods = ["Curiosity","First trust","Unease","Resolve","Doubt","Release"]
    for i in range(6):
        x=35+i*149
        p.art(board(4),x,176,143,68,crops[i])
        p.label(x,256,"ACT "+ROMANS[i],TINTS[i])
        p.text(x,276,names[i],18,"Display")
        p.text(x,302,"R"+ROOMS[i],12,"Text",DIM)
    p.label(35,336,"DESIGNED TENSION   /   LOW TO HIGH")
    tension=[[1,2],[2,3,2],[2,3],[3,4],[2,5],[5,3,1]]
    points=[]
    for i,levels in enumerate(tension):
        for j,v in enumerate(levels):
            points.append((36+i*149+j*138/(len(levels)-1),408-12*v))
    for a,b in zip(points,points[1:]):
        p.line(*a,*b,GOLD,2.2)
    for i,m in enumerate(moods):
        p.text(35+149*i,416,m,14,"Text",BONE)
    p.line(35,455,925,455)
    p.para(35,469,524,"A separate 51-room web campaign has a recorded zero-death input replay.",13.5,18,DIM,518)
    p.text(610,469,"Jury reveal  /  p. 6",13,"Bold",GOLD)
    p.text(610,492,"Continue spoiler-free  /  p. 7",13,"Bold",MINT)
    for y,target in [(469,"p6"),(492,"p7")]:
        p.c.linkRect("",target,(610,H-y-18,914,H-y+1),relative=0,thickness=0)
    p.end()


def twist(p):
    p.start("What the water remembers", "JURY ONLY   /   ACT V & ENDING SPOILERS", GOLD)
    p.art(meeting(22),35,119,466,246,(0,29,800,450))
    for i, cy in enumerate([134,180,224]):
        for j, cx in enumerate([133,316]):
            p.art(overview(NPC),35+i*88+j*38,401,37,41,(cx-20,cy-19,cx+20,cy+19))
    p.art(overview(NPC),303,388,198,70,(405,103,605,166))
    p.label(35,469,"SPIRIT / REMAINS PAIRS")
    p.label(304,469,"GHOST HEAD")
    for y,num,title,body,last in [
        (123,"01","Trust the reflection","Every visible platform is solid. An extra arch in the reflection marks a real, invisible foothold. Stepping onto it teaches the player to trust the water.",257),
        (266,"02","Look down again","The three spirits hover above the pool. Below each hangs a dry skeleton with the same claw, spines or arms. An ancient god’s dream is keeping the dead whale in motion.",394),
        (408,"03","Run through the ribs","The ghost gives chase. Its torso lets the hippo pass. Only the luminous head deals one heart of damage. The spirits hold it back long enough for a final pull.",532)]:
        p.label(527,y+4,num,GOLD)
        p.text(560,y,title,21,"Display")
        p.para(560,y+32,359,body,14,19,DIM,last)
    p.end()


def craftsmanship(p):
    p.start("How a room sounds underfoot", "CRAFT   /   PIXEL ART & ORIGINAL SOUND")
    for i, (left, right) in enumerate([(20,153),(164,297),(307,440)]):
        for row, top in enumerate([81,180]):
            p.art(overview(TILES),35+i*155,119+row*108,149,93,(left,top,right,top+74))
    p.label(35,349,"SIX REGIONAL PARALLAX STUDIES")
    p.art(overview(VFX),35,381,462,107,(557,66,771,116))
    p.label(35,496,"HARD IMPACT AND SOFT ABSORPTION   /   EFFECT FRAMES")
    p.note(525,120,"320 × 180 pixels","At integer scale, a thin rim of light keeps a bone ledge legible. Foreground tiles carry collision. The ribs and watching eye sit farther back.",395,241)
    p.note(525,250,"Six loops inside the whale","The game loops run at -18 LUFS-I. Bone cracks on impact, while flesh absorbs the shot with a thud. The sound bank holds 32 effects.",395,375)
    p.note(525,391,"Seven tracks on the record","The digital album runs 12:06, mastered to -14.0 LUFS-I. Track 7, Morning Shore Epilogue, brings the opening melody back to the coast.",395,530)
    p.end()


def production(p):
    p.start("Six acts, thirty rooms and a tuning lab", "PRODUCTION   /   HOST GODOT 4.4.1 HEADLESS ACCEPTANCE")
    datasets = [
        ("06", "Gold Edition demo", "One room per act. Act Select equips the gifts for each encounter.",
         ["GODOT_SIX_ACT_PASS", "GODOT_GOLD_EDITION_PASS"]),
        ("30", "Connected graybox", "The full map links six acts through 57 directed exits, from the mouth to the return route.",
         ["GODOT_30_ROOMS_PASS"]),
        ("04", "Tuning ranges", "Live sliders let the team measure recoil, test surface grip, tune buoyancy and rehearse the chase.",
         ["GODOT_TUNING_LAB_PASS"]),
    ]
    for i, (num, title, copy, marks) in enumerate(datasets):
        x = 35 + i*301
        p.text(x,115,num,53,"Display",[MINT,GOLD,BONE][i])
        p.text(x,184,title,21,"Display")
        p.para(x,224,270,copy,15,21,DIM,320)
        for j, mark in enumerate(marks):
            p.label(x,328+j*17,mark)
        p.line(x,372,x+272,372)
    p.para(35,386,890,"In the separate 51-room web campaign, a recorded replay restored all 21 relics in 22,629 physics frames with zero deaths.",14,20,DIM,436)
    for i, variant in enumerate(("with_hud", "clean_no_hud")):
        p.art(source(f"{SHOTS}/{variant}/05_*.png"),35+148*i,443,142,80)
    p.label(347,448,"STEAM STORE   /   10 SCENES IN TWO EDITIONS")
    p.para(347,474,564,"Each 1080p scene pairs an English HUD with a clean frame. Both are rendered offline from Godot room data and original sprite sheets.",14,20,DIM,530)
    p.end()


def market(p):
    p.start("Who will follow the red scarf?", "AUDIENCE   /   COMPARABLE TITLES")
    p.para(35,116,890,"For players who stop to study an empty ledge, repeat a jump for the feel of it, or return to a shrine because something about it has changed.",17,23,BONE,174)
    refs=[("Animal Well","Wordless discovery","A ripple can tell the player where to stand. Looking closely is a way to progress."),
          ("Celeste","Precision platforming","Eight-way aim and two frames of hitstop give a recoil jump a rhythm players can rehearse."),
          ("Hollow Knight","Emotional discovery","A familiar shrine means something different once the player learns who left it behind.")]
    for i,(title,trait,copy) in enumerate(refs):
        x=35+301*i
        p.line(x,213,x+273,213,[MINT,GOLD,"#b1a6df"][i],2.5)
        p.text(x,231,title,27,"Display")
        p.text(x,282,trait,15,"Bold")
        p.para(x,316,273,copy,14,21,DIM,425)
    p.box(0,438,W,102,PANEL)
    p.label(35,458,"PROPOSED RELEASE ROUTE",GOLD)
    p.para(272,455,640,"Steam Next Fest would bring first-time players to the public demo. For IGF, the team plans a juror build with Act Select and a separate guide to the mirror sequence.",15,21,BONE,530)
    p.end()


def roadmap(p):
    p.start("From the first room to overseas review", "PRODUCTION PLAN   /   INTERNAL TARGETS")
    p.para(35,112,885,"Kickoff on 2 December 2026. The four production stages below lead to a January submission target.",16,22,DIM,161)
    stages=[("11 DEC","Vertical Slice","Review the eight-room route and the first finished shrine. Watch a new player solve the paired plates."),
            ("04–12 JAN","30-Room Alpha","Join the outbound and return routes. Check each exit, checkpoint and anchor across all six acts."),
            ("BY 14 JAN","Blind Playtest","Observe the first unaided crossing. Record the room and input where players stall, then revise the cues."),
            ("22 JAN","Demo Lock","Freeze the candidate. Test a clean install, old saves and the last pull before the coast.")]
    for i,(date,title,copy) in enumerate(stages):
        x=35+225*i
        p.text(x,201,date,17,"Bold",GOLD)
        p.line(x,246,x+218,246,RULE,1.5)
        p.box(x,242,8,8,MINT)
        p.text(x,270,title,22,"Display")
        p.para(x,317,207,copy,14,21,DIM,437)
    p.box(0,451,W,89,PANEL)
    p.label(35,475,"29 JAN 2027")
    p.text(170,468,"Overseas release submission",23,"Display")
    p.para(509,469,410,"Send the English-first demo to selected partners and festivals. The public launch date is still open.",13.5,18,DIM,527)
    p.end()


def readiness(p):
    p.start("Make the same cues readable to more players", "GLOBAL READINESS   /   LOCALIZATION & ACCESS")
    p.art(overview(AUDIT),35,126,476,268)
    p.label(35,411,"MATERIAL AUDIT   /   ORIGINAL ART, BEFORE PATTERN OVERLAY")
    p.para(35,442,470,"In the green-blind simulation, rough flesh and mucus measure just 1.104:1 in mean luminance. Dots and zigzags give them distinct shapes.",14,20,DIM,527)
    p.note(540,119,"Eight language packs","EN, ZH-CN, JA, KO, ES, FR, DE and PT-BR. All eight are selectable in the Gold Edition demo. All 672 estimated text widths fit the UI budgets.",379,258,14)
    p.note(540,256,"Steam Deck input profile","The demo accepts gamepad input. Left stick moves, right stick aims. The kit also supports single-stick play. Its headless suite passed 199/199 checks (WR_A11Y_PASS).",379,397,14)
    p.note(540,405,"Assists and timed runs","Colorblind shader patterns, speed assists and sound captions work in the demo alongside 16 achievements and a six-act speedrun timer.",379,532,14)
    p.end()


def close_en(p):
    p.start("Play the 51-room campaign", "TEAM   /   REVIEW ACCESS")
    p.art(source(CAP+"steam_header*.png"),35,119,396,185)
    p.label(35,315,"STEAM HEADER CAPSULE   /   STORE ART")
    p.text(35,350,"Four people behind the whale",21,"Display")
    p.para(35,388,397,"Design & levels     /     Godot programming\nPixel art                /     Audio & effects",14,24,DIM,457)
    p.para(35,458,396,"We seek a publishing partner to recruit playtesters and bring the English-first demo to international festivals.",14,20,BONE,531)
    p.note(461,121,"Play offline","Save the paperclip attachment or use the PDF’s Attachments panel. Extract the ZIP. Open play.html to start the 51-room browser campaign.",452,243)
    p.note(461,254,"Review the Gold Edition","For a guided Godot session, reply with your platform and time zone. Act Select lets you go straight to any of the six encounters.",452,379)
    p.line(461,395,924,395)
    p.label(461,414,"CONTACT   /   REPLY TO THE SENDER",GOLD)
    p.para(461,447,445,"“We’d like to review Whale Requiem. Could you send the six-act build for [OS] and arrange a call in [time zone]?”",15,23,BONE,530)
    p.end()


PLATES = [
    ("齿隙尚有天光","口腔","被吞下的和谐","海面上，灯塔的光束扫过鱼群。沿着水纹往左读，最小的生灵已经游到了两排牙齿之间。","先让玩家看见出口，再让牙齿合拢。齿隙的一线暖光，是归途还能认出的第一个地标。","主角母版 · 宽吻、月牙眼与红领巾"),
    ("虾壳留在了骨台上","胃囊","碎闸的金色波纹","金色圆弧从虾螯向石闸扩开。循着碎屑回望，骨台上的虾壳仍一动不动。","玩家在白龛学会反冲。开火后听见硬骨的脆响，两帧停顿给眼睛留出时间，看清自己为何飞向反面。","祭坛设定 · 白龛与苏醒后的神像"),
    ("一道水线，两种命运","肺气道","托起同伴的河豚","河豚托起小小的同行者。水纹一直伸向上方的亮处，右下方的干涸气室里，只剩一副带刺的空壳。","深槽比浅槽留给河豚更长的上浮距离。玩家先沉底再鼓起，破水的高度把这条规律演给人看。","场景细节 · 肋环与引导视线的气流"),
    ("触腕扣住最后一环","心室","锈锚上的八腕","触腕绕紧巨锚，让小鱼从链条旁脱身。画面左下的骨台保留了垂落的八腕，读者可以回头找到它。","心搏让平台时开时合。玩家倒挂等过一拍，再用章鱼固定重物、借虾螯拔锚。救援的姿势成了手上的动作。","机关细节 · 吸牢与借力"),
    ("水面下的三位伙伴","大脑镜像","上下对位的三灵三骸","虾螯、圆刺、八腕在同一垂线上各出现两次。水上是三只可爱的灵体，水下是三具干枯骸骨。最底下，一只鲸眼睁开了。","现实可见皆为真。镜中多出的桥拱，标出隐形却承重的支点。三骸之下，古神借梦操纵死鲸；玩家亲手击碎投梦核心。","灵体与遗骸 · 虾、河豚、章鱼"),
    ("穿过鲸骨，回到海面","鲸魂归途","破齿时的日出","三灵牵住鲸魂。红领巾划过断齿，向日出的方向飞去。最后的静镜回到鲸腹，三具骸骨仍留在原地。","破坏投梦核心后，旧器官成为回程。鲸魂躯干可穿，只有发亮的头部碰撞扣一心。玩家拉开终锚，向牙齿开出最后一枪。","追逐设定 · 头部判伤，肋骨可穿"),
]


def gallery(p, i):
    title, organ, caption, reading, mechanic, detail = PLATES[i]
    tint = TINTS[i]
    p.start(title,f"MURAL GALLERY   /   PLATE {ROMANS[i]} OF VI",tint)
    # Original 16:9 stone frame and all four edges remain in the gallery.
    p.art(MURALS[i],35,121,644,362.25)
    p.line(35,498,679,498)
    p.text(35,509,organ+"  /  "+caption,14,p.body,BONE)
    p.text(528,509,"R"+ROOMS[i]+"   /   30 ROOMS",10,"Text",DIM)
    x=701
    p.text(x,126,"石刻里的故事",16,p.body,tint)
    p.para(x,158,221,reading,15,22,BONE,271)
    p.text(x,281,"玩家走到这里",16,p.body,tint)
    p.para(x,312,221,mechanic,14.5,21,DIM,423)
    if i==0:
        p.art(meeting(15),x,414,222,83,(195,138,624,337))
    elif i==1:
        for j, (left,right) in enumerate([(102,304),(493,697)]):
            p.art(board(3),x+105*j,420,103,75,(left,111,right,286))
    elif i==2:
        p.art(board(4),x,429,222,66,(537,108,779,182),True)
    elif i==3:
        p.art(meeting(21),x,426,222,69,(414,282,785,411))
    elif i==4:
        # Preserve the registration of all three live/dead pairs from the model sheet.
        for j,(left,right) in enumerate([(48,224),(319,479),(570,751)]):
            p.art(board(2),x+j*74,417,73,36,(left,120,right,233))
            p.art(board(2),x+j*74,458,73,39,(left,277,right,409))
    else:
        p.art(board(5),x,419,222,78,(59,80,715,239))
    p.text(x,510,detail,11.3,p.body,DIM,225)
    p.end()


def production_zh(p):
    p.start("从齿隙到海岸：金版制作进度","PRODUCTION   /   GOLD EDITION")
    for i, variant in enumerate(("with_hud", "clean_no_hud")):
        p.art(source(f"{SHOTS}/{variant}/05_*.png"),35+220*i,119,214,120)
    p.text(35,251,"英文 HUD",12,p.body,MINT)
    p.text(255,251,"洁净版",12,p.body,MINT)
    p.note(35,288,"Steam 商店十景","10 景各交付两张 1080p 图。画面按 Godot 房间数据与原始图集离线渲染，河豚跃出水面的同一瞬间可对照查看。",430,396,14)
    p.note(35,410,"七曲数字原声带","专辑全长 12 分 06 秒，母带 −14.0 LUFS-I。第七曲《海岸破晓尾声》在岸边重奏开场旋律。",430,527,14)
    p.line(480,119,480,519)
    p.label(503,119,"GODOT 4.4.1   /   HEADLESS")
    p.note(503,145,"六幕金版演示","主机无头验收通过六幕通关与金版功能：八语、手柄、色盲着色器、辅助模式、16 项成就与分幕速通计时。",415,256,14)
    p.note(503,265,"30 房灰盒与手感调参","30 房、57 条有向出口的全图灰盒和四靶场实时调参实验室均通过主机无头验收。手柄无障碍套件通过 199/199 项检查。",415,388,14)
    p.note(503,410,"随册试玩 · 51 房网页战役","全探索输入回放用 22,629 个物理帧走遍 51 房、复原 21 处遗迹，全程零死亡。",415,527,14)
    p.end()


def close_zh(p):
    p.start("从首屏走向海外评审","TEAM   /   ROADMAP & REVIEW ACCESS")
    p.label(35,123,"2026.12 — 2027.01",GOLD)
    stages=[("12.02–12.11","首屏切片","四人开工，联调八房体验线与双板谜题。"),
            ("01.04–01.12","30 房 Alpha","串起去程与归途，交叉检查房门和存档。"),
            ("至 01.14","无提示盲测","记录受阻房间、首次输入与镜桥识读。"),
            ("01.22 / 01.29","封包与海外提交","净环境复测后，交付英文优先的评审包。")]
    for i,(date,title,body) in enumerate(stages):
        y=158+i*69
        p.line(35,y-7,519,y-7)
        p.text(35,y+3,date,13,"Wen",MINT)
        p.text(153,y,title,18)
        p.text(154,y+27,body,13,p.body,DIM)
    p.para(35,441,475,"以上为团队内部目标。发行路径拟以 Steam Next Fest 公开试玩收集反馈，为 IGF 评委提供选幕版本。正式发售日待定。",14,20,DIM,524)
    p.art(source(CAP+"steam_header*.png"),548,117,377,135)
    p.text(548,274,"四人独立团队",19)
    p.para(548,306,375,"策划与关卡 / Godot 程序 / 像素美术 / 音频与动效",14,20,DIM,359)
    p.text(548,368,"离线试玩与联系",19)
    p.para(548,404,371,"点击回形针或打开 PDF 附件栏，保存并解压 ZIP。在解压后的文件夹里打开 play.html，即可离线试玩 51 房网页战役。回复投递邮件并注明平台与时区，可约看六幕 Godot 金版演示。",14.5,21,DIM,530)
    p.end()


def build(zh, temp, demo):
    name = ZH if zh else EN
    raw = temp / ("zh.pdf" if zh else "en.pdf")
    c = Canvas(str(raw), pagesize=(W,H), initialFontName="Wen" if zh else "Text",
               pageCompression=1, invariant=1, pdfVersion=(1,7), lang="zh-CN" if zh else "en")
    c.setTitle("鲸魂曲 · 立项路演与世界观美术设定集" if zh else "Whale Requiem | Publisher and Jury Pitch")
    c.setAuthor("Whale Requiem")
    p = Page(c, zh)
    for page in [cover,hook,forms,matrix]:
        page(p)
    if zh:
        for i in range(6):
            gallery(p,i)
        production_zh(p)
        close_zh(p)
    else:
        for page in [arc,twist,craftsmanship,production,market,roadmap,readiness,close_en]:
            page(p)
    c.save()
    writer = PdfWriter(clone_from=PdfReader(raw))
    attachment = writer.add_attachment(offline_demo.NAME, demo)
    attachment.description = TextStringObject("Offline 51-room browser campaign. Extract the ZIP, then open play.html.")
    # A page annotation and the Attachments panel point to the same FileSpec.
    x, y = (902,366) if zh else (898,119)
    clip = DictionaryObject({
        NameObject("/Type"): NameObject("/Annot"), NameObject("/Subtype"): NameObject("/FileAttachment"),
        NameObject("/FS"): attachment.pdf_object.indirect_reference, NameObject("/Name"): NameObject("/Paperclip"),
        NameObject("/Rect"): ArrayObject([FloatObject(v) for v in (x,H-y-18,x+19,H-y)]),
        NameObject("/C"): ArrayObject([FloatObject(v) for v in (.52,.87,.84)]),
        NameObject("/Contents"): TextStringObject("Save offline 51-room browser demo (ZIP)"),
    })
    writer.add_annotation(11, clip)
    writer.add_metadata({"/Creator": "Whale Requiem", "/Subject": "世界观与核心美术" if zh else "Independent game pitch and review access",
                         "/CreationDate":"D:20261202000000+08'00'", "/ModDate":"D:20261202000000+08'00'"})
    result=temp/name
    with result.open("wb") as dest:
        writer.write(dest)
    if result.stat().st_size > 18_000_000:
        raise ValueError(f"{name} exceeds the 18 MB budget: {result.stat().st_size:,} bytes")
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.parse_args()
    register_fonts()
    if len(MURALS)!=6:
        raise ValueError("The gallery requires exactly six original murals")
    with tempfile.TemporaryDirectory(prefix=".build-",dir=OUT) as folder:
        demo = offline_demo.build_demo(SITE)
        results=[build(zh,Path(folder),demo) for zh in (False,True)]
        for path in results:
            path.replace(OUT/path.name)
            print(path.name)


if __name__=="__main__":
    main()
