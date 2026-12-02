#!/usr/bin/env python3
"""检查指定素材，或直接读取 Git 暂存对象。退出码 1 表示有问题。"""
import argparse
from io import BytesIO
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import wave
import zlib

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parent.parent.parent
LIMIT = 50 * 1024 * 1024
CACHE = {'.git', '.godot', '__pycache__', '.pytest_cache', 'node_modules', '.cache', '.venv'}
TEMP = {'.tmp', '.temp', '.bak', '.swp', '.pyc', '.pyo', '.part', '.crdownload'}
AUDIO = {'.wav', '.wave', '.flac', '.ogg', '.opus', '.mp3', '.m4a', '.aiff', '.aif', '.aac'}
SPECIAL_SIZES = {'keycaps_sheet.png': (184, 32), 'ui_panels_ninepatch.png': (72, 48),
                 'abyss_eye_socket.png': (64, 40)}
ALPHA = {'whale_ghost_body_segments.png': {0, 109, 118, 159, 165, 181, 184, 196},
         'whale_ghost_head_sheet.png': {0, 109, 118, 159, 165, 184, 255}}


def git(*args):
    return subprocess.check_output(['git', '--no-optional-locks', *args], cwd=ROOT)


def staged():
    raw = git('diff', '--cached', '--raw', '--no-abbrev', '--no-renames', '--diff-filter=ACMTU',
              '--no-ext-diff', '-z', '--').split(b'\0')
    for header, name in zip(raw[::2], raw[1::2]):
        _, mode, _, oid, status = header.split()
        path = Path(os.fsdecode(name))
        if status == b'U' or mode not in {b'100644', b'100755'}:
            raise ValueError(f'{path}：暂存对象为冲突项、符号链接或子模块，请核实')
        yield path, int(git('cat-file', '-s', oid)), lambda oid=oid: git('cat-file', 'blob', oid)


def reject_cache(path):
    if any(p in CACHE for p in path.parts) or path.name in {'.DS_Store', 'Thumbs.db'}:
        raise ValueError('系统文件或缓存目录')
    if path.suffix.lower() in TEMP or path.name.startswith(('~$', '.#')) or path.name.endswith('~'):
        raise ValueError('临时文件或编辑器备份')


def working(paths):
    for path in paths:
        # Emit one finding for an entire cache directory without descending.
        if any(part in CACHE for part in path.parts):
            yield path, 0, None
            continue
        if path.is_symlink():
            raise ValueError(f'{path}：符号链接不能作为素材输入')
        if path.is_dir():
            yield from working(sorted(path.iterdir()))
        else:
            yield path, path.stat().st_size, path.read_bytes


def dimensions(path, size, grid):
    if grid is None:
        exact = SPECIAL_SIZES.get(path.name)
        capsule = re.search(r'_(\d+)x(\d+)\.png$', path.name, re.I)
        if 'store_capsules' in path.parts and capsule:
            exact = tuple(map(int, capsule.groups()))
        if exact:
            if size != exact:
                raise ValueError(f'尺寸 {size}，规范 {exact}')
            return
        # Full-screen art and overview plates use the project's logical viewport.
        w, h = size
        if w % 320 == 0 and h % 180 == 0 and w // 320 == h // 180:
            return
        grid = 16
    if any(n % grid for n in size):
        raise ValueError(f'{size[0]}×{size[1]} 未对齐 {grid} px 网格')


def readability(im, coords):
    """Use the same three simulations and linear luminance as the shipped kit."""
    audit_dir = ROOT / '03_宣发与出海交付/手柄无障碍与成就套件/colorblind_audit'
    sys.path.insert(0, str(audit_dir))
    try:
        import build_audit as audit
    finally:
        sys.path.pop(0)
    colors = []
    for x, y in zip(coords[::2], coords[1::2]):
        if not (0 <= x < im.width and 0 <= y < im.height):
            raise ValueError(f'取样点 ({x},{y}) 越界')
        r, g, b, a = im.getpixel((x, y))
        if a != 255:
            raise ValueError('可读性取样点须为不透明像素')
        colors.append((r, g, b))
    values = {}
    for mode in audit.MODES:
        lo, hi = sorted(audit.simulate(colors, mode) @ audit.WEIGHTS)
        values[mode] = (hi + .05) / (lo + .05)
    detail = ' '.join(f'{k}={v:.2f}' for k, v in values.items())
    if min(values.values()) < 3:
        raise ValueError('所选前景/背景在至少一种模拟下低于 3:1，' + detail)
    return detail


def check_png(path, data, args):
    from PIL import Image
    with Image.open(BytesIO(data), formats=['PNG']) as source:
        source.verify()
    with Image.open(BytesIO(data), formats=['PNG']) as source:
        dimensions(path, source.size, args.grid)
        allowed = ALPHA.get(path.name, {0, 255})
        for frame in range(source.n_frames):
            source.seek(frame)
            im = source.convert('RGBA')
            hist = im.getchannel('A').histogram()
            bad = sum(n for a, n in enumerate(hist) if a not in allowed)
            if bad:
                raise ValueError(f'第 {frame+1} 帧有 {bad} 个像素使用规范外的透明度')
            if args.readability:
                print(f'  {path}  ' + readability(im, args.readability))


def sample_rate(ext, data):
    if ext in {'.wav', '.wave'}:
        with wave.open(BytesIO(data)) as audio:
            return audio.getframerate()
    proc = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'a:0', '-show_entries',
                           'stream=sample_rate', '-of', 'csv=p=0', 'pipe:0'],
                          input=data, capture_output=True, timeout=20)
    if proc.returncode or not proc.stdout.strip().isdigit():
        raise ValueError('ffprobe 未能读取首条音轨的采样率')
    return int(proc.stdout)


def nonfinite(value):
    raise ValueError(f'JSON 含非法常量 {value}')


def lint(path, size, read, args):
    reject_cache(path)
    if size > LIMIT:
        raise ValueError(f'{size:,} B 超过单文件 50 MiB，请检查缓存或导出母版')
    ext = path.suffix.lower()
    if ext == '.json':
        json.loads(read(), parse_constant=nonfinite)
    elif ext == '.png':
        check_png(path, read(), args)
    elif ext in AUDIO:
        rate = sample_rate(ext, read())
        if rate != 44100:
            raise ValueError(f'音频采样率 {rate} Hz，素材交付要求 44100 Hz')


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('paths', type=Path, nargs='*', help='一个或多个工作树文件或目录')
    cli.add_argument('--staged', action='store_true', help='校验索引内本次提交的字节（含改名）')
    cli.add_argument('--grid', type=int, help='显式指定本批 PNG 的网格步长')
    cli.add_argument('--readability', nargs=4, type=int, metavar=('X1', 'Y1', 'X2', 'Y2'),
                     help='对比 PNG 中一对语义像素在正常、三类色觉与灰度下的亮度')
    args = cli.parse_args()
    if args.staged == bool(args.paths):
        cli.error('请选择 --staged 或提供文件/目录')
    if args.grid is not None and args.grid < 1:
        cli.error('--grid 须为正整数')
    sources = [staged()] if args.staged else [working([p]) for p in args.paths]
    failures = checked = 0
    for items in sources:
        try:
            for path, size, read in items:
                checked += 1
                try:
                    lint(path, size, read, args)
                except (ValueError, OSError, ImportError, EOFError, SyntaxError, wave.Error,
                        zlib.error, subprocess.SubprocessError) as exc:
                    print(f'FAIL  {path}  {exc}', file=sys.stderr)
                    failures += 1
        except (ValueError, OSError, subprocess.SubprocessError) as exc:
            print(f'FAIL  {exc}', file=sys.stderr)
            failures += 1
    print(f'{"FAIL" if failures else "PASS"}  检查 {checked} 个文件，{failures} 项问题')
    return int(bool(failures))


if __name__ == '__main__':
    sys.exit(main())
