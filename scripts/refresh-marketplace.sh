#!/bin/bash
# 刷新 Claude 插件 marketplace 的 git 仓库，直接采用 proxy.sh 探测出的线路
# （直连或某个代理，结果缓存 30 分钟）。
#
# 背景：`claude plugin marketplace update` 会用自己内置的 git 调用，
# 直连失败后还会尝试 SSH（git@github.com），在非交互环境里等 120s 才超时，
# 整个步骤能卡 4 分钟以上。这里先用外部 git 把仓库刷到最新，
# 再交给 claude 读取本地结果，避免它重新 clone。
#
# 用法：refresh-marketplace.sh <marketplace 名> [分支]
#   refresh-marketplace.sh plannotator main

set -u

name=${1:?usage: refresh-marketplace.sh <marketplace> [branch]}
branch=${2:-main}

MP="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/marketplaces/$name"
if [ ! -d "$MP/.git" ]; then
    echo "  ✗ marketplace 目录不存在：$MP"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/proxy.sh"

# 网络操作禁止交互式凭证提示，否则会一直等输入
export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"
# 不继承调用方的 GIT_CONFIG_* 改写规则（本脚本按探测结果自己加 -c），
# 否则对镜像 URL 会二次改写（双层前缀）。
unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 \
      GIT_CONFIG_KEY_1 GIT_CONFIG_VALUE_1 GIT_CONFIG_KEY_2 GIT_CONFIG_VALUE_2

# 启动探测阶段已经决定线路（空串=直连），这里直接复用，不再逐个候选试。
prefix="$(gh_proxy_detect 2>/dev/null)"
cfg=()
if [ -n "$prefix" ]; then
    cfg=(-c "url.${prefix}https://github.com/.insteadOf=https://github.com/")
fi

if (
    cd "$MP" || exit 1
    timeout -k 5 120 git "${cfg[@]}" fetch --depth 1 origin "$branch" &&
        git reset --hard "origin/$branch"
) >/dev/null 2>&1; then
    echo "  ✓ $name marketplace 已刷新（${prefix:-直连}）"
    exit 0
fi

echo "  ✗ $name marketplace 刷新失败（${prefix:-直连} 不可用）"
exit 1
