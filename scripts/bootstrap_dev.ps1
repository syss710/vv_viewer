# VV Viewer 开发环境引导脚本（Windows / PowerShell 可选版）
#
# scripts/bootstrap_dev.sh 是主版本（macOS / Linux / Git Bash）。
# 本文件供纯 PowerShell 环境使用，功能等价：
#   - 校验 Flutter 版本与 .fvmrc 一致（且 Dart SDK 满足 pubspec 的 ^3.11.4）
#   - 校验 JDK 17
#   - 校验 Android SDK 平台
#   - 把 sqlcipher AAR 发布到 mavenLocal
#   - flutter pub get
#
# 用法：
#   powershell -ExecutionPolicy Bypass -File scripts\bootstrap_dev.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\bootstrap_dev.ps1 -Check

[CmdletBinding()]
param(
    [switch]$Check
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $Root

$script:Failed = 0
$script:Warned = 0

function Pass($msg) { Write-Host "  OK   $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "  WARN $msg" -ForegroundColor Yellow; $script:Warned++ }
function Fail($msg) { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:Failed++ }
function Info($msg) { Write-Host ""; Write-Host $msg -ForegroundColor Cyan }

# ---------------------------------------------------------------- Flutter ---
Info "[1/5] Flutter 版本"

$RequiredFlutter = '3.41.6'
if (Test-Path '.fvmrc') {
    try {
        $fvmrc = Get-Content '.fvmrc' -Raw | ConvertFrom-Json
        if ($fvmrc.flutter) { $RequiredFlutter = $fvmrc.flutter }
    } catch { Warn "无法解析 .fvmrc，使用默认 $RequiredFlutter" }
}

$flutterCmd = $null
if (Get-Command fvm -ErrorAction SilentlyContinue) {
    $flutterCmd = 'fvm'
} elseif (Get-Command flutter -ErrorAction SilentlyContinue) {
    $flutterCmd = 'flutter'
}

if (-not $flutterCmd) {
    Fail "未找到 flutter 或 fvm。请安装 fvm 后执行 'fvm install; fvm use'，或安装 Flutter $RequiredFlutter"
} else {
    if ($flutterCmd -eq 'fvm') {
        $verOut = & fvm flutter --version 2>$null
    } else {
        $verOut = & flutter --version 2>$null
    }
    $firstLine = ($verOut | Select-Object -First 1)
    $actual = if ($firstLine -match 'Flutter\s+(\d[\d.]*)') { $Matches[1] } else { $null }
    $dartLine = ($verOut | Where-Object { $_ -match 'Dart' } | Select-Object -First 1)
    $dart = if ($dartLine -match 'Dart\s+(\d[\d.]*)') { $Matches[1] } else { $null }

    if (-not $actual) {
        Fail "无法解析 Flutter 版本"
    } elseif ($actual -eq $RequiredFlutter) {
        Pass "Flutter $actual（.fvmrc 要求 $RequiredFlutter），Dart $dart"
    } else {
        Fail "Flutter 版本 $actual 与 .fvmrc 要求的 $RequiredFlutter 不一致。执行 'fvm install; fvm use'"
    }

    if ($dart) {
        $parts = $dart.Split('.')
        $major = [int]$parts[0]; $minor = [int]$parts[1]
        if ($major -lt 3 -or ($major -eq 3 -and $minor -lt 11)) {
            Fail "Dart $dart 不满足 pubspec.yaml 的 sdk ^3.11.4（Flutter 3.38.x 只带 Dart 3.10.x）"
        } else {
            Pass "Dart $dart 满足 pubspec.yaml 的 ^3.11.4"
        }
    }
}

# -------------------------------------------------------------------- JDK ---
Info "[2/5] JDK 版本"

$javaCmd = Get-Command java -ErrorAction SilentlyContinue
if (-not $javaCmd) {
    Fail "未找到 java。请安装 Temurin JDK 17（不要装 21）"
} else {
    $jv = & java -version 2>&1 | Select-Object -First 1
    if ("$jv" -match '"(\d+)\.') {
        $jMajor = [int]$Matches[1]
        if ($jMajor -eq 17) {
            Pass "JDK 17（$($javaCmd.Source)）"
        } else {
            Fail "JDK $jMajor 不被支持，必须 17。JDK 21 会报 'Invalid source release: 21'"
        }
    } else {
        Fail "无法解析 java -version 输出"
    }
}

# ------------------------------------------------------------ Android SDK ---
Info "[3/5] Android SDK"

$sdkDir = $env:ANDROID_HOME
if (-not $sdkDir) { $sdkDir = $env:ANDROID_SDK_ROOT }
if (-not $sdkDir) {
    foreach ($cand in @("$env:LOCALAPPDATA\Android\Sdk", "$env:USERPROFILE\AppData\Local\Android\Sdk")) {
        if (Test-Path $cand) { $sdkDir = $cand; break }
    }
}

if (-not $sdkDir -or -not (Test-Path $sdkDir)) {
    Fail "未找到 Android SDK。设置 ANDROID_HOME（需要 compileSdk 36）"
} else {
    Pass "Android SDK: $sdkDir"
    if (Test-Path (Join-Path $sdkDir 'platforms\android-36')) {
        Pass "platform android-36 已安装"
    } else {
        Warn '缺少 platforms\android-36。执行：sdkmanager "platforms;android-36"'
    }
    if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
        Warn '未找到 adb（真机安装 APK 时需要）。执行：sdkmanager "platform-tools"'
    }
}

# --------------------------------------------------------- sqlcipher AAR ----
Info "[4/5] sqlcipher AAR -> mavenLocal"

$aarSrc = 'android\common\aars\android-database-sqlcipher-4.5.4.aar'
$m2Dir = Join-Path $env:USERPROFILE '.m2\repository\com\undatech\sqlcipher\android-database-sqlcipher\4.5.4'
$aarDst = Join-Path $m2Dir 'android-database-sqlcipher-4.5.4.aar'

if (-not (Test-Path $aarSrc)) {
    Fail "缺少 $aarSrc（仓库内的本地 AAR，未发布到任何公开仓库）"
} elseif ((Test-Path $aarDst) -and ((Get-FileHash $aarSrc).Hash -eq (Get-FileHash $aarDst).Hash)) {
    Pass "已存在于 mavenLocal 且校验和一致：$aarDst"
} elseif ($Check) {
    Warn "mavenLocal 中缺少或校验和不一致的 sqlcipher AAR（-Check 模式不写入）"
} else {
    New-Item -ItemType Directory -Force -Path $m2Dir | Out-Null
    Copy-Item -Force $aarSrc $aarDst
    $pomPath = Join-Path $m2Dir 'android-database-sqlcipher-4.5.4.pom'
    if (-not (Test-Path $pomPath)) {
        @'
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>com.undatech.sqlcipher</groupId>
  <artifactId>android-database-sqlcipher</artifactId>
  <version>4.5.4</version>
  <packaging>aar</packaging>
</project>
'@ | Set-Content -Path $pomPath -Encoding UTF8
    }
    Pass "已复制到 mavenLocal 并生成 pom：$m2Dir"
}

# ----------------------------------------------------------- pub get -------
Info "[5/5] flutter pub get"

if ($Check) {
    Warn "-Check 模式，跳过 pub get"
} elseif (-not $flutterCmd) {
    Fail "跳过 pub get（Flutter 不可用）"
} else {
    try {
        if ($flutterCmd -eq 'fvm') { & fvm flutter pub get --enforce-lockfile | Out-Null }
        else { & flutter pub get --enforce-lockfile | Out-Null }
        if ($LASTEXITCODE -eq 0) { Pass "pub get 成功（lockfile 未被改写）" }
        else { Fail "pub get 失败，检查 Flutter/Dart 版本" }
    } catch {
        Fail "pub get 抛异常：$_"
    }
}

# ---------------------------------------------------------------- summary ---
Write-Host ""
if ($script:Failed -eq 0) {
    Write-Host "环境就绪" -ForegroundColor Green -NoNewline
    if ($script:Warned -gt 0) { Write-Host "（$($script:Warned) 条警告，不影响构建）" } else { Write-Host "" }
    Write-Host "下一步：bash scripts/dev.sh build-debug"
    exit 0
} else {
    Write-Host "有 $($script:Failed) 项检查失败" -ForegroundColor Red -NoNewline
    if ($script:Warned -gt 0) { Write-Host "，$($script:Warned) 条警告" } else { Write-Host "" }
    Write-Host "修复上面标 FAIL 的项后重跑：powershell -File scripts\bootstrap_dev.ps1"
    exit 1
}