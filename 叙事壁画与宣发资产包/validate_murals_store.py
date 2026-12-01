"""Validate the Whale Requiem PNG delivery. Requires Python 3 and Pillow."""
import argparse
import hashlib
import math
import struct
import sys
from pathlib import Path

from PIL import Image, ImageStat


def manifest():
    acts = (
        "swallowed_harmony", "shrimp_sacrifice", "puffer_ascent",
        "octopus_anchor", "mirror_truth", "requiem_liberation",
    )
    expected = {
        f"murals/mural_{i:02}_{act}.png": (1280, 720)
        for i, act in enumerate(acts, 1)
    }
    for stem, size in (
        ("steam_library_hero", (3840, 1240)),
        ("steam_header_capsule", (920, 430)),
        ("steam_main_capsule", (1232, 706)),
        ("itch_cover", (630, 500)),
        ("social_og_card", (1200, 630)),
    ):
        w, h = size
        expected[f"store_capsules/{stem}_{w}x{h}.png"] = size
    expected["00_壁画与宣发总览画册.png"] = (1920, 1080)
    return expected


def check(path, size, store):
    length = path.stat().st_size
    if not 1024 <= length <= 32 * 1024**2:
        raise ValueError(f"package size outside 1 KiB–32 MiB ({length} bytes)")
    with path.open("rb") as data:
        if data.read(16) != b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR":
            raise ValueError("invalid PNG signature or IHDR")
        w, h, bits, color = struct.unpack(">IIBB", data.read(10))
        if (w, h) != size or bits != 8 or color not in ((2,) if store else (2, 6)):
            raise ValueError(f"unexpected IHDR {w}x{h}, depth {bits}, color type {color}")
        data.seek(-12, 2)
        if data.read() != b"\x00\x00\x00\x00IEND\xaeB\x60\x82":
            raise ValueError("missing final IEND or trailing data")
    with Image.open(path) as im:
        im.verify()  # Verify PNG chunk checksums before reopening for full decoding.
    with Image.open(path) as im:
        if im.n_frames != 1 or im.format != "PNG":
            raise ValueError("expected a single-frame PNG")
        im.load()
        if im.mode not in (("RGB",) if store else ("RGB", "RGBA")):
            raise ValueError(f"unsupported decoded mode {im.mode}")
        if store and "transparency" in im.info:
            raise ValueError("store artwork must be opaque RGB")
        rgba = im.convert("RGBA")
        visible = Image.new("RGB", im.size, (16, 22, 36))
        visible.paste(rgba, mask=rgba.getchannel("A"))
        sample = visible.resize((128, 72), Image.Resampling.BOX)
        rms = math.sqrt(sum(v*v for v in ImageStat.Stat(sample).stddev) / 3)
        # The most frequent flat color may cover a large area, but not the entire scene.
        flat = max(count for count, _ in sample.getcolors(128*72)) / (128*72)
        if rms < 7 or flat > .985:
            raise ValueError(f"visually empty (RGB σ={rms:.1f}, flat={flat:.1%})")
        digest = hashlib.sha256(visible.tobytes()).digest()
        return (f"{w}×{h}  {bits}-bit {im.mode}  {length:>9,} B  σ={rms:.1f}", digest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=Path(__file__).resolve().parent)
    root = parser.parse_args().directory
    expected = manifest()
    files = {p.relative_to(root).as_posix() for p in root.rglob("*")
             if p.is_file() and p.suffix.lower() == ".png"}
    errors = []
    for name in sorted(files - expected.keys()):
        errors.append(f"unexpected PNG: {name}")
    seen = {}
    passed = 0
    for name, size in expected.items():
        try:
            report, digest = check(root/name, size, name.startswith("store_capsules/"))
            if digest in seen:
                raise ValueError(f"identical decoded artwork to {seen[digest]}")
            seen[digest] = name
            print(f"PASS  {report}  {name}")
            passed += 1
        except (OSError, ValueError, SyntaxError, struct.error) as exc:
            errors.append(f"{name}: {exc}")
    for error in errors:
        print(f"FAIL  {error}", file=sys.stderr)
    print(f"{passed}/{len(expected)} expected PNGs passed; {len(files)} PNGs found; {len(errors)} error(s).")
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
