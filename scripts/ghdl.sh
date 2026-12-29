#!/bin/bash
# 大文件下载（GitHub release / raw 等）：直接采用 proxy.sh 探测出的线路
# （直连或某个代理，结果缓存 30 分钟，见 scripts/proxy.sh），不再逐个候选试。
# 支持断点续传（-C -）与两次重试；低于 100KB/s 持续 20s 即判定本次下载不可用。
#
# 用法：ghdl.sh <输出文件> <GitHub 相对路径>
#   ghdl.sh /tmp/cc.zip anthropics/claude-code/releases/latest/download/claude-win32-x64.zip

set -u

out=${1:?usage: ghdl.sh <out> <github-relative-path>}
rel=${2:?usage: ghdl.sh <out> <github-relative-path>}
rel=${rel#/}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/proxy.sh"

# 启动探测阶段已经决定走哪条线路（空串=直连），这里直接复用，不再回退枚举。
prefix="$(gh_proxy_detect 2>/dev/null)"
url="${prefix}https://github.com/$rel"

part="$out.part"
mkdir -p "$(dirname "$out")" 2>/dev/null || true
trap 'rm -f "$part"' EXIT

printf '  ↓ %s\n' "${prefix:-<direct>}"
for _ in 1 2; do
    if curl -fL -# -C - --connect-timeout 10 --max-time 900 \
            --speed-limit 100000 --speed-time 20 "$url" -o "$part"; then
        mv -f "$part" "$out"
        exit 0
    fi
    sleep 2
done

exit 1
