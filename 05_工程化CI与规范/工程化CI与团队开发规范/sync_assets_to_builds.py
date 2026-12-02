#!/usr/bin/env python3
"""核对或原子分发《鲸魂曲》各独立工程的已登记资产副本。"""
import argparse
from contextlib import ExitStack
from dataclasses import dataclass
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import stat
import sys
import tempfile
from typing import Optional

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
BUILDS = {
    'prototype': '99_历史归档与废弃原型/Godot4_鲸魂曲原型工程',
    'world30': '99_历史归档与废弃原型/Godot4_30房全图灰盒工程',
    'lab': '99_历史归档与废弃原型/Godot4_手感调参实验室',
    'workshop': '99_历史归档与废弃原型/鲸体关卡工坊',
    'website': '03_宣发与出海交付/官网与宣发展示页',
}
PHYSICS = Path('99_历史归档与废弃原型/技术验证_Godot与数值标定/physics_calibrated.json')
BLUEPRINT = Path('04_策划文档与会议纪要/完整关卡策划蓝图/rooms_blueprint.json')
SPEC = Path(BUILDS['lab']) / 'assets/data/tuning.json'


def unique_keys(items):
    result = {}
    for key, value in items:
        if key in result:
            raise ValueError(f'JSON 键重复：{key}')
        result[key] = value
    return result


def finite_float(token):
    value = float(token)
    if not math.isfinite(value):
        raise ValueError(f'非有限数值：{token}')
    return value


def parse(data):
    return json.loads(data, object_pairs_hook=unique_keys, parse_constant=finite_float,
                      parse_float=finite_float)


def asset_path(name):
    if not isinstance(name, str):
        raise ValueError(f'无效的资产路径：{name!r}')
    path = Path(name)
    if (path.is_absolute() or len(path.parts) < 2 or path.as_posix() != name
            or any(part.startswith('.') for part in path.parts) or '\\' in name):
        raise ValueError(f'需要仓库内规范相对路径：{name}')
    return path


def read_map(data):
    if not isinstance(data, dict) or data.get('version') != 1 or not isinstance(data.get('copies'), dict):
        raise ValueError('映射表需要 version 1 和 copies 对象')
    pairs = []
    destinations = set()
    build_roots = tuple(Path(b) for b in BUILDS.values())
    ci_root = HERE.relative_to(ROOT)
    for name, copies in data['copies'].items():
        source = asset_path(name)
        if any(source.is_relative_to(r) for r in (*build_roots, ci_root)) or not isinstance(copies, list) or not copies:
            raise ValueError(f'无效的上游或副本列表：{source}')
        for item in copies:
            dest = asset_path(item)
            if not any(dest.is_relative_to(r) for r in build_roots) or dest.suffix != source.suffix or dest in destinations:
                raise ValueError(f'无效或重复的下游：{dest}')
            destinations.add(dest)
            pairs.append((source, dest))
    required = {Path(BUILDS[key]) / 'assets/data/physics_calibrated.json'
                for key in ('prototype', 'world30', 'lab')}
    if {d for s, d in pairs if s == PHYSICS} != required:
        raise ValueError('标定源须映射至全部三个 Godot 工程')
    return pairs


def regular_path(rel):
    path = ROOT / rel
    if path.resolve() != path:
        raise ValueError(f'资产路径含符号链接：{rel}')
    if path.exists() and not path.is_file():
        raise ValueError(f'需要普通文件：{rel}')
    return path


def digest(rel):
    path = regular_path(rel)
    try:
        with path.open('rb') as stream:
            result = hashlib.sha256()
            for block in iter(lambda: stream.read(1024 * 1024), b''):
                result.update(block)
            return result.hexdigest()
    except FileNotFoundError:
        return None


def tuned_bytes(export):
    """Only controls shared by the lab and canonical schema may change."""
    old_bytes = regular_path(PHYSICS).read_bytes()
    base = parse(old_bytes)
    incoming = parse(export.read_bytes())
    spec = parse(regular_path(SPEC).read_bytes())
    changes = []
    ignored = []

    def project(old, new, field):
        if isinstance(old, dict):
            if not isinstance(new, dict):
                raise ValueError(f'{field or "根节点"} 应为对象')
            for key in new.keys() - old.keys():
                extra = f'{field}.{key}' if field else key
                if extra in spec['defaults']:
                    ignored.append(extra)
                elif isinstance(new[key], dict) and new[key] and all(
                        f'{extra}.{k}' in spec['defaults'] for k in new[key]):
                    ignored.extend(f'{extra}.{k}' for k in new[key])
                else:
                    raise ValueError(f'未识别的导出字段：{extra}')
            result = {}
            for key, original in old.items():
                name = f'{field}.{key}' if field else key
                if key not in new:
                    raise ValueError(f'导出缺少字段：{name}')
                result[key] = project(original, new[key], name)
            return result
        if field in spec['controls']:
            low, high, _step = spec['controls'][field]
            if type(new) not in (int, float) or not low <= new <= high:
                raise ValueError(f'{field} 应为 [{low}, {high}] 内的数值')
            if type(old) is int and int(new) != new:
                raise ValueError(f'{field} 应为整数帧')
            if new != old:
                changes.append(f'{field}: {old} → {new}')
            return type(old)(new)
        # All other fields (including revision, units and calibration samples)
        # travel through the exporter unchanged. Reject stale or edited inputs.
        if isinstance(old, list) and isinstance(new, list) and len(new) == len(old):
            return [project(a, b, f'{field}[{i}]') for i, (a, b) in enumerate(zip(old, new))]
        if type(old) in (int, float) and type(new) in (int, float) and new == old:
            return old
        if type(new) is not type(old) or new != old:
            raise ValueError(f'非滑块字段与当前标定不符：{field}')
        return old

    updated = project(base, incoming, '')
    for change in changes:
        print(change)
    if ignored:
        print('已过滤实验室字段：' + ', '.join(sorted(ignored)))
    if not changes:
        return old_bytes
    return (json.dumps(updated, ensure_ascii=False, indent=2) + '\n').encode()


@dataclass
class Difference:
    source: Path
    dest: Path
    expected: Optional[str]
    actual: Optional[str]


def inspect(pairs, replacement):
    hashes = {}
    if replacement is not None:
        hashes[PHYSICS] = hashlib.sha256(replacement).hexdigest()
        pairs = [(PHYSICS, PHYSICS), *pairs]
    differences = []
    for source, dest in pairs:
        if source not in hashes:
            hashes[source] = digest(source)
        expected, actual = hashes[source], digest(dest)
        if expected is None or expected != actual:
            differences.append(Difference(source, dest, expected, actual))
    return differences


def display(differences):
    print('状态\t上游\t目标\t预期 SHA-256\t当前 SHA-256')
    for row in differences:
        status = '源缺失' if row.expected is None else ('副本缺失' if row.actual is None else '漂移')
        print(status, row.source, row.dest, row.expected or '—', row.actual or '—', sep='\t')


def install(differences, replacement):
    # Stage every changed file beside its destination before the first rename.
    with ExitStack() as cleanup:
        pending = []
        for row in differences:
            src, dst = regular_path(row.source), regular_path(row.dest)
            target_root = next((Path(b) for b in BUILDS.values() if row.dest.is_relative_to(Path(b))), Path(row.dest.parts[0]))
            if not (ROOT / target_root).is_dir():
                raise ValueError(f'下游工程目录缺失：{target_root}')
            dst.parent.mkdir(parents=True, exist_ok=True)
            stage = Path(cleanup.enter_context(tempfile.TemporaryDirectory(dir=dst.parent, prefix='.ssot-')))
            temp = stage / 'new'
            backup = None
            if row.actual is not None:
                backup = stage / 'old'
                shutil.copy2(dst, backup)
            with temp.open('wb') as f:
                if replacement is None:
                    with src.open('rb') as source:
                        shutil.copyfileobj(source, f)
                else:
                    f.write(replacement)
                mode = (dst if row.actual is not None else src).stat().st_mode
                os.fchmod(f.fileno(), stat.S_IMODE(mode))
                f.flush()
                os.fsync(f.fileno())
            if digest(temp.relative_to(ROOT)) != row.expected:
                raise ValueError(f'准备分发时源内容已改变：{row.source}')
            pending.append((temp, dst, backup))
        for row in differences:
            if digest(row.dest) != row.actual:
                raise ValueError(f'准备分发时目标已改变：{row.dest}')
        published = []
        try:
            for temp, dst, backup in pending:
                os.replace(temp, dst)
                published.append((dst, backup))
        except (OSError, KeyboardInterrupt):
            for dst, backup in reversed(published):
                if backup is None:
                    dst.unlink()
                else:
                    os.replace(backup, dst)
            raise


def run(args):
    with (HERE / 'asset_sync_map.json').open(encoding='utf-8') as manifest:
        writing = (args.apply or args.from_tuned) and not args.dry_run
        fcntl.flock(manifest, fcntl.LOCK_EX if writing else fcntl.LOCK_SH)
        pairs = read_map(parse(manifest.read()))
        replacement = None
        if args.from_tuned:
            replacement = tuned_bytes(args.from_tuned)
            pairs = [(s, d) for s, d in pairs if s == PHYSICS]
        elif args.target:
            build = Path(BUILDS.get(args.target, args.target))
            pairs = [(s, d) for s, d in pairs if d.is_relative_to(build)]
        if not pairs:
            raise ValueError('所选工程没有已登记映射')
        differences = inspect(pairs, replacement)
        print(f'{len(set(s for s, _ in pairs))} 个源文件 · {len(pairs)} 条映射 · {len(differences)} 处差异')
        if differences:
            display(differences)
        if any(row.expected is None for row in differences):
            return 1
        if args.dry_run:
            print(f'DRY_RUN  预计更新 {len(differences)} 个文件')
            return 0
        if differences and not writing:
            return 1
        if differences:
            install(differences, replacement)
            remaining = inspect(pairs, replacement)
            if remaining:
                display(remaining)
                return 1
        print('SSOT_SYNC_PASS')
        if writing:
            if any(row.source == BLUEPRINT for row in differences):
                print('重编房间：python3 99_历史归档与废弃原型/Godot4_30房全图灰盒工程/tools/compile_30_rooms.py')
            print(f'在仓库根目录验收：python3 {HERE.name}/ci_verify_all.py --fast')
        return 0


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    modes = cli.add_mutually_exclusive_group()
    modes.add_argument('--check', action='store_true', help='只读 SHA-256 比对（默认）')
    modes.add_argument('--apply', action='store_true', help='从真源修复副本')
    modes.add_argument('--from-tuned', metavar='JSON', type=Path, help='回流实验室导出到真源与三个工程')
    cli.add_argument('--dry-run', action='store_true', help='预览写入计划')
    cli.add_argument('--target', choices=[*BUILDS, *BUILDS.values()], help='限制检查或分发的下游工程')
    args = cli.parse_args()
    if args.from_tuned and args.target:
        cli.error('--from-tuned 必须覆盖全部三个工程')
    if args.dry_run and not (args.apply or args.from_tuned):
        cli.error('--dry-run 需配合 --apply 或 --from-tuned')
    try:
        return run(args)
    except (ValueError, OSError, RuntimeError) as exc:
        print(f'SSOT_SYNC_FAIL  {exc}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
