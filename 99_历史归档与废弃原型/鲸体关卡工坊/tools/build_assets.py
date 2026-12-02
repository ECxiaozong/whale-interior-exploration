#!/usr/bin/env python3
"""Initialize the single library from the existing local study pack."""
import json
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
LEGACY = ROOT / "packs" / "ooo-study"
LOCAL_SPRITES = ROOT.parents[1] / "ooo-reverse" / "dump" / "Sprites"
LOCAL_ATLAS = ROOT.parent / "地图编辑器" / "assets" / "ooo-tileset.png"
LOCAL_NAMES = dict(zip(
    "hippo_idle puffer exit checkpoint checkpoint_corrupt spike breakable pressure_plate pressure_plate_on "
    "gate candle teeth_up teeth_down bg_eye deco_torch deco_mushroom deco_vine deco_lamp bone_box salt_block "
    "bone_plug acid_bubble".split(),
    "sPlayerIdle sBombBalloon sWarpDoorIdle sCheckPointActiveIdle sErrorCheckPoint sSpikeIdle sBreakWallIdle "
    "sSwitchOffIdle sSwitchOnIdle sSwitchDoorUp sCandle sUpTeeth sDownTeeth sBigBirdEye sTorch sGlowMushroom "
    "sGlowVine sPendantLamp sBombHako sBombEgg sKeyIdle sAcidBubble".split(),
))

# Slot, UI label, category, suggested transparent PNG size, placement.
SLOTS = [
    ("hippo_idle", "主角", "角色", "16×16", "出生点与普通形态，透明留边尽量少"),
    ("puffer", "河豚", "角色", "24×24", "主角膨胀形态，底部对齐脚底"),
    ("exit", "出口", "实体", "16×32", "门洞，底部对齐，四周留透明"),
    ("checkpoint", "存档点", "实体", "16×32", "普通存档点"),
    ("checkpoint_corrupt", "腐化存档点", "实体", "16×32", "腐化状态的存档点"),
    ("spike", "尖刺", "实体", "16×16", "画成朝上，程序负责旋转"),
    ("breakable", "脆岩", "地形", "16×16", "单格脆岩"),
    ("pressure_plate", "压板", "实体", "16×16", "未按下，踏板画在底部"),
    ("pressure_plate_on", "压板亮起", "实体", "16×16", "按下及延时状态，与普通压板对齐"),
    ("gate", "机关门", "实体", "16×16", "沿竖直方向重复拼接"),
    ("candle", "蜡烛", "装饰", "16×24", "祭坛蜡烛及背景蜡烛，共用一张"),
    ("teeth_up", "下颚牙齿", "实体", "32×16", "牙尖朝上"),
    ("teeth_down", "上颚牙齿", "实体", "32×16", "牙尖朝下"),
    ("bg_eye", "背景巨眼", "装饰", "32×32", "画眼眶及眼白，瞳孔由程序绘制"),
    ("deco_torch", "火把", "装饰", "16×16", "壁面火把"),
    ("deco_mushroom", "蘑菇", "装饰", "16×16", "贴地发光蘑菇"),
    ("deco_vine", "藤蔓", "装饰", "16×48", "自上向下垂挂"),
    ("deco_lamp", "吊灯", "装饰", "16×48", "自上向下垂挂"),
    ("bone_box", "硬骨箱", "实体", "16×16", "一格可推拉箱"),
    ("salt_block", "可溶盐块", "实体", "16×16", "一格可溶解盐块"),
    ("bone_plug", "骨刺栓", "实体", "16×32", "章鱼触腕拔除的骨栓"),
    ("float_platform", "漂浮板", "实体", "48×16", "靠上对齐，横向随浮板宽度缩放"),
    ("acid_bubble", "消化液气泡", "特效", "8×8", "消化液表面与池内的气泡"),
]

CROPS = {
    "hippo_idle": [7, 15, 18, 16],
    "puffer": [4, 7, 17, 17],
    "bone_box": [4, 8, 15, 15],
    "salt_block": [4, 7, 16, 16],
    "candle": [11, 5, 10, 22],
    "checkpoint": [17, 9, 12, 22],
}


def main():
    manifest_path = ASSETS / "manifest.json"
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {
        "tileSize": 16, "atlas": "tileset.png", "slots": {},
    }
    slots = manifest["slots"]
    sources = {manifest["atlas"]: LOCAL_ATLAS}
    for key, label, category, _, _ in SLOTS:
        slot = slots.setdefault(key, {
            "path": f"sprites/{key}.png", "label": label, "category": category,
            "source": "ooo" if key in LOCAL_NAMES else "ai",
        })
        if slot["source"] == "ooo" and key in LOCAL_NAMES:
            if key in CROPS:
                slot.setdefault("studyCrop", CROPS[key])
            sources[slot["path"]] = LOCAL_SPRITES / (LOCAL_NAMES[key] + "_0.png")
        elif not (ASSETS / slot["path"]).is_file():
            raise SystemExit(f'缺少已替换的素材，请恢复 assets/{slot["path"]}')
    missing = {path: LEGACY / path if (LEGACY / path).is_file() else source
               for path, source in sources.items() if not (ASSETS / path).is_file()}
    unavailable = [str(source) for source in missing.values() if not source.is_file()]
    if unavailable:
        raise SystemExit("素材缺失，请恢复已有的本地素材文件：\n" + "\n".join(unavailable))
    for path, source in missing.items():
        target = ASSETS / path
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    spec = """# 鲸体素材规格

将透明背景 PNG 拖入工坊「素材库」对应的槽位。尺寸是绘制参考，实体大小和碰撞范围以地图的格坐标为准。贴图通常底部对齐，漂浮板、自动布置的藤蔓和吊灯顶部对齐。一个槽位可以单独还原，也可用覆盖包 JSON 批量交接。

磁盘替换请沿用文件名，将 `manifest.json` 的对应 `source` 标为 `art`（正式美术）或 `ai`（AI 占位）。浏览器替换会自动标为正式美术，可用导出的覆盖包同步给 CLI。软肉壁、硬骨壁和单向台共用 `tileset.png`，每格 16×16 像素，整张图为 624×384 像素，沿用 39 列索引。地形替换应保留原有格位。

| PNG（位于 `sprites/`） | 用途 | 建议尺寸（像素） | 绘制要求 |
| --- | --- | --- | --- |
"""
    for key, label, _, size, usage in SLOTS:
        spec += f"| `{key}.png` | {label} | {size} | {usage} |\n"
    (ASSETS / "README_给美术的素材规格.md").write_text(spec)
    print(f"OK: assets/ contains the atlas and {len(SLOTS)} slots ({len(missing)} initialized)")


if __name__ == "__main__":
    main()
