#!/usr/bin/env python3
"""Validate both final PDFs and render all 24 pages with Poppler."""
import argparse
import hashlib
import io
import os
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageChops
from pypdf import PdfReader

OUT = Path(__file__).resolve().parent
SOURCE_ZIP = OUT.parent / "官网与宣发展示页/whale-requiem-showcase.zip"
BOOKS = {
    "en": ("01_WhaleRequiem_PitchDeck_EN_16x9.pdf", [
        ("WHALE REQUIEM", "Cute hippo. Haunted whale. No words."),
        ("No dialogue", "red scarf"), ("Pistol shrimp", "1.5 × 1.5", "Octopus crown"),
        ("K17", "Absorbs shot", "Mucus wall"), ("Six acts", "51-room", "zero-death"),
        ("JURY ONLY", "reflection", "skeleton"), ("320 × 180", "-18 LUFS-I", "32 effects"),
        ("GODOT_SIX_ACT_PASS", "GODOT_30_ROOMS_PASS", "22,629"),
        ("Animal Well", "Celeste", "Hollow Knight", "Steam Next Fest", "IGF"),
        ("Vertical Slice", "30-Room Alpha", "Blind Playtest", "Demo Lock"),
        ("672", "Steam Deck", "single-stick"), ("play.html","index.html","CONTACT")]),
    "zh": ("02_鲸魂曲_立项路演与美术设定画册_ZH_16x9.pdf", [
        ("鲸魂曲","世界观"), ("红领巾", "Animal Well"),
        ("手枪虾","河豚","章鱼冠"), ("软肉","黏液软壁","K17"),
        ("口腔", "被吞下的和谐"), ("胃囊","碎闸的金色波纹"),
        ("肺气道", "托起同伴的河豚"), ("心室","锈锚上的八腕"),
        ("大脑镜像","三灵三骸"), ("鲸魂归途","破齿时的日出"),
        ("Godot 4.4.1","22,629", "−18 LUFS-I"), ("四人独立团队","play.html","海外提交")]),
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def run(*args):
    result = subprocess.run([str(x) for x in args], check=True,
                            env=dict(os.environ, LC_ALL="C"), capture_output=True)
    if result.stderr.strip():
        raise ValueError(result.stderr.decode(errors="replace"))
    return result.stdout.decode("utf-8")


def check_text(path, keys):
    doc = ET.fromstring(run("pdftotext","-bbox","-enc","UTF-8",path,"-"))
    pages = doc.findall(".//{*}page")
    require(len(pages)==12, f"{path.name}: bbox page count")
    extracted = run("pdftotext","-layout","-enc","UTF-8",path,"-").split("\f")
    for n, (node, expected) in enumerate(zip(pages, keys),1):
        words = node.findall(".//{*}word")
        require(words, f"Missing text on page {n}")
        clean = re.sub(r"\s+", "", extracted[n-1])
        for token in expected:
            require(re.sub(r"\s+", "", token) in clean, f"{path.name} p{n} missing {token}")
        require(not any(x in clean for x in ("�","□","\x00")), f"Invalid character on p{n}")
        boxes = []
        for word in words:
            x0,y0,x1,y1 = [float(word.attrib[k]) for k in ["xMin","yMin","xMax","yMax"]]
            require(0 <= x0 < x1 <= 960 and 0 <= y0 < y1 <= 540,
                    f"Clipped word on p{n}: {word.text}")
            for a,b,c,d,other in boxes:
                # Fractional em-box contact is possible even when ink is separated.
                shared_w = min(c,x1)-max(a,x0)
                shared_h = min(d,y1)-max(b,y0)
                require(not(shared_w>1 and shared_h>0.4*min(y1-y0,d-b)),
                        f"Word collision on p{n}: {word.text} / {other}")
            boxes.append((x0,y0,x1,y1,word.text))


def check_file(path, lang, keys):
    info = run("pdfinfo","-f","1","-l","12","-box",path)
    require(re.search(r"^Pages:\s+12$", info, re.M),"Expected 12 pages")
    require(len(re.findall(r"Page\s+\d+ size:\s+960 x 540 pts",info))==12,"Page size differs")
    require(path.stat().st_size <= 18_000_000,"File exceeds 18 decimal MB")
    fonts = run("pdffonts",path).splitlines()[2:]
    require(fonts and all(re.search(r"\syes\s+yes\s+yes\s+\d+\s+\d+\s*$",f) for f in fonts),
            "Expected embedded subsets with Unicode maps")
    if lang=="zh":
        require(any("LXGWWenKaiLite" in f for f in fonts),"Missing WenKai font")
    check_text(path, keys)
    reader=PdfReader(path,strict=True)
    require(len(reader.outline)==12, "Missing page bookmarks")
    for i, page in enumerate(reader.pages):
        require(list(page.cropbox)==[0,0,960,540] and page.rotation==0,"Crop box or rotation differs")
        if lang=="zh" and 4<=i<=9:
            xobjects=page["/Resources"]["/XObject"]
            require(any((v.get_object().get("/Width"),v.get_object().get("/Height"))==(1280,720)
                        for v in xobjects.values()), f"Missing native-resolution mural, p{i+1}")
    if lang=="en":
        destinations=[reader.get_page_number(x.get_object()["/Dest"][0].get_object())
                      for x in reader.pages[4]["/Annots"]]
        require(destinations==[5,6],"Spoiler navigation targets are incorrect")
    require(set(reader.attachments)=={SOURCE_ZIP.name},"Missing review ZIP")
    payload=reader.attachments[SOURCE_ZIP.name][0]
    require(hashlib.sha256(payload).digest()==hashlib.sha256(SOURCE_ZIP.read_bytes()).digest(),
            "Extracted PDF attachment differs from the tested project archive")
    clips=[ref.get_object() for ref in reader.pages[11]["/Annots"]
           if ref.get_object().get("/Subtype")=="/FileAttachment"]
    require(len(clips)==1 and clips[0]["/FS"]["/EF"]["/F"].get_data()==payload,
            "Page 12 attachment does not resolve to the same ZIP")
    with ZipFile(io.BytesIO(payload)) as archive:
        require(archive.testzip() is None,"ZIP checksum failure")
        for entry in ["index.html","play.html","assets/game/campaign-data.js","assets/game/workshop.js"]:
            require(entry in archive.namelist(),f"Missing offline entry {entry}")
    return len(fonts)


def render(path,lang,folder):
    run("pdftoppm","-png","-r","96",path,folder/lang)
    files=sorted(folder.glob(f"{lang}-[0-9][0-9].png"))
    require(len(files)==12, f"Rendered {len(files)} pages")
    sheet=Image.new("RGB",(3*400+4*10,4*225+5*10),"#354158")
    for i,file in enumerate(files):
        with Image.open(file) as im:
            require(im.size==(1280,720),"Unexpected render size")
            require(ImageChops.difference(im.convert("RGB"), Image.new("RGB",im.size,im.getpixel((0,0)))).getbbox(),
                    f"Blank render {file.name}")
            thumb=im.resize((400,225),Image.Resampling.LANCZOS)
            sheet.paste(thumb,(10+(i%3)*410,10+(i//3)*235))
    sheet.save(folder/f"{lang}-contact.jpg",quality=93)


def verify(folder):
    for lang,(name,keys) in BOOKS.items():
        path=OUT/name
        nfonts=check_file(path,lang,keys)
        render(path,lang,folder)
        print(f"PASS {lang.upper()} | 12 pages | 960 × 540 pt | {path.stat().st_size:,} bytes | "
              f"{nfonts} embedded Unicode subsets | keywords, bounds, bookmarks, offline ZIP, 12 renders")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keep-previews",action="store_true",
                        help="Keep 24 PNG pages and two contact sheets in a new folder under this delivery.")
    args=parser.parse_args()
    if args.keep_previews:
        directory=Path(tempfile.mkdtemp(prefix=".previews-",dir=OUT))
        verify(directory)
        print(directory)
    else:
        with tempfile.TemporaryDirectory(prefix=".quality-",dir=OUT) as folder:
            verify(Path(folder))


if __name__=="__main__":
    main()
