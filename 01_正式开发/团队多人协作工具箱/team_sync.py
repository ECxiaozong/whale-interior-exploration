#!/usr/bin/env python3
"""鲸魂曲团队协作入口。提交验收需要 Python 3.10+、Pillow 和 Git。"""
import argparse
import fnmatch
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from collections import defaultdict

HERE = Path(__file__).resolve().parent
MANIFEST = HERE / "团队领地与防撞车分工表.json"
GODOT = "01_正式开发/Godot4_LDtk实时热重载无字主工程"
TILED = "01_正式开发/Tiled_鲸魂曲大世界关卡工程"
FORMAL_LEVELS = Path(TILED) / "正式关卡"
FORMAL_WORLD = FORMAL_LEVELS / "正式大世界.world"
LDTK = "99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程"
CI = "05_工程化CI与规范/工程化CI与团队开发规范"
ROLES = ("designer", "art", "audio", "code", "all")


class Stop(Exception):
    """可直接展示给队友的操作提示。"""


class RoleConflict(Stop):
    """需由对应分工确认才能继续。"""


def run(root, command, timeout=120):
    try:
        return subprocess.run(command, cwd=root, capture_output=True, text=True,
                              encoding="utf-8", errors="surrogateescape", timeout=timeout,
                              env=dict(os.environ, GIT_TERMINAL_PROMPT="0", PYTHONDONTWRITEBYTECODE="1",
                                       LC_ALL="C"))
    except subprocess.TimeoutExpired:
        raise Stop("等待超时。请检查网络和 GitHub Desktop 的登录状态，再重试。")


def git(root, *args):
    return run(root, ["git", *args])


def checked(result, hint):
    if result.returncode:
        raise Stop(hint + "\n" + (result.stderr or result.stdout).strip())
    return result.stdout


def changes(root):
    raw = checked(git(root, "status", "--porcelain=v1", "--no-renames", "-z", "-uall"),
                  "无法读取改动，请在 GitHub Desktop 打开这个仓库。")
    return sorted({entry[3:] for entry in raw.split("\0") if entry})


def matches(path, patterns):
    return any(fnmatch.fnmatchcase(path, pattern) for pattern in patterns)


def owner(path, manifest):
    if matches(path, manifest["shared"]):
        return "shared"
    for role, area in manifest["roles"].items():
        if matches(path, area["paths"]):
            return role
    return "shared"


def room_files(paths):
    # 设计意图随同名房间认领，即使本次只改了说明也要显示幕和房号。
    return {Path(p.removesuffix(".intent.json") + ".tmj" if p.endswith(".intent.json") else p)
            for p in paths if p.endswith((".tmj", ".ldtkl", ".intent.json"))}


def describe(paths, manifest, role):
    groups = defaultdict(list)
    conflicts = []
    for path in paths:
        area = owner(path, manifest)
        groups[area].append(path)
        if role not in ("all", area) and area != "shared":
            conflicts.append(path)
    rooms = sorted({p.stem for p in room_files(paths)})
    if rooms:
        print("关卡房间：" + "、".join(rooms))
        formal_rooms = [p for p in room_files(paths) if p.parent.parent == FORMAL_LEVELS]
        for act in manifest["acts"]:
            claimed = sorted(p.stem for p in formal_rooms if p.match(act["room_pattern"]))
            if claimed:
                print(f"  {act['claim']}（{act['area']}）：{'、'.join(claimed)}")
    if any(matches(path, manifest["shared_level_files"]) for path in paths):
        print("公共关卡文件有改动，请和本次整合人核对。")
    for area, files in groups.items():
        print(f"{manifest['roles'].get(area, {}).get('label', '公共文件')}（{len(files)}）")
        for path in files:
            print("  " + path)
    if not paths:
        print("工作区干净。")
    if conflicts:
        print("⚠ 以下改动属于其他分工，请和负责人核对：\n  " + "\n  ".join(conflicts))
    elif role == "all" and len(groups.keys() - {"shared"}) > 1:
        print("⚠ 本次改动涉及多个分工，请逐项核对负责人。")
    return conflicts


def commit_message(paths, manifest):
    areas = {owner(p, manifest) for p in paths} - {"shared"}
    rooms = sorted({p.stem for p in room_files(paths)})
    if areas == {"designer"}:
        return "level(" + (",".join(rooms) or "world") + "): 更新关卡地形与机关"
    scope = ",".join(sorted({Path(p).parts[0] for p in paths})[:3])
    prefix, summary = {frozenset(["art"]): ("art", "更新美术素材"),
                       frozenset(["audio"]): ("art", "更新音频"),
                       frozenset(["code"]): ("feat", "更新程序脚本")}.get(
                           frozenset(areas), ("chore", "同步团队修改"))
    return f"{prefix}({scope}): {summary}"


def mid_rebase(root):
    for name in ("rebase-merge", "rebase-apply"):
        path = git(root, "rev-parse", "--git-path", name).stdout.strip()
        if path and (root / path).is_dir():
            return True
    return False


def ensure_resolved(root):
    if mid_rebase(root):
        raise Stop("两份提交需要合并。请在 GitHub Desktop 查看冲突文件，与队友选定保留内容，"
                   "保存后标记已解决并继续变基。要退回拉取前，可选择中止变基（git rebase --abort）。")
    if checked(git(root, "ls-files", "-u"), "无法检查冲突文件。"):
        raise Stop("本地还有冲突文件。请在 GitHub Desktop 查看并与队友合并两份修改。"
                   "若出现在拉取之后，Git 可能已把本地工作保存在暂存栈（stash），请保留该备份直到核对完成。")


def upstream(root):
    branch = git(root, "symbolic-ref", "--quiet", "--short", "HEAD").stdout.strip()
    remote = git(root, "config", "--get", f"branch.{branch}.remote").stdout.strip()
    ref = git(root, "config", "--get", f"branch.{branch}.merge").stdout.strip()
    if not branch or not remote or not ref.startswith("refs/heads/"):
        raise Stop("当前分支还没有关联团队分支。请在 GitHub Desktop 选择团队分支，或使用 Publish branch 后重试。")
    return remote, ref


def pull(root):
    ensure_resolved(root)
    upstream(root)
    result = git(root, "pull", "--rebase", "--autostash")
    ensure_resolved(root)  # Autostash conflicts can accompany a successful exit.
    checked(result, "未能拉取。请确认网络、仓库权限与 GitHub Desktop 登录状态，再双击 01。")
    print("🟢 已拉取团队进度，本地修改已保留。")


def validator(root, script, *args):
    if not (root / script).is_file():
        return
    print(f"检查 {script.name} …", flush=True)
    result = run(root, [sys.executable, str(script), *args])
    if result.returncode and "No module named 'PIL'" in result.stderr:
        raise Stop(f"{script.name} 需要 Pillow 读取图集。请让程序同学配置带 Pillow 的 Python，再双击 02。")
    if result.returncode:
        raise Stop(f"{script.name} 检查未通过，请按下列提示修复后重试。\n"
                   + (result.stdout + result.stderr).strip())


def guard_files(root, paths):
    for path in paths:
        p = root / path
        if not p.exists():  # Allow removal of accidentally tracked caches or broken files.
            continue
        if any(part in (".godot", "__pycache__", ".pytest_cache") for part in Path(path).parts) or matches(
                p.name, [".DS_Store", "*.tmp", "*.temp", "*.sw?", "*~", "*.bak", "*.pyc", ".#*", "~$*"]):
            raise Stop("请将缓存或临时文件移出提交：" + path)
        if p.name.endswith(".intent.json") or p.suffix.lower() in (".tmj", ".tsj", ".world", ".ldtk", ".ldtkl"):
            try:
                with p.open(encoding="utf-8") as stream:
                    doc = json.load(stream, parse_constant=reject_constant)
                if not isinstance(doc, dict):
                    raise ValueError("关卡文件应是 JSON 对象")
            except (ValueError, OSError) as exc:
                raise Stop(f"关卡 JSON 不完整：{path}\n请等待地图编辑器保存完成后重试。{exc}")


def project_checks(root, skip):
    result = run(root / GODOT, [sys.executable, "-c",
                 "from pathlib import Path; import sys; from validate_ldtk_godot import check_tiled_world; "
                 "check_tiled_world(Path(sys.argv[1]), required_rooms=False)", str(root / FORMAL_WORLD)])
    checked(result, f"{FORMAL_WORLD} 检查未通过。")
    if not skip:
        validator(root, Path(TILED) / "validate_tiled_world.py", "--要求可步行接缝")
        validator(root, Path("whale.py"), "world", "regressions")
        validator(root, Path(LDTK) / "validate_ldtk_world.py")
        validator(root, Path(GODOT) / "validate_ldtk_godot.py")
        validator(root, Path(CI) / "sync_assets_to_builds.py", "--check")


def reject_constant(value):
    raise ValueError("无效的 JSON 数值 " + value)


def outgoing(root):
    raw = checked(git(root, "diff", "--name-only", "--no-renames", "-z", "@{upstream}...HEAD"),
                  "无法比较团队分支，请先在 GitHub Desktop 获取最新进度。")
    return {p for p in raw.split("\0") if p}


def push(root, args, manifest):
    ensure_resolved(root)
    local = changes(root)
    tracking = git(root, "rev-parse", "--verify", "--quiet", "@{upstream}").returncode == 0
    paths = sorted(set(local) | (outgoing(root) if tracking else set()))
    if describe(paths, manifest, args.role) and not args.force:
        raise RoleConflict("提交已暂停。请核对误改的文件，或与负责人确认后使用 --force 放行跨角色改动。")
    guard_files(root, paths)
    if local:
        message = args.message if args.message is not None else commit_message(local, manifest)
        header = message.partition("\n")[0]
        match = re.fullmatch(r"(?:feat|fix|level|art|docs|refactor|chore)(?:\([^()\n]+\))?: (\S.*)", header)
        if not match or not re.search(r"[\u3400-\u9fff]", match[1]):
            raise Stop("提交说明须使用项目规定的英文前缀和中文说明，例如 art(audio): 更新音频。")
        print("提交说明：" + message)
    if args.dry_run:
        project_checks(root, args.skip_checks)
        print("预演完成。工作区、提交历史和远端均保持原状。")
        return
    remote, ref = upstream(root)
    if local:
        checked(git(root, "add", "-A"), "暂存失败，文件已保留。")
        staged = checked(git(root, "diff", "--cached", "--name-only", "--no-renames", "-z"),
                         "无法读取待提交内容。")
        staged_paths = {path for path in staged.split("\0") if path}
        if staged_paths - set(local):
            raise Stop("预览后出现了新文件，请再次运行 02 核对清单。")
        tree = checked(git(root, "write-tree"), "无法读取暂存版本。")
        guard_files(root, paths)
        project_checks(root, args.skip_checks)
        if git(root, "diff", "--quiet").returncode or git(root, "write-tree").stdout != tree:
            raise Stop("检查期间文件又有改动，请等编辑器保存完成后再次运行 02。")
        if staged_paths:
            checked(git(root, "commit", "-m", message),
                    "提交失败。请双击 04 检查署名，修复提示的问题后重试。")
    else:
        project_checks(root, args.skip_checks)
    for attempt in range(3):
        previous = git(root, "rev-parse", "HEAD").stdout
        pull(root)
        if previous != git(root, "rev-parse", "HEAD").stdout and outgoing(root):
            guard_files(root, outgoing(root))
            project_checks(root, args.skip_checks)
        result = git(root, "push", "--porcelain", remote, "HEAD:" + ref)
        if not result.returncode:
            print("🟢 当前分支已同步到团队仓库。")
            return
        report = result.stdout + result.stderr
        if attempt == 2 or not any(msg in report for msg in ("fetch first", "non-fast-forward", "failed to update ref", "cannot lock ref")):
            checked(result, "推送未完成，本地提交已保存。请检查网络、分支权限后再次运行 02。")
        print("队友刚刚推送，正在拉取并重试。")


# Relative engine paths preserve the runtime's resource references. LDtk's three
# existing atlas definitions use flat filenames; keep those paths as well.
ART_SOURCES = (
    ("02_权威美术与音频资产/场景瓦片与视差背景包/tilesets", "environment/tilesets", ("*.png", "*.tres", "*.tscn")),
    ("02_权威美术与音频资产/场景瓦片与视差背景包/props", "environment/props", ("*.png", "*.json")),
    ("02_权威美术与音频资产/美术精灵动画帧包", "sprites", ("*.png", "*.json", "*.tres")),
    ("02_权威美术与音频资产/音频与原声带包", "audio", ("audio_manifest.json", "**/*.wav")),
    ("02_权威美术与音频资产/Godot4_像素着色器与氛围特效库/shaders", "shaders", ("*.gdshader",)),
)
FLAT_ATLASES = {"wall_2x2_autotile_sheet.png", "fluid_water_acid_sheet.png", "props_sheet.png"}


def asset_pairs(root):
    pairs = {}
    for folder, area, patterns in ART_SOURCES:
        source = root / folder
        files = sorted({f for pattern in patterns for f in source.glob(pattern)
                        if f.is_file() and not f.name.startswith("00_")})
        if not files:
            raise Stop("缺少美术或音频源文件，请检查源包：" + folder)
        for file in files:
            relative = Path("assets") / area / file.relative_to(source)
            adapted = root / "99_历史归档与废弃原型/Godot4_鲸魂曲原型工程" / relative
            if file.suffix in (".tres", ".tscn") and adapted.is_file():
                file = adapted  # Godot build-specific resource references.
            for engine in (GODOT, LDTK):
                dest = root / engine / relative
                pairs[dest] = file
            if (root / TILED).is_dir() and area in ("environment/tilesets", "environment/props") and file.suffix == ".png":
                pairs[root / TILED / "assets" / file.name] = file
            if file.name in FLAT_ATLASES:
                pairs[root / LDTK / "assets" / file.name] = file
    # 第五幕彩蛋短曲随 Godot 主工程分发，旧版 LDtk 不加载。
    chime = root / "02_权威美术与音频资产/音频与原声带包/sfx/worldline_chime.mp3"
    if chime.is_file():
        pairs[root / GODOT / "assets/audio/sfx/worldline_chime.mp3"] = chime
    overlay = root / "99_历史归档与废弃原型/Godot4_鲸魂曲原型工程/scripts/addon/colorblind_pattern_overlay.gdshader"
    if overlay.is_file():
        for engine in (GODOT, LDTK):
            pairs[root / engine / "assets/shaders" / overlay.name] = overlay
    # NPC and effect sprites use the filenames registered in the existing CI map.
    mapping = root / CI / "asset_sync_map.json"
    if mapping.is_file():
        for source, destinations in json.loads(mapping.read_text(encoding="utf-8"))["copies"].items():
            for dest in map(Path, destinations):
                if dest.parts[:3] == ("99_历史归档与废弃原型", "Godot4_鲸魂曲原型工程", "assets") and dest.parts[3] in ("npc", "vfx"):
                    for engine in (GODOT, LDTK):
                        pairs[root / engine / Path(*dest.parts[2:])] = root / source
    for dest, src in pairs.items():
        if not src.is_file() or not src.resolve().is_relative_to(root) or dest.resolve() != dest:
            raise Stop(f"资产路径异常，请检查源文件和目标目录：{src} → {dest}")
    return pairs


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def replace_bytes(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        stage = Path(handle.name)
        try:
            handle.write(data)
            handle.flush()
            stage.chmod(path.stat().st_mode & 0o777 if path.exists() else 0o644)
            os.replace(stage, path)
        finally:
            stage.unlink(missing_ok=True)


def sync_art(root):
    for project in (LDTK, GODOT):
        if not (root / project / "assets").is_dir():
            raise Stop(f"找不到 {project}/assets，请先拉取完整仓库。")
    helper = Path(CI) / "sync_assets_to_builds.py"
    if (root / helper).is_file():
        help_text = run(root, [sys.executable, str(helper), "--help"]).stdout
        flag = "--apply" if "--apply" in help_text and "--sync" not in help_text else "--sync"
        validator(root, helper, flag)
    pairs = asset_pairs(root)
    hashes = {src: digest(src) for src in set(pairs.values())}
    updated = 0
    for dest, src in pairs.items():
        if not dest.is_file() or digest(dest) != hashes[src]:
            replace_bytes(dest, src.read_bytes())
            updated += 1
    for dest, src in pairs.items():
        if digest(dest) != hashes[src] or digest(src) != hashes[src]:
            raise Stop(f"同步期间文件发生变化，请再次运行 03：{src.name}")
    # Keep the runtime's existing integrity catalogue aligned with distributed art.
    catalogue = root / GODOT / "assets/source_sha256.json"
    if catalogue.is_file():
        existing = json.loads(catalogue.read_text(encoding="utf-8"))
        revised = dict(existing)
        for dest, src in pairs.items():
            if dest.is_relative_to(root / GODOT) and dest.suffix != ".wav":
                revised[dest.relative_to(root / GODOT).as_posix()] = hashes[src]
        if revised != existing:
            replace_bytes(catalogue, (json.dumps(revised, indent=2, sort_keys=True, ensure_ascii=False) + "\n").encode())
    print(f"🟢 工程素材已同步。更新 {updated} 份副本，逐份校验 {len(pairs)} 份，0 处漂移。")


def doctor(root):
    def line(ok, label, remedy):
        print(("🟢 " if ok else "🟡 ") + label + ("" if ok else " · " + remedy))

    for key, field in (("user.name", "姓名"), ("user.email", "邮箱")):
        line(bool(git(root, "config", "--get", key).stdout.strip()), "Git " + field,
             "在 GitHub Desktop → Settings → Git 填写" + field)
    remotes = git(root, "remote").stdout.splitlines()
    branch = git(root, "symbolic-ref", "--short", "HEAD").stdout.strip()
    remote = git(root, "config", "--get", f"branch.{branch}.remote").stdout.strip()
    remote = remote or ("origin" if "origin" in remotes else next(iter(remotes), ""))
    online = False
    if remote:
        try:
            online = run(root, ["git", "ls-remote", remote, "HEAD"], timeout=12).returncode == 0
        except Stop:
            pass
    line(online, "团队远端 " + (remote or "未设置"), "在 GitHub Desktop 登录，确认网络和仓库权限")
    for name in ("Tiled.app", "LDtk.app", "Godot-4.4.1.app"):
        options = [base / name for base in (Path.home() / "Applications", Path("/Applications"))]
        app = next((p for p in options if p.is_dir()), None)
        line(app is not None, str(app or name), "请安装到“应用程序”或个人 Applications 文件夹")
    attrs = (root / ".gitattributes").is_file()
    line(attrs, ".gitattributes", "请程序同学补充团队仓库的属性规则")
    for filetype, attribute, expected, label in (("png", "diff", "unset", "美术二进制保护"),
                                                 ("wav", "diff", "unset", "音频二进制保护"),
                                                 ("tmj", "eol", "lf", "Tiled 房间换行 LF"),
                                                 ("tsj", "eol", "lf", "Tiled 图块集换行 LF"),
                                                 ("world", "eol", "lf", "Tiled 世界换行 LF"),
                                                 ("ldtkl", "eol", "lf", "房间换行 LF"),
                                                 ("ldtk", "eol", "lf", "主索引换行 LF"),
                                                 ("command", "eol", "lf", "启动器换行 LF")):
        result = git(root, "check-attr", attribute, "--", "probe." + filetype)
        ok = attrs and result.stdout.rstrip().endswith(": " + expected)
        if not ok and filetype in {"png", "wav"}:
            lfs = git(root, "check-attr", "filter", "--", "probe." + filetype)
            ok = attrs and lfs.stdout.rstrip().endswith(": lfs")
        line(ok, label, "请程序同学核对 *." + filetype + " 的 Git 属性")
    line(git(root, "lfs", "version").returncode == 0, "Git LFS 已安装", "请安装 Git LFS 后重开 GitHub Desktop")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest="command", required=True)
    for name, help_text in (("status", "查看改动与分工"), ("pull", "拉取团队进度"), ("push", "自检、提交并推送"),
                            ("sync-art", "同步关卡编辑器与引擎素材"), ("doctor", "新人体检")):
        sub = commands.add_parser(name, help=help_text)
        if name in ("status", "push"):
            sub.add_argument("--role", choices=ROLES, help="本次分工")
        if name == "push":
            sub.add_argument("-m", "--message", help="提交说明，默认自动生成")
            sub.add_argument("--dry-run", action="store_true", help="只看提交预演")
            sub.add_argument("--skip-checks", action="store_true", help="跳过其余工程验证，保留正式大世界、文件与分工检查")
            sub.add_argument("--force", action="store_true", help="仅放行已确认的跨角色改动")
    args = cli.parse_args()
    if not shutil.which("git"):
        raise Stop("未找到 Git。请安装 macOS 命令行工具后重新打开启动器。")
    root = Path(checked(git(Path.cwd(), "rev-parse", "--show-toplevel"), "请先打开团队仓库。").strip()).resolve()
    if args.command in ("status", "push"):
        manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
        args.role = args.role or git(root, "config", "--get", "team.role").stdout.strip() or "all"
        if args.role not in ROLES:
            raise Stop("本机分工设置无效，请用 --role 选择本次分工。")
        if args.command == "status":
            describe(changes(root), manifest, args.role)
        else:
            push(root, args, manifest)
    elif args.command == "pull":
        pull(root)
    elif args.command == "sync-art":
        sync_art(root)
    else:
        doctor(root)


if __name__ == "__main__":
    try:
        main()
    except RoleConflict as exc:
        print("🟡 " + str(exc), file=sys.stderr)
        sys.exit(3)
    except (Stop, OSError, ValueError, KeyError) as exc:
        sys.exit("🟡 " + str(exc))
