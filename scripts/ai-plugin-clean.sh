#!/bin/bash
# 清理 AI 插件旧版本缓存（just ai-update 更新后调用）
#   Claude：~/.claude/plugins/cache/<marketplace>/<plugin>/<version>/ 只保留 installed_plugins.json 引用的版本
#   OpenCode：~/.cache/opencode/npm/@plannotator/opencode@latest/<时间戳>/ 只保留版本最高的一个
#
# 用法：ai-plugin-clean.sh [--dry-run]

set -u
dry=0
[ "${1:-}" = "--dry-run" ] && dry=1

removed=0

rm_dir() {
    local d="$1"
    [ -d "$d" ] || return 0
    if [ "$dry" = 1 ]; then
        echo "  [dry-run] rm $d"
    else
        rm -rf "$d"
    fi
    removed=$((removed + 1))
}

# ── Claude 插件缓存 ──
CLAUDE_PLUGINS_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
CLAUDE_CACHE_DIR="$CLAUDE_PLUGINS_DIR/plugins/cache"
INSTALLED="$CLAUDE_PLUGINS_DIR/plugins/installed_plugins.json"
if [ -f "$INSTALLED" ] && [ -d "$CLAUDE_CACHE_DIR" ]; then
    # 输出 "marketplace/plugin/version" 列表，保持 installed_plugins.json 引用的版本
    keep="$(python3 - "$INSTALLED" <<'PY' 2>/dev/null
import json, sys, os
p = sys.argv[1]
try:
    d = json.load(open(p, encoding='utf-8'))
except Exception:
    sys.exit(0)
for key, entries in d.get('plugins', {}).items():
    if '@' not in key:
        continue
    plugin, marketplace = key.split('@', 1)
    for e in entries or []:
        ip = e.get('installPath') or ''
        if not ip:
            continue
        parts = ip.replace('\\', '/').rstrip('/').split('/')
        # .../cache/<marketplace>/<plugin>/<version>
        if len(parts) >= 3:
            print('/'.join(parts[-3:]))
PY
)"
    for mp in "$CLAUDE_CACHE_DIR"/*/; do
        [ -d "$mp" ] || continue
        mpname="$(basename "$mp")"
        for pl in "$mp"*/; do
            [ -d "$pl" ] || continue
            plname="$(basename "$pl")"
            for ver in "$pl"*/; do
                [ -d "$ver" ] || continue
                vname="$(basename "$ver")"
                key="$mpname/$plname/$vname"
                printf '%s\n' "$keep" | grep -qxF "$key" && continue
                rm_dir "${ver%/}"
            done
        done
    done
fi

# ── OpenCode 包插件缓存（@plannotator/opencode@latest/<ts>）──
OC_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/opencode"
for base in "$OC_CACHE/npm/@plannotator/opencode@latest" "$OC_CACHE/packages/@plannotator/opencode@latest"; do
    [ -d "$base" ] || continue
    # 只保留时间戳最大的一个目录（按修改时间）
    newest="$(ls -1t "$base" 2>/dev/null | head -1)"
    [ -n "$newest" ] || continue
    for d in "$base"/*/; do
        [ -d "$d" ] || continue
        name="$(basename "$d")"
        [ "$name" = "$newest" ] && continue
        rm_dir "${d%/}"
    done
done

# 旧版本固定目录（opencode@0.28.67 等，config 只用 @latest）只保留最新的一份
for base in "$OC_CACHE/npm/@plannotator" "$OC_CACHE/packages/@plannotator"; do
    [ -d "$base" ] || continue
    for d in "$base"/opencode@*/; do
        [ -d "$d" ] || continue
        name="$(basename "$d")"
        [ "$name" = "opencode@latest" ] && continue
        # 若存在 @latest，固定版本目录都是遗留
        [ -d "$base/opencode@latest" ] && rm_dir "${d%/}"
    done
done

if [ "$dry" = 1 ]; then
    echo "  (dry-run) 将清理 $removed 项"
else
    echo "  ✓ AI 插件旧缓存已清理（$removed 项）"
fi
