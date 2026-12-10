#!/usr/bin/env python3
"""《鲸魂曲》全品类美术素材影子沙盒 CLI（跨平台 Windows/macOS，零污染正式仓库）。"""
import argparse
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import time
from collections import deque
from pathlib import Path

from PIL import Image

CONFIG_PATH = Path.home() / ".whale_art_preview_config.json"
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
GODOT_REL = Path("01_正式开发/Godot4_LDtk实时热重载无字主工程")
FORMAL_WORLD_REL = Path("01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world")
SHOWCASE_WORLD_REL = Path("01_正式开发/Tiled_鲸魂曲大世界关卡工程/示例/02_机制与知识锁展厅/机制与知识锁展厅.world")

WALL_PANELS = {
    "wall:bone":   (0, "骨质壁(硬骨/脆岩)", (16, 16), "A1_01"),
    "wall:flesh":  (1, "软肉壁(柔肉)",     (16, 16), "A2_01"),
    "wall:smooth": (2, "光滑骨质壁",       (16, 16), "B04"),
    "wall:mucus":  (3, "带粘液软肉壁",     (16, 16), "A2_01"),
}

ALIASES = {
    "主角": "sprites/hippo_base_sheet.png",
    "河马": "sprites/hippo_base_sheet.png",
    "小河马": "sprites/hippo_base_sheet.png",
    "河豚": "sprites/hippo_puffer_sheet.png",
    "章鱼": "sprites/octopus_hat_cling_sheet.png",
    "章鱼帽": "sprites/octopus_hat_cling_sheet.png",
    "虾炮": "sprites/shrimp_claw_vfx_sheet.png",
    "手枪虾": "sprites/shrimp_claw_vfx_sheet.png",
    "虾灵": "npc/spirits_and_skeletons/shrimp_spirit_sheet.png",
    "河豚灵": "npc/spirits_and_skeletons/puffer_spirit_sheet.png",
    "章鱼灵": "npc/spirits_and_skeletons/octopus_spirit_sheet.png",
    "鹈鹕": "npc/pelican_boss/pelican_body_part.png",
    "鲸魂头": "npc/whale_ghost_boss/whale_ghost_head_sheet.png",
    "鲸魂身": "npc/whale_ghost_boss/whale_ghost_body_segments.png",
    "环境生物": "npc/ambient_creatures/ambient_creatures_sheet.png",
    "电水母": "npc/ambient_creatures/ambient_creatures_sheet.png",
    "ui": "ui/hud_icons_sheet.png",
    "血条": "ui/hud_icons_sheet.png",
    "心": "ui/hud_icons_sheet.png",
    "特效": "vfx/vfx_combat_impact_sheet.png",
    "魔法特效": "vfx/vfx_world_magic_sheet.png",
    "中景": "environment/tilesets/cavern_arch_midground_sheet.png",
    "流体": "environment/tilesets/fluid_water_acid_sheet.png",
    "水": "environment/tilesets/fluid_water_acid_sheet.png",
    "胃酸": "environment/tilesets/fluid_water_acid_sheet.png",
    "墙面": "environment/tilesets/wall_2x2_autotile_sheet.png",
    "壁画": "environment/props/mural_shrimp_grant.png",
    "神龛": "environment/props/shrine_shrimp.png",
    "额外装饰": "environment/props/extra_props_decor_sheet.png",
    "第一幕远景": "environment/parallax/act1_mouth/bg_far.png",
    "口腔远景": "environment/parallax/act1_mouth/bg_far.png",
    "口腔中景": "environment/parallax/act1_mouth/bg_mid.png",
    "口腔近景": "environment/parallax/act1_mouth/bg_near.png",
    "胃袋远景": "environment/parallax/act2_stomach/bg_far.png",
    "胃袋中景": "environment/parallax/act2_stomach/bg_mid.png",
    "胃袋近景": "environment/parallax/act2_stomach/bg_near.png",
    "肺腔远景": "environment/parallax/act3_lung/bg_far.png",
    "肺腔中景": "environment/parallax/act3_lung/bg_mid.png",
    "肺腔近景": "environment/parallax/act3_lung/bg_near.png",
    "心脏远景": "environment/parallax/act4_heart/bg_far.png",
    "心脏中景": "environment/parallax/act4_heart/bg_mid.png",
    "心脏近景": "environment/parallax/act4_heart/bg_near.png",
    "大脑远景": "environment/parallax/act5_brain/bg_far.png",
    "大脑中景": "environment/parallax/act5_brain/bg_mid.png",
    "大脑近景": "environment/parallax/act5_brain/bg_near.png",
    "海岸远景": "environment/parallax/act6_requiem/bg_far.png",
    "海岸中景": "environment/parallax/act6_requiem/bg_mid.png",
    "海岸近景": "environment/parallax/act6_requiem/bg_near.png",
}


def load_cfg() -> dict:
    if CONFIG_PATH.is_file():
        try:
            return json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {}


def save_cfg(data: dict) -> None:
    try:
        CONFIG_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    except Exception:
        pass


def find_repo(explicit: str | None) -> Path:
    candidates: list[Path] = []
    if explicit:
        candidates.append(Path(explicit).expanduser())
    cfg = load_cfg()
    if cfg.get("repo"):
        candidates.append(Path(cfg["repo"]))
    for base in [Path.cwd(), Path(__file__).resolve()]:
        candidates.extend([base, *base.parents])
    home = Path.home()
    for sub in ("Workspace", "Desktop", "Documents", "Downloads", "Projects", "Code"):
        d = home / sub
        if d.is_dir():
            candidates.append(d)
            for child in d.iterdir():
                if child.is_dir():
                    candidates.append(child)
    seen = set()
    for c in candidates:
        rc = c.resolve()
        if rc in seen:
            continue
        seen.add(rc)
        if (rc / GODOT_REL / "project.godot").is_file():
            cfg["repo"] = str(rc)
            save_cfg(cfg)
            return rc
    raise RuntimeError("未能自动找到《鲸魂曲》工程目录，请用 --repo 指定工程根目录。")


def _is_godot_441(exe: Path) -> bool:
    if not exe.is_file():
        return False
    try:
        res = subprocess.run([str(exe), "--version"], capture_output=True, text=True, timeout=5)
        return res.returncode == 0 and res.stdout.strip().startswith("4.4.1.")
    except Exception:
        return False


def find_godot(repo: Path, explicit: str | None) -> Path:
    cfg = load_cfg()
    cands: list[Path] = []
    if explicit:
        cands.append(Path(explicit).expanduser())
    if cfg.get("godot"):
        cands.append(Path(cfg["godot"]))
    if os.environ.get("GODOT_BIN"):
        cands.append(Path(os.environ["GODOT_BIN"]).expanduser())
    local_cfg = repo / "01_正式开发/团队多人协作工具箱/美术贴图实机预览器/.local_godot_path.txt"
    if local_cfg.is_file():
        cands.append(Path(local_cfg.read_text(encoding="utf-8").strip()))
    if platform.system() == "Darwin":
        cands.extend([
            Path("/Users/zongyi/Applications/Godot-4.4.1.app/Contents/MacOS/Godot"),
            Path("/Applications/Godot.app/Contents/MacOS/Godot"),
            Path.home() / "Applications/Godot-4.4.1.app/Contents/MacOS/Godot",
        ])
    else:
        for name in ("Godot_v4.4.1-stable_win64.exe", "godot.exe", "godot4.exe"):
            cands.append(repo / GODOT_REL / name)
            cands.append(repo / name)
            w = shutil.which(name)
            if w:
                cands.append(Path(w))
        for d in (Path.home() / "Desktop", Path.home() / "Downloads", Path("C:/Program Files/Godot"), Path("D:/Godot")):
            if d.is_dir():
                for p in d.glob("*Godot*4.4.1*.exe"):
                    cands.append(p)
    for c in cands:
        if _is_godot_441(c):
            cfg["godot"] = str(c)
            save_cfg(cfg)
            return c
    raise RuntimeError("未找到 Godot 4.4.1 可执行文件，请设置 GODOT_BIN 或用 --godot 指定路径。")


def sandbox_dir(repo: Path) -> Path:
    return repo / ".art_preview_sandbox" / "godot_proj"


def _copy_if_changed(src: Path, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.is_file():
        s_st, d_st = src.stat(), dst.stat()
        if s_st.st_size == d_st.st_size and int(s_st.st_mtime) == int(d_st.st_mtime):
            return
    shutil.copy2(src, dst)


def ensure_sandbox(repo: Path, force_clean: bool = False) -> Path:
    src_proj = repo / GODOT_REL
    sbx = sandbox_dir(repo)
    if force_clean and sbx.parent.exists():
        shutil.rmtree(sbx.parent, ignore_errors=True)
    sbx.mkdir(parents=True, exist_ok=True)
    skip_dirs = {".git", ".godot", "__pycache__"}
    for item in src_proj.iterdir():
        if item.name in skip_dirs:
            continue
        dst_item = sbx / item.name
        if item.is_dir():
            for f in item.rglob("*"):
                if f.is_file() and "__pycache__" not in f.parts:
                    _copy_if_changed(f, dst_item / f.relative_to(item))
        elif item.is_file():
            _copy_if_changed(item, dst_item)
    # 复制已导入缓存加速首跑，后续按文件触发局部重导
    src_imp = src_proj / ".godot/imported"
    dst_imp = sbx / ".godot/imported"
    if src_imp.is_dir() and not dst_imp.exists():
        shutil.copytree(src_imp, dst_imp, dirs_exist_ok=True)
    return sbx


def mark_dirty(sbx: Path, asset_rel: str | None = None) -> None:
    dirty = sbx.parent / ".dirty"
    dirty.write_text("1", encoding="utf-8")
    if asset_rel:
        stem = Path(asset_rel).name
        imp_dir = sbx / ".godot/imported"
        if imp_dir.is_dir():
            for p in imp_dir.glob(f"{stem}*"):
                p.unlink(missing_ok=True)


def guess_role(name: str, w: int, h: int, has_alpha: bool) -> str:
    low = name.lower()
    if (w, h) == (48, 48):
        if any(k in low for k in ("z2", "骨", "bone")):
            return "48x48九宫格 -> 高度疑似 wall:bone (骨质壁)"
        if any(k in low for k in ("z3", "光", "smooth")):
            return "48x48九宫格 -> 高度疑似 wall:smooth (光滑骨质壁)"
        if any(k in low for k in ("2224", "粘", "黏", "mucus")):
            return "48x48九宫格 -> 高度疑似 wall:mucus (带粘液软肉壁)"
        if any(k in low for k in ("2223", "肉", "flesh")):
            return "48x48九宫格 -> 高度疑似 wall:flesh (软肉壁)"
        return "48x48九宫格 -> 墙面材质(wall:*) 或 河豚膨胀动画帧"
    if (w, h) == (320, 180):
        return "320x180 -> 整屏视差背景 (bg_far / bg_mid / bg_near)"
    if (w, h) == (320, 160):
        return "320x160 -> 完整 2x2 墙面图集 (wall_2x2_autotile_sheet.png)"
    if (w, h) in ((16, 16), (32, 32)):
        return f"{w}x{h} 单格图 -> 可能是道具(prop:*)、单格砖、或全新装饰物件(place)"
    if w >= h * 2 and h in (16, 24, 32, 48):
        return f"{w}x{h} 横排条带 -> 序列帧动画 ({max(1, w // h)} 帧) 或道具/精灵"
    return f"{w}x{h} ({'带透明底' if has_alpha else '无透明通道'}) -> 可直接摆拍进场景(place)或匹配同名资产"


def cmd_find_recent(args) -> None:
    dirs = [Path(d).expanduser() for d in args.dirs] if args.dirs else [
        Path.home() / "Desktop",
        Path.home() / "Downloads",
        Path.home() / "Pictures",
        Path.home() / "Documents",
    ]
    cutoff = time.time() - args.minutes * 60
    found = []
    for d in dirs:
        if not d.is_dir():
            continue
        for root, subdirs, files in os.walk(d):
            subdirs[:] = [s for s in subdirs if not s.startswith(".") and s not in ("node_modules", "__pycache__")]
            depth = len(Path(root).relative_to(d).parts)
            if depth > 2:
                subdirs[:] = []
            for fn in files:
                p = Path(root) / fn
                if p.suffix.lower() not in IMAGE_EXTS:
                    continue
                try:
                    st = p.stat()
                    if st.st_mtime < cutoff:
                        continue
                    with Image.open(p) as im:
                        w, h = im.size
                        rgba = im.convert("RGBA")
                        amin, _ = rgba.getchannel("A").getextrema()
                        has_alpha = amin < 255
                    found.append((st.st_mtime, p, w, h, has_alpha))
                except Exception:
                    continue
    found.sort(key=lambda x: x[0], reverse=True)
    out = []
    for mtime, p, w, h, has_alpha in found[:args.limit]:
        mins = round((time.time() - mtime) / 60, 1)
        out.append({
            "path": str(p),
            "size": f"{w}x{h}",
            "has_alpha": has_alpha,
            "age_minutes": mins,
            "guess": guess_role(p.name, w, h, has_alpha),
        })
    print(json.dumps({"count": len(out), "images": out}, ensure_ascii=False, indent=2))


def cmd_catalog(repo: Path, query: str) -> None:
    assets_root = repo / GODOT_REL / "assets"
    props_json = json.loads((assets_root / "environment/props/props_sheet.json").read_text(encoding="utf-8"))
    items = []
    for k, (idx, desc, sz, rec_room) in WALL_PANELS.items():
        items.append({"target": k, "label": desc, "size": "48x48(推荐)/16x16/160x80", "recommended_room": rec_room})
    for k, v in props_json["sprites"].items():
        r = v["frames"][0]["rect"]
        items.append({"target": f"prop:{k}", "label": v["label"], "size": f"{r[2]}x{r[3]} (共{len(v['frames'])}帧)", "recommended_room": "A1_01"})
    for p in sorted(assets_root.rglob("*.png")):
        rel = p.relative_to(assets_root).as_posix()
        with Image.open(p) as im:
            w, h = im.size
        items.append({"target": rel, "label": rel, "size": f"{w}x{h}", "recommended_room": "A1_01"})
    q = query.strip().lower()
    if q:
        alias_hit = ALIASES.get(query.strip(), "")
        items = [it for it in items if q in it["target"].lower() or q in it["label"].lower() or (alias_hit and alias_hit == it["target"])]
    print(json.dumps({"items": items[:40], "aliases_sample": list(ALIASES.keys())[:20]}, ensure_ascii=False, indent=2))


def remove_solid_bg(im: Image.Image, tol: int = 24) -> Image.Image:
    rgba = im.convert("RGBA")
    amin, _ = rgba.getchannel("A").getextrema()
    if amin < 250:
        return rgba
    w, h = rgba.size
    px = rgba.load()
    corners = [px[0, 0], px[w - 1, 0], px[0, h - 1], px[w - 1, h - 1]]
    bg = max(set(corners), key=corners.count)
    if sum(abs(c[k] - bg[k]) for c in corners for k in range(3)) > tol * 4 * 3:
        return rgba
    visited = set()
    q = deque([(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)])
    while q:
        x, y = q.popleft()
        if (x, y) in visited or not (0 <= x < w and 0 <= y < h):
            continue
        r, g, b, a = px[x, y]
        if abs(r - bg[0]) <= tol and abs(g - bg[1]) <= tol and abs(b - bg[2]) <= tol:
            visited.add((x, y))
            px[x, y] = (0, 0, 0, 0)
            q.extend([(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)])
    return rgba


def _slice_48_to_panel(src_im: Image.Image, panel_idx: int, official_sheet: Image.Image, target_sheet: Image.Image) -> None:
    offsets = ((0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1))
    def canon(m: int) -> int:
        for k in (1, 3, 5, 7):
            if not (m & (1 << (k - 1)) and m & (1 << ((k + 1) % 8))):
                m &= ~(1 << k)
        return m
    sq = {(x, y) for x in range(3) for y in range(3)}
    nine = [canon(sum(1 << k for k, (dx, dy) in enumerate(offsets) if (x + dx, y + dy) in sq)) for y in range(3) for x in range(3)]
    shapes = nine + [0] + sorted(set(map(canon, range(256))) - set(nine) - {0})
    places = [(x, y) for y in range(3) for x in range(3)]
    places += [(x, y) for y in range(5) for x in range(10) if (x, y) not in places]
    px0, py0 = 10 * (panel_idx % 2), 5 * (panel_idx // 2)

    if src_im.size == (160, 80):
        target_sheet.paste(src_im, (px0 * 16, py0 * 16))
        return
    if src_im.size == (16, 16):
        tiled = Image.new("RGBA", (48, 48))
        for gy in range(3):
            for gx in range(3):
                tiled.paste(src_im, (gx * 16, gy * 16))
        src_im = tiled
    if src_im.size != (48, 48):
        raise ValueError(f"墙面图尺寸需为 48x48、16x16 或 160x80，当前是 {src_im.size[0]}x{src_im.size[1]}")

    src = [[src_im.crop((cx * 16, cy * 16, (cx + 1) * 16, (cy + 1) * 16)) for cx in range(3)] for cy in range(3)]
    c0 = src[0][1].getpixel((8, 0))
    c1 = src[0][1].getpixel((8, 1))
    if c0[3] == 0:
        c0 = src[0][0].getpixel((1, 0)) if src[0][0].getpixel((1, 0))[3] > 0 else c1
    if c1[3] == 0:
        c1 = c0
    quads = ((0, 0, 6, 0, 7), (8, 0, 2, 0, 1), (0, 8, 6, 4, 5), (8, 8, 2, 4, 3))
    for i, mask in enumerate(shapes):
        ax, ay = places[i][0] + px0, places[i][1] + py0
        if i < 9:
            tile = src[i // 3][i % 3]
        else:
            tile = Image.new("RGBA", (16, 16))
            for qx, qy, hb, vb, db in quads:
                hh, vv, dd = bool(mask & (1 << hb)), bool(mask & (1 << vb)), bool(mask & (1 << db))
                sx = 1 if hh else (0 if qx == 0 else 2)
                sy = 1 if vv else (0 if qy == 0 else 2)
                tile.paste(src[sy][sx].crop((qx, qy, qx + 8, qy + 8)), (qx, qy))
                if hh and vv and not dd:
                    cx, cy = (0 if qx == 0 else 7), (0 if qy == 0 else 7)
                    nx, ny = (1 if qx == 0 else 6), (1 if qy == 0 else 6)
                    tile.putpixel((qx + cx, qy + cy), c0)
                    tile.putpixel((qx + nx, qy + cy), c1)
                    tile.putpixel((qx + cx, qy + ny), c1)
        target_sheet.paste(tile, (ax * 16, ay * 16))
    compat = official_sheet.crop(((px0 + 7) * 16, (py0 + 4) * 16, (px0 + 10) * 16, (py0 + 5) * 16))
    target_sheet.paste(compat, ((px0 + 7) * 16, (py0 + 4) * 16))


def _resolve_target(repo: Path, raw_target: str) -> str:
    t = raw_target.strip()
    if t.startswith(("wall:", "prop:")):
        return t
    if t in ALIASES:
        return ALIASES[t]
    assets_root = repo / GODOT_REL / "assets"
    props = json.loads((assets_root / "environment/props/props_sheet.json").read_text(encoding="utf-8"))["sprites"]
    for pk, pv in props.items():
        if t.lower() == pk or t == pv["label"]:
            return f"prop:{pk}"
    low = t.lower().lstrip("/")
    if low.startswith("assets/"):
        low = low[len("assets/"):]
    all_pngs = [p.relative_to(assets_root).as_posix() for p in sorted(assets_root.rglob("*.png"))]
    for rel in all_pngs:
        if rel.lower() == low or Path(rel).name.lower() == low or Path(rel).stem.lower() == low:
            return rel
    for k, v in ALIASES.items():
        if k in t:
            return v
    raise ValueError(f"找不到匹配素材 '{raw_target}'，请先运行 catalog --query 查询。")


def cmd_replace(repo: Path, args) -> None:
    sbx = ensure_sandbox(repo)
    target = _resolve_target(repo, args.target)
    im = Image.open(Path(args.image).expanduser()).convert("RGBA")
    if args.remove_bg:
        im = remove_solid_bg(im)
    assets_sbx = sbx / "assets"

    if target.startswith("wall:"):
        if target not in WALL_PANELS:
            raise ValueError(f"未知墙面槽位 {target}")
        panel_idx = WALL_PANELS[target][0]
        sheet_rel = "environment/tilesets/wall_2x2_autotile_sheet.png"
        sheet_path = assets_sbx / sheet_rel
        official_path = repo / GODOT_REL / "assets" / sheet_rel
        cur = Image.open(sheet_path).convert("RGBA")
        off = Image.open(official_path).convert("RGBA")
        _slice_48_to_panel(im, panel_idx, off, cur)
        cur.save(sheet_path)
        mark_dirty(sbx, sheet_rel)
        print(json.dumps({"ok": True, "mode": "wall_panel", "target": target, "sandbox_file": str(sheet_path)}, ensure_ascii=False))
        return

    if target.startswith("prop:"):
        pkey = target.split(":", 1)[1]
        meta = json.loads((assets_sbx / "environment/props/props_sheet.json").read_text(encoding="utf-8"))["sprites"][pkey]
        sheet_rel = "environment/props/props_sheet.png"
        sheet_path = assets_sbx / sheet_rel
        sheet = Image.open(sheet_path).convert("RGBA")
        frames = meta["frames"]
        for idx, f in enumerate(frames):
            rx, ry, rw, rh = f["rect"]
            src_cell = im
            if im.width >= rw * len(frames) and im.height == rh:
                src_cell = im.crop((idx * rw, 0, (idx + 1) * rw, rh))
            elif im.size != (rw, rh):
                src_cell = im.resize((rw, rh), Image.Resampling.NEAREST)
            sheet.paste((0, 0, 0, 0), (rx, ry, rx + rw, ry + rh))
            sheet.paste(src_cell, (rx, ry))
        sheet.save(sheet_path)
        mark_dirty(sbx, sheet_rel)
        print(json.dumps({"ok": True, "mode": "prop_slot", "target": target, "label": meta["label"], "frames": len(frames)}, ensure_ascii=False))
        return

    dst_path = assets_sbx / target
    with Image.open(dst_path) as orig:
        ow, oh = orig.size
    if im.size != (ow, oh):
        if args.mode == "stretch" or (args.mode == "auto" and (ow, oh) == (320, 180)):
            im = im.resize((ow, oh), Image.Resampling.NEAREST)
        elif args.mode == "fit" or args.mode == "auto":
            scale = min(ow / im.width, oh / im.height)
            nw, nh = max(1, int(round(im.width * scale))), max(1, int(round(im.height * scale)))
            resized = im.resize((nw, nh), Image.Resampling.NEAREST)
            canvas = Image.new("RGBA", (ow, oh), (0, 0, 0, 0))
            canvas.paste(resized, ((ow - nw) // 2, (oh - nh) // 2))
            im = canvas
    im.save(dst_path)
    mark_dirty(sbx, target)
    print(json.dumps({"ok": True, "mode": "whole_sheet", "target": target, "expected_size": f"{ow}x{oh}"}, ensure_ascii=False))


def _resolve_world(repo: Path, world_kind: str) -> Path:
    if world_kind == "showcase":
        return (repo / SHOWCASE_WORLD_REL).resolve()
    if world_kind == "formal":
        return (repo / FORMAL_WORLD_REL).resolve()
    p = Path(world_kind)
    return p.resolve() if p.exists() else (repo / FORMAL_WORLD_REL).resolve()


def _find_spawn_xy(repo: Path, room_id: str, world_path: Path) -> tuple[float, float]:
    wdoc = json.loads(world_path.read_text(encoding="utf-8"))
    for entry in wdoc.get("maps", []):
        tmj_path = world_path.parent / entry["fileName"]
        if not tmj_path.is_file():
            continue
        mdoc = json.loads(tmj_path.read_text(encoding="utf-8"))
        props = {p["name"]: p["value"] for p in mdoc.get("properties", [])}
        if props.get("id") != room_id:
            continue
        for layer in mdoc.get("layers", []):
            if layer.get("type") == "objectgroup":
                for obj in layer.get("objects", []):
                    if obj.get("type") == "Spawn" or obj.get("class") == "出生点":
                        return float(obj["x"]) + 40.0, float(obj["y"])
        return float(mdoc.get("width", 32)) * 8.0, float(mdoc.get("height", 18)) * 8.0
    return 256.0, 144.0


def cmd_place(repo: Path, args) -> None:
    sbx = ensure_sandbox(repo)
    im = Image.open(Path(args.image).expanduser()).convert("RGBA")
    if args.remove_bg:
        im = remove_solid_bg(im)
    ov_dir = sbx / ".preview_overlays"
    ov_dir.mkdir(parents=True, exist_ok=True)
    out_png = ov_dir / f"overlay_{int(time.time() * 1000)}.png"
    im.save(out_png)

    world_path = _resolve_world(repo, args.world)
    sx, sy = _find_spawn_xy(repo, args.room, world_path)
    px = args.x if args.x is not None else sx
    py = args.y if args.y is not None else sy
    layer_z = {"mid": -2, "behind": -1, "front": 1}.get(args.layer, -1)

    cfg_path = sbx / ".preview_overlays.json"
    items = json.loads(cfg_path.read_text(encoding="utf-8")) if cfg_path.is_file() else []
    if args.replace_room:
        items = [it for it in items if it.get("room") != args.room]
    entry = {
        "room": args.room,
        "image": str(out_png),
        "x": px,
        "y": py,
        "z_index": layer_z,
        "scale": args.scale,
        "frames": args.frames,
        "fps": args.fps,
        "glow_hex": args.glow or "",
        "glow_energy": args.glow_energy,
    }
    items.append(entry)
    cfg_path.write_text(json.dumps(items, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({"ok": True, "mode": "new_overlay", "entry": entry}, ensure_ascii=False, indent=2))


def _reimport_if_dirty(sbx: Path, godot: Path) -> None:
    dirty = sbx.parent / ".dirty"
    if dirty.is_file() or not (sbx / ".godot/imported").is_dir():
        res = subprocess.run([str(godot), "--headless", "--path", str(sbx), "--import"], capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError(f"沙盒重导资源失败:\n{res.stdout}\n{res.stderr}")
        dirty.unlink(missing_ok=True)


def cmd_shot(repo: Path, args) -> None:
    sbx = ensure_sandbox(repo)
    godot = find_godot(repo, args.godot)
    _reimport_if_dirty(sbx, godot)
    world_path = _resolve_world(repo, args.world)
    out_root = Path(args.out).expanduser() if args.out else (repo / ".art_preview_sandbox/shots")
    crts = ["1", "0"] if args.crt == "both" else [args.crt]
    outputs = {}
    for c in crts:
        sub = out_root / f"crt{c}"
        sub.mkdir(parents=True, exist_ok=True)
        cmd = [
            str(godot), "--path", str(sbx), "--script", "res://scripts/capture_formal_gallery.gd",
            "--", "--world", str(world_path), "--rooms", args.room, "--crt", c, "--out", str(sub),
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode != 0 or "GALLERY_CAPTURE_PASS" not in res.stdout:
            raise RuntimeError(f"截图失败 (crt={c}):\n{res.stdout}\n{res.stderr}")
        outputs[f"crt{c}"] = str(sub / f"{args.room}.png")
    print(json.dumps({"ok": True, "room": args.room, "world": str(world_path), "screenshots": outputs}, ensure_ascii=False, indent=2))


def cmd_play(repo: Path, args) -> None:
    sbx = ensure_sandbox(repo)
    godot = find_godot(repo, args.godot)
    _reimport_if_dirty(sbx, godot)
    world_path = _resolve_world(repo, args.world)
    env = os.environ.copy()
    sess = tempfile.mkdtemp(prefix="whale-art-play-")
    if platform.system() == "Windows":
        env["APPDATA"] = sess
    else:
        env["HOME"] = sess
    cmd = [
        str(godot), "--path", str(sbx), "--",
        f"--world-path={world_path.as_posix()}", f"--start-room={args.room}",
    ]
    proc = subprocess.Popen(cmd, env=env)
    print(json.dumps({"ok": True, "pid": proc.pid, "room": args.room, "world": str(world_path)}, ensure_ascii=False))


def main() -> None:
    ap = argparse.ArgumentParser(description="鲸魂曲全品类美术影子沙盒工具")
    ap.add_argument("--repo", help="工程根目录")
    ap.add_argument("--godot", help="Godot 4.4.1 可执行路径")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_find = sub.add_parser("find-recent", help="自动扫描桌面/下载/图片目录近期图片")
    p_find.add_argument("--minutes", type=int, default=360)
    p_find.add_argument("--limit", type=int, default=15)
    p_find.add_argument("--dirs", nargs="*")

    p_cat = sub.add_parser("catalog", help="查询游戏内素材目录与别名")
    p_cat.add_argument("--query", default="")

    sub.add_parser("init", help="初始化或增量同步影子沙盒")
    sub.add_parser("reset", help="清空影子沙盒并恢复默认")

    p_rep = sub.add_parser("replace", help="在沙盒中替换既有图集/墙面/单格道具")
    p_rep.add_argument("--target", required=True)
    p_rep.add_argument("--image", required=True)
    p_rep.add_argument("--mode", choices=("auto", "fit", "stretch"), default="auto")
    p_rep.add_argument("--remove-bg", action="store_true")

    p_plc = sub.add_parser("place", help="在沙盒任意房间摆拍全新素材")
    p_plc.add_argument("--image", required=True)
    p_plc.add_argument("--room", default="A1_01")
    p_plc.add_argument("--world", default="formal")
    p_plc.add_argument("--x", type=float)
    p_plc.add_argument("--y", type=float)
    p_plc.add_argument("--layer", choices=("mid", "behind", "front"), default="behind")
    p_plc.add_argument("--frames", type=int, default=1)
    p_plc.add_argument("--fps", type=float, default=6.0)
    p_plc.add_argument("--scale", type=float, default=1.0)
    p_plc.add_argument("--glow", default="")
    p_plc.add_argument("--glow-energy", type=float, default=0.55)
    p_plc.add_argument("--remove-bg", action="store_true")
    p_plc.add_argument("--replace-room", action="store_true")

    p_shot = sub.add_parser("shot", help="截取沙盒真实游戏实机图")
    p_shot.add_argument("--room", default="A1_01")
    p_shot.add_argument("--world", default="formal")
    p_shot.add_argument("--crt", choices=("both", "0", "1"), default="both")
    p_shot.add_argument("--out")

    p_play = sub.add_parser("play", help="拉起沙盒 Godot 窗口直接进房试玩")
    p_play.add_argument("--room", default="A1_01")
    p_play.add_argument("--world", default="formal")

    args = ap.parse_args()
    if args.cmd == "find-recent":
        cmd_find_recent(args)
        return
    repo = find_repo(args.repo)
    if args.cmd == "catalog":
        cmd_catalog(repo, args.query)
    elif args.cmd == "init":
        sbx = ensure_sandbox(repo)
        print(json.dumps({"ok": True, "sandbox": str(sbx)}, ensure_ascii=False))
    elif args.cmd == "reset":
        sbx = ensure_sandbox(repo, force_clean=True)
        print(json.dumps({"ok": True, "reset": str(sbx)}, ensure_ascii=False))
    elif args.cmd == "replace":
        cmd_replace(repo, args)
    elif args.cmd == "place":
        cmd_place(repo, args)
    elif args.cmd == "shot":
        cmd_shot(repo, args)
    elif args.cmd == "play":
        cmd_play(repo, args)


if __name__ == "__main__":
    main()



