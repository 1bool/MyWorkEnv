#!/bin/bash
# 大文件下载（GitHub release / raw 等）：直连优先，失败或持续低速时自动切镜像。
# 支持断点续传（-C -）与两次重试；低于 100KB/s 持续 20s 即判定当前线路不可用。
#
# 用法：ghdl.sh <输出文件> <GitHub 相对路径>
#   ghdl.sh /tmp/cc.zip anthropics/claude-code/releases/latest/download/claude-win32-x64.zip

set -u

out=${1:?usage: ghdl.sh <out> <github-relative-path>}
rel=${2:?usage: ghdl.sh <out> <github-relative-path>}
rel=${rel#/}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/proxy.sh"

urls=()
# 显式 GH_PROXY 排最前；否则直连优先
[ -n "${GH_PROXY:-}" ] && urls+=("${GH_PROXY}https://github.com/$rel")
urls+=("https://github.com/$rel")
for p in $GH_PROXY_CANDIDATES_DEFAULT; do
    [ "$p" = "${GH_PROXY:-}" ] && continue
    urls+=("${p}https://github.com/$rel")
done

part="$out.part"
mkdir -p "$(dirname "$out")" 2>/dev/null || true
trap 'rm -f "$part"' EXIT

for u in "${urls[@]}"; do
    printf '  ↓ %s\n' "${u#https://github.com/}"
    for try in 1 2; do
        if curl -fL -# -C - --connect-timeout 10 --max-time 900 \
                --speed-limit 100000 --speed-time 20 "$u" -o "$part"; then
            mv -f "$part" "$out"
            exit 0
        fi
        sleep 2
    done
    rm -f "$part"
done

exit 1
