#!/bin/bash
# SSH Agent设置脚本
# 使用方式: source tool/ssh-agent.sh

# 获取脚本所在目录（兼容 Linux 与 macOS）
_sam_script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
_sam_current_key_file="$_sam_script_dir/../.ssh_keys/current_key"
_sam_prev_agent_started="${_SAM_AGENT_STARTED:-false}"
_sam_prev_agent_pid="${_SAM_STARTED_AGENT_PID:-}"
_sam_prev_key_added="${_SAM_KEY_ADDED_BY_US:-false}"
_sam_prev_key_path="${_SAM_KEY_PATH:-}"
_SAM_AGENT_STARTED=false
_SAM_KEY_ADDED_BY_US=false
_SAM_KEY_PATH=""

_sam_is_sourced() {
    [[ "${BASH_SOURCE[0]}" != "$0" ]]
}

# 停止由本脚本新启动的临时 agent（用于失败回滚）
_sam_cleanup_new_agent_on_error() {
    if [[ "${_SAM_AGENT_STARTED:-false}" == "true" ]]; then
        eval "$(ssh-agent -k)" >/dev/null 2>&1 || true
        _SAM_AGENT_STARTED=false
    fi
}

_sam_cleanup_temp_vars() {
    unset _sam_script_dir _sam_current_key_file _sam_target_fp _sam_added_fps \
        _sam_prev_agent_started _sam_prev_agent_pid _sam_prev_key_added _sam_prev_key_path
    unset -f _sam_is_sourced _sam_cleanup_new_agent_on_error _sam_cleanup_temp_vars
}

# 检查 current_key 配置文件是否存在
if [[ ! -f "$_sam_current_key_file" ]]; then
    echo "错误: 未找到密钥配置文件: $_sam_current_key_file，请先运行 ./init.sh 初始化" >&2
    if _sam_is_sourced; then
        _sam_cleanup_temp_vars
        return 1
    else
        exit 1
    fi
fi

_SAM_KEY_PATH="$(head -n 1 "$_sam_current_key_file")"
_SAM_KEY_PATH="${_SAM_KEY_PATH%%$'\r'}"

# 检查密钥文件是否存在
if [[ -z "$_SAM_KEY_PATH" || ! -f "$_SAM_KEY_PATH" ]]; then
    echo "错误: 密钥文件不存在: ${_SAM_KEY_PATH:-<空>}，请重新运行 ./init.sh 初始化" >&2
    if _sam_is_sourced; then
        _sam_cleanup_temp_vars
        return 1
    else
        exit 1
    fi
fi

# 检查ssh-agent是否已经在运行
if [[ -n "${SSH_AUTH_SOCK:-}" && -S "${SSH_AUTH_SOCK:-}" ]]; then
    echo "✓ 使用现有的ssh-agent (PID: ${SSH_AGENT_PID:-未知})"
    if [[ "$_sam_prev_agent_started" == "true" && -n "$_sam_prev_agent_pid" && "${SSH_AGENT_PID:-}" == "$_sam_prev_agent_pid" ]]; then
        _SAM_AGENT_STARTED=true
    else
        _SAM_AGENT_STARTED=false
    fi
else
    echo "启动ssh-agent..."
    eval "$(ssh-agent -s)" > /dev/null
    _SAM_AGENT_STARTED=true
    _SAM_STARTED_AGENT_PID="${SSH_AGENT_PID:-}"
    echo "✓ ssh-agent已启动 (PID: $SSH_AGENT_PID)"
fi

# 判断密钥是否已添加到ssh-agent
# 1. 获取目标密钥的指纹（格式：密钥长度 指纹 注释）
_sam_target_fp="$(ssh-keygen -lf "$_SAM_KEY_PATH" 2>/dev/null | awk '{print $2}')"
if [[ -z "$_sam_target_fp" ]]; then
    echo "错误: 无法获取密钥指纹: $_SAM_KEY_PATH" >&2
    _sam_cleanup_new_agent_on_error
    if _sam_is_sourced; then
        _sam_cleanup_temp_vars
        return 1
    else
        exit 1
    fi
fi

# 2. 获取当前已添加的所有密钥指纹
_sam_added_fps="$(ssh-add -l 2>/dev/null || true)"
echo "目标密钥指纹: $_sam_target_fp"
echo "已添加的密钥指纹: $_sam_added_fps"

# 检查目标指纹是否在已添加列表中（使用 -Fq 防止空串或正则元字符误匹配）
if printf '%s\n' "$_sam_added_fps" | grep -Fq -- "$_sam_target_fp"; then
    if [[ "$_sam_prev_key_added" == "true" && "$_sam_prev_key_path" == "$_SAM_KEY_PATH" ]]; then
        _SAM_KEY_ADDED_BY_US=true
    else
        _SAM_KEY_ADDED_BY_US=false
    fi
    echo "✓ 密钥 $(basename "$_SAM_KEY_PATH") 已添加到ssh-agent，无需重复添加"
else
    # 添加密钥到ssh-agent
    echo "添加SSH密钥: $(basename "$_SAM_KEY_PATH")"
    if ssh-add "$_SAM_KEY_PATH"; then
        _SAM_KEY_ADDED_BY_US=true
        echo "✓ 密钥已成功添加到ssh-agent"
        echo ""
        echo "现在您可以在当前会话中使用SSH而无需重复输入密码:"
        echo "  ssh user@host"
        echo ""

        # 如果是我们启动的agent，提供清理命令
        if [[ "$_SAM_AGENT_STARTED" == "true" ]]; then
            echo "提示: 退出终端时将自动关闭临时 ssh-agent，也可手动运行:"
            echo "  eval \"\$(ssh-agent -k)\""
        fi
    else
        echo "✗ 密钥添加失败" >&2
        _sam_cleanup_new_agent_on_error
        if _sam_is_sourced; then
            _sam_cleanup_temp_vars
            return 1
        else
            exit 1
        fi
    fi
fi

_sam_cleanup_temp_vars
