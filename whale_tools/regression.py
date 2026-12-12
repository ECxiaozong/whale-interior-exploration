"""比较正式世界已登记的设计问题。不修改、豁免或降级原检查结果。"""
from collections import Counter
from pathlib import Path
import re

import build_tiled_mechanisms as art
from validate_room_design import scan
from . import storage, intent
from .room import Room
from .world import world

BASELINE = Path(__file__).with_name("known_issues.json")


def issues():
    current = []
    tiles = {art.tile_sample(tile): tile for tile in storage.read(art.SHEET)["tiles"]}
    for report in scan(world().path):
        rid = report.rid or report.path.name
        current.extend(f"{rid} | {level} | {msg}" for level, messages in [
                       ("error", report.errors), ("warning", report.warnings)] for msg in messages)
        if report.path.suffix == ".tmj" and report.path.is_file():
            if report.path.with_suffix(".intent.json").exists():
                try:
                    errors = intent.issues(Room(rid))
                except (ValueError, KeyError, TypeError, OSError) as error:
                    errors = [str(error)]
                current.extend(f"{rid} | intent | {e}" for e in errors)
            doc = storage.read(report.path)
            for instance, obj, sample in art.room_objects(report.path, doc):
                if sample and not obj.get("gid") and art.preview_tile(sample, tiles):
                    current.append(f"{rid} | no_gid | {sample[0]}#{instance['id']}")
    return sorted(current)


def category(issue):
    message = issue.split(" | ", 2)[-1]
    rule = re.search(r"\bG[0-9]{2}\b", message)
    if rule:
        return rule[0]
    for name in ("临界台", "开放面积", "薄框", "镜头"):
        if name in message:
            return name
    return "其他"


def compare(*, details=False):
    before = Counter(storage.read(BASELINE))
    now = Counter(issues())
    added, resolved = now-before, before-now
    result = dict(passed=not added, existing=sum((now & before).values()),
                added=sorted(added.elements()), resolved=sorted(resolved.elements()))
    if details:
        existing = sorted((now & before).elements())
        result["by_category"] = dict(Counter(map(category, existing)))
        result["by_room"] = dict(Counter(row.split(" | ")[0] for row in existing))
    return result
