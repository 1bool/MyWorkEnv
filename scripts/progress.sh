#!/bin/bash
# progress.sh — 给长时间步骤加进度提示，避免误以为卡死
#
# 用法：
#   bash scripts/progress.sh run "<说明>" <命令...>      # 旋转指示 + 实时秒数
#   bash scripts/progress.sh note "<说明>"               # 只打印一行提示
#
# 说明里建议带上预估（如「约 1-3 分钟」），用户就知道该等多久。
# TTY 下用 \r 原地刷新；非 TTY（CI/日志）只打印开始/结束两行，避免刷屏。

set -u

_spin_run() {
    local label=$1
    shift
    local start now dur rc spinner
    start=$(date +%s)

    if [ -t 2 ]; then
        (
            i=0
            while :; do
                sleep 1
                i=$((i + 1))
                printf '\r  ⏳ %s ... %ss\033[K' "$label" "$i" >&2
            done
        ) &
        spinner=$!
    fi

    "$@"
    rc=$?

    if [ -n "${spinner:-}" ]; then
        kill "$spinner" 2>/dev/null
        wait "$spinner" 2>/dev/null
        printf '\r\033[K' >&2
        spinner=
    fi

    now=$(date +%s)
    dur=$((now - start))
    if [ "$rc" -eq 0 ]; then
        printf '  ✓ %s（%ss）\n' "$label" "$dur" >&2
    else
        printf '  ✗ %s 失败（%ss，退出码 %s）\n' "$label" "$dur" "$rc" >&2
    fi
    return "$rc"
}

cmd=${1:-}
case "$cmd" in
    run)
        shift
        label=${1:-}
        shift || true
        [ -n "$label" ] || { echo "progress.sh: 缺少说明" >&2; exit 2; }
        [ "$#" -gt 0 ] || { echo "progress.sh: 缺少命令" >&2; exit 2; }
        _spin_run "$label" "$@"
        ;;
    note)
        shift
        printf '  ⏳ %s\n' "${1:-}" >&2
        ;;
    *)
        cat >&2 <<'EOF'
usage:
  progress.sh run "<说明>" <命令...>
  progress.sh note "<说明>"
EOF
        exit 2
        ;;
esac