"""Offline acceptance for the shipped assets. Use --godot to run the 4.4.1 engine probe."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import tokenize
from io import StringIO
import xml.etree.ElementTree as ET

from PIL import Image
import numpy as np
from colorblind_audit import build_audit as audit

ROOT = Path(__file__).resolve().parent
ADDON = ROOT / 'godot_addon'
COMMUNITY = ROOT / 'community'
ACT_ENDS = [4, 10, 16, 21, 26, 30]


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def load_json(path):
    def unique(pairs):
        obj = {}
        for key, val in pairs:
            require(key not in obj, f'{path}: duplicate {key}')
            obj[key] = val
        return obj
    return json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=unique,
                      parse_constant=lambda v: require(False, f'Nonfinite {v}'))


def check_community():
    documents = {p: load_json(p) for p in ROOT.rglob('*.json') if not p.name.startswith('.')}
    catalog = documents[COMMUNITY / 'steam_achievements_16.json']
    rows = catalog['achievements']
    require(len(rows) == len({a['api_name'] for a in rows}) == 16, 'Achievement IDs')
    md = (COMMUNITY / 'steam_achievements_16.md').read_text(encoding='utf-8')
    with Image.open(COMMUNITY / catalog['icon_atlas']) as atlas:
        tiles = set()
        for a in rows:
            require(type(a['hidden']) is bool and a['condition'], 'Achievement rule')
            for field in ['name', 'description']:
                for lang in ['en', 'zh_CN']:
                    require(a[field][lang] and a[field][lang] in md, 'Missing translation')
            require(a['api_name'] in md and a['condition'] in md, 'Missing catalog row')
            x, y, w, h = a['icon_rect']
            require(0 <= x < x + w <= atlas.width and 0 <= y < y + h <= atlas.height, 'Icon bounds')
            tiles.add(atlas.crop((x, y, x+w, y+h)).tobytes())
        require(len(tiles) == 16, 'Repeated icons')
    expected = {'whale_requiem_6act_demo': ('6 Act Demo', 6), 'whale_requiem_30room_any_percent': ('30 Room Any%', 30)}
    for file, (category, count) in expected.items():
        root = ET.parse(COMMUNITY / (file + '.lss')).getroot()
        require(root.tag == 'Run' and root.attrib == {'version': '1.7.0'}, 'LSS version')
        require([n.tag for n in root] == 'GameIcon GameName CategoryName Metadata Offset AttemptCount AttemptHistory Segments AutoSplitterSettings'.split(), 'LSS structure')
        require(root.findtext('GameName') == 'Whale Requiem' and root.findtext('CategoryName') == category, 'LSS category')
        require(root.findtext('Offset') == '00:00:00' and root.findtext('AttemptCount') == '0', 'LSS fresh run')
        require(root.find('Metadata/Platform').get('usesEmulator') == 'False' and root.find('Metadata/Run').get('id') == '', 'LSS metadata')
        segments = root.findall('Segments/Segment')
        require(len(segments) == count, 'LSS segment count')
        for i, seg in enumerate(segments, 1):
            require([n.tag for n in seg] == ['Name', 'Icon', 'SplitTimes', 'BestSegmentTime', 'SegmentHistory'], 'LSS segment structure')
            require(seg.find('SplitTimes/SplitTime').attrib == {'name': 'Personal Best'}, 'LSS PB')
            name = seg.findtext('Name')
            prefix = 'A' if count == 6 else 'R'
            require(name.startswith(f'{prefix}{i:02} ') and ' / ' in name, 'LSS order')
            if count == 6:
                require(name.endswith(f'(R{ACT_ENDS[i-1]:02})'), 'LSS act boundary')
    source = (ADDON / 'achievement_and_speedrun.gd').read_text(encoding='utf-8')
    rules = dict(re.findall(r'^\s*"([a-z_]+)": "(WR_[A-Z]+)"', source, re.MULTILINE))
    for row in rows:
        rule, api = row['condition'], row['api_name']
        if rule.startswith('act_end:'):
            act = int(api[-2:]) - 1
            require(rule == f'act_end:R{ACT_ENDS[act]:02}', 'Runtime act mismatch')
        elif rule.isidentifier():
            require(rules.get(rule) == api, 'Runtime event/catalog mismatch: ' + rule)
        else:
            require(f'_unlock("{api}")' in source, 'Unimplemented composite ' + api)
    require(re.search(r'const ACT_ENDS := (\[[0-9, ]+\])', source).group(1) == str(ACT_ENDS), 'Runtime act boundaries')
    cfg = (ADDON / 'input_map_snippet.cfg').read_text(encoding='utf-8')
    actions = re.findall(r'^(wr_\w+)=\{', cfg, re.MULTILINE)
    require(len(actions) == len(set(actions)) == 14 and cfg.startswith('[input]'), 'InputMap action set')
    print('PASS 16 bilingual achievements, 16 distinct icon crops, LiveSplit 1.7 XML with 6 + 30 ordered segments')


def check_audit():
    directory = ROOT / 'colorblind_audit'
    paths = [directory / 'source' / name for name in audit.FILES]
    for p in paths:
        original = ROOT.parent / ('美术精灵动画帧包' if p.name == audit.HIPPO else '场景瓦片与视差背景包/tilesets') / p.name
        if original.is_file():
            require(original.read_bytes() == p.read_bytes(), 'Source mismatch: ' + p.name)
    chips, scenes = audit.samples(paths)
    report = audit.report(paths, audit.metrics(chips))
    require(report == (directory / 'colorblind_audit_report.md').read_text(encoding='utf-8'), 'Audit metrics/provenance mismatch')
    with Image.open(directory / audit.PLATE) as plate:
        require(plate.format == 'PNG' and plate.size == (1920, 1080), 'Audit PNG dimensions')
        for row, mode in enumerate(audit.MODES):
            for x, im in zip([340, 585, 830, 1075, 1325, 1595], scenes):
                rgb = np.uint8(np.rint(audit.encode(audit.simulate(im, mode)) * 255))
                y = 181 + 161 * row
                shown = plate.crop((x, y, x+3*im.width, y+3*im.height))
                require(np.array_equal(np.asarray(shown), rgb.repeat(3, 0).repeat(3, 1)), 'Audit patch ' + mode)
    print('PASS 3 source sheets, 30 image patches, 75 pair/mode comparisons, 1920×1080 PNG')


def check_scripts():
    # tokenize verifies quoted strings, bracket matching and indentation for the
    # Python-like GDScript source. The optional engine stage uses the real parser.
    for path in ADDON.rglob('*.gd'):
        code = path.read_text(encoding='utf-8')
        stack = []
        for tok in tokenize.generate_tokens(StringIO(code).readline):
            if tok.type == tokenize.OP:
                if tok.string in ['(', '[', '{']:
                    stack.append(tok.string)
                elif tok.string in [')', ']', '}']:
                    require(stack and stack.pop() == {')':'(', ']':'[', '}':'{'}[tok.string], 'GDScript brackets ' + path.name)
        require(not stack and re.search(r'^extends \w+', code, re.MULTILINE), 'Script header/brackets')
        for rel in re.findall(r'preload\("([^"]+)"\)', code):
            require((path.parent / rel).exists(), 'Preload path ' + rel)
    try:
        from gdtoolkit.parser.gdscript_indenter import GDScriptIndenter
        from lark import Lark
    except ImportError:
        pass
    else:
        import inspect
        grammar = Path(inspect.getfile(GDScriptIndenter)).with_name('gdscript.lark')
        parser = Lark.open(str(grammar), parser='lalr', postlex=GDScriptIndenter(),
                           regex=True, maybe_placeholders=False, cache=False)
        for path in ADDON.rglob('*.gd'):
            parser.parse(path.read_text(encoding='utf-8') + '\n')
        print('PASS gdtoolkit grammar for all GDScript files')
    shader = (ADDON / 'colorblind_pattern_overlay.gdshader').read_text(encoding='utf-8')
    require(shader.startswith('shader_type canvas_item;') and shader.count('{') == shader.count('}'), 'Shader block structure')
    require(all(x in shader for x in ['void vertex()', 'void fragment()', 'COLOR.rgb', 'material_kind', 'strength']), 'Shader interface')
    print('PASS GDScript lexical structure and preloads, canvas shader structure/interface')


def compile_shader_stages():
    compiler = shutil.which('glslc')
    if not compiler:
        print('GLSL stage compilation skipped (glslc unavailable); --godot also tests shader uniforms.')
        return
    source = (ADDON / 'colorblind_pattern_overlay.gdshader').read_text(encoding='utf-8')
    vertex, fragment = source.split('void vertex()', 1)[1].split('void fragment()', 1)
    # Adapt the CanvasItem-provided interface only. Compile the original bodies.
    stages = {
        'vert': 'layout(location=0) in vec2 VERTEX;\nlayout(location=0) out vec2 local_pixel;\nvoid main()' + vertex,
        'frag': ('layout(location=0) in vec2 local_pixel;\nlayout(location=0) out vec4 COLOR;\n'
                 'layout(push_constant) uniform Params {int material_kind; float strength;};\nvoid main()' + fragment)
    }
    with tempfile.TemporaryDirectory(dir=ROOT) as temp:
        for stage, body in stages.items():
            command = [compiler, '-fshader-stage=' + stage, '-', '-o', str(Path(temp) / (stage + '.spv'))]
            subprocess.run(command, input='#version 450\n' + body, text=True, check=True)
    print('PASS glslc compiled both unchanged shader function bodies to SPIR-V')


def engine(binary):
    exe = Path(binary).expanduser().resolve()
    require(exe.is_file(), 'Godot executable missing: ' + str(exe))
    with tempfile.TemporaryDirectory(dir=ROOT, prefix='.engine-qa-') as tmp:
        work = Path(tmp)
        project = work / 'project'
        shutil.copytree(ADDON, project / 'godot_addon')
        (project / 'community').mkdir()
        shutil.copyfile(COMMUNITY / 'steam_achievements_16.json', project / 'community/steam_achievements_16.json')
        header = ('config_version=5\n[application]\nconfig/name="WRKitQA"\n'
                  '[debug]\nfile_logging/enable_file_logging=false\n'
                  '[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        (project / 'project.godot').write_text(header + (ADDON / 'input_map_snippet.cfg').read_text())
        # Self-contained editor: data, import cache, saves and logs stay in this sandbox.
        if exe.parent.name == 'MacOS' and exe.parents[2].suffix == '.app':
            bundle = exe.parents[2]
            shutil.copytree(bundle, work / bundle.name, symlinks=True)
            local = work / bundle.name / exe.relative_to(bundle)
        else:
            local = work / exe.name
            shutil.copy2(exe, local)
        (work / '_sc_').touch()
        env = os.environ.copy()
        env.pop('HOME', None)
        env.update(TMPDIR=str(work), APPDATA=str(work), LOCALAPPDATA=str(work), XDG_DATA_HOME=str(work), XDG_CONFIG_HOME=str(work), XDG_CACHE_HOME=str(work))
        def run(*args):
            p = subprocess.run([str(local), '--headless', *args], cwd=project, env=env, text=True,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
            require(p.returncode == 0 and not re.search(r'(?:SCRIPT ERROR|SHADER ERROR|ERROR):', p.stdout),
                    f'Godot {args} exit {p.returncode}\n{p.stdout or ("SIGABRT before engine output" if p.returncode == -6 else "No engine output")}')
            return p.stdout.strip()
        version = run('--version')
        require(version.startswith('4.4.1.'), 'Requires Godot 4.4.1: ' + version)
        for script in sorted((project / 'godot_addon').rglob('*.gd')):
            run('--check-only', '--script', 'res://' + script.relative_to(project).as_posix())
        log = run('--script', 'res://godot_addon/tests/verify_a11y_modules.gd')
        require('WR_A11Y_PASS' in log, 'Missing success marker: ' + log)
        print('PASS Godot', version, 'WR_A11Y_PASS', log.split('WR_A11Y_PASS')[-1].strip())


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--godot', nargs='?', const=shutil.which('godot') or str(Path.home() / 'Applications/Godot-4.4.1.app/Contents/MacOS/Godot'), metavar='EXECUTABLE')
    args = cli.parse_args()
    check_community()
    check_audit()
    check_scripts()
    compile_shader_stages()
    if args.godot:
        engine(args.godot)
    else:
        print('Engine parse/runtime checks skipped. Use --godot [EXECUTABLE] to run them.')
