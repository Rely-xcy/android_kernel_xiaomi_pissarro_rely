#!/bin/sh
# ============================================================================
# 为 vendor 的内核源码目录补齐可用的本地 git 仓库
#
#   BakaSU/kernel/Kbuild 会检查 ../.git 是否存在，并在缺失时用 $(error) 中断，
#   还会用 `git rev-list --count HEAD` 推导 KSU_VERSION。git 不会提交嵌套的
#   .git 目录，所以克隆主仓库后这些目录天然没有历史，必须就地重建。
#
#   用法：
#     sh scripts/init-vendor-git.sh
#
#   幂等：目录自有的仓库已存在且 HEAD 可解析时不做任何改动。
# ============================================================================
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VENDORS="KernelSU KernelSU-Next BakaSU"

# 判断 $1 是否有属于自己的 git 仓库。必须在子目录里执行 rev-parse，
# 否则嵌套目录会向上找到主仓库，把主仓库误判成自己的历史。
has_own_git() {
    [ -e "$ROOT/$1/.git" ] || return 1
    top=$(git -C "$ROOT/$1" rev-parse --show-toplevel 2>/dev/null) || return 1
    [ "$top" = "$ROOT/$1" ]
}

for d in $VENDORS; do
    [ -d "$ROOT/$d" ] || continue

    if has_own_git "$d" &&
       git -C "$ROOT/$d" rev-parse --verify -q HEAD >/dev/null 2>&1; then
        continue
    fi

    echo "==> 初始化 $d/.git"
    rm -rf "$ROOT/$d/.git"
    git -C "$ROOT/$d" init -q
    git -C "$ROOT/$d" config user.name "rely-build"
    git -C "$ROOT/$d" config user.email "rely-build@localhost"
    git -C "$ROOT/$d" config commit.gpgsign false
    git -C "$ROOT/$d" add -A
    git -C "$ROOT/$d" commit -q -m "vendored Rely kernel source snapshot"

    has_own_git "$d" || {
        echo "初始化 $d/.git 后仍未建立自有仓库" >&2
        exit 1
    }
    git -C "$ROOT/$d" rev-parse --verify -q HEAD >/dev/null 2>&1 || {
        echo "初始化 $d/.git 后仍无法解析 HEAD" >&2
        exit 1
    }
done
