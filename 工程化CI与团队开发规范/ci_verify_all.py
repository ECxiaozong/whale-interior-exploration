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
ROOT = HERE.parent
WORKSHOP = '鲸体关卡工坊/tools/'
OPTIONAL = '手柄无障碍与成就套件/validate_a11y_kit.py'
TILES = '场景瓦片与视差背景包/validate_tiles_pack.py'
MEDIA = '宣传片与实机GIF素材包/validate_media_pack.py'
SHOWCASE = '官网与宣发展示页/test_showcase.mjs'
BROWSER = WORKSHOP + 'test_requiem_browser.mjs'
NPC = 'NPC与Boss精灵动画帧包/validate_npc_boss_pack.py'
ENGINE = {TILES, NPC, OPTIONAL, '特效粒子与UI像素资产包/validate_vfx_ui_pack.py',
          'Godot4_鲸魂曲原型工程/validate_project.py', 'Godot4_30房全图灰盒工程/validate_30_world.py',
          'Godot4_手感调参实验室/validate_tuning_lab.py'}
BASELINE = ENGINE | {MEDIA, SHOWCASE, BROWSER,
    '美术精灵动画帧包/validate_sheets.py', '音频与原声带包/build_audio.py',
    '完整关卡策划蓝图/03_房间连通与数值标尺自动校验.py', '叙事壁画与宣发资产包/validate_murals_store.py',
    '出海宣发与Playtest套件/validate_launch_kit.py', '多语种出海本地化包/validate_localization.py',
    '技术验证_Godot与数值标定/simulate_physics.py',
} | {WORKSHOP + name for name in ('check_project.py', 'test_play_physics.mjs', 'test_atlas_widget.mjs',
                                'test_github_sync.mjs', 'test_requiem_media.mjs', 'test_self_update.mjs',
                                'replay_requiem.mjs')}
IGNORED = {'.git', '.godot', '.acceptance', '__pycache__', '.DS_Store', '.pytest_cache',
           '.venv', 'node_modules'}
# The shipped tiles CLI always launches Godot. Reuse its complete static suite.
TILE_STATIC = """from validate_tiles_pack import static_checks
results = []
static_checks(results)
print(*results, sep='\\n')
"""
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
        skipped.add(HERE.name)
    return skipped


def discover(repo):
    paths = set(BASELINE)
    for pattern in ('validate_*.py', 'test_*.mjs', 'check_*.py', '*自动校验.py'):
        paths.update(p.relative_to(repo).as_posix() for p in repo.rglob(pattern) if p.is_file())
    return sorted(paths)


def environment(work):
    # Keep user-installed read-only libraries visible after redirecting HOME.
    env = os.environ.copy()
    env.pop('PYTHONOPTIMIZE', None)
    primary = os.environ.get('WHALE_CI_PYTHON') or sys.executable
    scientific = primary
    candidates = [primary]
    if sys.platform == 'darwin' and 'WHALE_CI_PYTHON' not in env:
        candidates.append('/usr/bin/python3')
    for exe in dict.fromkeys(candidates):
        if shutil.which(exe) and subprocess.run(
                [exe, '-B', '-c', 'import PIL, numpy, scipy'], env=env,
                capture_output=True).returncode == 0:
            scientific = exe
            break
    sites = {}
    probe = "import site; print(site.getusersitepackages() if site.ENABLE_USER_SITE else '')"
    for exe in {primary, scientific}:
        sites[exe] = subprocess.check_output([exe, '-B', '-c', probe], text=True, env=env).strip()
    modules = [ROOT / 'node_modules', ROOT / '鲸体关卡工坊/node_modules',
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
    return primary, scientific, sites, env


def invocation(rel, python, full, godot):
    name = Path(rel).name
    scope = '原生验证器'
    if rel == MEDIA and full:
        scope = '完整解码、音频响度与逐帧核对'
    if full and rel in {BROWSER, SHOWCASE}:
        scope = 'Chromium 交互'
    if rel == SHOWCASE and not full:
        scope = '资源、脚本与引用静态校验'
    if rel == TILES and not godot:
        return [python, '-B', '-c', TILE_STATIC], '原生 static_checks'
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
    if rel == '音频与原声带包/build_audio.py':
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
        errors = [s for s in lines if 'not ok ' in s or 'error:' in s.lower()]
        return ' · '.join((errors[:2] + lines[-4:]))[:1000]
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


def check(repo, rel, python, env, full, godot):
    start = time.monotonic()
    path = repo / rel
    cmd, scope = invocation(rel, python, full, godot)
    status, code, log = 'FAIL', None, ''
    if not path.is_file():
        if rel == OPTIONAL and not path.parent.exists():
            status, log = 'SKIP', '可选套件尚未落盘'
        else:
            log = '缺少已登记的验证器'
    else:
        try:
            code, log = execute(cmd, path.parent, env, 600 if full or godot else 240)
            if godot and rel in ENGINE and re.search(r'^SKIP\s+Godot', log, re.M | re.I):
                log += '\n要求的 Godot 验收被上游跳过'
            elif code == 0:
                status = 'PASS'
        except OSError as exc:
            log = str(exc)
    return dict(module=rel.split('/')[0], validator=rel, scope=scope, status=status, exit_code=code,
                elapsed_ms=round((time.monotonic()-start)*1000), summary=summary(log, status == 'FAIL'),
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
    modules = []
    for module in sorted({r['module'] for r in rows}):
        group = [r for r in rows if r['module'] == module]
        statuses = {r['status'] for r in group}
        status = 'FAIL' if 'FAIL' in statuses else ('PASS' if 'PASS' in statuses else 'SKIP')
        modules.append(dict(name=module, status=status, elapsed_ms=sum(r['elapsed_ms'] for r in group)))
    def counts(items):
        counter = Counter(item['status'] for item in items)
        return {key: counter[key] for key in ('PASS', 'FAIL', 'SKIP')}
    report = dict(schema_version=1, generated_at=datetime.now(timezone.utc).isoformat(),
                  mode='full' if args.full else 'fast', godot=args.with_godot, python=python,
                  elapsed_ms=elapsed, module_counts=counts(modules), check_counts=counts(rows),
                  modules=modules, checks=rows)
    lines = ['# 鲸魂曲 · CI 健康报告', '',
             f"{report['generated_at']} · {report['mode']} · Godot {args.with_godot or '未启用'} · {elapsed} ms",
             '', '| 统计 | PASS | FAIL | SKIP |', '|---|---:|---:|---:|']
    for label, field in [('模块', 'module_counts'), ('验证项', 'check_counts')]:
        lines.append('| ' + label + ' | ' + ' | '.join(map(str, report[field].values())) + ' |')
    lines.extend(['', '| 模块 | 结果 | ms |', '|---|---|---:|'])
    for m in modules:
        lines.append(f"| {m['name']} | {m['status']} | {m['elapsed_ms']} |")
    lines.extend(['', '| 验证器 | 覆盖范围 | 结果 | ms | 指标 / 诊断 |', '|---|---|---|---:|---|'])
    for r in rows:
        info = r['summary'].replace('|', '／')
        lines.append(f"| `{r['validator']}` | {r['scope']} | {r['status']} | {r['elapsed_ms']} | {info} |")
    data = json.dumps(report, ensure_ascii=False, indent=2) + '\n'
    # Concurrent runs publish complete pairs in completion order.
    with open(__file__, 'rb') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        for path in {HERE / 'ci_report.json', args.json_out} - {None}:
            atomic_write(path, data)
        atomic_write(HERE / 'CI_HEALTH_REPORT.md', '\n'.join(lines) + '\n')
    print(f"模块 {counts(modules)} · 验证项 {counts(rows)} · {elapsed} ms", flush=True)
    return int(any(r['status'] == 'FAIL' for r in rows))


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    group = cli.add_mutually_exclusive_group()
    group.add_argument('--fast', action='store_true', help='静态全检（默认）')
    group.add_argument('--full', action='store_true', help='加入完整媒体解码、浏览器交互、重建与全收集回放')
    cli.add_argument('--with-godot', metavar='EXECUTABLE', help='向支持引擎验证的模块传入 Godot 4.4.1')
    cli.add_argument('--json-out', type=Path, metavar='PATH', help='本目录内的额外 JSON 输出，相对路径以本目录为基准')
    args = cli.parse_args()
    if args.json_out:
        args.json_out = (HERE / args.json_out).resolve()
        if HERE not in args.json_out.parents or args.json_out.suffix != '.json':
            cli.error('--json-out 需要本目录内的 .json 路径')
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
            for link in repo.rglob('*'):
                if link.is_symlink() and not link.resolve().is_relative_to(repo):
                    raise ValueError(f'符号链接离开隔离工作区：{link.relative_to(repo)}')
            python, scientific, sites, env = environment(work)
            for rel in discover(repo):
                exe = scientific if rel in {OPTIONAL, '音频与原声带包/build_audio.py'} else python
                run_env = env.copy()
                run_env['PYTHONPATH'] = os.pathsep.join(filter(None, [sites[exe], env.get('PYTHONPATH')]))
                row = check(repo, rel, exe, run_env, args.full, args.with_godot)
                row['runtime'] = exe if rel.endswith('.py') else 'node'
                print(f"{row['status']:4} {row['elapsed_ms']:6} ms  {rel}  {row['summary'][:120]}", flush=True)
                rows.append(row)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        rows.append(dict(module='CI', validator='隔离工作区', scope='运行环境', status='FAIL',
                         exit_code=None, elapsed_ms=0, summary=str(exc), output=str(exc)))
    return publish(rows, args, round((time.monotonic()-started)*1000), python)


if __name__ == '__main__':
    sys.exit(main())
