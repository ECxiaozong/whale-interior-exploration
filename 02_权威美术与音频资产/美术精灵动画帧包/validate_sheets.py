"""Verify the shipped sprite atlases and projection proof. Requires Python and Pillow."""
from pathlib import Path
import json
import math
import struct
import zlib

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parent
MIDNIGHT = (7, 11, 30)
# Independent delivery specification. Each action has a count, FPS and looping flag.
SHEETS = {
    "hippo_base_sheet": (32, 6, [
        ("idle", 4, 6, True), ("walk", 6, 10, True),
        ("jump_fall_land", 4, 10, False), ("push", 4, 8, True),
        ("eat_orange", 4, 6, False), ("hurt", 2, 12, False),
    ]),
    "hippo_puffer_sheet": (48, 4, [
        ("inflate", 3, 9, False), ("float_glide", 4, 6, True),
        ("spike_poke", 2, 12, False),
    ]),
    "shrimp_claw_vfx_sheet": (48, 4, [
        ("claw_flash", 4, 16, False), ("muzzle_ring", 4, 16, False),
    ]),
    "octopus_hat_cling_sheet": (32, 4, [
        ("hat_pop", 3, 8, False), ("wall_cling_climb", 4, 8, True),
        ("pull_box", 4, 8, True),
    ]),
}
POSTER = "00_全套动画帧总览检视图.png"
# Left edge, top edge of action rows, width, label width, row height, zoom, lanes.
PROOF_LAYOUT = {
    "hippo_base_sheet": (48, 205, 990, 197, 76, 2, 6),
    "hippo_puffer_sheet": (1082, 205, 790, 180, 152, 3, 4),
    "shrimp_claw_vfx_sheet": (48, 734, 990, 197, 141, 3, 4),
    "octopus_hat_cling_sheet": (1082, 734, 790, 180, 94, 2, 4),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_png(name, size, mode):
    path = ROOT / name
    blob = path.read_bytes()
    require(blob[:8] == b"\x89PNG\r\n\x1a\n", f"{name} invalid PNG signature")
    pos = 8
    chunks = []
    while pos < len(blob):
        length = struct.unpack_from(">I", blob, pos)[0]
        end = pos + length + 12
        require(end <= len(blob), f"{name} truncated chunk")
        kind = blob[pos + 4:pos + 8]
        stored_crc = struct.unpack_from(">I", blob, end - 4)[0]
        require(zlib.crc32(blob[pos + 4:end - 4]) == stored_crc, f"{name} invalid CRC")
        chunks.append(kind)
        pos = end
        if kind == b"IEND":
            break
    require(pos == len(blob) and chunks[0] == b"IHDR" and chunks[-1] == b"IEND"
            and b"IDAT" in chunks, f"{name} incomplete PNG or trailing data")
    require(blob[24:26] == bytes([8, 6 if mode == "RGBA" else 2]), f"{name} invalid IHDR")
    with Image.open(path) as source:
        source.verify()
    with Image.open(path) as source:
        source.load()
        require(source.mode == mode and source.size == size, f"{name} incorrect size or mode")
        return source.copy()


def compare_proof(poster, stem, row, column, frame):
    left, top, width, labels, height, zoom, lanes = PROOF_LAYOUT[stem]
    side = frame.width * zoom
    x = left + labels + round((column + 0.5) * (width - labels) / lanes) - side // 2
    y = top + height * row + height // 2 - side // 2
    capture = poster.crop((x, y, x + side, y + side))
    sprite = frame.resize((side, side), Image.Resampling.NEAREST)
    difference = ImageChops.difference(capture, sprite.convert("RGB"))
    visible_difference = Image.new("RGB", sprite.size)
    visible_difference.paste(difference, mask=sprite.getchannel("A"))
    require(visible_difference.getbbox() is None, f"{stem} overview differs at row {row} col {column}")


def check_sheet(stem, cell, cols, actions, poster):
    rows = len(actions)
    size = (cell * cols, cell * rows)
    atlas = read_png(stem + ".png", size, "RGBA")
    meta = json.loads((ROOT / (stem + ".json")).read_text(encoding="utf-8"))
    is_vfx = stem == "shrimp_claw_vfx_sheet"
    anchor = [cell // 2, cell // 2 if is_vfx else cell - 1]
    fields = {"image": stem + ".png", "size": list(size), "rows": rows, "columns": cols,
              "cell_size": [cell, cell], "anchor_px": anchor, "origin": "top_left", "units": "pixels"}
    require(all(meta[key] == val for key, val in fields.items()), stem + " grid metadata mismatch")
    alpha_values = {entry[1] for entry in atlas.getchannel("A").getcolors(256)}
    require(alpha_values == {0, 255}, stem + " alpha must be binary")
    require(set(meta["animations"]) == {a[0] for a in actions}, stem + " action keys")
    frame_count = 0
    for row, (action, count, fps, loop) in enumerate(actions):
        anim = meta["animations"][action]
        require((anim["row"], len(anim["frames"]), anim["fps"], anim["loop"])
                == (row, count, fps, loop), action + " incorrect timeline")
        distinct = set()
        for col in range(cols):
            x, y = cell * col, cell * row
            frame = atlas.crop((x, y, x + cell, y + cell))
            alpha = frame.getchannel("A")
            bounds = alpha.getbbox()
            if col >= count:
                require(bounds is None, action + " data in unused cell")
                continue
            descriptor = anim["frames"][col]
            require(descriptor["rect"] == [x, y, cell, cell] and descriptor["anchor_px"] == anchor,
                    f"{action} invalid frame geometry {col}")
            require(bounds is not None and alpha.getextrema() == (0, 255), f"{action} blank or filled cell")
            if not is_vfx:
                bottom = anchor[1]
                # The base redraw leaves one extra pixel of ground clearance,
                # except for the stretched first hurt pose.
                if stem == "hippo_base_sheet" and (action, col) != ("hurt", 0):
                    bottom -= 1
                require(bounds[3] == bottom, f"{action} frame {col} foot baseline")
            else:
                for py in range(cell):
                    for px in range(cell):
                        if alpha.getpixel((px, py)):
                            radius = math.hypot(px + 0.5 - anchor[0], py + 0.5 - anchor[1])
                            require(radius < cell / 2, f"{action} rotation clearance")
            if action in ("push", "pull_box", "wall_cling_climb"):
                contact = 30 if stem == "hippo_base_sheet" else 31
                require(bounds[2] == contact, action + " right contact plane")
            compare_proof(poster, stem, row, col, frame)
            distinct.add(frame.tobytes())
            frame_count += 1
        require(len(distinct) == count, action + " duplicated pose")
    if is_vfx:
        require(meta["aim_steps"] == 8 and meta["recoil_degrees"] == 180, "aim metadata")
        for alias, indices in (("ring_air", [0, 1]), ("ring_solid", [2, 3])):
            require(meta["subclips"][alias] == {"source": "muzzle_ring", "indices": indices}, alias)
    if stem == "octopus_hat_cling_sheet":
        require(meta["hat_overlay"]["rect"] == [43, 0, 8, 6], "hat crop")
        require(meta["ceiling_walk"]["scale"] == [1, -1], "ceiling scale")
        hat = atlas.crop((43, 0, 51, 6)).getchannel("A")
        require(hat.getextrema() == (0, 255), "empty hat overlay")
    print(f"PASS  {stem:<25} {size[0]}×{size[1]}  {len(actions)} actions  {frame_count} frames")
    return frame_count


def main():
    expected = {stem + ".png" for stem in SHEETS} | {POSTER}
    require({p.name for p in ROOT.glob("*.png")} == expected, "unexpected or missing PNG")
    poster = read_png(POSTER, (1920, 1080), "RGB")
    require(max(poster.getcolors(poster.width * poster.height))[1] == MIDNIGHT, "overview background")
    frames = sum(check_sheet(stem, *config, poster) for stem, config in SHEETS.items())
    print(f"PASS  5 PNGs, 4 JSONs, 14 actions, {frames} unique action frames checked against overview")


if __name__ == "__main__":
    main()
