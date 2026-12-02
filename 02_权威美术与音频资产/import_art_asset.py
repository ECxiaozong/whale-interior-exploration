#!/usr/bin/env python3
"""检验交付 PNG，备份后替换同名权威素材及其 Godot、Tiled 镜像。"""
import argparse
from contextlib import contextmanager, redirect_stdout
from dataclasses import dataclass
from datetime import datetime
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile

# 预演和 --help 也不应在工程中生成 __pycache__。
sys.dont_write_bytecode = True
import verify_art_delivery as verifier

ART = Path(__file__).resolve().parent
ROOT = ART.parent
DEV = ROOT / "01_正式开发"
sys.path.insert(0, str(DEV / "团队多人协作工具箱"))
import team_sync

GODOT = ROOT / team_sync.GODOT
sys.path.insert(0, str(GODOT))
import validate_ldtk_godot as validator

MIRRORS = (GODOT / "assets", ROOT / team_sync.TILED / "assets")
PACKS = tuple(ART / name for name in (*verifier.PACKS, "Godot4_像素着色器与氛围特效库"))
CATALOGUE = MIRRORS[0] / "source_sha256.json"
ARCHIVE = ROOT / "99_历史归档与废弃原型"
BACKUPS = ART / "_历史替换备份"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def json_bytes(obj):
    return (json.dumps(obj, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode()


def checked_target(path):
    if path.resolve() != path or not path.is_file():
        raise ValueError(f"目标缺失或含符号链接：{path}")
    if path == CATALOGUE:
        return
    if path.suffix.lower() != ".png" or not any(path.is_relative_to(d) for d in (*PACKS, *MIRRORS)):
        raise ValueError(f"目标超出素材目录：{path}")


def png_index(folders):
    matches = {}
    for folder in folders:
        for path in sorted(folder.rglob("*")):
            if path.is_file() and path.suffix.lower() == ".png":
                matches.setdefault(path.name.casefold(), []).append(path)
    return matches


def master_for(path, candidates):
    # 六幕都有 bg_far.png 等图层。以连续匹配的末尾目录（如幕名）消歧。
    if not candidates:
        raise ValueError(f"找不到同名权威素材：{path.name}")
    scores = {}
    for candidate in candidates:
        score = 0
        for a, b in zip(reversed(path.parts), reversed(candidate.parts)):
            if a.casefold() != b.casefold():
                break
            score += 1
        scores[candidate] = score
    highest = max(scores.values())
    best = [p for p in candidates if scores[p] == highest]
    if len(best) != 1:
        raise ValueError("同名目标有歧义，请保留素材的幕名或子目录：" + "、".join(map(str, best)))
    return best[0]


def inspect(source, master, base):
    data = source.read_bytes()
    kind = verifier.guess_kind(master.relative_to(ART))
    if kind is None:
        raise ValueError(f"检图器无法识别权威素材类型：{master}")
    # inspect_file 的布尔结果容许黄色提醒。正式入库将疑似模糊也列入返修。
    log = io.StringIO()
    with redirect_stdout(log):
        passed = verifier.inspect_file(source, kind, base, {})
    print(log.getvalue(), end="")
    issues = [line.strip() for line in log.getvalue().splitlines()
              if line.lstrip().startswith(("🔴 失败", "🟡 警告"))]
    if not passed or issues:
        raise ValueError("；".join(issues) or "检图失败")
    with verifier.Image.open(io.BytesIO(data)) as image, verifier.Image.open(master) as old:
        if image.size != old.size:
            raise ValueError(f"权威底稿要求 {old.width}×{old.height}，收到 {image.width}×{image.height}")
        if kind == "bg":
            if image.size != (320, 180):
                raise ValueError("视差背景锁定为 320×180")
            # 独立检图允许不透明背景；入库仍须满足透明底交付约束。
            alpha = image.getchannel("A") if image.mode == "RGBA" else None
            def report(level, message):
                if level == "失败":
                    issues.append(message)

            verifier.check_alpha(image, alpha, alpha.histogram() if alpha is not None else [], report)
    if issues:
        raise ValueError("；".join(issues))
    if source.read_bytes() != data:
        raise ValueError("检图期间交付文件发生变化，请重试")
    return data


@dataclass
class Change:
    path: Path
    before: bytes
    after: bytes


def prepare(source):
    base = source if source.is_dir() else source.parent
    if source.is_dir():
        extensions = verifier.Image.registered_extensions()
        files = sorted(p for p in source.rglob("*") if p.is_file()
                       and p.suffix.lower() in extensions
                       and not any(s.casefold() in verifier.LOCAL_REFS for s in p.relative_to(base).parts[:-1]))
    else:
        files = [source] if source.is_file() else []
    if not files:
        raise ValueError(f"未找到待检图片：{source}")

    masters = png_index(PACKS)
    mirrors = png_index(MIRRORS)
    checked_target(CATALOGUE)
    original_catalogue = CATALOGUE.read_bytes()
    hashes = json.loads(original_catalogue)
    if not isinstance(hashes, dict):
        raise ValueError(f"资产哈希清单格式错误：{CATALOGUE}")
    revised = dict(hashes)
    planned = {}
    failures = []
    for file in files:
        try:
            name = file.name.casefold()
            candidates = masters.get(name, [])
            master = master_for(file, candidates)
            checked_target(master)
            data = inspect(file, master, base)
            targets = [master] + [p for p in mirrors.get(name, []) if master_for(p, candidates) == master]
            if not any(p.is_relative_to(MIRRORS[0]) for p in targets):
                raise ValueError(f"找不到对应的 Godot 同名镜像，请先核对同步位置：{master.name}")
            for target in targets:
                checked_target(target)
                if target in planned:
                    raise ValueError(f"批次内重复交付：{target}")
                if target.is_relative_to(MIRRORS[0]):
                    key = target.relative_to(GODOT).as_posix()
                    frozen = ARCHIVE / "Godot4_鲸魂曲原型工程" / key
                    if frozen.is_file() and frozen.read_bytes() != data:
                        raise ValueError(f"静态校验要求与冻结原型一致，当前规则阻止替换：{frozen}")
                    revised[key] = sha(data)
                planned[target] = Change(target, target.read_bytes(), data)
                print(f"  目标  {target.relative_to(ROOT)}")
        except (ValueError, OSError) as exc:
            failures.append(f"  {file} — {exc}")
    if failures:
        raise ValueError("返修清单\n" + "\n".join(failures))
    if revised != hashes:
        planned[CATALOGUE] = Change(CATALOGUE, original_catalogue, json_bytes(revised))
        print(f"  刷新  {CATALOGUE.relative_to(ROOT)}")
    return list(planned.values())


@contextmanager
def exclusive_run():
    # 使用已有脚本作为稳定的锁对象；进程退出时系统会自动释放。
    with open(__file__, "rb") as handle:
        try:
            if os.name == "nt":
                import msvcrt
                msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as exc:
            raise ValueError("已有入库或回滚正在执行，请稍后重试") from exc
        yield


def backup(changes, parent):
    parent = parent.expanduser().resolve()
    if any(parent.is_relative_to(d) for d in (*PACKS, DEV, ARCHIVE, ROOT / ".git")):
        raise ValueError("请将备份保存在默认备份目录或工程素材目录之外")
    parent.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    folder = parent / stamp
    suffix = 0
    while True:
        try:
            folder.mkdir()
            break
        except FileExistsError:
            suffix += 1
            folder = parent / f"{stamp}_{suffix:02}"
    entries = []
    try:
        for change in changes:
            name = change.path.relative_to(ROOT).as_posix()
            saved = folder / "files" / name
            saved.parent.mkdir(parents=True, exist_ok=True)
            saved.write_bytes(change.before)
            if saved.read_bytes() != change.before:
                raise ValueError(f"备份校验失败：{saved}")
            entries.append(dict(path=name, old_sha256=sha(change.before), new_sha256=sha(change.after)))
        (folder / "manifest.json").write_bytes(json_bytes(dict(version=1, files=entries)))
    except BaseException:
        shutil.rmtree(folder)
        raise
    print(f"备份目录  {folder}", flush=True)
    return folder


def replace(path, data):
    out = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    stage = Path(out.name)
    try:
        with out:
            out.write(data)
            stage.chmod(path.stat().st_mode & 0o777)
        os.replace(stage, path)
    finally:
        stage.unlink(missing_ok=True)


def apply(changes, validate=False):
    written = []
    try:
        for change in changes:
            checked_target(change.path)
            if change.path.read_bytes() != change.before:
                raise ValueError(f"操作期间目标已变化：{change.path}")
            if change.before != change.after:
                replace(change.path, change.after)
                written.append(change)
        for change in changes:
            if change.path.read_bytes() != change.after:
                raise ValueError(f"写后校验失败：{change.path}")
        if validate:
            validator.check_assets()
    except BaseException as cause:
        conflicts = []
        for change in reversed(written):
            try:
                if change.path.read_bytes() != change.after:
                    raise ValueError("目标在操作期间再次变化")
                replace(change.path, change.before)
            except (ValueError, OSError) as exc:
                conflicts.append(f"{change.path} — {exc}")
        if conflicts:
            raise ValueError(f"操作失败（{cause}），以下路径需依据备份核对：\n" + "\n".join(conflicts)) from cause
        raise


def rollback(folder):
    folder = folder.expanduser().resolve()
    manifest = json.loads((folder / "manifest.json").read_bytes())
    if not isinstance(manifest, dict) or manifest.get("version") != 1 or not isinstance(manifest.get("files"), list):
        raise ValueError("无法识别备份 manifest.json")
    changes = {}
    for entry in manifest["files"]:
        name = Path(entry["path"])
        if name.is_absolute() or ".." in name.parts:
            raise ValueError(f"备份含越界路径：{name}")
        path = ROOT / name
        checked_target(path)
        saved = folder / "files" / name
        if saved.resolve() != saved or path in changes:
            raise ValueError(f"备份路径异常：{name}")
        old = saved.read_bytes()
        current = path.read_bytes()
        if sha(old) != entry["old_sha256"]:
            raise ValueError(f"备份内容损坏：{name}")
        # 允许重试中断的事务，同时保护备份后队友的新改动。
        if current != old and sha(current) != entry["new_sha256"]:
            raise ValueError(f"目标已有后续修改，已停止回滚：{name}")
        changes[path] = Change(path, current, old)
    if not changes:
        raise ValueError("备份清单为空")
    apply(list(changes.values()))
    print(f"回滚完成，已核验 {len(changes)} 个文件的原始字节。")


def main(argv=None):
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="示例\n  %(prog)s 交付/ --dry-run\n  %(prog)s 交付/ --backup-dir ~/鲸魂曲备份\n"
               "  %(prog)s --rollback ~/鲸魂曲备份/20261203_100000\n\n"
               "默认备份会出现在 Git 工作区，可用 --backup-dir 存到仓库外。\n"
               "若校验器要求与冻结原型逐字节一致，该素材的新版本会在覆盖前被拦截。")
    choice = parser.add_mutually_exclusive_group(required=True)
    choice.add_argument("source", nargs="?", type=Path, metavar="新PNG或目录", help="交付图或含交付图的目录")
    choice.add_argument("--rollback", type=Path, metavar="备份目录", help="从指定批次恢复原图、镜像和哈希清单")
    parser.add_argument("--dry-run", action="store_true", help="仅检图并列出目标路径，零写入")
    parser.add_argument("--backup-dir", type=Path, metavar="父目录", help="在此创建时间戳目录，默认位于权威库的 _历史替换备份/")
    args = parser.parse_args(argv)
    if args.rollback and (args.dry_run or args.backup_dir):
        parser.error("--rollback 请单独使用")
    try:
        with exclusive_run():
            if args.rollback:
                rollback(args.rollback)
            else:
                changes = prepare(args.source.expanduser().absolute())
                if args.dry_run:
                    print("预演完成。")
                elif all(c.before == c.after for c in changes):
                    validator.check_assets()
                    print("目标文件已是交付版本。")
                else:
                    backup(changes, args.backup_dir or BACKUPS)
                    apply(changes, validate=True)
                    print("入库完成，静态资产校验通过。")
    except (OSError, ValueError, TypeError, KeyError) as exc:
        print(f"失败：{exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
