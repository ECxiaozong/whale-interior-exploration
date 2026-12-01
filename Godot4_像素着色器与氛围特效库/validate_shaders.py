"""Audit the gallery package. Optionally run it through the Godot 4.4.1 frontend."""
import argparse
import ast
from pathlib import Path
import re
import subprocess
import sys

sys.dont_write_bytecode = True
import numpy as np
from PIL import Image

from review.render_overview import CATALOG, IMAGE_Y, OUTPUT, ROOT, origin, pair

NAMES = """
01_deepsea_caustics_godrays
02_gastric_acid_surface_glow
03_lung_wind_stream_distort
04_heart_organ_pulse_vignette
05_brain_mirror_water_reflection
06_whale_ghost_spectral_aura
07_hitstop_flash_and_pixel_outline
08_coast_sunrise_bloom_palette
""".split()
DECLARATION = re.compile(
    r"^uniform\s+(\w+)\s+(\w+)\s*(?::\s*hint_range\(([^)]*)\))?\s*=\s*([^;]+);$",
    re.MULTILINE,
)
TABLE_ROW = re.compile(r"^\| `([\w]+)` \| `(\w+)` \| `([^`]+)` \| `([^`]+)` \| ([^|]+) \|$", re.M)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def resolve(uri):
    path = (ROOT / uri.removeprefix("res://")).resolve()
    require(path.is_relative_to(ROOT) and path.is_file(), f"Broken or external reference {uri}")
    return path


def shader_uniforms(name, readme):
    source = (ROOT / "shaders" / (name + ".gdshader")).read_text(encoding="utf-8")
    code = re.sub(r"//[^\n]*|/\*.*?\*/", "", source, flags=re.S)
    require("/*" not in code and "*/" not in code, f"{name} has an unclosed comment")
    stack = []
    for char in code:
        if char in "([{":
            stack.append(char)
        elif char in ")]}":
            require(stack and stack.pop() == {")": "(", "]": "[", "}": "{"}[char], f"{name} mismatched {char}")
    require(not stack, f"{name} unclosed {stack}")
    require(re.findall(r"\bshader_type\s+(\w+)\s*;", code) == ["canvas_item"], name + " shader type")
    require(len(re.findall(r"void\s+fragment\s*\(\s*\)\s*\{", code)) == 1 and
            re.search(r"\bCOLOR\s*=", code) and "texelFetch(" in code and "floor(UV * dims)" in code,
            name + " fragment or source grid")
    fields = DECLARATION.findall(code)
    notes = re.findall(r"^// @uniform (\w+) — (.+)$", source, re.M)
    keys = [key for _, key, _, _ in fields]
    require(len(re.findall(r"\buniform\b", code)) == len(fields) == len(set(keys)) > 0, name + " declarations")
    require([k for k, _ in notes] == keys, name + " @uniform comments")
    marker = f"`{name}.gdshader`"
    require(readme.count(marker) == 1, name + " README section")
    section = re.split(r"\n#{2,3} ", readme.split(marker)[1], maxsplit=1)[0]
    expected = [(key, typ, default.strip(), hint or "—", note)
                for (typ, key, hint, default), (_, note) in zip(fields, notes)]
    require(TABLE_ROW.findall(section) == expected, name + " README uniform mismatch")
    return {key: (hint, default) for _, key, hint, default in fields}


def check_paths():
    refs = set()
    paths = [ROOT / "project.godot", ROOT / "README.md"]
    for folder in ("shaders", "scenes", "tests"):
        paths.extend(p for p in (ROOT / folder).rglob("*") if p.suffix in {".tscn", ".gdshader", ".gd", ".json", ".tres"})
    for path in paths:
        refs.update(re.findall(re.escape("res://") + r"""[^\s"'‘’`<>()[\]{},;]+""", path.read_text(encoding="utf-8")))
    # Python also owns a literal resource path for launching the runtime probe.
    # Catalog-backed f-strings are resolved in the per-plate checks below.
    for script in (ROOT / "validate_shaders.py", ROOT / "review/render_overview.py"):
        tree = ast.parse(script.read_text(encoding="utf-8"))
        fragments = {id(part) for node in ast.walk(tree) if isinstance(node, ast.JoinedStr)
                     for part in node.values}
        for node in ast.walk(tree):
            if isinstance(node, ast.Constant) and isinstance(node.value, str) and id(node) not in fragments:
                if node.value.startswith("res://") and len(node.value) > len("res://"):
                    refs.add(node.value)
    for uri in sorted(refs):
        resolve(uri)
    return len(refs)


def static_check():
    names = [p.stem for p in sorted((ROOT / "shaders").glob("*.gdshader"))]
    require(names == NAMES and len(CATALOG) == 8, "Shader set or plate count")
    refs = check_paths()
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    textures = set()
    with Image.open(OUTPUT) as png:
        require(png.size == (1920, 1080) and png.format == "PNG", "Overview size or format")
        artwork = np.asarray(png.convert("RGB"))
    for i, (name, plate) in enumerate(zip(names, CATALOG)):
        fields = shader_uniforms(name, readme)
        require(plate["shader"] == f"res://shaders/{name}.gdshader", name + " gallery order")
        hint, default = fields[plate["control"]]
        lo, hi = map(float, hint.split(","))
        require(lo == 0 and hi == plate["max"] and float(default) == plate["value"], name + " slider")
        roles = {layer[3] for layer in plate["layers"]}
        expected_roles = {5: {"base", "head", "body"}, 6: {"base", "hero", "prop"}}.get(i, {"base"})
        require(roles == expected_roles, name + " missing material roles")
        for uri, _, _, role in plate["layers"]:
            path = resolve(uri)
            textures.add(path)
            with Image.open(path) as im:
                require(im.format == "PNG" and im.mode == "RGBA", f"RGBA texture required: {path.name}")
                if role != "base":
                    alpha_box = im.getchannel("A").getbbox()
                    require(alpha_box and min(alpha_box[:2]) >= 2 and
                            alpha_box[2] <= im.width - 2 and alpha_box[3] <= im.height - 2,
                            f"Sprite guard band: {path.name}")
        x, y = origin(i)
        samples = []
        for offset, reference in zip((0, 226), pair(i)):
            patch = artwork[y + IMAGE_Y:y + IMAGE_Y + 232, x + offset:x + offset + 222]
            require(len(np.unique(patch.reshape(-1, 3), axis=0)) > 12, name + " blank art")
            require(np.array_equal(patch, np.asarray(reference)), name + " source/effect witness mismatch")
            samples.append(patch[::2, ::2].astype(int))
        diff = np.abs(samples[1] - samples[0]).max(axis=2)
        changed = (diff >= 3).mean()
        require(changed >= .01, name + " insufficient changed source pixels")
        print(f"  {name[:2]}  {len(fields)} uniforms   |   {changed:.1%} of sampled texels changed")
    require(textures == set((ROOT / "assets").glob("*.png")), "Unused / missing gallery assets")
    print(f"STATIC_SHADERS_PASS   8 shaders   |   {refs} resource paths   |   {len(textures)} PNG assets", flush=True)


BAD_LOG = re.compile(
    r"(?im)^\s*(?:(?:SCRIPT|SHADER|USER) )?ERROR\s*:|shader compilation failed|"
    r"ObjectDB instances leaked|resources still in use|\bRID\w*\b[^\n]*\bleak|\bleak\w*\b[^\n]*\bRID\w*"
)


def run_engine(binary):
    exe = str(Path(binary).expanduser().resolve(strict=True))

    def checked(args):
        result = subprocess.run([exe, *args], cwd=ROOT, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, errors="replace", timeout=150)
        if result.returncode or BAD_LOG.search(result.stdout):
            log = result.stdout.replace("GODOT_SHADERS_PASS", "[pre-exit marker withheld]")
            raise ValueError(f"Godot {' '.join(args)} exited {result.returncode}\n{log}")
        return result.stdout

    version = checked(["--headless", "--version"]).strip()
    require(re.match(r"^4\.4\.1(?:[.\s-]|$)", version), f"Expected Godot 4.4.1, got {version!r}")
    checked(["--headless", "--path", str(ROOT), "--import"])
    output = checked(["--headless", "--verbose", "--path", str(ROOT), "--script", "res://tests/verify_shaders.gd"])
    require("GODOT_SHADERS_PASS" in output.splitlines(), "Missing Godot success marker\n" + output)
    print(f"GODOT_SHADERS_PASS   {version}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", metavar="BINARY", help="Run the Godot 4.4.1 headless acceptance test")
    args = parser.parse_args()
    try:
        static_check()
        if args.godot:
            run_engine(args.godot)
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        sys.exit(f"VALIDATION_FAILED: {error}")
