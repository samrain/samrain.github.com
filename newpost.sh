#!/usr/bin/env bash
# -*- coding: utf-8 -*-
#
# newpost.sh —— 一条命令把「手绘图 + 感悟」发布到 Hugo 博客
#
# 用法（在仓库根目录执行）：
#   ./newpost.sh 图片1.png 图片2.png
#   ./newpost.sh                # 交互式询问图片路径
#
# 它做四件事：
#   1. 把原图压成 WebP（长边 1200 / q82 / method 6），落到 static/images/YYYY/MM/
#   2. 生成 content/posts/YYYY-MM-DD-<slug>.md（front matter 已填好，图片置顶）
#   3. 打开编辑器让你一次性补全标题/标签/正文
#   4. git add + git commit（不 push、不构建）
#
# 它不做的事：不动原图、不 push、不跑 hugo、不碰 Blog 产物仓库。
#
set -euo pipefail

# ---------- 可调参数（改这里即可） ----------
MAX_EDGE="${MAX_EDGE:-1200}"        # 长边像素上限
QUALITY="${QUALITY:-82}"            # WebP 质量
METHOD="${METHOD:-6}"               # WebP 压缩算法（0-6，6 最慢最好）
MAX_BYTES="${MAX_BYTES:-307200}"    # 体积硬指标 300KB
CATEGORY="${CATEGORY:-work}"        # 固定分类

# ---------- 输出助手 ----------
if [ -t 1 ]; then
  C_R=$'\033[31m'; C_G=$'\033[32m'; C_Y=$'\033[33m'; C_C=$'\033[36m'; C_D=$'\033[2m'; C_0=$'\033[0m'
else
  C_R=''; C_G=''; C_Y=''; C_C=''; C_D=''; C_0=''
fi
die()  { printf '%s✗ %s%s\n' "$C_R" "$*" "$C_0" >&2; exit 1; }
info() { printf '%s› %s%s\n' "$C_C" "$*" "$C_0"; }
ok()   { printf '%s✓ %s%s\n' "$C_G" "$*" "$C_0"; }
warn() { printf '%s! %s%s\n' "$C_Y" "$*" "$C_0" >&2; }

# ---------- 0. 环境校验 ----------
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

[ -f "$ROOT/config.toml" ] || die "当前目录不是 Hugo 仓库根目录（找不到 config.toml）：$ROOT"
[ -d "$ROOT/content/posts" ] || die "找不到 content/posts 目录"
command -v python3 >/dev/null 2>&1 || die "没找到 python3，请先安装"
python3 -c 'import PIL' 2>/dev/null || die "缺少 Pillow，请先执行：python3 -m pip install --user pillow"

# ---------- 1. 收集图片 ----------
IMAGES=()
for a in "$@"; do
  case "$a" in
    -h|--help)
      sed -n '4,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) IMAGES+=("$a") ;;
  esac
done

if [ ${#IMAGES[@]} -eq 0 ]; then
  [ -t 0 ] || die "没有传入图片，且当前不是交互终端"
  read -r -p "图片路径（多个用空格分隔）: " -a IMAGES
fi
[ ${#IMAGES[@]} -gt 0 ] || die "没有提供任何图片"

for img in "${IMAGES[@]}"; do
  [ -f "$img" ] || die "图片不存在：$img"
done

# ---------- 2. 交互：slug ----------
[ -t 0 ] || die "需要在交互终端里运行（要输入 slug）"

printf '%s\n' "$C_D" "提示：slug 会进 URL，用 3-5 个英文单词，小写短横线相连，如 today-i-learned" "$C_0"
SLUG=''
while :; do
  read -r -p "slug: " SLUG || die "输入被中断"
  SLUG="$(printf '%s' "$SLUG" | tr 'A-Z' 'a-z' | tr ' _' '--' | sed -e 's/--*/-/g' -e 's/^-//' -e 's/-$//')"
  if [ -z "$SLUG" ]; then warn "slug 不能为空"; continue; fi
  if ! printf '%s' "$SLUG" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$'; then
    warn "只允许小写字母 / 数字 / 短横线"; continue
  fi
  wc=$(( $(printf '%s' "$SLUG" | tr -cd '-' | wc -c) + 1 ))
  if [ "$wc" -gt 6 ]; then warn "单词有点多（$wc 个），建议 3-5 个，确认就回车，重来按 Ctrl+C"; fi
  break
done

# ---------- 3. 计算路径 ----------
TODAY="$(date +%Y-%m-%d)"
YEAR="$(date +%Y)"
MONTH="$(date +%m)"
NOW="$(date +%Y-%m-%dT%H:%M:%S%:z)"

MD_PATH="$ROOT/content/posts/${TODAY}-${SLUG}.md"
IMG_DIR="$ROOT/static/images/${YEAR}/${MONTH}"
IMG_URL_PREFIX="/images/${YEAR}/${MONTH}"

if [ -e "$MD_PATH" ]; then
  die "文章已存在：content/posts/${TODAY}-${SLUG}.md（换个 slug，或先处理掉旧文件）"
fi
mkdir -p "$IMG_DIR"

# ---------- 4. 压缩图片 ----------
export MAX_EDGE QUALITY METHOD MAX_BYTES
MD_IMG_LINES=()
idx=0
for src in "${IMAGES[@]}"; do
  base="$SLUG"
  n=1
  while [ -e "$IMG_DIR/${base}.webp" ]; do
    n=$((n + 1)); base="${SLUG}-${n}"
  done
  dst="$IMG_DIR/${base}.webp"

  info "压缩 $(basename "$src") → ${base}.webp"
  result="$(python3 - "$src" "$dst" <<'PY'
import os, sys
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
max_edge = int(os.environ["MAX_EDGE"])
quality  = int(os.environ["QUALITY"])
method   = int(os.environ["METHOD"])
cap      = int(os.environ["MAX_BYTES"])

def render(edge, q):
    im = Image.open(src)
    im.load()
    if im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info):
        im = im.convert("RGBA")
        bg = Image.new("RGB", im.size, (255, 255, 255))
        bg.paste(im, mask=im.split()[-1])
        im = bg
    else:
        im = im.convert("RGB")
    im.thumbnail((edge, edge), Image.LANCZOS)
    im.save(dst, "WEBP", quality=q, method=method)
    return os.path.getsize(dst)

size = render(max_edge, quality)
if size > cap:
    size = render(max_edge, 75)
if size > cap:
    size = render(1024, 75)

print(("OVER " if size > cap else "OK ") + str(size))
PY
)" || die "压缩失败：$src"

  case "$result" in
    OK*)   ok   "  $(basename "$dst")  $(awk -v b="${result#OK }" 'BEGIN{printf "%.1f", b/1024}') KB" ;;
    OVER*) warn "  $(basename "$dst")  $(awk -v b="${result#OVER }" 'BEGIN{printf "%.1f", b/1024}') KB —— 压不到 300KB 以内，照常写入" ;;
    *)     die "压缩脚本返回未知结果：$result" ;;
  esac

  MD_IMG_LINES+=("![](${IMG_URL_PREFIX}/${base}.webp)")
  idx=$((idx + 1))
done

# ---------- 5. 生成 Markdown 骨架 ----------
{
  printf -- '+++\n'
  printf 'title = ""\n'
  printf 'date = %s\n' "$NOW"
  printf 'tags = []\n'
  printf 'categories = ["%s"]\n' "$CATEGORY"
  printf 'draft = false\n'
  printf -- '+++\n\n'
  for line in "${MD_IMG_LINES[@]}"; do
    printf '%s\n\n' "$line"
  done
  printf '<<< 在这里写今天的感悟 >>>\n'
} > "$MD_PATH"

ok "已生成 content/posts/${TODAY}-${SLUG}.md"

# ---------- 6. 打开编辑器 ----------
# 优先级：NEWPOST_EDITOR > VISUAL > EDITOR > 自动探测（rhun 优先）
pick_editor() {
  local cand bin
  for cand in ${NEWPOST_EDITOR:+"$NEWPOST_EDITOR"} ${VISUAL:+"$VISUAL"} ${EDITOR:+"$EDITOR"}; do
    bin="${cand%% *}"
    if command -v "$bin" >/dev/null 2>&1; then
      printf '%s' "$cand"; return 0
    fi
    warn "跳过不存在的编辑器：$bin" >&2
  done
  for cand in "rhun --wait" "hx" "micro" "nvim" "vim" "vi" "nano"; do
    bin="${cand%% *}"
    if command -v "$bin" >/dev/null 2>&1; then
      printf '%s' "$cand"; return 0
    fi
  done
  return 1
}

EDITOR_CMD="$(pick_editor || true)"

if [ -z "$EDITOR_CMD" ]; then
  warn "没找到任何可用编辑器，请手动补全：$MD_PATH"
else
  info "打开编辑器：$EDITOR_CMD"
  case "$EDITOR_CMD" in
    *nano*)
      printf '%s\n' "  nano 里粘贴用 Ctrl+Shift+V 或 Shift+Insert（Ctrl+V 是翻页，粘不进去）" ;;
    *rhun*|*hx*)
      printf '%s\n' "  模态编辑器：按 i 进入插入模式再粘贴（Ctrl+Shift+V / 右键粘贴），Esc 后输入 :wq 回车保存退出" ;;
  esac
  read -r -a ED_ARGS <<< "$EDITOR_CMD"
  "${ED_ARGS[@]}" "$MD_PATH" || die "编辑器异常退出（退出码 $?）"
fi

# ---------- 7. 校验 ----------
check="$(python3 - "$MD_PATH" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
m = re.match(r"^\+\+\+\n(.*?)\n\+\+\+\n?(.*)$", text, re.S)
if not m:
    print("BAD 没有找到 front matter"); raise SystemExit
fm, body = m.group(1), m.group(2)
title = re.search(r'^title\s*=\s*"?(.*?)"?\s*$', fm, re.M)
tags  = re.search(r'^tags\s*=\s*\[(.*?)\]', fm, re.M)
t = (title.group(1).strip() if title else "")
if not t or t in ("TODO", "todo"):
    print("WARN 标题还是空的")
tg = (tags.group(1).strip() if tags else "")
if not tg:
    print("WARN 标签还是空的")
body = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", body).replace("<<< 在这里写今天的感悟 >>>", "").strip()
if not body:
    print("WARN 正文还是空的")
else:
    print("OK")
PY
)" || die "校验失败"

case "$check" in
  *BAD*) die "front matter 被改坏了，请检查：$MD_PATH" ;;
esac

warned=0
while IFS= read -r l; do
  case "$l" in WARN*) warn "  ${l#WARN }"; warned=1 ;; esac
done <<< "$check"

if [ "$warned" -eq 1 ]; then
  read -r -p "上面有未填项，仍要提交吗？[y/N] " ans
  case "$ans" in [yY]*) ;; *) warn "已取消提交，文件保留在 $MD_PATH"; exit 0 ;; esac
fi

# ---------- 8. 提交 ----------
if git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  git -C "$ROOT" add "$MD_PATH" "$IMG_DIR"
  git -C "$ROOT" commit -q -m "post: ${TODAY} ${SLUG}" && ok "已提交：post: ${TODAY} ${SLUG}"
else
  warn "当前目录不是 git 仓库，跳过提交"
fi

printf '\n'
ok "完成。接下来手动执行："
printf '   %sgit -C %s log -1 --stat%s\n' "$C_D" "$ROOT" "$C_0"
printf '   %sgit -C %s push%s\n' "$C_D" "$ROOT" "$C_0"
printf '   %s./dp.sh   # 若你的构建脚本叫这个名字%s\n\n' "$C_D" "$C_0"
