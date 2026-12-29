#requires -Version 7.0
<#
  构建 LstormPlayer Windows x64 安装程序（Avalonia 自绘的现代化安装 / 卸载界面）。

  用法：
    pwsh ./installer/windows/build-installer.ps1 -PayloadZip <发布包 zip 路径> -Version 2.3.2 -OutDir <输出目录>

  说明：
    1. 先发布一个不含内嵌载荷的轻量卸载程序 LstormPlayer-Uninstall.exe（运行时会被重命名为 uninstall.exe）；
    2. 再发布安装程序 LstormPlayer-Setup.exe，把完整发行包 zip 与卸载程序作为内嵌资源打进单文件；
    3. 最终输出 <OutDir>/LstormPlayer-<Version>-windows-x64-setup.exe（自包含、单文件，无需管理员权限）。

  产物：
    <OutDir>/LstormPlayer-<ver>-windows-x64-setup.exe
#>
param(
    [Parameter(Mandatory = $true)][string]$PayloadZip,
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$OutDir = "",
    [string]$Configuration = "Release",
    [string]$Runtime = "win-x64"
)

$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$project = Join-Path $here "LstormPlayer.Setup\LstormPlayer.Setup.csproj"
if (-not (Test-Path -LiteralPath $project)) {
    throw "未找到安装器工程：$project"
}
if (-not (Test-Path -LiteralPath $PayloadZip)) {
    throw "缺少发行包 zip：$PayloadZip"
}
$PayloadZip = (Resolve-Path -LiteralPath $PayloadZip).Path

if (-not $OutDir) {
    $outCandidate = Join-Path (Split-Path $here -Parent) "dist"
    New-Item -ItemType Directory -Force -Path $outCandidate | Out-Null
    $OutDir = $outCandidate
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

# ---- 定位 dotnet ----
$dotnet = $null
$candidates = @()
if ($env:DOTNET_ROOT) { $candidates += (Join-Path $env:DOTNET_ROOT "dotnet.exe") }
$candidates += (Join-Path $env:USERPROFILE ".dotnet\dotnet.exe")
foreach ($c in $candidates) {
    if (Test-Path -LiteralPath $c) { $dotnet = $c; break }
}
if (-not $dotnet) {
    $cmd = Get-Command dotnet -ErrorAction SilentlyContinue
    if ($cmd) { $dotnet = $cmd.Source }
}
if (-not $dotnet) { throw "未找到 dotnet，请先安装 .NET SDK 10。" }
$dotnetRoot = Split-Path $dotnet -Parent
if (Test-Path -LiteralPath (Join-Path $dotnetRoot "sdk")) { $env:DOTNET_ROOT = $dotnetRoot }

$publishProps = @(
    "-p:Version=$Version",
    "-p:PublishSingleFile=true",
    "-p:EnableCompressionInSingleFile=true",
    "-p:IncludeNativeLibrariesForSelfExtract=true",
    "-p:DebugType=none",
    "-p:DebugSymbols=false"
)

$tmpRoot = Join-Path ([IO.Path]::GetTempPath()) ("lstorm-setup-" + [Guid]::NewGuid().ToString("N"))
$uninstOut = Join-Path $tmpRoot "uninst"
$setupOut = Join-Path $tmpRoot "setup"

try {
    Write-Host "[1/2] 发布轻量卸载程序 LstormPlayer-Uninstall.exe ..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $uninstOut | Out-Null
    & $dotnet publish $project -c $Configuration -r $Runtime --self-contained true --nologo -v:q @publishProps "-p:UninstallOnly=true" -o $uninstOut
    if ($LASTEXITCODE -ne 0) { throw "发布卸载程序失败（LstormPlayer-Uninstall）" }
    $builtUninst = Join-Path $uninstOut "LstormPlayer-Uninstall.exe"
    if (-not (Test-Path -LiteralPath $builtUninst)) { throw "未找到卸载程序输出：$builtUninst" }
    Write-Host ("      卸载程序 {0:N1} MB" -f ((Get-Item -LiteralPath $builtUninst).Length / 1MB)) -ForegroundColor DarkGray

    Write-Host "[2/2] 发布安装程序 LstormPlayer-Setup.exe（内嵌完整发行包 + 卸载程序）..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $setupOut | Out-Null
    & $dotnet publish $project -c $Configuration -r $Runtime --self-contained true --nologo -v:q @publishProps `
        "-p:PayloadZip=$PayloadZip" "-p:UninstallerExe=$builtUninst" -o $setupOut
    if ($LASTEXITCODE -ne 0) { throw "发布安装程序失败（LstormPlayer-Setup）" }
    $builtSetup = Join-Path $setupOut "LstormPlayer-Setup.exe"
    if (-not (Test-Path -LiteralPath $builtSetup)) { throw "未找到安装程序输出：$builtSetup" }

    $platformName = $Runtime -replace '^win-', 'windows-'
    $outExe = Join-Path $OutDir "LstormPlayer-$Version-$platformName-setup.exe"
    Copy-Item -LiteralPath $builtSetup -Destination $outExe -Force

    $len = (Get-Item -LiteralPath $outExe).Length
    $hash = (Get-FileHash -LiteralPath $outExe -Algorithm SHA256).Hash
    Write-Host ""
    Write-Host ("已生成安装程序：{0}" -f $outExe) -ForegroundColor Green
    Write-Host ("  {0:N1} MB  SHA256 {1}" -f ($len / 1MB), $hash) -ForegroundColor DarkGray
}
finally {
    if (Test-Path -LiteralPath $tmpRoot) {
        Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}