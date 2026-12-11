<#
.SYNOPSIS
    按《2026年秋 10-17周成果物交付说明.docx》目录结构一键组装并校验 V2.0 提交压缩包。
.PARAMETER GroupName
    小组名称，例如 "第3小组"（默认使用待确认占位名称）。
.PARAMETER LeaderName
    组长姓名，默认 "付佳航"。
.PARAMETER ProjectName
    项目规范名称，默认 "基于AI智能体的多上市公司财务报表总览与分析系统"。
.PARAMETER OutputDir
    组装产物输出目录，默认 ".\dist_submission"。
.PARAMETER Zip
    组装完成后生成 .zip 压缩包。
.PARAMETER VerifyOnly
    仅校验仓库必需交付物是否齐全，不执行复制与打包。
#>
param(
    [string]$GroupName = "第X小组_待确认",
    [string]$LeaderName = "付佳航",
    [string]$ProjectName = "基于AI智能体的多上市公司财务报表总览与分析系统",
    [string]$OutputDir = ".\dist_submission",
    [switch]$Zip,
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
    if (-not (Test-Path $Full)) {
        $Missing += $Rel
    }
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
    Write-Host "[FAIL] 缺少以下关键交付文件：" -ForegroundColor Red
    $Missing | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
Write-Host "[ OK ] 全部 $($RequiredFiles.Count) 项主交付文件、$($Meetings.Count) 份会议记录、$($Shots.Count) 张界面截图检查齐全。" -ForegroundColor Green

if ($VerifyOnly) {
    Write-Host "[ OK ] -VerifyOnly 模式检查完成。" -ForegroundColor Green
    exit 0
}

# 2. Clean copy helper excluding archive_v1, node_modules, .git, .runtime, dist, .env, caches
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
    foreach ($RootFile in @("README.md", "start_system.ps1", "一键启动系统.bat", "一键停止系统.bat")) {
        $RF = Join-Path $RepoRoot $RootFile
        if (Test-Path $RF) { Copy-Item $RF (Join-Path $TargetCodeRoot $RootFile) -Force }
    }
    $Manual = Join-Path $RepoRoot "docs\release\开发环境搭建与运行配置手册.md"
    if (Test-Path $Manual) { Copy-Item $Manual (Join-Path $TargetCodeRoot "开发环境搭建与运行配置手册.md") -Force }
}

$OutBase = if ([System.IO.Path]::IsPathRooted($OutputDir)) { $OutputDir } else { Join-Path $RepoRoot $OutputDir }
$PkgRoot = Join-Path $OutBase $PackageName
if (Test-Path $PkgRoot) { Remove-Item $PkgRoot -Recurse -Force }
New-Item -ItemType Directory -Path $PkgRoot -Force | Out-Null

# 3. Build 01_项目管理
$PmRoot = Join-Path $PkgRoot "01_项目管理"
$DWeekly = Join-Path $PmRoot "02_项目周报（可以不写）"
$DDaily = Join-Path $PmRoot "03_日报（可以不写）"
$DMeet = Join-Path $PmRoot "04_会议记录"
New-Item -ItemType Directory -Path $DWeekly, $DDaily, $DMeet -Force | Out-Null
"按《2026年秋 10-17周成果物交付说明》，周报/日报可免交；如团队有额外补充记录可放入本目录。" | Set-Content (Join-Path $DWeekly "说明.txt") -Encoding UTF8
"按《2026年秋 10-17周成果物交付说明》，周报/日报可免交；如团队有额外补充记录可放入本目录。" | Set-Content (Join-Path $DDaily "说明.txt") -Encoding UTF8
Copy-Item (Join-Path $RepoRoot "docs\pm\*") $DMeet -Force

# 4. Build 02_项目开发
$DevRoot = Join-Path $PkgRoot "02_项目开发"
$DReq = Join-Path $DevRoot "02.需求分析"
$DHld = Join-Path $DevRoot "04.概要设计"
$DCode = Join-Path $DevRoot "06.编码"
$DTest = Join-Path $DevRoot "08.集成测试"
$DTech = Join-Path $DevRoot "10.技术调查"
New-Item -ItemType Directory -Path $DReq, $DHld, $DCode, $DTest, $DTech -Force | Out-Null

# 02.需求分析（保持 srs / screenshots / rtm 同构相对路径，确保导览页 ../screenshots/ 链接可用）
Copy-CleanTree -Src (Join-Path $RepoRoot "docs\srs") -Dst (Join-Path $DReq "srs")
Copy-CleanTree -Src (Join-Path $RepoRoot "docs\screenshots") -Dst (Join-Path $DReq "screenshots")
Copy-CleanTree -Src (Join-Path $RepoRoot "docs\rtm") -Dst (Join-Path $DReq "rtm")

# 04.概要设计（保持 hld / db_design 同构相对路径）
Copy-CleanTree -Src (Join-Path $RepoRoot "docs\hld") -Dst (Join-Path $DHld "hld")
Copy-CleanTree -Src (Join-Path $RepoRoot "docs\db_design") -Dst (Join-Path $DHld "db_design")

# 06.编码
Copy-CleanCodeBundle -TargetCodeRoot $DCode

# 08.集成测试
Copy-Item (Join-Path $RepoRoot "docs\testing\*") $DTest -Force

# 10.技术调查
Copy-Item (Join-Path $RepoRoot "docs\tech_survey\*") $DTech -Force

# 5. Build 03_产品发布
$RelRoot = Join-Path $PkgRoot "03_产品发布"
$PubIn = Join-Path $RelRoot "01_内部发布"
$DPpt = Join-Path $PubIn "01_答辩ppt"
$DVid = Join-Path $PubIn "02_视频"
$DRelCode = Join-Path $PubIn "03_代码"
$DEval = Join-Path $RelRoot "小组人员分工评价"
New-Item -ItemType Directory -Path $DPpt, $DVid, $DRelCode, $DEval -Force | Out-Null

Copy-Item (Join-Path $RepoRoot "docs\release\答辩汇报_V2.0.pptx") $DPpt -Force
Copy-Item (Join-Path $RepoRoot "docs\release\视频录制分镜与台词脚本.md") $DVid -Force
"请在此目录放入3类实拍视频：`n1. 小组成员风采展示及自我介绍.mp4`n2. 软件成果物功能展示视频.mp4`n3. 个人感想和体会_姓名.mp4 (每人1份)" | Set-Content (Join-Path $DVid "待放入视频清单_README.txt") -Encoding UTF8
Copy-CleanCodeBundle -TargetCodeRoot $DRelCode
Copy-Item (Join-Path $RepoRoot "docs\release\小组人员分工评价.xlsx") $DEval -Force

# 6. Audit excluded paths inside package
$ForbiddenHits = Get-ChildItem $PkgRoot -Recurse -Force | Where-Object {
    $_.FullName -match 'archive_v1|node_modules|\.git(\\|$)|\.runtime|\.env$|\\dist(\\|$)|__pycache__'
}
if ($ForbiddenHits.Count -gt 0) {
    Write-Host "[FAIL] 发现禁止打包的残留目录或敏感文件：" -ForegroundColor Red
    $ForbiddenHits | Select-Object -First 10 | ForEach-Object { Write-Host "  - $($_.FullName)" -ForegroundColor Red }
    exit 1
}
Write-Host "[ OK ] 排除规则审计通过（0 个 archive_v1/node_modules/.git/.runtime/.env/dist/缓存 残留）。" -ForegroundColor Green

$TotalFiles = (Get-ChildItem $PkgRoot -Recurse -File).Count
Write-Host "[ OK ] 交付目录已生成：$PkgRoot（共 $TotalFiles 个文件）" -ForegroundColor Green

if ($Zip) {
    $ZipPath = Join-Path $OutBase "${PackageName}.zip"
    if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }
    Compress-Archive -Path $PkgRoot -DestinationPath $ZipPath -CompressionLevel Optimal
    $ZipBytes = (Get-Item $ZipPath).Length
    Write-Host "[ OK ] 压缩包已生成：$ZipPath ($([math]::Round($ZipBytes / 1MB, 2)) MB)" -ForegroundColor Green
}
