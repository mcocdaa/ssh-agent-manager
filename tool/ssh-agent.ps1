# SSH Agent设置脚本 (PowerShell版本)
# 使用方式: . .\tool\ssh-agent.ps1

# UTF-8 编码（无 BOM）
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding = [System.Text.Encoding]::UTF8

$_samScriptDir = $PSScriptRoot
$_samCurrentKeyFile = Join-Path $_samScriptDir "../.ssh_keys/current_key"
$script:_SAM_SSH_AGENT_READY = $false
$script:_SAM_KEY_ADDED_BY_US = $false
$script:_SAM_KEY_PATH = ""

# 校验密钥文件
if (-not (Test-Path $_samCurrentKeyFile)) {
    [Console]::Error.WriteLine("[ERROR] 密钥配置文件不存在: $_samCurrentKeyFile")
    Write-Host "[INFO] 请先运行根目录的 init.ps1" -ForegroundColor Cyan
    return
}
$_samKeyPath = (Get-Content $_samCurrentKeyFile -First 1)
if ($null -ne $_samKeyPath) {
    $_samKeyPath = $_samKeyPath.Trim()
}
if ([string]::IsNullOrWhiteSpace($_samKeyPath) -or -not (Test-Path $_samKeyPath)) {
    [Console]::Error.WriteLine("[ERROR] 私钥不存在: $_samKeyPath")
    return
}
$script:_SAM_KEY_PATH = $_samKeyPath

# 确保 Windows OpenSSH ssh-agent 服务处于运行状态（若被禁用则切换为手动并启动）
function Start-WindowsSshAgent {
    $service = Get-Service -Name ssh-agent -ErrorAction SilentlyContinue
    if (-not $service) {
        [Console]::Error.WriteLine("[ERROR] 未安装 Windows OpenSSH 客户端")
        return $false
    }

    if ($service.StartType -eq 'Disabled') {
        Write-Host "[INFO] 启用 ssh-agent 服务（禁用 -> 手动）..." -ForegroundColor Cyan
        Start-Process powershell -ArgumentList "-Command","Set-Service ssh-agent -StartupType Manual" -Verb RunAs -Wait
        $service.Refresh()
    }

    if ($service.Status -ne 'Running') {
        Write-Host "[INFO] 启动 ssh-agent 服务..." -ForegroundColor Cyan
        Start-Service ssh-agent
        $service.Refresh()
    }

    return $service.Status -eq 'Running'
}

if (-not (Start-WindowsSshAgent)) {
    [Console]::Error.WriteLine("[ERROR] ssh-agent 启动失败")
    return
}

Write-Host "[INFO] ssh-agent 服务运行中" -ForegroundColor Green

# 检查指纹并按需加载密钥
$_samTargetFingerprint = ((ssh-keygen -lf $_samKeyPath 2>$null) -split '\s+' | Select-Object -Index 1)
if ([string]::IsNullOrWhiteSpace($_samTargetFingerprint)) {
    [Console]::Error.WriteLine("[ERROR] 无法获取密钥指纹: $_samKeyPath")
    return
}
$_samAdded = (ssh-add -l 2>&1 | Out-String)

if ($_samAdded -match [regex]::Escape($_samTargetFingerprint)) {
    $script:_SAM_KEY_ADDED_BY_US = $false
    Write-Host "[INFO] 密钥已加载，无需重复操作" -ForegroundColor Green
}
else {
    Write-Host "[INFO] 加载密钥: $(Split-Path $_samKeyPath -Leaf)" -ForegroundColor Cyan
    ssh-add $_samKeyPath
    if ($LASTEXITCODE -eq 0) {
        $script:_SAM_KEY_ADDED_BY_US = $true
        Write-Host "[INFO] 密钥加载成功" -ForegroundColor Green
        Write-Host "[INFO] 现在可以直接免密登录：ssh 用户名@服务器IP" -ForegroundColor Yellow
    }
    else {
        [Console]::Error.WriteLine("[ERROR] 密钥加载失败")
        return
    }
}

$script:_SAM_SSH_AGENT_READY = $true

Write-Host "`n[INFO] 手动卸载当前密钥命令：ssh-add -d `"$_samKeyPath`"" -ForegroundColor Gray
