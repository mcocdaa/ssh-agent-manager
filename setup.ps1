# PowerShell 版本的 setup.sh
# 设置 UTF-8 编码
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding = [System.Text.Encoding]::UTF8

$_samRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$_samRoot = [System.IO.Path]::GetFullPath($_samRoot)

function _sam_log_info { param([string]$msg) Write-Host "[INFO] $msg" -ForegroundColor Green }
function _sam_log_warn { param([string]$msg) Write-Host "[WARN] $msg" -ForegroundColor Yellow }
function _sam_log_error { param([string]$msg) [Console]::Error.WriteLine("[ERROR] $msg") }

_sam_log_info "SSH Agent Manager root: $_samRoot"

# 导入 ssh-agent.ps1
$script:_SAM_SSH_AGENT_READY = $false
$script:_SAM_KEY_ADDED_BY_US = $false
$script:_SAM_KEY_PATH = ""
$_samAgentScript = Join-Path $_samRoot "tool/ssh-agent.ps1"
if (Test-Path $_samAgentScript) {
    . $_samAgentScript
} else {
    _sam_log_error "未找到脚本: $_samAgentScript"
    return
}

# 仅当本次会话确实加载了新密钥时才注册退出事件；绝不卸载预加载密钥或关闭系统服务
if ($script:_SAM_SSH_AGENT_READY -and $script:_SAM_KEY_ADDED_BY_US -and -not [string]::IsNullOrWhiteSpace($script:_SAM_KEY_PATH)) {
    Register-EngineEvent -SourceIdentifier PowerShell.Exiting -MessageData $script:_SAM_KEY_PATH -Action {
        $keyToUnload = $Event.MessageData
        if (-not [string]::IsNullOrWhiteSpace($keyToUnload)) {
            & ssh-add -d $keyToUnload 2>$null | Out-Null
        }
    } | Out-Null
    _sam_log_info "已注册会话退出钩子：退出时将自动卸载密钥 $(Split-Path $script:_SAM_KEY_PATH -Leaf)"
}
