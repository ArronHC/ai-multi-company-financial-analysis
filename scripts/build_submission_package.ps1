<#
.SYNOPSIS
    按《2026年秋 10-17周成果物交付说明.docx》目录结构组装、校验并生成 V2.0 提交压缩包。
.PARAMETER GroupName
    小组名称，例如 "第3小组"。
.PARAMETER LeaderName
    组长姓名，默认 "付佳航"。
.PARAMETER ProjectName
    项目规范名称，默认 "基于AI智能体的多上市公司财务报表总览与分析系统"。
.PARAMETER VideosDir
    实拍视频所在目录（默认 "docs\release\videos"，需包含 3 份 .mp4 视频）。
.PARAMETER OutputDir
    组装产物输出目录，默认 ".\dist_submission"。
.PARAMETER Zip
    组装完成后生成 .zip 压缩包。
.PARAMETER AllowDraft
    允许在缺少实拍视频或团队待填项未完成时仅做工程结构组装自测（产物会标明草稿未就绪）。
.PARAMETER VerifyOnly
    仅执行交付就绪检查与必需文件审计，不复制文件。
#>
param(
    [string]$GroupName = "第X小组_待确认",
    [string]$LeaderName = "付佳航",
    [string]$ProjectName = "基于AI智能体的多上市公司财务报表总览与分析系统",
    [string]$VideosDir = "docs\release\videos",
    [string]$OutputDir = ".\dist_submission",
    [string]$PythonExe = "",
    [switch]$Zip,
    [switch]$AllowDraft,
    [switch]$VerifyOnly
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$PackageName = "${GroupName}_${LeaderName}_${ProjectName}"

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  V2.0 成果物交付打包与合规检查：$PackageName" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan

# 1. Required source artifacts check
$RequiredFiles = @(
    "README.md",
    "start_system.ps1",
    "一键启动系统.bat",
    "一键停止系统.bat",
    "data\ai_fas_real.db",
    "data\build_real_db.py",
    "data\export_mysql_full.py",
    "docs\srs\基于AI智能体的多上市公司财务报表总览与分析系统_需求定义书.md",
    "docs\srs\基于AI智能体的多上市公司财务报表总览与分析系统_需求定义书.docx",
    "docs\srs\V2.0_UI原型设计与交互说明.md",
    "docs\srs\V2.0_UI原型交互导览.html",
    "docs\rtm\基于AI智能体的多上市公司财务报表总览与分析系统_需求跟踪矩阵_V2.0.xlsx",
    "docs\rtm\需求口径变更说明_CR02.md",
    "docs\hld\基于AI智能体的多上市公司财务报表总览与分析系统_概要设计说明书.md",
    "docs\hld\基于AI智能体的多上市公司财务报表总览与分析系统_概要设计说明书.docx",
    "docs\hld\接口契约_API_Contract.md",
    "docs\db_design\ai_fas_db_v2.xlsx",
    "docs\db_design\db\ai_fas.db",
    "docs\db_design\sql\ai_fas_pg14.sql",
    "docs\db_design\sql\ai_fas_mysql.sql",
    "docs\db_design\sql\ai_fas_mysql_full.sql",
    "docs\db_design\sql\ai_fas_sqlite.sql",
    "docs\testing\基于AI智能体的多上市公司财务报表总览与分析系统_集成测试成绩书.xlsx",
    "docs\release\开发环境搭建与运行配置手册.md",
    "docs\release\答辩汇报_V2.0.pptx",
    "docs\release\视频录制分镜与台词脚本.md",
    "docs\release\小组人员分工评价.xlsx",
    "docs\tech_survey\技术调查与开发心得.md"
)

$Missing = @()
foreach ($Rel in $RequiredFiles) {
    $Full = Join-Path $RepoRoot $Rel
    if (-not (Test-Path $Full)) { $Missing += $Rel }
}

$Meetings = Get-ChildItem (Join-Path $RepoRoot "docs\pm") -Filter "会议记录_*.md" -ErrorAction SilentlyContinue
if ($Meetings.Count -lt 3) {
    $Missing += "docs\pm\会议记录_*.md (至少3份，当前仅 $($Meetings.Count) 份)"
}
$Shots = Get-ChildItem (Join-Path $RepoRoot "docs\screenshots") -Filter "p*.png" -ErrorAction SilentlyContinue
if ($Shots.Count -lt 18) {
    $Missing += "docs\screenshots\p01~p18.png (应为18张，当前仅 $($Shots.Count) 张)"
}

if ($Missing.Count -gt 0) {
    Write-Host "[FAIL] 缺少以下关键工程文件：" -ForegroundColor Red
    $Missing | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
Write-Host "[ OK ] 全部 $($RequiredFiles.Count) 项主工程交付文件、$($Meetings.Count) 份会议记录、$($Shots.Count) 张界面截图存在。" -ForegroundColor Green

# 2. Course submission readiness gate (pure Python stdlib checker, fail-closed on any execution error)
$ReadinessIssues = @()
$ResolvedVideosDir = if ([System.IO.Path]::IsPathRooted($VideosDir)) { $VideosDir } else { Join-Path $RepoRoot $VideosDir }
$VideoFiles = @()
if (Test-Path -LiteralPath $ResolvedVideosDir) {
    $VideoFiles = @(Get-ChildItem -LiteralPath $ResolvedVideosDir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @('.mp4', '.mkv', '.mov', '.avi') })
}

$CheckerScript = Join-Path $PSScriptRoot "check_submission_readiness.py"
if (-not (Test-Path -LiteralPath $CheckerScript)) {
    Write-Host "[FAIL] 缺少门禁校验脚本: $CheckerScript" -ForegroundColor Red
    exit 2
}

$PyCmd = $PythonExe
$PyArgs = @()
if (-not $PyCmd) {
    if (Get-Command py -ErrorAction SilentlyContinue) {
        $PyCmd = "py"
        $PyArgs = @("-3.12")
    } else {
        $PyCmd = "python"
    }
}

$PrevEAP = $ErrorActionPreference
$ErrorActionPreference = "Continue"
try {
    $GateOut = & $PyCmd @PyArgs $CheckerScript --repo-root $RepoRoot --videos-dir $ResolvedVideosDir --group-name $GroupName 2>&1
    $GateExit = $LASTEXITCODE
} catch {
    $GateOut = @($_.Exception.Message)
    $GateExit = 1
} finally {
    $ErrorActionPreference = $PrevEAP
}

$GateText = ($GateOut | ForEach-Object { $_.ToString() }) -join "`n"
$HasComplete = ($GateText -match '(?m)^GATE_CHECK_COMPLETE=1\r?$')
$ReadyLineMatch = [regex]::Match($GateText, '(?m)^READY=(true|false)\r?$')
$IssueCountMatch = [regex]::Match($GateText, '(?m)^ISSUE_COUNT=(\d+)\r?$')

if ($GateExit -ne 0 -or -not $HasComplete -or -not $ReadyLineMatch.Success -or -not $IssueCountMatch.Success) {
    Write-Host "[FAIL] 就绪门禁脚本执行异常（拒绝放行，fail-closed）：exit=$GateExit" -ForegroundColor Red
    if ($GateText) { Write-Host $GateText -ForegroundColor Red }
    exit 2
}

$IssueLines = ($GateText -split "`r?`n") | Where-Object { $_ -like 'ISSUE:*' }
foreach ($line in $IssueLines) {
    $ReadinessIssues += $line.Substring(6)
}
$ReportedCount = [int]$IssueCountMatch.Groups[1].Value
if ($ReadinessIssues.Count -ne $ReportedCount) {
    Write-Host "[FAIL] 门禁输出计数不一致 ($($ReadinessIssues.Count) vs $ReportedCount)，拒绝放行。" -ForegroundColor Red
    exit 2
}

$IsReadyForSubmission = ($ReadyLineMatch.Groups[1].Value -eq "true" -and $ReadinessIssues.Count -eq 0)
if (-not $IsReadyForSubmission) {
    Write-Host "[NOT READY] 交付包尚处于草稿待补齐状态，以下课程必需实拍/团队确认项未就绪：" -ForegroundColor Yellow
    $ReadinessIssues | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
    if (-not $AllowDraft) {
        Write-Host "[BLOCKED] 未传 -AllowDraft，拒绝将缺视频/未填评价表的包标记为最终提交完成！请补齐团队材料后再执行，或加 -AllowDraft 仅测试工程打包。" -ForegroundColor Red
        exit 2
    }
    Write-Host "[WARN] 已指定 -AllowDraft，将继续组装用于工程验证的草稿包并显式标注未就绪状态。" -ForegroundColor Yellow
} else {
    Write-Host "[ OK ] 3 份实拍视频与小组差异化分工评价（合计=100）就绪校验全部通过。" -ForegroundColor Green
}

if ($VerifyOnly) {
    Write-Host "[ OK ] -VerifyOnly 检查完成 (Ready=$IsReadyForSubmission)。" -ForegroundColor Green
    exit 0
}

# 3. Clean copy helper excluding archive_v1, node_modules, .git, .runtime, dist, .env, caches
function Copy-CleanTree {
    param([string]$Src, [string]$Dst)
    if (-not (Test-Path $Dst)) { New-Item -ItemType Directory -Path $Dst -Force | Out-Null }
    $ExcludeDirs = @("archive_v1", "node_modules", ".git", ".runtime", "dist", "__pycache__", ".pytest_cache", ".venv", "venv", ".codex_work", "dist_submission")
    $ExcludeFiles = @(".env", "*.pyc", "*.pyo", "Thumbs.db", ".DS_Store")
    & robocopy $Src $Dst /E /XD $ExcludeDirs /XF $ExcludeFiles /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) {
        throw "robocopy 复制失败 ($Src -> $Dst), exit=$LASTEXITCODE"
    }
}

function Copy-CleanCodeBundle {
    param([string]$TargetCodeRoot)
    if (-not (Test-Path $TargetCodeRoot)) { New-Item -ItemType Directory -Path $TargetCodeRoot -Force | Out-Null }
    foreach ($Sub in @("backend", "frontend", "data", "scripts")) {
        $S = Join-Path $RepoRoot $Sub
        if (Test-Path $S) {
            Copy-CleanTree -Src $S -Dst (Join-Path $TargetCodeRoot $Sub)
        }
    }
    # Include SQLite/PG14/MySQL DDLs & full export & db dir so build_real_db.py / export_mysql_full.py run cleanly inside 06.编码 and 03_代码
    Copy-CleanTree -Src (Join-Path $RepoRoot "docs\db_design\sql") -Dst (Join-Path $TargetCodeRoot "docs\db_design\sql")
    Copy-CleanTree -Src (Join-Path $RepoRoot "docs\db_design\db") -Dst (Join-Path $TargetCodeRoot "docs\db_design\db")
    foreach ($RootFile in @("README.md", "start_system.ps1", "一键启动系统.bat", "一键停止系统.bat")) {
        $RF = Join-Path $RepoRoot $RootFile
        if (Test-Path $RF) { Copy-Item $RF (Join-Path $TargetCodeRoot $RootFile) -Force }
    }
    $Manual = Join-Path $RepoRoot "docs\release\开发环境搭建与运行配置手册.md"
    if (Test-Path $Manual) {
        $ManualText = Get-Content -LiteralPath $Manual -Raw -Encoding UTF8
        # Rewrite relative links from docs/release/ to code-bundle root paths
        $RootManualText = $ManualText -replace '\(\.\./db_design/', '(docs/db_design/' -replace '\(\.\./\.\./', '('
        Set-Content -LiteralPath (Join-Path $TargetCodeRoot "开发环境搭建与运行配置手册.md") -Value $RootManualText -Encoding UTF8
    }
}

$OutBase = if ([System.IO.Path]::IsPathRooted($OutputDir)) { $OutputDir } else { Join-Path $RepoRoot $OutputDir }
$PkgRoot = Join-Path $OutBase $PackageName
if (Test-Path $PkgRoot) { Remove-Item $PkgRoot -Recurse -Force }
New-Item -ItemType Directory -Path $PkgRoot -Force | Out-Null

# 4. Build 01_项目管理
$PmRoot = Join-Path $PkgRoot "01_项目管理"
$DWeekly = Join-Path $PmRoot "02_项目周报（可以不写）"
$DDaily = Join-Path $PmRoot "03_日报（可以不写）"
$DMeet = Join-Path $PmRoot "04_会议记录"
New-Item -ItemType Directory -Path $DWeekly, $DDaily, $DMeet -Force | Out-Null
"按《2026年秋 10-17周成果物交付说明》，周报/日报可免交；如团队有额外补充记录可放入本目录。" | Set-Content (Join-Path $DWeekly "说明.txt") -Encoding UTF8
"按《2026年秋 10-17周成果物交付说明》，周报/日报可免交；如团队有额外补充记录可放入本目录。" | Set-Content (Join-Path $DDaily "说明.txt") -Encoding UTF8
Copy-Item (Join-Path $RepoRoot "docs\pm\*") $DMeet -Force

# 5. Build 02_项目开发
$DevRoot = Join-Path $PkgRoot "02_项目开发"
$DReq = Join-Path $DevRoot "02.需求分析"
$DHld = Join-Path $DevRoot "04.概要设计"
$DCode = Join-Path $DevRoot "06.编码"
$DTest = Join-Path $DevRoot "08.集成测试"
$DTech = Join-Path $DevRoot "10.技术调查"
New-Item -ItemType Directory -Path $DReq, $DHld, $DCode, $DTest, $DTech -Force | Out-Null

Copy-CleanTree -Src (Join-Path $RepoRoot "docs\srs") -Dst (Join-Path $DReq "srs")
Copy-CleanTree -Src (Join-Path $RepoRoot "docs\screenshots") -Dst (Join-Path $DReq "screenshots")
Copy-CleanTree -Src (Join-Path $RepoRoot "docs\rtm") -Dst (Join-Path $DReq "rtm")

Copy-CleanTree -Src (Join-Path $RepoRoot "docs\hld") -Dst (Join-Path $DHld "hld")
Copy-CleanTree -Src (Join-Path $RepoRoot "docs\db_design") -Dst (Join-Path $DHld "db_design")

Copy-CleanCodeBundle -TargetCodeRoot $DCode
Copy-Item (Join-Path $RepoRoot "docs\testing\*") $DTest -Force
Copy-Item (Join-Path $RepoRoot "docs\tech_survey\*") $DTech -Force

# 6. Build 03_产品发布
$RelRoot = Join-Path $PkgRoot "03_产品发布"
$PubIn = Join-Path $RelRoot "01_内部发布"
$DPpt = Join-Path $PubIn "01_答辩ppt"
$DVid = Join-Path $PubIn "02_视频"
$DRelCode = Join-Path $PubIn "03_代码"
$DEval = Join-Path $RelRoot "小组人员分工评价"
New-Item -ItemType Directory -Path $DPpt, $DVid, $DRelCode, $DEval -Force | Out-Null

Copy-Item (Join-Path $RepoRoot "docs\release\答辩汇报_V2.0.pptx") $DPpt -Force
Copy-Item (Join-Path $RepoRoot "docs\release\视频录制分镜与台词脚本.md") $DVid -Force
if ($VideoFiles.Count -gt 0) {
    foreach ($vf in $VideoFiles) { Copy-Item $vf.FullName $DVid -Force }
} else {
    @(
        "【未就绪提示】本目录尚缺课程要求的 3 份实拍视频：",
        "1. 01_项目宣传片.mp4（要求 <= 3 分钟，生动有效）",
        "2. 02_项目功能演示视频（现场兜底）.mp4（现场演示异常兜底）",
        "3. 03_开发环境搭建与运行配置视频.mp4（对照开发环境搭建与运行配置手册）"
    ) | Set-Content (Join-Path $DVid "待放入3份视频_未就绪说明.txt") -Encoding UTF8
}
Copy-CleanCodeBundle -TargetCodeRoot $DRelCode
Copy-Item (Join-Path $RepoRoot "docs\release\小组人员分工评价.xlsx") $DEval -Force

if (-not $IsReadyForSubmission) {
    @(
        "PACKAGE_STATUS=DRAFT_NOT_READY_FOR_SUBMISSION",
        "原因：",
        ($ReadinessIssues | ForEach-Object { " - $_" })
    ) | Set-Content (Join-Path $PkgRoot "交付包草稿未就绪说明.txt") -Encoding UTF8
}

# 7. Audit excluded paths inside package
$ForbiddenHits = Get-ChildItem $PkgRoot -Recurse -Force | Where-Object {
    $rel = $_.FullName.Substring($PkgRoot.Length)
    $rel -match 'archive_v1|node_modules|\.git(\\|$)|\.runtime|\.env$|\\dist(\\|$)|__pycache__'
}
if ($ForbiddenHits.Count -gt 0) {
    Write-Host "[FAIL] 发现禁止打包的残留目录或敏感文件：" -ForegroundColor Red
    $ForbiddenHits | Select-Object -First 10 | ForEach-Object { Write-Host "  - $($_.FullName)" -ForegroundColor Red }
    exit 1
}
Write-Host "[ OK ] 排除规则审计通过（0 个 archive_v1/node_modules/.git/.runtime/.env/dist/缓存 残留）。" -ForegroundColor Green

$TotalFiles = (Get-ChildItem $PkgRoot -Recurse -File).Count
$StatusTag = if ($IsReadyForSubmission) { "FINAL_READY" } else { "DRAFT_INCOMPLETE" }
Write-Host "[ OK ] 交付目录已生成（$StatusTag）：$PkgRoot（共 $TotalFiles 个文件）" -ForegroundColor Green

if ($Zip) {
    $ZipPath = Join-Path $OutBase "${PackageName}.zip"
    if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }
    Compress-Archive -Path $PkgRoot -DestinationPath $ZipPath -CompressionLevel Optimal
    $ZipBytes = (Get-Item $ZipPath).Length
    Write-Host "[ OK ] 压缩包已生成（$StatusTag）：$ZipPath ($([math]::Round($ZipBytes / 1MB, 2)) MB)" -ForegroundColor Green
}
