#!/usr/bin/env python3
"""从工作树创建隔离副本，逐项运行《鲸魂曲》仓库验收。"""
import argparse
from collections import Counter
from datetime import datetime, timezone
import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
WORKSHOP = '99_历史归档与废弃原型/鲸体关卡工坊/tools/'
A11Y = '03_宣发与出海交付/手柄无障碍与成就套件/validate_a11y_kit.py'
LAUNCH = '03_宣发与出海交付/出海宣发与Playtest套件/validate_launch_kit.py'
TILES = '02_权威美术与音频资产/场景瓦片与视差背景包/validate_tiles_pack.py'
MEDIA = '03_宣发与出海交付/宣传片与实机GIF素材包/validate_media_pack.py'
SHOWCASE = '03_宣发与出海交付/官网与宣发展示页/test_showcase.mjs'
BROWSER = WORKSHOP + 'test_requiem_browser.mjs'
NPC = '02_权威美术与音频资产/NPC与Boss精灵动画帧包/validate_npc_boss_pack.py'
SHEETS = '02_权威美术与音频资产/美术精灵动画帧包/validate_sheets.py'
VFX = '02_权威美术与音频资产/特效粒子与UI像素资产包/validate_vfx_ui_pack.py'
AUDIO = '02_权威美术与音频资产/音频与原声带包/build_audio.py'
DECKS = '03_宣发与出海交付/立项宣讲与世界观设定集/validate_decks.py'
ALBUM = '03_宣发与出海交付/原声带数字专辑包/validate_ost_album.py'
SHOTS = '03_宣发与出海交付/Steam商店实机截图包/validate_screenshots.py'
MURALS = '03_宣发与出海交付/叙事壁画与宣发资产包/validate_murals_store.py'
GOLD = '99_历史归档与废弃原型/Godot4_鲸魂曲原型工程/validate_project.py'
PROTOTYPE_ASSETS = Path(GOLD).parent / 'assets'
SHADERS = '02_权威美术与音频资产/Godot4_像素着色器与氛围特效库/validate_shaders.py'
LDTK = '99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程/validate_ldtk_world.py'
TILED = '01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_tiled_world.py'
TILED_PREVIEW = str(Path(TILED).with_name('validate_tiled_preview.py'))
LDTK_GODOT = '01_正式开发/Godot4_LDtk实时热重载无字主工程/validate_ldtk_godot.py'
TEAM_SYNC = '01_正式开发/团队多人协作工具箱/test_team_sync.py'
ROOM_DESIGN = str(Path(TILED).with_name('validate_room_design.py'))
ROOM_TEST = str(Path(TILED).with_name('test_validate_room_design.py'))
OVERVIEW_TEST = str(Path(TILED).with_name('test_render_formal_overview.py'))
DOCTOR = str(Path(TEAM_SYNC).with_name('doctor_all.py'))
DOCTOR_TEST = str(Path(TEAM_SYNC).with_name('test_doctor_all.py'))
PLAYTEST_TEST = str(Path(TEAM_SYNC).with_name('test_summarize_playtest.py'))
ART_VERIFY_TEST = '02_权威美术与音频资产/test_verify_art_delivery.py'
ART_IMPORT_TEST = '02_权威美术与音频资产/test_import_art_asset.py'
FROZEN_FINDINGS = {A11Y, LAUNCH}
SYNC = '05_工程化CI与规范/工程化CI与团队开发规范/sync_assets_to_builds.py'
ENGINE = {TILES, NPC, A11Y, SHEETS, VFX, SHADERS, LDTK_GODOT, TILED_PREVIEW,
          GOLD, '99_历史归档与废弃原型/Godot4_30房全图灰盒工程/validate_30_world.py',
          '99_历史归档与废弃原型/Godot4_手感调参实验室/validate_tuning_lab.py'}
BASELINE = ENGINE | {MEDIA, SHOWCASE, BROWSER, SYNC, LDTK, TILED, TEAM_SYNC,
    ROOM_DESIGN, ROOM_TEST, OVERVIEW_TEST, DOCTOR, DOCTOR_TEST, PLAYTEST_TEST, ART_VERIFY_TEST, ART_IMPORT_TEST,
    DECKS, ALBUM, SHOTS, AUDIO,
    '04_策划文档与会议纪要/完整关卡策划蓝图/03_房间连通与数值标尺自动校验.py', MURALS,
    LAUNCH, '03_宣发与出海交付/多语种出海本地化包/validate_localization.py',
    '99_历史归档与废弃原型/技术验证_Godot与数值标定/simulate_physics.py',
} | {WORKSHOP + name for name in ('check_project.py', 'test_play_physics.mjs', 'test_atlas_widget.mjs',
                                'test_github_sync.mjs', 'test_requiem_media.mjs', 'test_self_update.mjs',
                                'replay_requiem.mjs')}
IGNORED = {'.git', '.godot', '.whale', '.acceptance', '__pycache__', '.DS_Store', '.pytest_cache',
           '.venv', 'node_modules'}
# Inspect container structure, the six named animations and the contact sheet.
# Full mode delegates stream decoding and timing checks to the original CLI.
MEDIA_STATIC = """from validate_media_pack import ROOT, MOVIE, LOOPS, SHEET, faststart, require, Image
faststart(MOVIE)
require({p.name for p in (ROOT/'gifs').glob('*.gif')} == set(LOOPS), 'GIF inventory')
frames = 0
for name in LOOPS:
    with Image.open(ROOT/'gifs'/name) as im:
        require(im.format == 'GIF' and im.size == (640, 360) and im.info.get('loop') == 0, name)
        require(im.n_frames >= 30, name + ' frame count')
        frames += im.n_frames
with Image.open(SHEET) as im:
    require(im.format == 'PNG' and im.size == (1920, 1080), 'contact sheet')
    im.verify()
print(f'MP4 faststart {MOVIE.stat().st_size} B · {len(LOOPS)} GIF / {frames} frames · 1920×1080 PNG')
"""


def ignore(directory, names):
    skipped = set(names) & IGNORED
    if Path(directory) == ROOT:
        skipped.add('05_工程化CI与规范')
    if Path(directory) == ROOT / PROTOTYPE_ASSETS:
        # The formal validator falls back to the authoritative pack when the
        # prototype copy is absent. Reserve frozen audio for snapshot checks.
        skipped.add('audio')
    if Path(directory) == (ROOT / SHOWCASE).parent:
        # Website QA renders, deployment rehearsals and live browser profiles.
        skipped.add('.qa')
        skipped.update(name for name in names if name.startswith('.showcase-test-'))
    return skipped


def is_frozen(rel):
    return rel.startswith('99_历史归档与废弃原型/') or rel in FROZEN_FINDINGS


def discover(repo):
    paths = set(BASELINE)
    for pattern in ('validate_*.py', 'test_*.mjs', 'check_*.py', '*自动校验.py'):
        paths.update(p.relative_to(repo).as_posix() for p in repo.rglob(pattern) if p.is_file())
    # Check the untouched snapshot before any validator can regenerate files.
    return [SYNC, *sorted(paths - {SYNC}, key=lambda rel: (is_frozen(rel), rel))]


def environment(work):
    # Keep user-installed read-only libraries visible after redirecting HOME.
    env = os.environ.copy()
    env.pop('PYTHONOPTIMIZE', None)
    primary = os.environ.get('WHALE_CI_PYTHON') or sys.executable
    candidates = [primary]
    if not env.get('WHALE_CI_PYTHON'):
        candidates.extend(['python3', '/usr/bin/python3',
                           str(Path.home() / '.cache/codex-runtimes/codex-primary-runtime/dependencies/python/bin/python3')])
        if sys.platform == 'darwin':
            candidates.extend(['/opt/homebrew/bin/python3', '/usr/local/bin/python3'])
    # Resolve the original user site before moving HOME. Probe imports below in
    # the same isolated environment and with the same PYTHONPATH as each check.
    sites = {}
    probe = "import site; print(site.getusersitepackages() if site.ENABLE_USER_SITE else '')"
    for candidate in candidates:
        exe = shutil.which(candidate)
        if exe and exe not in sites:
            result = subprocess.run([exe, '-B', '-c', probe], text=True, capture_output=True, env=env)
            if result.returncode == 0:
                sites[exe] = result.stdout.strip()
    modules = [ROOT / 'node_modules', ROOT / '99_历史归档与废弃原型/鲸体关卡工坊/node_modules',
               Path.home() / '.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules']
    for directory in modules:
        entry = directory / 'playwright/index.mjs'
        if entry.is_file():
            env.setdefault('PLAYWRIGHT_MODULE', str(entry))
            break
    if sys.platform == 'darwin':
        cache = Path.home() / 'Library/Caches/ms-playwright'
    else:
        cache = Path.home() / '.cache/ms-playwright'
    if env.get('CODEX_SANDBOX') == 'seatbelt':
        env.setdefault('CHROMIUM_SINGLE_PROCESS', '1')
    if cache.is_dir():
        env.setdefault('PLAYWRIGHT_BROWSERS_PATH', str(cache))
    for name in ('HOME', 'TMPDIR', 'TEMP', 'TMP', 'XDG_CACHE_HOME', 'XDG_CONFIG_HOME',
                 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'XDG_RUNTIME_DIR'):
        path = work / name.lower()
        path.mkdir(mode=0o700, exist_ok=True)
        env[name] = str(path)
    env.update(GIT_CEILING_DIRECTORIES=str(work), GIT_OPTIONAL_LOCKS='0', PYTHONDONTWRITEBYTECODE='1',
               PYTHONUNBUFFERED='1', PYTHONUTF8='1', NO_COLOR='1')
    return primary, sites, env


def python_requirements(rel, full):
    if rel == VFX or (rel == NPC and full):
        return ('Pillow（字节重建基准 12.3.0）',
                "import PIL.Image; assert PIL.__version__ == '12.3.0'", 'from PIL import Image')
    if rel == DECKS:
        return 'Pillow + pypdf', 'from PIL import Image; from pypdf import PdfReader'
    if rel in {A11Y, ALBUM, SHADERS}:
        return 'Pillow + numpy', 'from PIL import Image; import numpy'
    if rel == AUDIO:
        return 'numpy + scipy', 'import numpy; from scipy import signal'
    if rel == DOCTOR:
        return 'Python 3.10+ 和 Pillow', 'assert sys.version_info >= (3, 10); from PIL import Image'
    if rel in {SHOTS, SHEETS, TILES, NPC, MEDIA, MURALS, LDTK, TILED, WORKSHOP + 'check_project.py',
               TILED_PREVIEW, OVERVIEW_TEST, DOCTOR_TEST, ART_VERIFY_TEST, ART_IMPORT_TEST}:
        return 'Pillow', 'from PIL import Image; Image.Resampling.NEAREST'
    return 'Python 3.9+', 'pass'


def select_python(requirement, sites, env):
    label, *probes = requirement
    for imports in probes:
        for exe, site in sites.items():
            run_env = env.copy()
            run_env['PYTHONPATH'] = os.pathsep.join(filter(None, [site, env.get('PYTHONPATH')]))
            probe = 'import sys; assert sys.version_info >= (3, 9); ' + imports
            if subprocess.run([exe, '-B', '-c', probe], env=run_env, capture_output=True).returncode == 0:
                return exe, run_env
    raise ValueError(f"缺少可运行此项的 Python 环境（{label}）。已探测：{', '.join(sites) or '无可用解释器'}")


def invocation(rel, python, full, godot, strict=False):
    name = Path(rel).name
    if name == 'validate_playthrough_tests.py':
        return [python, '-B', name, '--scan-tagged'], '实走脚本标记与反瞬移规则'
    if rel == DOCTOR:
        return [python, '-B', name, '--quick'], '正式开发静态总检与新增问题拦截'
    if rel == SYNC:
        return [python, '-B', name, '--check'], '上游与下游副本 SHA-256'
    if rel == ROOM_DESIGN and strict:
        return [python, '-B', name, '--strict'], '正式关卡设计（警告也失败）'
    scope = {DECKS: '双语 PDF 内容、嵌入 ZIP 与 24 页渲染', ALBUM: '双格式解码、母带哈希与响度',
             SHOTS: 'PNG 哈希、6 倍像素、HUD 与接触表',
             ROOM_DESIGN: '正式关卡设计（错误阻断，警告提示）'}.get(rel, '原生验证器')
    if rel == MEDIA and full:
        scope = '完整解码、音频响度与逐帧核对'
    if full and rel in {BROWSER, SHOWCASE}:
        scope = 'Chromium 交互'
    if rel == SHOWCASE and not full:
        scope = '资源、脚本与引用静态校验'
    if rel == TILES and not godot:
        return [python, '-B', name, '--static'], '原生静态检查'
    if rel == MEDIA and not full:
        return [python, '-B', '-c', MEDIA_STATIC], 'MP4/GIF/接触表静态结构'
    if rel == BROWSER and not full:
        return ['node', '--check', name], '仅浏览器用例语法（交互见 full）'
    if name.endswith('.mjs'):
        cmd = ['node', name] if rel == SHOWCASE or not name.startswith('test_') else [
            'node', '--test', '--test-reporter=tap', name]
    else:
        cmd = [python, '-B', name]
    if rel == SHOWCASE and not full:
        cmd.append('--static')
    if rel == AUDIO:
        cmd.append('--verify')
    if rel == NPC and full:
        cmd.append('--rebuild')
    if rel == WORKSHOP + 'replay_requiem.mjs' and full:
        cmd.append('--all')
    if rel in ENGINE and godot:
        cmd.extend(['--godot', godot])
        scope += ' + Godot'
    return cmd, scope


def execute(cmd, cwd, env, timeout):
    proc = subprocess.Popen(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            start_new_session=True)
    try:
        output, _ = proc.communicate(timeout=timeout)
    except (subprocess.TimeoutExpired, KeyboardInterrupt) as exc:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        output, _ = proc.communicate()
        if isinstance(exc, KeyboardInterrupt):
            raise
        return 124, output.decode(errors='replace') + f'\n超过 {timeout}s'
    return proc.returncode, output.decode(errors='replace')


def summary(log, failed):
    lines = [s.strip() for s in log.splitlines() if s.strip()]
    if failed:
        errors = [s for s in lines if re.search(r'not ok |error(?: \[.*?\])?:| !== ', s, re.I)]
        return ' · '.join(errors[:3] or lines[-4:])[:1000]
    counts = [s[2:] for s in lines if re.match(r'^# (tests|pass|fail|skipped) \d+$', s)]
    if counts:
        return ', '.join(counts)
    # Prefer native success markers and totals over per-file/per-room logs.
    key = [s for s in lines if re.search(r'PASS|passed;|ending reached|all .*locales|^H.264|^AAC |^Contact sheet',
                                          s, re.I) and re.search(r'\d', s)]
    if not key:
        key = [s for s in lines if re.search(r'\d', s) and not s.startswith('|')]
    selected = key if len(key) <= 3 else [key[0], key[1], key[-1]]
    return ' · '.join(selected or lines[-1:])[:500] or '退出码 0'


def probe_sprite_sheets(project, godot, env):
    # validate_sheets.py ignores argv. Load the delivered resources in Godot.
    (project / 'project.godot').write_text(
        'config_version=5\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
    shutil.copyfile(HERE / 'probe_sprite_sheets.gd', project / 'probe_sprite_sheets.gd')
    common = [godot, '--headless', '--path', str(project)]
    logs = []
    for args in (['--import'], ['--script', 'res://probe_sprite_sheets.gd', '--quit-after', '5']):
        code, output = execute(common + args, project, env, 180)
        logs.append(output)
        if code or re.search(r'(?:SCRIPT ERROR|ERROR):', output):
            logs.append(f"Godot {' '.join(args)} 退出码 {code}")
            return code or 1, '\n'.join(logs)
    if 'GODOT_SHEETS_PASS' not in output.splitlines():
        return 1, '\n'.join(logs + ['缺少 GODOT_SHEETS_PASS'])
    return 0, '\n'.join(logs)


def check(repo, rel, python, env, full, godot, dependency_error=None, strict=False):
    start = time.monotonic()
    path = repo / rel
    cmd, scope = invocation(rel, python, full, godot, strict)
    status, code, log = 'FAIL', None, ''
    if rel == SHADERS and not path.exists() and not path.is_symlink():
        status, log = 'SKIP', '可选着色器库尚未提供 validate_shaders.py'
    elif not path.is_file():
        log = '缺少已登记的验证器'
    elif rel == TILED_PREVIEW and not godot:
        status, log = 'SKIP', 'Tiled 预览需要 --with-godot'
    elif dependency_error:
        log = dependency_error
    else:
        try:
            code, log = execute(cmd, path.parent, env, 600 if full or godot else 240)
            if code == 0 and rel == SYNC and 'SSOT_SYNC_PASS' not in log.splitlines():
                code, log = 1, log + '\n缺少 SSOT_SYNC_PASS'
            if code == 0 and rel == TILES and godot and 'WHALE_QA_PASS' not in log:
                code, log = 1, log + '\n缺少瓦片包引擎验收标记 WHALE_QA_PASS'
            if code == 0 and godot and rel == SHEETS:
                code, engine_log = probe_sprite_sheets(path.parent, godot, env)
                log += '\n' + engine_log
            if code == 0 and rel in {GOLD, SHADERS}:
                suite = 'GOLD_EDITION' if rel == GOLD else 'SHADERS'
                required = [f'STATIC_{suite}_PASS']
                if godot:
                    required.append(f'GODOT_{suite}_PASS')
                missing = [token for token in required if not re.search(r'^' + token + r'\b', log, re.M)]
                if missing:
                    log += '\n缺少验收标记：' + ', '.join(missing)
                    code = 1
            if godot and rel in ENGINE and re.search(r'^SKIP\s+Godot', log, re.M | re.I):
                log += '\n要求的 Godot 验收被上游跳过'
            elif code == 0:
                status = 'PASS'
        except OSError as exc:
            log += f"\n{exc}"
    info = summary(log, status == 'FAIL')
    if rel == ROOM_DESIGN and status == 'PASS' and not strict:
        warnings = [line for line in log.splitlines() if line.startswith('[WARN]')]
        if warnings:
            info = f'{len(warnings)} 间房有设计警告 · ' + ' · '.join(warnings)
    return dict(module=rel.split('/')[0], validator=rel, scope=scope, status=status, exit_code=code,
                elapsed_ms=round((time.monotonic()-start)*1000), summary=info[:500],
                output=log.rstrip())


def atomic_write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode='w', encoding='utf-8') as f:
        temp = Path(f.name)
        try:
            f.write(content)
            f.flush()
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def publish(rows, args, elapsed, python):
    blocking = [r for r in rows if not is_frozen(r['validator'])]
    historical = [r for r in rows if is_frozen(r['validator'])]
    for row in rows:
        row['blocking'] = not is_frozen(row['validator'])
    modules = []
    for module in sorted({r['module'] for r in blocking}):
        group = [r for r in blocking if r['module'] == module]
        statuses = {r['status'] for r in group}
        status = 'FAIL' if 'FAIL' in statuses else ('PASS' if 'PASS' in statuses else 'SKIP')
        modules.append(dict(name=module, status=status, elapsed_ms=sum(r['elapsed_ms'] for r in group)))
    def counts(items):
        counter = Counter(item['status'] for item in items)
        return {key: counter[key] for key in ('PASS', 'FAIL', 'SKIP')}
    report = dict(schema_version=1, generated_at=datetime.now(timezone.utc).isoformat(),
                  mode='full' if args.full else 'fast', godot=args.with_godot, python=python,
                  elapsed_ms=elapsed, module_counts=counts(modules), check_counts=counts(blocking),
                  historical_counts=counts(historical),
                  modules=modules, checks=rows)
    lines = ['# 鲸魂曲 · CI 健康报告', '',
             f"{report['generated_at']} · {report['mode']} · Godot {args.with_godot or '未启用'} · {elapsed} ms",
             '', '| 统计 | PASS | FAIL | SKIP |', '|---|---:|---:|---:|']
    for label, field in [('门禁模块', 'module_counts'), ('门禁验证项', 'check_counts'),
                         ('历史快照观察项', 'historical_counts')]:
        lines.append('| ' + label + ' | ' + ' | '.join(map(str, report[field].values())) + ' |')
    lines.extend(['', '| 模块 | 结果 | ms |', '|---|---|---:|'])
    for m in modules:
        lines.append(f"| {m['name']} | {m['status']} | {m['elapsed_ms']} |")
    lines.extend(['', '| 验证器 | 覆盖范围 | 结果 | ms | 指标 / 诊断 |', '|---|---|---|---:|---|'])
    for r in blocking:
        info = r['summary'].replace('|', '／')
        lines.append(f"| `{r['validator']}` | {r['scope']} | {r['status']} | {r['elapsed_ms']} | {info} |")
    lines.extend(['', '## 历史快照观察项', '',
                  '| 验证器 | 覆盖范围 | 结果 | ms | 指标 / 诊断 |', '|---|---|---|---:|---|'])
    for r in historical:
        info = r['summary'].replace('|', '／')
        lines.append(f"| `{r['validator']}` | {r['scope']} | {r['status']} | {r['elapsed_ms']} | {info} |")
    data = json.dumps(report, ensure_ascii=False, indent=2) + '\n'
    # Concurrent runs publish complete pairs in completion order.
    with open(__file__, 'rb') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        for path in {HERE / 'ci_report.json', args.json_out} - {None}:
            atomic_write(path, data)
        atomic_write(HERE / 'CI_HEALTH_REPORT.md', '\n'.join(lines) + '\n')
    print(f"门禁模块 {counts(modules)} · 门禁验证项 {counts(blocking)} · 历史观察项 {counts(historical)} · {elapsed} ms", flush=True)
    return int(any(r['status'] == 'FAIL' for r in blocking))


def check_snapshot_links(repo, directory):
    for link in directory.rglob('*'):
        if link.is_symlink() and not link.resolve().is_relative_to(repo):
            raise ValueError(f'符号链接离开隔离工作区：{link.relative_to(repo)}')


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    group = cli.add_mutually_exclusive_group()
    group.add_argument('--fast', action='store_true', help='静态全检（默认）')
    group.add_argument('--full', action='store_true', help='加入完整媒体解码、浏览器交互、重建与全收集回放')
    cli.add_argument('--with-godot', metavar='EXECUTABLE', help='向支持引擎验证的模块传入 Godot 4.4.1')
    cli.add_argument('--skip-team-sync', action='store_true', help='跳过会在临时仓库提交和推送的团队同步测试')
    cli.add_argument('--no-frozen', action='store_true', help='跳过所有历史快照观察项')
    cli.add_argument('--strict', action='store_true', help='房间设计警告也阻断 CI')
    cli.add_argument('--json-out', type=Path, metavar='PATH', help='本目录内的额外 JSON 输出，相对路径以本目录为基准')
    args = cli.parse_args()
    if args.json_out:
        args.json_out = (HERE / args.json_out).resolve()
        if HERE not in args.json_out.parents or args.json_out.suffix != '.json':
            cli.error('--json-out 需要本目录内的 .json 路径')
        if args.json_out == HERE / 'asset_sync_map.json':
            cli.error('--json-out 不能覆盖资产映射表')
    if args.with_godot:
        args.with_godot = str(Path(shutil.which(args.with_godot) or args.with_godot).expanduser().resolve())
    started = time.monotonic()
    rows = []
    python = sys.executable
    try:
        with tempfile.TemporaryDirectory(prefix='.ci-', dir=HERE) as tmp:
            work = Path(tmp)
            repo = work / 'repo'
            shutil.copytree(ROOT, repo, ignore=ignore, symlinks=True)
            ci_rel = HERE.relative_to(ROOT)
            (repo / ci_rel).mkdir(parents=True, exist_ok=True)
            for name in ('sync_assets_to_builds.py', 'asset_sync_map.json'):
                if (HERE / name).is_file():
                    shutil.copyfile(HERE / name, repo / ci_rel / name)
            check_snapshot_links(repo, repo)
            python, sites, env = environment(work)
            runtimes = {}
            previous_group = None
            for rel in discover(repo):
                frozen = is_frozen(rel)
                group_name = '历史快照观察项（非阻断）' if frozen else '正式门禁'
                if group_name != previous_group:
                    print(f'\n{group_name}', flush=True)
                    previous_group = group_name
                    if frozen and not args.no_frozen:
                        archived_audio = PROTOTYPE_ASSETS / 'audio'
                        if (ROOT / archived_audio).is_dir():
                            shutil.copytree(ROOT / archived_audio, repo / archived_audio,
                                            ignore=ignore, symlinks=True)
                            check_snapshot_links(repo, repo / archived_audio)
                reason = None
                if args.skip_team_sync and rel == TEAM_SYNC:
                    reason = '--skip-team-sync'
                if args.no_frozen and frozen:
                    reason = '--no-frozen'
                if reason:
                    rows.append(dict(module=rel.split('/')[0], validator=rel, scope='按选项跳过', status='SKIP',
                                     exit_code=None, elapsed_ms=0, summary=reason, output='', runtime=None))
                    print(f'SKIP {rel}  {reason}', flush=True)
                    continue
                exe, run_env, error = 'node', env, None
                if rel.endswith('.py'):
                    requirement = python_requirements(rel, args.full)
                    if requirement not in runtimes:
                        try:
                            selected, selected_env = select_python(requirement, sites, env)
                            runtimes[requirement] = selected, selected_env, None
                        except ValueError as exc:
                            runtimes[requirement] = None, env, str(exc)
                    exe, run_env, error = runtimes[requirement]
                row = check(repo, rel, exe, run_env, args.full, args.with_godot, error, args.strict)
                row['runtime'] = exe
                print(f"{row['status']:4} {row['elapsed_ms']:6} ms  {rel}  {row['summary'][:120]}", flush=True)
                rows.append(row)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        rows.append(dict(module='CI', validator='隔离工作区', scope='运行环境', status='FAIL',
                         exit_code=None, elapsed_ms=0, summary=str(exc), output=str(exc)))
    return publish(rows, args, round((time.monotonic()-started)*1000), python)


if __name__ == '__main__':
    sys.exit(main())
