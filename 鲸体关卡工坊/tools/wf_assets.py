"""Load the shared on-disk asset library and optional browser overrides."""
import base64
from copy import deepcopy
from io import BytesIO
from pathlib import Path

from wf_project import ROOT, read_json, write_json

ASSETS = ROOT / "assets"
PNG_URL = "data:image/png;base64,"


def load_assets(override_path=None):
    manifest = read_json(ASSETS / "manifest.json")
    overrides = {}
    if override_path is not None:
        data = read_json(override_path)
        legacy = data.get("format") == "whaleforge-pack" and data.get("base") in (
            "ooo-study", "whitebox", "custom-whale",
        ) if isinstance(data, dict) else False
        if not isinstance(data, dict) or data.get("version") != 1 or (
            data.get("format") != "whaleforge-assets" and not legacy
        ) or not isinstance(data.get("slots"), dict):
            raise ValueError("覆盖包格式无效")
        for key, url in data["slots"].items():
            if key not in manifest["slots"] and legacy:
                continue
            if key not in manifest["slots"] or not isinstance(url, str) or not url.startswith(PNG_URL):
                raise ValueError(f"无效的 PNG 槽位 {key}")
            raw = base64.b64decode(url[len(PNG_URL):], validate=True)
            from PIL import Image
            with Image.open(BytesIO(raw), formats=["PNG"]) as im:
                im.verify()
            overrides[key] = raw
    return manifest, overrides


def sprite_file(manifest, overrides, key):
    if key in overrides:
        return BytesIO(overrides[key])
    return ASSETS / manifest["slots"][key]["path"]


def export_assets(directory, manifest, overrides):
    out = deepcopy(manifest)
    paths = {out["atlas"]: (ASSETS / out["atlas"]).read_bytes()}
    for key, slot in out["slots"].items():
        path = slot["path"]
        if key in overrides:
            slot["source"] = "art"
            paths[path] = overrides[key]
        else:
            paths[path] = (ASSETS / path).read_bytes()
    for path, content in paths.items():
        target = Path(directory) / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)
    write_json(Path(directory) / "manifest.json", out)
