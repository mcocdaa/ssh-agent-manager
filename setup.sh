#!/bin/bash
# 使用方式: source setup.sh

_SAM_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

_sam_red='\033[0;31m'
_sam_green='\033[0;32m'
_sam_yellow='\033[0;33m'
_sam_nc='\033[0m'

_sam_log_info()  { echo -e "${_sam_green}[INFO]${_sam_nc} $*"; }
_sam_log_warn()  { echo -e "${_sam_yellow}[WARN]${_sam_nc} $*"; }
_sam_log_error() { echo -e "${_sam_red}[ERROR]${_sam_nc} $*" >&2; }

_sam_extract_exit_trap() {
    local raw
    raw="$(trap -p EXIT)"
    [[ -z "$raw" ]] && return 0
    raw="${raw#trap -- }"
    raw="${raw% EXIT}"
    if [[ "$raw" == \'*\' ]]; then
        raw="${raw#\'}"
        raw="${raw%\'}"
        raw="${raw//\'\\\'\'/\'}"
    fi
    printf '%s' "$raw"
}

_sam_unset_setup_temps() {
    unset _sam_red _sam_green _sam_yellow _sam_nc
    unset -f _sam_log_info _sam_log_warn _sam_log_error _sam_extract_exit_trap _sam_unset_setup_temps
}

_sam_log_info "SSH Agent Manager root: $_SAM_ROOT"

# shellcheck source=tool/ssh-agent.sh
# shellcheck disable=SC1091
if ! source "$_SAM_ROOT/tool/ssh-agent.sh"; then
    _sam_log_error "SSH Agent 初始化失败，跳过退出清理钩子注册"
    if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
        _sam_unset_setup_temps
        return 1
    else
        exit 1
    fi
fi

# 添加 shell 退出钩子：
# - 若由本脚本新启动了临时 agent，退出时关闭该 agent
# - 否则仅当本次确实通过 ssh-add 加载了密钥时卸载该密钥（绝不卸载预加载密钥）
# - 链式保留用户原有的 EXIT trap，不覆盖交互式 shell 的其他钩子
_sam_cleanup() {
    local exit_code=$?
    set +e

    if [[ "${_SAM_AGENT_STARTED:-false}" == "true" ]]; then
        if [[ -n "${SSH_AGENT_PID:-}" ]]; then
            echo -e "\n自动关闭临时 ssh-agent（PID: $SSH_AGENT_PID）..."
            eval "$(ssh-agent -k)" >/dev/null 2>&1 || true
        fi
    elif [[ "${_SAM_KEY_ADDED_BY_US:-false}" == "true" && -n "${_SAM_KEY_PATH:-}" ]]; then
        ssh-add -d "$_SAM_KEY_PATH" >/dev/null 2>&1 || true
    fi

    if [[ -n "${_SAM_PREV_EXIT_TRAP:-}" ]]; then
        (exit "$exit_code")
        eval "$_SAM_PREV_EXIT_TRAP"
    fi

    return "$exit_code"
}

if [[ "${_SAM_AGENT_STARTED:-false}" == "true" || "${_SAM_KEY_ADDED_BY_US:-false}" == "true" ]]; then
    if [[ "${_SAM_TRAP_INSTALLED:-false}" != "true" ]]; then
        _SAM_PREV_EXIT_TRAP="$(_sam_extract_exit_trap)"
        if [[ "$_SAM_PREV_EXIT_TRAP" == "_sam_cleanup" ]]; then
            _SAM_PREV_EXIT_TRAP=""
        fi
        trap _sam_cleanup EXIT
        _SAM_TRAP_INSTALLED=true
    fi
fi

_sam_unset_setup_temps
