"""Tiled 图块使用原画首帧，参考图集则按各自的原始帧尺寸裁切。"""
from pathlib import Path

from PIL import Image

PLAYER = Path("02_权威美术与音频资产/美术精灵动画帧包")
NPC = Path("02_权威美术与音频资产/NPC与Boss精灵动画帧包")
FX = Path("02_权威美术与音频资产/特效粒子与UI像素资产包")
EYE = Path("02_权威美术与音频资产/场景瓦片与视差背景包/parallax/act5_brain")

# 中文名、源图、原始帧尺寸。眼睛两层分别保留在参考图集中。
HEROES = (
    ("河马", PLAYER/"hippo_base_sheet.png", (32,32)),
    ("河豚形态", PLAYER/"hippo_puffer_sheet.png", (48,48)),
    ("章鱼帽", PLAYER/"octopus_hat_cling_sheet.png", (32,32)),
)
CREATURES = (
    ("虾灵", NPC/"spirits_and_skeletons/shrimp_spirit_sheet.png", (32,32)),
    ("河豚灵", NPC/"spirits_and_skeletons/puffer_spirit_sheet.png", (32,32)),
    ("章鱼灵", NPC/"spirits_and_skeletons/octopus_spirit_sheet.png", (32,32)),
    ("鲸魂", NPC/"whale_ghost_boss/whale_ghost_head_sheet.png", (96,64)),
    ("深渊眼窝", EYE/"abyss_eye_socket.png", (64,40)),
    ("环境生物", NPC/"ambient_creatures/ambient_creatures_sheet.png", (16,16)),
    ("深渊瞳孔", EYE/"abyss_eye_pupil.png", (16,16)),
)
EFFECTS = (
    ("界面图标", FX/"ui/hud_icons_sheet.png", (16,16)),
    ("世界魔法", FX/"vfx/vfx_world_magic_sheet.png", (32,32)),
)
# 使用游戏 PROP_KIND 的画面映射。32px 道具需从四块拼成完整图标。
PROP_SLOTS = dict(Orange=13, Crate=4, Plate=10, Gate=20, Spike=0, Salt=5,
                  PurpleCandle=17, AcidRaft=10, MirrorBridge=10)
LARGE_PROPS = (("祭坛","altar_white"), ("重锚","rust_anchor"), ("断后门","altar_blood"))
ICON_NAMES = tuple(label for label,_,_ in CREATURES) + tuple(label for label,_ in LARGE_PROPS) + tuple(label for label,_,_ in HEROES)
ICON_ATLAS = "tiled_entity_icons.png"


def object_gid(kind, values):
    if kind == "ExitDoor":
        return None
    if kind in PROP_SLOTS:
        return 513 + PROP_SLOTS[kind]
    if kind == "Spawn":
        return 769
    if kind == "Spirit":
        return 897 + {"shrimp":0,"puffer":1,"octopus":2}[values["animal"]]
    return 897 + {"WhaleGhostTrigger":3, "AbyssalEye":4, "Altar":7, "HeavyAnchor":8, "HoldoutGate":9}[kind]


def collection(name, tiles, version):
    return dict(**version, type="tileset", name=name, columns=0, objectalignment="bottomleft",
                grid=dict(orientation="orthogonal",width=1,height=1), tiles=tiles, tilecount=len(tiles),
                tilewidth=max(t["width"] for t in tiles), tileheight=max(t["height"] for t in tiles))


def region(slot, name, image, size, rect):
    x,y,w,h = rect
    return dict(id=slot, type=name, image="../assets/"+image, imagewidth=size[0], imageheight=size[1],
                x=x, y=y, width=w, height=h, properties=[dict(name="说明",type="string",value=name)])


def reference_set(assets, name, sources, version):
    tiles = []
    for label,path,(w,h) in sources:
        with Image.open(assets/path.name) as image:
            for y in range(0,image.height,h):
                for x in range(0,image.width,w):
                    if image.crop((x,y,x+w,y+h)).convert("RGBA").getchannel("A").getbbox():
                        tiles.append(region(len(tiles),label,path.name,image.size,(x,y,w,h)))
    return collection(name, tiles, version)


def sprite_sets(assets, names, version, props):
    frames = []
    for _,path,(w,h) in CREATURES:
        with Image.open(assets/path.name) as im:
            frame = im.convert("RGBA").crop((0,0,w,h))
        if path.name=="abyss_eye_socket.png":
            with Image.open(assets/"abyss_eye_pupil.png") as pupil:
                frame.alpha_composite(pupil.convert("RGBA"),((w-pupil.width)//2,(h-pupil.height)//2))
        frames.append(frame)
    with Image.open(assets/"props_sheet.png") as im:
        for _,sprite in LARGE_PROPS:
            x,y,w,h = props[sprite]["frames"][0]["rect"]
            frames.append(im.convert("RGBA").crop((x,y,x+w,y+h)))
    for _,path,(w,h) in HEROES:
        with Image.open(assets/path.name) as im:
            frames.append(im.convert("RGBA").crop((0,0,w,h)))

    atlas = Image.new("RGBA",(32*len(frames),32))
    for i,frame in enumerate(frames):
        frame = frame.crop(frame.getchannel("A").getbbox())
        scale = min(32/frame.width,32/frame.height)
        icon = frame.resize((round(frame.width*scale),round(frame.height*scale)),Image.Resampling.NEAREST)
        atlas.alpha_composite(icon,(i*32+(32-icon.width)//2,32-icon.height))
    atlas.save(assets/ICON_ATLAS)
    heroes = [region(i,label,ICON_ATLAS,atlas.size,(ICON_NAMES.index(label)*32,0,32,32))
              for i,(label,_,_) in enumerate(HEROES)]
    icons = dict(**version, type="tileset", name=names[1], objectalignment="bottomleft", tilewidth=32,
                 tileheight=32, columns=len(frames),tilecount=len(frames),imagewidth=atlas.width,imageheight=32,
                 image="../assets/"+ICON_ATLAS,margin=0,spacing=0,
                 tiles=[dict(id=i,type=label,properties=[dict(name="说明",type="string",value=label)])
                        for i,label in enumerate(ICON_NAMES)])
    return [collection(names[0],heroes,version), icons,
            *(reference_set(assets,name,group,version) for name,group in zip(names[2:],(HEROES,CREATURES,EFFECTS)))]
