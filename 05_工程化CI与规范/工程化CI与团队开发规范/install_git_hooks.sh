#!/bin/sh
set -eu

usage() { echo "用法：$0 [--dry-run | --apply]" >&2; }
[ "$#" -le 1 ] || { usage; exit 2; }
case "${1:---dry-run}" in
  --dry-run) apply=0 ;;
  --apply) apply=1 ;;
  --help|-h) usage; exit 0 ;;
  *) usage; exit 2 ;;
esac

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel)
cd "$root"
hooks=$(git rev-parse --git-common-dir)/hooks
target=$hooks/pre-commit
hook_body() {
  cat <<'HOOK'
#!/bin/sh
set -eu
root=$(git rev-parse --show-toplevel)
exec python3 -B "$root/工程化CI与团队开发规范/team_asset_linter.py" --staged
HOOK
}
echo "目标：$target"
hook_body
if git config --get core.hooksPath >/dev/null; then
  echo "检测到 core.hooksPath，请将上述调用接入团队现有钩子。" >&2
  [ "$apply" -eq 0 ] && exit 0
  exit 1
fi
if [ -L "$target" ] || [ -e "$target" ]; then
  if [ ! -L "$target" ] && [ -f "$target" ] && [ -x "$target" ] && hook_body | cmp -s - "$target"; then
    echo "已安装相同钩子。"
    exit 0
  fi
  echo "目标已有其他钩子或权限不同，请将上述调用合并到现有钩子。" >&2
  [ "$apply" -eq 0 ] && exit 0
  exit 1
fi
if [ "$apply" -eq 0 ]; then
  echo "预览完成。使用 --apply 安装。"
  exit 0
fi
mkdir -p "$hooks"
tmp=$(mktemp "$hooks/.pre-commit.XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
hook_body > "$tmp"
chmod 755 "$tmp"
# Publish atomically. If another installer wins the race, preserve its hook.
ln "$tmp" "$target"
echo "已安装 $target"
