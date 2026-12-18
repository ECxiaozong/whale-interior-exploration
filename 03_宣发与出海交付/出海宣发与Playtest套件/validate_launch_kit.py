#!/usr/bin/env python3
"""Offline release-kit acceptance with isolated temporary test outputs."""
import argparse
import base64
import configparser
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
from urllib.parse import unquote, urlsplit
from zipfile import ZipFile, ZIP_DEFLATED

sys.dont_write_bytecode = True
import telemetry_io
from telemetry_io import KIT, SCHEMA, check_schema, read_log

PRESS = KIT / "01_English_PressKit_IGF_IndieCade_Steam.md"
TRAILER = KIT / "02_60s_Trailer_Shotlist_and_Audio_CueSheet.md"
PROTOCOL = KIT / "03_Blind_Playtest_Protocol_and_Telemetry_Schema.md"
ANALYZER = KIT / "04_Playtest_Log_and_30Room_Pacing_Analyzer.py"
RELEASE = KIT / "05_Release_Export_Checklist_and_Itch_Manifest.md"
SAMPLE = KIT / "sample_blind_playtest.jsonl"
SHELL = KIT / "itch_butler_release.sh"
ROOT = KIT.parents[1]
ASSETS = ROOT / "02_权威美术与音频资产"
ARCHIVE = ROOT / "99_历史归档与废弃原型"
ART = KIT.parent / "叙事壁画与宣发资产包"
AUDIO = ASSETS / "音频与原声带包"
GAME = ARCHIVE / "Godot4_鲸魂曲原型工程"
WORKSHOP = ARCHIVE / "鲸体关卡工坊"
BLUEPRINT = ROOT / "04_策划文档与会议纪要/完整关卡策划蓝图"
RELOCATED = {p.name: p for p in (AUDIO, GAME, WORKSHOP, BLUEPRINT, ARCHIVE / "技术验证_Godot与数值标定")}
ZIP = KIT / "Whale_Requiem_Press_Selection.zip"
LINK = re.compile(r'\[[^\]\n]+\]\(([^)\n]+)\)')


def require(value, msg):
    if not value:
        raise ValueError(msg)


def call(args, *, success=True, **kwargs):
    p = subprocess.run(args, cwd=kwargs.pop("cwd", KIT), text=True, capture_output=True, timeout=120, **kwargs)
    require((p.returncode==0)==success, f"{args}: exit {p.returncode}\n{p.stdout}\n{p.stderr}")
    return p.stdout


def press_files():
    copy = PRESS.read_text(encoding="utf-8")
    start = copy.index("### Elevator pitch")
    stop = copy.index("### Credit and contact card")
    members = {"Press_Copy.md": ("# Whale Requiem\n\n"+copy[start:stop].rstrip()+"\n").encode()}
    for p in [*sorted((ART/"store_capsules").glob("*.png")),
              ART/"murals/mural_01_swallowed_harmony.png", GAME/"assets/ui/whale_requiem_title_logo.png"]:
        members["Art/"+p.name] = p.read_bytes()
    members["Asset_Captions.txt"] = (
        "Whale Requiem / Press selection\n\n"
        "Store capsules and social card: promotional illustrations, sized as named.\n"
        "mural_01_swallowed_harmony.png: Act I carved mural, narrative artwork.\n"
        "whale_requiem_title_logo.png: transparent bilingual title mark.\n"
        "Request build-specific gameplay screenshots and editorial credits from the sender.\n").encode()
    return members


def validate_assets(repack):
    expected = press_files()
    if repack:
        with TemporaryDirectory(dir=KIT) as tmp:
            candidate = Path(tmp)/ZIP.name
            with ZipFile(candidate,"w",compression=ZIP_DEFLATED) as z:
                for name, data in expected.items():
                    z.writestr(name,data)
            candidate.replace(ZIP)
    with ZipFile(ZIP) as z:
        require(sorted(z.namelist()) == sorted(expected) and z.testzip() is None, "press ZIP inventory")
        require(all(z.read(k)==v for k,v in expected.items()), "stale press ZIP; use --pack-press")
    targets, count, urls = set(), 0, set()
    for doc in KIT.glob("*.md"):
        for href in LINK.findall(doc.read_text(encoding="utf-8")):
            url = urlsplit(href)
            if url.scheme in ("http","https"):
                urls.add(href)
                continue
            require(not url.scheme and not href.startswith("/"), f"{doc.name}: non-portable {href}")
            if not url.path:
                continue
            relative = Path(unquote(url.path))
            p = doc.parent / relative
            # The delivered copy still names the former sibling packages.
            parts = relative.parts
            if not p.exists() and len(parts) >= 2 and parts[0] == ".." and parts[1] in RELOCATED:
                p = RELOCATED[parts[1]].joinpath(*parts[2:])
            p = p.resolve()
            require(ROOT in p.parents and p.is_file() and p.stat().st_size, f"{doc.name} → {href}")
            targets.add(p)
            count += 1
    catalog = json.loads((AUDIO/"audio_manifest.json").read_text(encoding="utf-8"))["assets"]
    require(len(catalog)==len({a["path"] for a in catalog})==61,"audio catalog")
    for entry in catalog:
        p = AUDIO/entry["path"]
        require(p in targets and hashlib.sha256(p.read_bytes()).hexdigest()==entry["sha256"],f"audio: {p}")
    murals = sorted((ART/"murals").glob("*.png"))
    caps = sorted((ART/"store_capsules").glob("*.png"))
    require((len(murals),len(caps))==(6,5),"press art inventory")
    for p in murals+caps:
        header = p.read_bytes()[:24]
        size = (1280,720) if p in murals else tuple(map(int,re.search(r"(\d+)x(\d+)\.png$",p.name).groups()))
        require(p in targets and header[:8]==b"\x89PNG\r\n\x1a\n" and struct.unpack(">II",header[16:24])==size,p)
    for p in (GAME/"scenes/rooms").glob("*.tscn"):
        require(p in targets, f"missing trailer capture link {p}")
    print(f"PASS local links {count}/{count} · {len(targets)} unique files · 61 WAV hashes · 6 murals · 5 capsules · press ZIP")
    print(f"INFO {len(urls)} external documentation URLs excluded from offline link count")


def editorial():
    press = PRESS.read_text(encoding="utf-8")
    for n in (30,100,300):
        excerpt = press.split(f"### {n} words\n\n")[1].split("\n\n###")[0]
        require(len(excerpt.split())==n,f"{n}-word copy")
    doc = TRAILER.read_text(encoding="utf-8")
    timecodes = re.findall(r"^\| (\d\d):(\d\d) → (\d\d):(\d\d) \|",doc,re.M)
    last = 0
    for a,b,c,d in timecodes:
        start, end = 60*int(a)+int(b),60*int(c)+int(d)
        require(start==last and start<end, "gap/overlap in shotlist")
        last=end
    require(last==60 and "00:38 → 00:40 | G05" in doc,"reveal timing")
    shots = [l for l in doc.splitlines() if re.match(r"^\| \d\d:\d\d →",l)]
    require(sum("**" in l.split("|")[-2] for l in shots)==3,"on-screen hook count")
    for i in range(1,7):
        require(f"G0{i} / M{i}" in doc, "room/music map")
    require(re.findall(r"^- \[ \] (\d+) ·",RELEASE.read_text(),re.M)==[f"{i:02}" for i in range(1,26)],"25 release checks")
    require(re.findall(r"^\| (\d+) \|",PROTOCOL.read_text(),re.M)==[str(i) for i in range(1,11)],"10 survey questions")
    html = (KIT/"participant_sheet.html").read_text(encoding="utf-8")
    atlas = GAME/"assets/environment/tilesets/wall_2x2_autotile_sheet.png"
    require(base64.b64decode(re.search("data:image/png;base64,([A-Za-z0-9+/=]+)",html)[1],validate=True)==atlas.read_bytes(),"blind material stimuli")
    cfg = configparser.ConfigParser(interpolation=None,strict=True)
    cfg.read(KIT/"export_presets.cfg",encoding="utf-8")
    for i, name in enumerate(["macOS","Windows Desktop","Web"]):
        require(cfg[f"preset.{i}"]["platform"]==cfg[f"preset.{i}"]["name"]==f'"{name}"',"preset mismatch")
    require(cfg["preset.2.options"]["variant/thread_support"]=="false","web thread setting")
    print("PASS copy lengths 30/100/300 · contiguous 60 s / 3 hooks · questionnaire and atlas · 25 checks · three presets")


def exercise(tmp):
    # The standalone analyzer and observer import the same sibling-based telemetry helper.
    mini = tmp/"console"
    mini.mkdir()
    for name in (ANALYZER.name, "observe_playtest.py", "telemetry_io.py", SCHEMA.name):
        shutil.copy2(KIT/name,mini/name)
    for source in (WORKSHOP, BLUEPRINT):
        (tmp/source.name).symlink_to(source,target_is_directory=True)
    sessions = read_log(SAMPLE)
    require(len(sessions)==5 and len({s.meta["experience"] for s in sessions.values()})>=4,"sample cohort")
    forge = json.loads(telemetry_io.FORGE.read_text(encoding="utf-8"))
    edges = {r["id"]:{e["props"]["toRoom"] for e in r["entities"] if e["type"]=="exit"} for r in forge["rooms"]}
    acts = {r["id"]:r["act"] for r in forge["rooms"]}
    for s in sessions.values():
        ids = [r["room"] for r in s.rows if r["event"]=="room_enter"]
        require(s.meta["source"]=="synthetic" and s.meta["language"]=="en" and ids[0]=="daybreak"
                and s.rows[-1]["data"]["result"]=="coast" and {acts[i] for i in ids}==set(range(1,7)),
                "incomplete simulated trajectory")
        require(all(b in edges[a] for a,b in zip(ids,ids[1:])), "impossible transition in fixture")
    for name, args in [("pacing_audit_report.md",[]),("sample_playtest_diagnosis.md",["--analyze-telemetry",str(SAMPLE)])]:
        out=tmp/name
        call([sys.executable,"-B",str(mini/ANALYZER.name),*args,"--output",str(out)])
        require(out.read_bytes()==(KIT/name).read_bytes(),f"stale report {name}; rerun the analyzer")
    pacing = (KIT/"pacing_audit_report.md").read_text()
    require(len(re.findall(r"^\| R\d\d ",pacing,re.M))==30,"pacing rows")
    report = (KIT/"sample_playtest_diagnosis.md").read_text()
    require(len(re.findall(r"^\| K\d+",report,re.M))==17 and "SYNTHETIC" in report,"telemetry findings")
    base = next(iter(sessions.values())).rows
    for changed in [dict(base[0],extra="disallowed"),dict(base[0],event="boss"),
                    dict(base[1],seq=4),dict(base[1],room="G01")]:
        rows = list(base)
        rows[0 if changed["event"] in ("session_start","boss") else 1] = changed
        path = tmp/"invalid.jsonl"
        path.write_text("\n".join(json.dumps(r) for r in rows),encoding="utf-8")
        try:
            read_log(path)
        except ValueError:
            pass
        else:
            raise ValueError(f"accepted invalid event {changed}")
    call([sys.executable,"-B",str(mini/"observe_playtest.py"),"godot6","macos","qa","regular","--route","spot"],
         input="\nenter G05\nsee K13\npause\nresume\nsolve K13\nleave stopped\nend timebox\n")
    pilot = read_log(next(mini.glob("obs-*.jsonl")))
    require(len(next(iter(pilot.values())).rows)==6,"observer console round trip")
    print(f"PASS official Draft 7 + session semantics · {sum(len(s.rows) for s in sessions.values())} events / 5 end-to-end sessions · two reports reproduced · negative fixtures · observer round trip")


def release_test(tmp):
    for p in [ANALYZER,SHELL,KIT/"validate_launch_kit.py",KIT/"observe_playtest.py"]:
        require(os.access(p,os.X_OK),"missing executable bit: "+str(p))
    call(["bash","-n",str(SHELL)])
    env=dict(os.environ,BUTLER_BIN="/intentionally-unavailable",GODOT_BIN="/intentionally-unavailable")
    for args in [[],["--dry-run","candidate","studio/game"]]:
        plan=call([str(SHELL),*args],env=env)
        require(plan.count("butler push")==3 and all(x in plan for x in ("osx-universal","windows-x64","html5")),"default dry run")
    call([str(SHELL),"--dry-run","../escape"],success=False)
    call([str(SHELL),"--push","missing-version"],success=False)
    # Exercise staging, hashes and partial-build rollback using an offline exporter double.
    fixture = tmp/"release test"
    desk = fixture/"delivery/kit"
    dev = fixture/"01_正式开发"
    project = dev/"Godot4_LDtk实时热重载无字主工程"
    maps = dev/"Tiled_鲸魂曲大世界关卡工程/正式关卡"
    desk.mkdir(parents=True)
    for folder in ("scenes", "scripts", "assets"):
        (project/folder).mkdir(parents=True)
    maps.mkdir(parents=True)
    entries = []
    for rid, act in (("A1_01", 1), ("A5_01", 5), ("A6_01", 6)):
        entries.append({"fileName":rid+".tmj"})
        (maps/(rid+".tmj")).write_text(json.dumps({"properties":[{"name":"act","value":act},
            {"name":"id","value":rid}], "tilesets":[], "layers":[]}))
    (maps/"正式大世界.world").write_text(json.dumps({"maps":entries}))
    (project/"project.godot").write_text("config_version=5")
    for path in (SHELL,KIT/"export_presets.cfg",KIT/"stage_campaign.py",KIT/"check_campaign.gd"):
        shutil.copy2(path,desk/path.name)
    editor = fixture/"fake editor"
    editor.write_text("""#!/usr/bin/env python3
import os, sys, zipfile
from pathlib import Path
if "--version" in sys.argv:
    print("4.4.1.stable.fixture")
elif "--main-pack" in sys.argv:
    assert Path(sys.argv[sys.argv.index("--main-pack")+1]).is_file()
    assert Path(sys.argv[sys.argv.index("--script")+1]).is_file()
    print("CAMPAIGN_PASS 1")
elif "--import" in sys.argv:
    project = Path(sys.argv[sys.argv.index("--path")+1])
    assert (project/"export_presets.cfg").exists()
    assert sorted(p.name for p in (project/"campaign").rglob("*.tmj")) == ["A1_01.tmj"]
else:
    platform, out = sys.argv[-2], Path(sys.argv[-1])
    if platform == "macOS":
        with zipfile.ZipFile(out,"w") as z:
            z.writestr("Whale.app/Contents/MacOS/game","fixture")
            z.writestr("Whale.app/Contents/Resources/game.pck","pack")
    elif platform == "Windows Desktop":
        out.write_bytes(b"MZ")
        out.with_suffix(".pck").write_bytes(b"pack")
    elif platform == "Web" and not os.environ.get("KIT_TEST_FAIL_WEB"):
        for ext in (".html",".js",".wasm",".pck"):
            out.with_suffix(ext).write_bytes(b"fixture")
    else:
        sys.exit(2)
""")
    editor.chmod(0o755)
    env = dict(os.environ,GODOT_BIN=str(editor),BUTLER_BIN="/intentionally-unavailable",
               PRESETS_FILE=str(desk/"export_presets.cfg"))
    driver = str(desk/SHELL.name)
    call([driver,"--build","qa"],env=env)
    payload = desk/"releases/qa"
    require(len(json.loads((payload/"sha256.json").read_text()))==7, "fixture export manifest")
    call([driver,"--build","qa"],env=env,success=False)
    call([driver,"--build","broken"],env=dict(env,KIT_TEST_FAIL_WEB="1"),success=False)
    require(not (desk/"releases/broken").exists() and not list(desk.glob(".export.*")),
            "incomplete payload or staging left behind")
    (payload/"web/index.js").write_bytes(b"modified")
    broken=subprocess.run([driver,"--push","qa","fixture/game"],capture_output=True,text=True,env=env)
    require(broken.returncode!=0 and "differs" in broken.stderr, "tamper detection before upload")
    print("PASS executable modes · dry runs · offline fixture export / rollback / integrity · no live upload")



def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pack-press",action="store_true",help="rebuild the public selection before verification")
    parser.add_argument("--five-act",action="store_true",help="verify the staged five-act world and current Godot project")
    args=parser.parse_args()
    telemetry_io.FORGE = WORKSHOP / "samples/whale-requiem-full.whaleforge.json"
    validate_assets(args.pack_press)
    editorial()
    check_schema([])
    with TemporaryDirectory(prefix="whale-launch-") as path:
        tmp = Path(path)
        exercise(tmp)
        release_test(tmp)
        if args.five_act:
            from stage_campaign import stage
            dev = ROOT/"01_正式开发"
            current = dev/"Godot4_LDtk实时热重载无字主工程"
            project = tmp/"campaign-check"
            project.mkdir()
            shutil.copy2(current/"project.godot", project)
            stage(dev/"Tiled_鲸魂曲大世界关卡工程", project)
            world = project/"campaign/正式关卡/正式大世界.world"
            result = call([sys.executable, "-B", str(current/"validate_ldtk_godot.py")])
            require("STATIC_LDTK_GODOT_PASS" in result, "five-act project verifier")
            call([sys.executable, "-B", "-c",
                  "from pathlib import Path; import sys, validate_ldtk_godot as v; "
                  "v.check_tiled_world(Path(sys.argv[1]), required_rooms=False)", str(world)], cwd=current)
            print("PASS current Godot project and staged world\nFIVE_ACT_LAUNCH_KIT_PASS")
            return
        # The frozen verifier requires a sibling shader library and checks project symlinks.
        project = shutil.copytree(GAME, tmp/GAME.name, symlinks=True, ignore=shutil.ignore_patterns(".godot"))
        shaders = ASSETS / "Godot4_像素着色器与氛围特效库"
        (tmp/shaders.name).symlink_to(shaders, target_is_directory=True)
        result=call([sys.executable,"-B",str(project/"validate_project.py")])
    require("STATIC_SIX_ACT_PASS" in result,"Godot static verifier")
    print("PASS upstream static six-act project verifier\nLAUNCH_KIT_PASS")


if __name__=="__main__":
    try:
        main()
    except (OSError,ValueError,KeyError,IndexError,subprocess.SubprocessError) as e:
        sys.exit(f"Validation failed: {e}")
