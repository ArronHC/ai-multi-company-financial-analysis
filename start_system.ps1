param(
    [switch]$Stop,
    [switch]$NoBrowser
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$RootDir = $PSScriptRoot
$BackendDir = Join-Path $RootDir "backend"
$FrontendDir = Join-Path $RootDir "frontend"
$RuntimeDir = Join-Path $BackendDir ".runtime"
$PidsFile = Join-Path $RuntimeDir "pids.json"
$BackendPort = 8000
$FrontendPort = 5173
$BackendUrl = "http://127.0.0.1:$BackendPort"
$FrontendUrl = "http://127.0.0.1:$FrontendPort"

function Write-Info([string]$Msg) { Write-Host "[INFO] $Msg" -ForegroundColor Cyan }
function Write-Ok([string]$Msg)   { Write-Host "[ OK ] $Msg" -ForegroundColor Green }
function Write-Warn([string]$Msg) { Write-Host "[WARN] $Msg" -ForegroundColor Yellow }
function Write-Err([string]$Msg)  { Write-Host "[ERR ] $Msg" -ForegroundColor Red }

function Get-ListeningPids([int]$Port) {
    try {
        $conns = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
        if ($conns) {
            return ($conns | Select-Object -ExpandProperty OwningProcess -Unique)
        }
    } catch {}
    $pids = @()
    $lines = netstat -ano | Select-String ":$Port\s+.*LISTENING\s+(\d+)$"
    foreach ($line in $lines) {
        if ($line -match "(\d+)\s*$") {
            $pids += [int]$Matches[1]
        }
    }
    return ($pids | Select-Object -Unique)
}

function Test-HttpReady([string]$Url) {
    try {
        $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop
        return ($resp.StatusCode -ge 200 -and $resp.StatusCode -lt 400)
    } catch {
        return $false
    }
}

function Stop-ServiceOnPort([int]$Port, [string]$Label) {
    $pids = Get-ListeningPids -Port $Port
    if (-not $pids -or $pids.Count -eq 0) {
        Write-Info "$Label (端口 $Port) 未在运行。"
        return
    }
    foreach ($procId in $pids) {
        try {
            $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue
            $name = if ($proc) { $proc.ProcessName } else { "PID $procId" }
            Stop-Process -Id $procId -Force -ErrorAction Stop
            Write-Ok "已停止 $Label 进程: $name (PID=$procId, 端口 $Port)"
        } catch {
            Write-Warn "停止 PID=$procId 失败: $($_.Exception.Message)"
        }
    }
}

function Resolve-BackendPython {
    $candidates = @()
    $venvPy = Join-Path $BackendDir ".venv\Scripts\python.exe"
    if (Test-Path $venvPy) {
        $candidates += @{ Exe = $venvPy; PrefixArgs = @() }
    }
    if (Get-Command py -ErrorAction SilentlyContinue) {
        $candidates += @{ Exe = "py"; PrefixArgs = @("-3.12") }
    }
    $py312 = "C:\Program Files\Python312\python.exe"
    if (Test-Path $py312) {
        $candidates += @{ Exe = $py312; PrefixArgs = @() }
    }
    if (Get-Command python -ErrorAction SilentlyContinue) {
        $candidates += @{ Exe = "python"; PrefixArgs = @() }
    }

    foreach ($cand in $candidates) {
        try {
            $testArgs = @($cand.PrefixArgs) + @("-c", "import fastapi, uvicorn, sqlalchemy; print('OK')")
            $out = & $cand.Exe @testArgs 2>$null
            if ($LASTEXITCODE -eq 0 -and ($out -join "") -match "OK") {
                return $cand
            }
        } catch {}
    }
    return $null
}

Write-Host ""
Write-Host "==================================================================" -ForegroundColor Blue
Write-Host "  基于 AI 智能体的多上市公司财务报表总览与分析系统（V2.0）" -ForegroundColor White
Write-Host "==================================================================" -ForegroundColor Blue

if ($Stop) {
    Write-Info "正在停止前后端本地服务..."
    Stop-ServiceOnPort -Port $BackendPort -Label "FastAPI 后端"
    Stop-ServiceOnPort -Port $FrontendPort -Label "Vite 前端"
    if (Test-Path $PidsFile) {
        try {
            $pidData = Get-Content -Path $PidsFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($prop in @("backendShellPid", "frontendShellPid")) {
                $shellPid = $pidData.$prop
                if ($shellPid) {
                    $proc = Get-Process -Id ([int]$shellPid) -ErrorAction SilentlyContinue
                    if ($proc -and $proc.ProcessName -match "^(powershell|pwsh)$") {
                        Stop-Process -Id ([int]$shellPid) -Force -ErrorAction SilentlyContinue
                        Write-Ok "已关闭残留终端窗口 (PID=$shellPid)"
                    }
                }
            }
        } catch {}
        Remove-Item -Path $PidsFile -Force -ErrorAction SilentlyContinue
    }
    Write-Ok "服务停止完成。"
    exit 0
}

$TrackedShellPids = @{ backendShellPid = $null; frontendShellPid = $null }
if (Test-Path $PidsFile) {
    try {
        $oldPids = Get-Content -Path $PidsFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($oldPids.backendShellPid) { $TrackedShellPids.backendShellPid = $oldPids.backendShellPid }
        if ($oldPids.frontendShellPid) { $TrackedShellPids.frontendShellPid = $oldPids.frontendShellPid }
    } catch {}
}

# 1. 启动后端
if (Test-HttpReady "$BackendUrl/health") {
    Write-Ok "后端服务已在运行: $BackendUrl"
} else {
    $pyInfo = Resolve-BackendPython
    if (-not $pyInfo) {
        Write-Err "未检测到安装了 fastapi / uvicorn / sqlalchemy 的 Python 环境（推荐 Python 3.12）。"
        Write-Host "请先在 backend 目录执行：py -3.12 -m pip install -r requirements.txt" -ForegroundColor Yellow
        exit 1
    }

    $realDb = Join-Path $RootDir "data\ai_fas_real.db"
    if (-not (Test-Path $realDb)) {
        Write-Warn "未找到真实财报种子库 data\ai_fas_real.db，正在尝试自动构建..."
        $buildArgs = @($pyInfo.PrefixArgs) + @(Join-Path $RootDir "data\build_real_db.py")
        & $pyInfo.Exe @buildArgs
    }

    $pyCmd = if ($pyInfo.PrefixArgs.Count -gt 0) {
        "`"$($pyInfo.Exe)`" $($pyInfo.PrefixArgs -join ' ') -m uvicorn app.main:app --host 127.0.0.1 --port $BackendPort"
    } else {
        "`"$($pyInfo.Exe)`" -m uvicorn app.main:app --host 127.0.0.1 --port $BackendPort"
    }

    Write-Info "正在启动 FastAPI 后端服务 (端口 $BackendPort)..."
    $backendPs = "`$Host.UI.RawUI.WindowTitle = 'AI财务分析系统 - 后端服务 ($BackendPort)'; Set-Location -LiteralPath '$BackendDir'; & $pyCmd"
    $backendProc = Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-Command", $backendPs) -WorkingDirectory $BackendDir -PassThru
    $TrackedShellPids.backendShellPid = $backendProc.Id
}

# 2. 启动前端
if (Test-HttpReady $FrontendUrl) {
    Write-Ok "前端服务已在运行: $FrontendUrl"
} else {
    if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
        Write-Err "未检测到 Node.js / npm，请先安装 Node.js 18+。"
        exit 1
    }
    $nodeModules = Join-Path $FrontendDir "node_modules"
    if (-not (Test-Path $nodeModules)) {
        Write-Warn "首次启动检测到缺少 frontend\node_modules，正在执行 npm install..."
        Push-Location $FrontendDir
        try { npm install } finally { Pop-Location }
    }

    Write-Info "正在启动 Vite 前端服务 (端口 $FrontendPort)..."
    $frontendPs = "`$Host.UI.RawUI.WindowTitle = 'AI财务分析系统 - 前端界面 ($FrontendPort)'; Set-Location -LiteralPath '$FrontendDir'; npm run dev -- --host 127.0.0.1 --port $FrontendPort"
    $frontendProc = Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-Command", $frontendPs) -WorkingDirectory $FrontendDir -PassThru
    $TrackedShellPids.frontendShellPid = $frontendProc.Id
}

if (-not (Test-Path $RuntimeDir)) {
    New-Item -ItemType Directory -Path $RuntimeDir -Force | Out-Null
}
$TrackedShellPids | ConvertTo-Json | Set-Content -Path $PidsFile -Encoding UTF8

# 3. 等待健康检查就绪
Write-Info "等待前后端服务就绪..."
$backendOk = $false
$frontendOk = $false
for ($i = 0; $i -lt 30; $i++) {
    if (-not $backendOk)  { $backendOk  = Test-HttpReady "$BackendUrl/health" }
    if (-not $frontendOk) { $frontendOk = Test-HttpReady $FrontendUrl }
    if ($backendOk -and $frontendOk) { break }
    Start-Sleep -Seconds 1
}

Write-Host ""
if ($backendOk)  { Write-Ok "后端已就绪：$BackendUrl  (Swagger 接口文档：$BackendUrl/docs)" } else { Write-Warn "后端仍在启动中，请查看后端窗口日志。" }
if ($frontendOk) { Write-Ok "前端已就绪：$FrontendUrl" } else { Write-Warn "前端仍在启动中，请查看前端窗口日志。" }

Write-Host ""
Write-Host "  默认角色账号（统一密码 Demo2026）：" -ForegroundColor White
Write-Host "    analyst01 (财务分析师) | cfo01 (财务总监) | ir01 (董秘/IR) | audit01 (审计员) | admin01 (管理员)" -ForegroundColor Gray
Write-Host "  停止全部服务：双击根目录「一键停止系统.bat」或运行 .\start_system.ps1 -Stop" -ForegroundColor Gray
Write-Host ""

if (-not $NoBrowser -and $frontendOk) {
    Write-Info "正在为您打开系统页面..."
    Start-Process $FrontendUrl
}
