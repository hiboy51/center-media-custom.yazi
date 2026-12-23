#!/usr/bin/env bash
set -euo pipefail

upstream_url=https://github.com/ENEmyr/center-media.yazi.git
upstream_ref=refs/remotes/upstream/main
offline=false

usage() {
    printf '%s\n' '用法：bash scripts/check-upstream.sh [--offline]' \
        '默认获取 ENEmyr/center-media.yazi 的 main，并与本地 main 比较。' \
        '--offline 使用上次获取的 upstream/main。'
}

fail() {
    printf '检查中止：%s\n' "$*" >&2
    exit 2
}

[[ $# -le 1 ]] || { usage >&2; exit 2; }
case ${1-} in
    '') ;;
    --offline) offline=true ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

export GIT_OPTIONAL_LOCKS=0 GIT_NO_LAZY_FETCH=1 GIT_NO_REPLACE_OBJECTS=1
if $offline; then
    export GIT_ALLOW_PROTOCOL=
fi

cd "$(dirname "${BASH_SOURCE[0]}")/.." || fail '无法进入脚本所在仓库。'
[[ $(git symbolic-ref -q HEAD) == refs/heads/main ]] ||
    fail '请从 Fork 的本地 main 分支运行。'
head=$(git rev-parse --verify HEAD) || fail '本地 main 尚无提交。'

remotes=$(git remote) || fail '无法列出远程仓库。'
upstream_source=$upstream_url
case $'\n'"$remotes"$'\n' in
    *$'\nupstream\n'*) upstream_source=upstream ;;
esac
effective_url=$(git ls-remote --get-url "$upstream_source") ||
    fail '无法读取上游获取地址。'
normalized_url=$(printf '%s' "$effective_url" | LC_ALL=C tr '[:upper:]' '[:lower:]')
normalized_url=${normalized_url%/}
case ${normalized_url%.git} in
    https://github.com/enemyr/center-media.yazi|git@github.com:enemyr/center-media.yazi|ssh://git@github.com/enemyr/center-media.yazi) ;;
    *) fail '上游获取地址必须指向 GitHub 上的 ENEmyr/center-media.yazi。请检查 upstream 和 Git URL 重写。' ;;
esac

if $offline; then
    printf '%s\n' '离线检查：使用本地缓存 upstream/main，远端当前状态未知。'
else
    printf '%s\n' '获取 ENEmyr/center-media.yazi 的 main。'
    git -c core.hooksPath=/dev/null -c http.followRedirects=false fetch \
        --no-tags --no-prune --no-prune-tags --no-recurse-submodules \
        --no-write-fetch-head --no-auto-maintenance --no-write-commit-graph \
        --show-forced-updates --refmap= -- "$upstream_source" "+refs/heads/main:$upstream_ref" ||
        fail '获取失败。可用 --offline 检查已有缓存。'
fi
candidate=$(git rev-parse --verify -q "$upstream_ref^{commit}") ||
    fail '没有 upstream/main 缓存。请先执行一次在线检查。'

dirty=$(git status --porcelain=v1 --untracked-files=normal) ||
    fail '无法读取工作区状态。'
if [[ -n $dirty ]]; then
    printf '%s\n' '工作区有未提交改动。本报告和试合并仅比较已提交的 HEAD 与 upstream/main。'
fi
printf '本地 main      %s\n上游 main      %s\n' "$head" "$candidate"

counts=$(git rev-list --left-right --count "$head...$candidate") ||
    fail '无法读取候选提交范围。'
read -r local_only upstream_only <<< "$counts"
printf '本地独有 %s 条提交，上游独有 %s 条提交。\n' "$local_only" "$upstream_only"
if [[ $upstream_only == 0 ]]; then
    printf '%s\n' '当前比较范围内没有上游候选提交。'
    exit 0
fi

base=$(git merge-base "$head" "$candidate") ||
    fail '找不到共同祖先。请检查仓库来源和浅克隆历史。'
printf '\n上游候选提交\n'
git --no-pager log --no-show-signature --no-color --format='%h %s' "$head..$candidate" ||
    fail '无法列出候选提交。'
printf '\n上游净改动（共同祖先 %s）\n' "$base"
git --no-pager -c core.quotePath=false diff --no-ext-diff --no-textconv \
    --name-status --find-renames "$base" "$candidate" -- ||
    fail '无法列出上游改动路径。'

printf '\n试合并与后续操作\n'
drivers=$(git config --name-only --get-regexp '^merge\..*\.driver$') ||
    [[ $? == 1 ]] || fail '无法检查 Git 的自定义合并驱动。'
renormalize=$(git config --type=bool --get merge.renormalize) ||
    [[ $? == 1 ]] || fail '无法读取 Git 的合并正规化设置。'
if [[ -n $drivers || $renormalize == true ]]; then
    printf '%s\n' '检测到自定义合并驱动或 merge.renormalize，试合并已跳过，请人工检查。'
elif merge_output=$(git merge-tree --write-tree --name-only --messages "$head" "$candidate"); then
    printf '%s\n' '已提交版本的试合并通过。审阅补丁后，可在单独分支合并或挑选所需提交。'
else
    merge_status=$?
    if [[ $merge_status != 1 ]]; then
        [[ -z $merge_output ]] || printf '%s\n' "$merge_output" >&2
        fail "试合并执行失败（Git 退出码 $merge_status）。Git 2.38 及以上支持此试合并模式。"
    fi
    printf '%s\n' '试合并发现冲突。请逐一检查下列路径，再决定合并或挑选提交。'
    printf '%s\n' "${merge_output#*$'\n'}"
fi

path_changed() {
    if git diff --quiet --no-ext-diff --no-textconv "$base" "$candidate" -- "$@"; then
        return 1
    else
        [[ $? == 1 ]] || fail '无法检查改动路径。'
    fi
}

printf '\n兼容性复核\n'
if path_changed '*.lua' ':(exclude)tests/**'; then
    printf '%s\n' '- Lua 运行代码有变更。检查 Yazi API、预览定位、终端图像协议和外部媒体工具调用。'
fi
if path_changed README.md '*.toml'; then
    printf '%s\n' '- README 或 TOML 有变更。核对 Yazi 最低版本、插件配置、默认选项、参数和快捷键。'
fi
if path_changed .github ci tests; then
    printf '%s\n' '- 工作流、检查脚本或测试有变更。核对测试覆盖、依赖版本和权限。'
fi
printf '%s\n' '请在审阅候选补丁后，按 ci/README.md 运行兼容性检查，并在实际终端中验证受影响的预览。'
