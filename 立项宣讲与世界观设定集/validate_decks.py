#!/usr/bin/env python3
"""Validate both final PDFs and render all 24 pages with Poppler."""
import argparse
import base64
import hashlib
import io
import os
import re
import stat
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageChops
from pypdf import PdfReader

import offline_demo

OUT = Path(__file__).resolve().parent
BOOKS = {
    "en": ("01_WhaleRequiem_PitchDeck_EN_16x9.pdf", [
        ("WHALE REQUIEM", "Cute hippo. Haunted whale. No words."),
        ("No dialogue", "red scarf"), ("Pistol shrimp", "1.5 × 1.5", "Octopus crown"),
        ("K17", "Absorbs shot", "Mucus wall"), ("Six acts", "51-room", "zero-death"),
        ("JURY ONLY", "reflection", "skeleton"), ("320 × 180", "-18 LUFS-I", "32 effects", "12:06", "-14.0 LUFS-I", "Morning Shore Epilogue"),
        ("GODOT 4.4.1 HEADLESS", "GODOT_SIX_ACT_PASS", "GODOT_GOLD_EDITION_PASS",
         "GODOT_30_ROOMS_PASS", "GODOT_TUNING_LAB_PASS", "22,629", "10 SCENES", "1080p"),
        ("Animal Well", "Celeste", "Hollow Knight", "Steam Next Fest", "IGF"),
        ("Vertical Slice", "30-Room Alpha", "Blind Playtest", "Demo Lock"),
        ("672", "Steam Deck", "single-stick", "WR_A11Y_PASS", "199/199", "16 achievements", "speedrun timer"),
        ("play.html","51-room","CONTACT")]),
    "zh": ("02_鲸魂曲_立项路演与美术设定画册_ZH_16x9.pdf", [
        ("鲸魂曲","世界观"), ("红领巾", "Animal Well"),
        ("手枪虾","河豚","章鱼冠"), ("软肉","黏液软壁","K17"),
        ("口腔", "被吞下的和谐"), ("胃囊","碎闸的金色波纹"),
        ("肺气道", "托起同伴的河豚"), ("心室","锈锚上的八腕"),
        ("大脑镜像","三灵三骸"), ("鲸魂归途","破齿时的日出"),
        ("GODOT 4.4.1", "六幕金版", "30 房灰盒", "四靶场", "199/199", "八语", "16 项成就",
         "22,629", "七曲", "12 分 06 秒", "−14.0 LUFS-I", "海岸破晓尾声", "10 景", "1080p"), ("四人独立团队","play.html","海外提交")]),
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
    # At a shared baseline, layout order can interleave two independent columns.
    extracted = run("pdftotext","-raw","-enc","UTF-8",path,"-").split("\f")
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


def check_campaign(data):
    project = data["project"]
    campaign = project["campaign"]
    rooms = project["rooms"]
    by_id = {room["id"]: room for room in rooms}
    require(campaign["id"] == "whale-requiem-full" and len(rooms) == len(by_id) == 51,
            "Expected 51 unique campaign rooms")
    require(len(campaign["acts"]) == 6 and {r["act"] for r in rooms} == set(range(1, 7)),
            "Missing campaign act")
    require(sum(bool(r.get("instrument")) for r in rooms) == 21, "Missing campaign relic")
    spawns = {r["id"]: {e["id"] for e in r["entities"] if e["type"] == "spawn"} for r in rooms}
    edges = {key: set() for key in by_id}
    for key, room in by_id.items():
        require(key and spawns[key] and room["cols"] > 0 and room["rows"] > 0
                and len(room["terrain"]) == room["rows"]
                and all(isinstance(row, str) and len(row) == room["cols"] for row in room["terrain"]),
                f"Incomplete terrain or spawn in {key}")
        for entity in room["entities"]:
            if entity["type"] == "exit":
                dest = entity["props"]
                target = dest["toRoom"]
                require(dest["toSpawnId"] in spawns.get(target, ()), f"Broken exit in {key}: {dest}")
                edges[key].add(target)
    seen = set()
    pending = [campaign["startRoom"]]
    while pending:
        key = pending.pop()
        if key not in seen:
            seen.add(key)
            pending.extend(edges[key] - seen)
    require(seen == by_id.keys(), "Unreachable campaign rooms")
    require(any(e["type"] == "final_tooth" for r in rooms if r["act"] == 6 for e in r["entities"]),
            "Missing final encounter")


def check_demo(payload):
    require(0 < len(payload) <= offline_demo.LIMIT, "Offline demo exceeds 6 decimal MB")
    with ZipFile(io.BytesIO(payload)) as archive:
        entries = archive.infolist()
        names = set(archive.namelist())
        require(len(entries) == len(names), "Duplicate ZIP members")
        require(sum(e.file_size for e in entries) <= 32_000_000, "Oversized unpacked demo")
        for entry in entries:
            require(re.fullmatch(r"[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*\.(html|css|js|png|webp)",
                                 entry.orig_filename)
                    and stat.S_IFMT(entry.external_attr >> 16) in (0, stat.S_IFREG)
                    and not entry.flag_bits & 1 and entry.file_size > 0,
                    f"Invalid ZIP member: {entry.filename!r}")
        require(archive.testzip() is None, "ZIP CRC failure")
        require(offline_demo.ENTRY_FILES <= names, "Missing offline entry files")

        def read_text(name):
            return archive.read(name).decode("utf-8")

        html, css = read_text("play.html"), read_text("play.css")
        game = read_text(offline_demo.GAME)
        data = offline_demo.campaign_data(read_text(offline_demo.DATA))
        check_campaign(data)
        scripts = re.findall(r'<script defer src="([^"]+)"></script>', html)
        require(scripts == [offline_demo.READER, offline_demo.DATA, offline_demo.GAME]
                and 'rel="stylesheet" href="play.css"' in html, "Broken entry page")
        require("index.html" not in html + game and ".rq-cover" in css, "Invalid standalone entry")
        expected = offline_demo.runtime_assets(html, css, game, data)
        require(names == expected, f"Missing or unexpected demo files: {sorted(names ^ expected)}")
        require(len(data["sprites"]) == 23 and len(data["pixels"]["sheets"]) == 18,
                "Incomplete sprite or pixel-sheet manifest")
        for name in sorted(names):
            if name.endswith((".png", ".webp")):
                with Image.open(io.BytesIO(archive.read(name))) as im:
                    require(im.format == Path(name).suffix[1:].upper(), f"Incorrect image format: {name}")
                    im.verify()
                with Image.open(io.BytesIO(archive.read(name))) as im:
                    im.load()
            elif name.startswith("assets/local-audio/"):
                match = re.fullmatch(r"window\.receiveOpus\('([a-z0-9_]+)','([A-Za-z0-9+/=]+)'\);\s*",
                                     read_text(name))
                require(match and match[1] == Path(name).stem, f"Invalid audio wrapper: {name}")
                audio = base64.b64decode(match[2], validate=True)
                require(audio.startswith(b"OggS") and b"OpusHead" in audio[:64], f"Invalid Opus data: {name}")
                decoded = subprocess.run(["ffmpeg", "-v", "error", "-xerror", "-f", "ogg", "-i", "pipe:0",
                                          "-map", "0:a:0", "-f", "null", "-"],
                                         input=audio, capture_output=True)
                require(decoded.returncode == 0, f"Cannot decode {name}: {decoded.stderr.decode(errors='replace')}")
        for script in (offline_demo.GAME, offline_demo.READER):
            subprocess.run(["node", "--check", "-"], input=archive.read(script), check=True)
    return hashlib.sha256(payload).hexdigest()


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
    require([reader.get_destination_page_number(mark) for mark in reader.outline] == list(range(12)),
            "Bookmarks must lead to pages 1 through 12 in order")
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
    require(set(reader.attachments) == {offline_demo.NAME}, "Missing stand-alone demo attachment")
    copies = reader.attachments[offline_demo.NAME]
    require(len(copies) == 1, "Duplicate attachment")
    payload = copies[0]
    clips=[ref.get_object() for ref in reader.pages[11]["/Annots"]
           if ref.get_object().get("/Subtype")=="/FileAttachment"]
    require(len(clips)==1 and clips[0]["/FS"]["/EF"]["/F"].get_data()==payload,
            "Page 12 attachment does not resolve to the same ZIP")
    return len(fonts), len(payload), check_demo(payload)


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
    hashes = set()
    for lang,(name,keys) in BOOKS.items():
        path=OUT/name
        nfonts, size, digest = check_file(path,lang,keys)
        hashes.add(digest)
        render(path,lang,folder)
        print(f"PASS {lang.upper()} | 12 pages | 960 × 540 pt | {path.stat().st_size:,} bytes | "
              f"{nfonts} embedded Unicode subsets | keywords, bounds, bookmarks, 51-room ZIP ({size:,} bytes), 12 renders")
    require(len(hashes) == 1, "EN and ZH embedded demos differ")
    print(f"PASS matching demo SHA-256 {hashes.pop()}")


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
