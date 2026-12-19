#!/usr/bin/env bash
# Build in a private staging copy. Only --push calls butler.
set -euo pipefail
kit=$(cd "$(dirname "$0")" && pwd -P)
development="$kit/../../01_正式开发"
source_project="$development/Godot4_LDtk实时热重载无字主工程"
tiled="$development/Tiled_鲸魂曲大世界关卡工程"
presets=${PRESETS_FILE:-"$kit/export_presets.cfg"}
editor=${GODOT_BIN:-godot}
uploader=${BUTLER_BIN:-butler}
mode=${1:---dry-run}
version=${2:-demo-local}
target=${3:-}
die() { echo "$*" >&2; exit 1; }
case "$mode" in
  --dry-run|--build|--build-qa|--push) ;;
  *) die "Usage: $0 [--dry-run|--build|--build-qa|--push] [version] [account/game]" ;;
esac
[[ $# -le 3 && "$version" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || die "Invalid release arguments"
if [[ -n "$target" && ! "$target" =~ ^[a-z0-9][a-z0-9-]*/[a-z0-9][a-z0-9-]*$ ]]; then
  die "Expected lowercase account/game"
fi
out="$kit/releases/$version"
# 单独目录和包标识，不生成可供 --push 读取的正式清单。
if [[ "$mode" == --build-qa ]]; then
  out="$kit/releases/qa/$version"
  mkdir -p "$kit/releases/qa"
fi
channels=(osx-universal windows-x64 html5)
payloads=(macos/WhaleRequiem.zip windows web)
if [[ "$mode" == --dry-run ]]; then
  echo "DRY RUN · local plan only · $version"
  echo "Stage a clean project copy. Import, then export macOS / Windows Desktop / Web with Godot 4.4.1."
  for i in 0 1 2; do
    python3 -c 'import shlex, sys; print(shlex.join(["butler","push",sys.argv[1],sys.argv[2],"--userversion",sys.argv[3]]))' "$out/${payloads[$i]}" "${target:-ACCOUNT/GAME}:${channels[$i]}" "$version"
  done
  exit 0
fi

integrity() {
  python3 - "$1" "$2" <<'PY'
import hashlib, json, sys, zipfile
from pathlib import Path
root, mode = Path(sys.argv[1]), sys.argv[2]
required = ['macos/WhaleRequiem.zip','windows/WhaleRequiem.exe','windows/WhaleRequiem.pck',
            'web/index.html','web/index.js','web/index.wasm','web/index.pck']
for name in required:
    p = root / name
    if not p.is_file() or not p.stat().st_size:
        sys.exit('Missing or empty export: '+name)
with zipfile.ZipFile(root / required[0]) as z:
    if z.testzip() or not any('.app/Contents/MacOS/' in n and not n.endswith('/') for n in z.namelist()):
        sys.exit('Invalid macOS application ZIP')
files = {}
for folder in ('macos','windows','web'):
    for p in sorted((root/folder).rglob('*')):
        if p.is_symlink():
            sys.exit('Unexpected external payload link: '+str(p))
        if p.is_file():
            files[p.relative_to(root).as_posix()] = hashlib.sha256(p.read_bytes()).hexdigest()
manifest = root/'sha256.json'
if mode=='write':
    manifest.write_text(json.dumps(files,indent=2)+'\n',encoding='utf-8')
elif json.loads(manifest.read_text(encoding='utf-8')) != files:
    sys.exit('Payload differs from the built release manifest')
PY
}

if [[ "$mode" == --push ]]; then
  [[ -n "$target" ]] || die "--push requires an explicit account/game"
  [[ -d "$out" ]] || die "Build the version first: $version"
  integrity "$out" verify
  command -v "$uploader" >/dev/null || die "butler is unavailable"
  for i in 0 1 2; do
    "$uploader" push "$out/${payloads[$i]}" "$target:${channels[$i]}" --userversion "$version"
  done
  exit 0
fi

[[ -f "$presets" && -f "$source_project/project.godot" ]] || die "Project or export preset missing"
command -v "$editor" >/dev/null || die "Set GODOT_BIN to the Godot 4.4.1 editor executable"
engine_version=$("$editor" --version)
[[ "$engine_version" == 4.4.1.stable* ]] || die "Expected stable Godot 4.4.1, found $engine_version"
mkdir -p "$kit/releases"
lock="$kit/releases/.$version.lock"
mkdir "$lock" || die "Build already in progress or stale lock: $lock"
stage=""
cleanup() {
  if [[ -n "$stage" ]]; then rm -rf -- "$stage"; fi
  rmdir "$lock"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
[[ ! -e "$out" ]] || die "Version already exists; choose a new version"
stage=$(mktemp -d "$kit/.export.XXXXXXXX")
project="$stage/project"
pkg="$stage/payload"
mkdir -p "$project" "$pkg/macos" "$pkg/windows" "$pkg/web"
rsync -a --exclude=.DS_Store --exclude='test_*' --exclude='capture_*' --exclude='export_*' \
  "$source_project"/{project.godot,assets,scenes,scripts} "$project/"
python3 "$kit/stage_campaign.py" "$tiled" "$project"
if [[ "$mode" == --build-qa ]]; then
  sed -e 's/custom_features="five_act"/custom_features="five_act,qa_tools"/g' \
      -e 's/game.whalerequiem.fiveacts"/game.whalerequiem.fiveacts.qa"/g' \
      "$presets" > "$project/export_presets.cfg"
  check_mode=--qa
else
  cp "$presets" "$project/export_presets.cfg"
  check_mode=--retail
fi
"$editor" --headless --path "$project" --import
"$editor" --headless --path "$project" --export-release macOS "$pkg/macos/WhaleRequiem.zip"
"$editor" --headless --path "$project" --export-release "Windows Desktop" "$pkg/windows/WhaleRequiem.exe"
"$editor" --headless --path "$project" --export-release Web "$pkg/web/index.html"
# Validate actual resource packs outside the project, including the copy inside the signed app.
python3 - "$pkg/macos/WhaleRequiem.zip" "$stage/macos.pck" <<'PYTHON'
import sys, zipfile
from pathlib import Path
with zipfile.ZipFile(sys.argv[1]) as archive:
    pack, = (name for name in archive.namelist() if name.endswith(".pck"))
    Path(sys.argv[2]).write_bytes(archive.read(pack))
PYTHON
for pack in "$stage/macos.pck" "$pkg/windows/WhaleRequiem.pck" "$pkg/web/index.pck"; do
  env -u WR_PLAYTEST_LOG -u WR_PLAYTEST_SAVE "$editor" --headless --main-pack "$pack" \
    --script "$kit/check_campaign.gd" -- --skip-title --world-path=/missing --start-room=A5_17 "$check_mode" \
    2>&1 | tee "$stage/check.log"
  grep -q '^CAMPAIGN_PASS ' "$stage/check.log" || die "Campaign failed to boot: $pack"
  if grep -q 'ERROR:' "$stage/check.log"; then die "Runtime errors in $pack"; fi
done
if [[ "$mode" != --build-qa ]]; then integrity "$pkg" write; fi
mv "$pkg" "$out"
printf 'Built %s\n' "$out"
