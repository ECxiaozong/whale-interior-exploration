"""Verify the delivered PNGs without using the scene compositor to check the pixels."""
import argparse
import hashlib
import itertools
import json
import shutil
import struct
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from PIL import Image, ImageChops, ImageStat

PACK = Path(__file__).resolve().parent
REPO = PACK.parents[1]
ASSETS = REPO / "02_权威美术与音频资产"
CONTACT = "00_Steam商店十图预览接触表.png"
NAMES = (
    "01_mouth_first_contrast", "02_shrimp_recoil_hitstop", "03_stomach_2x2_material_puzzle",
    "04_puffer_acid_glide", "05_lung_deep_water_breach", "06_heart_octopus_ceiling",
    "07_k17_heavy_anchor_yank", "08_ancient_mural_and_altar",
    "09_SPOILER_brain_mirror_truth", "10_SPOILER_whale_ghost_chase",
)
ACTS = (1,1,2,2,3,4,4,1,5,6)
VERSIONS = ("with_hud","clean_no_hud")
HUD_BANDS = [[0,0,320,20],[0,161,320,19]]
MIN_ENTROPY = 4.75  # bits per native luminance sample
MIN_DISTANCE = 12.0  # mean absolute luma difference on a 32 x 18 playfield thumbnail
FULL, NATIVE = (1920,1080), (320,180)
NEAR = Image.Resampling.NEAREST


def check(condition, message):
    if not condition:
        raise ValueError(message)


def decode(path, spoiler):
    with path.open("rb") as file:
        header = file.read(33)
        file.seek(-12, 2)
        tail = file.read()
    check(header[:16] == b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR", f"{path.name}: invalid PNG header")
    w,h,depth,color = struct.unpack(">IIBB",header[16:26])
    check((w,h,depth,color) == (*FULL,8,2),f"{path.name}: IHDR is not 1920 x 1080 RGB8")
    check(tail == bytes.fromhex("0000000049454e44ae426082"),f"{path.name}: invalid PNG end")
    with Image.open(path) as im:
        im.verify()
    with Image.open(path) as im:
        im.load()
        check(im.format=="PNG" and im.mode=="RGB" and im.n_frames==1 and "transparency" not in im.info,
              f"{path.name}: expected one opaque RGB frame")
        check(im.info.get("Title","").startswith("[SPOILER]")==spoiler,f"{path.name}: spoiler title tag")
        check(im.info.get("Usage")==("Jury / post-release" if spoiler else "Public selection"),
              f"{path.name}: publication tag")
        return im.copy()


def native_grid(image, name):
    native=image.resize(NATIVE,NEAR)
    diff=ImageChops.difference(image,native.resize(FULL,NEAR)).getbbox()
    check(diff is None,f"{name}: inconsistent 6 x 6 pixel block at {diff}")
    return native


def compare_pair(hud,clean,name):
    diff=ImageChops.difference(hud,clean)
    illegal=diff.crop((0,20,320,161)).getbbox()
    check(illegal is None,f"{name}: world differs outside HUD: {illegal}")
    for _,y,_,h in HUD_BANDS:
        check(diff.crop((0,y,320,y+h)).getbbox() is not None,f"{name}: HUD band at y={y} is missing")


def verify_icons(im, index, atlas, groups):
    # Compare all opaque ink, independent of the reconstructed background under each icon.
    # This catches swapped ability slots, shield states and a health-only HUD.
    active_codes=("LLL","ALL","RLL","RAL","RAL","RRA","ARA","RLL","RRR","RRR")[index]
    slots=[("health","shield_full" if index in (3,4) else "full",x) for x in (2,18,34)]
    abilities={"A":"active","L":"locked","R":"ready"}
    for group,x,code in zip(("shrimp","puffer","octopus"),(51,67,83),active_codes):
        slots.append((group,abilities[code],x))
    slots.append(("orange","idle",99))
    for group,state,offset in slots:
        x,y,w,h=groups[group]["frames"][state]["rect"]
        glyph=atlas.crop((x,y,x+w,y+h))
        mask=glyph.getchannel("A").point(lambda a: 255 if a==255 else 0)
        actual=im.crop((offset,2,offset+w,2+h))
        delta=ImageChops.difference(actual,glyph.convert("RGB"))
        ink=Image.composite(delta,Image.new("RGB",delta.size),mask)
        check(mask.getbbox() and ink.getbbox() is None,f"{NAMES[index]}: wrong {group}/{state} at {offset}")


def integrity(meta,relative):
    path=PACK/relative
    check(meta["path"]==relative,f"{relative}: manifest path")
    check(meta["bytes"]==path.stat().st_size,f"{relative}: length differs from manifest")
    check(meta["sha256"]==hashlib.sha256(path.read_bytes()).hexdigest(),f"{relative}: SHA-256 differs")


def validate():
    manifest=json.loads((PACK/"screenshots_manifest.json").read_text(encoding="utf-8"))
    expected={f"{v}/{name}.png" for v in VERSIONS for name in NAMES}|{CONTACT}
    actual={p.relative_to(PACK).as_posix() for p in PACK.rglob("*") if p.is_file() and p.suffix.lower()==".png"}
    check(actual==expected, f"PNG inventory differs: {sorted(actual ^ expected)}")
    check(manifest["native"]==list(NATIVE) and manifest["output"]==list(FULL) and manifest["scale"]==6,
          "manifest dimensions")
    check(manifest["hud_rectangles_native_xywh"]==HUD_BANDS, "manifest HUD geometry")
    entries=manifest["scenes"]
    check([x["filename"] for x in entries]==[name+".png" for name in NAMES],"manifest order")
    ui=ASSETS/"特效粒子与UI像素资产包/ui"
    spec=json.loads((ui/"hud_icons.json").read_text(encoding="utf-8"))
    with Image.open(ui/spec["image"]) as src:
        atlas=src.convert("RGBA")
    sheet=decode(PACK/CONTACT,True)
    sheet_meta=manifest["contact_sheet"]
    check(sheet_meta["spoiler"] is True and sheet_meta["layout"]==[5,2] and
          "[SPOILER]" in sheet_meta["publication"],"contact sheet designation")
    integrity(sheet_meta,CONTACT)
    entropies=[]
    thumbnails=[]
    for i,entry in enumerate(entries):
        name=NAMES[i]
        spoiler=i>=8
        check(entry["act"]==ACTS[i] and entry["spoiler"] is spoiler and
              ("[SPOILER]" in entry["publication"])==spoiler,f"{name}: act/spoiler grouping")
        check(entry["shield"] is (i in (3,4)) and entry["hearts"]==3,f"{name}: health spec")
        pair=[]
        for folder in VERSIONS:
            rel=f"{folder}/{name}.png"
            native=native_grid(decode(PACK/rel,spoiler),rel)
            entropy=native.convert("L").entropy()
            check(entropy>=MIN_ENTROPY,f"{rel}: luma entropy {entropy:.4f}")
            integrity(entry["files"][folder],rel)
            pair.append(native)
            entropies.append(entropy)
        hud,clean=pair
        compare_pair(hud,clean,name)
        verify_icons(hud,i,atlas,spec["groups"])
        x,y=32+(i%5)*376,201+(i//5)*421
        tile=sheet.crop((x,y,x+352,y+198))
        check(ImageChops.difference(tile,hud.resize((352,198),NEAR)).getbbox() is None,
              f"{name}: contact sheet thumbnail mismatch")
        # Exclude all HUD rows. Near-identical scenes with different icons/titles
        # therefore cannot pass the composition-distance test.
        thumbnails.append(clean.crop((0,20,320,161)).convert("L").resize((32,18),Image.Resampling.BOX))
    distances=[]
    for i,j in itertools.combinations(range(10),2):
        delta=ImageChops.difference(thumbnails[i],thumbnails[j])
        distance=ImageStat.Stat(delta).mean[0]
        check(distance>=MIN_DISTANCE,f"Near-duplicate worlds {i+1:02d}/{j+1:02d}: {distance:.3f}")
        distances.append((distance,i+1,j+1))
    distance,left,right=min(distances)
    print("21/21 decoded RGB8 PNGs with verified SHA-256; 20/20 exact 6 x 6 grids.")
    print("10/10 pixel-identical playfields outside HUD; 70/70 atlas icons; 10/10 contact thumbnails.")
    print(f"Luma entropy {min(entropies):.4f}..{max(entropies):.4f} bits (minimum {MIN_ENTROPY}).")
    print(f"45/45 distinct pairs; closest {left:02d}/{right:02d} = {distance:.3f} (minimum {MIN_DISTANCE}).")
    print("Public 01-08; spoiler metadata confirmed on both 09-10 pairs and the review contact sheet.")


def compare_rebuild():
    # Both original builders resolve their inputs relative to their own scripts.
    with TemporaryDirectory() as tmp:
        root = Path(tmp)
        pack = root / PACK.name
        pack.mkdir()
        shutil.copy2(PACK / "build_screenshots.py", pack)
        for name in (*VERSIONS, CONTACT, "screenshots_manifest.json"):
            (pack / name).symlink_to(PACK / name)
        trailer = PACK.parent / "宣传片与实机GIF素材包"
        (root / trailer.name).mkdir()
        shutil.copy2(trailer / "build_trailer_and_gifs.py", root / trailer.name)
        for source in (ASSETS / "美术精灵动画帧包", ASSETS / "场景瓦片与视差背景包",
                       ASSETS / "NPC与Boss精灵动画帧包", ASSETS / "特效粒子与UI像素资产包",
                       ASSETS / "音频与原声带包", PACK.parent / "叙事壁画与宣发资产包",
                       REPO / "99_历史归档与废弃原型/Godot4_鲸魂曲原型工程"):
            (root / source.name).symlink_to(source, target_is_directory=True)
        subprocess.run([sys.executable, "-B", str(pack / "build_screenshots.py"), "--compare"], check=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rebuild",action="store_true",help="Also compare an independent rebuild of all PNGs and JSON.")
    args=parser.parse_args()
    validate()
    if args.rebuild:
        sys.stdout.flush()
        compare_rebuild()
