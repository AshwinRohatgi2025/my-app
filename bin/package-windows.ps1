# Run in a Visual Studio 2022 x64 developer shell with Qt's bin directory in PATH.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($env:OS -ne 'Windows_NT') { throw 'Run this script on Windows with MSVC 2022 and Qt installed.' }
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$BuildPath = Join-Path $ProjectRoot 'build/windows-x64'
$DistPath = Join-Path $ProjectRoot 'dist'
function Invoke-Checked {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed with exit code $LASTEXITCODE" }
}
foreach ($tool in @('qmake', 'nmake', 'windeployqt', 'python')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "Missing tool: $tool" }
}
if (-not $env:VCToolsRedistDir) { throw 'VCToolsRedistDir is missing. Use a Visual Studio x64 developer shell.' }
$CrtPath = Join-Path $env:VCToolsRedistDir 'x64/Microsoft.VC143.CRT'
if (-not (Test-Path $CrtPath)) { throw "Visual C++ app-local runtime not found: $CrtPath" }
New-Item -ItemType Directory -Force -Path $BuildPath, $DistPath | Out-Null
Push-Location $BuildPath
try {
    Invoke-Checked 'qmake' @((Join-Path $ProjectRoot 'lazycord.pro'), 'CONFIG+=release', 'CONFIG-=debug_and_release', 'DESTDIR=.')
    Invoke-Checked 'nmake' @('/NOLOGO')
    $StagePath = Join-Path $BuildPath ('package-' + [guid]::NewGuid().ToString('N'))
    $AppPath = Join-Path $StagePath 'lazycord'
    New-Item -ItemType Directory -Path $AppPath | Out-Null
    try {
        $AppExe = Join-Path $AppPath 'lazycord.exe'
        Copy-Item (Join-Path $BuildPath 'lazycord.exe') $AppExe
        Copy-Item (Join-Path $ProjectRoot 'packaging/windows/register-protocol.ps1') $AppPath
        Invoke-Checked 'windeployqt' @('--release', '--no-compiler-runtime', '--qmldir', (Join-Path $ProjectRoot 'src'), '--dir', $AppPath, $AppExe)
        # App-local DLLs avoid requiring an administrator to install vcredist.
        Copy-Item (Join-Path $CrtPath '*.dll') $AppPath
        Invoke-Checked 'python' @((Join-Path $ProjectRoot 'bin/package-metadata.py'), $AppPath, '--arch', 'x86_64')
        $QtPrefix = (& qmake -query QT_INSTALL_PREFIX).Trim()
        if ($LASTEXITCODE -ne 0) { throw 'Could not locate the Qt SDK.' }
        Invoke-Checked 'python' @((Join-Path $ProjectRoot 'bin/verify-package.py'), $AppPath, '--qt-prefix', $QtPrefix, '--screenshot', (Join-Path $DistPath 'demo-windows-x64.png'))
        $TestsPath = Join-Path $BuildPath 'tests'
        New-Item -ItemType Directory -Force -Path $TestsPath | Out-Null
        Push-Location $TestsPath
        try {
            Invoke-Checked 'qmake' @((Join-Path $ProjectRoot 'tests/lazycord_tests.pro'), 'CONFIG+=release', 'CONFIG-=debug_and_release', 'DESTDIR=.')
            Invoke-Checked 'nmake' @('/NOLOGO')
            Invoke-Checked '.\lazycord_tests.exe' @('navigationPolicy', 'zoomBounds', 'injectedScript', 'qmlEnums', 'localFilePaths', 'qmlSyntax', 'channelLinks', 'authPopups', 'gatewayResponses', 'releaseMetadata', 'desktopFallback', 'pushToTalkDefaults')
            Invoke-Checked '.\lazycord_tests.exe' @('interface')
        } finally { Pop-Location }
        $Version = ((Get-Content (Join-Path $ProjectRoot 'lazycord.pro') | Where-Object { $_ -match '^VERSION = ' }) -replace '^VERSION = ', '').Trim()
        $Archive = Join-Path $DistPath "lazycord-$Version-windows-x64.zip"
        Compress-Archive -Path $AppPath -DestinationPath $Archive -Force
        $Hash = (Get-FileHash -Algorithm SHA256 $Archive).Hash.ToLowerInvariant()
        "$Hash  $([IO.Path]::GetFileName($Archive))" | Set-Content -Encoding ascii ($Archive + '.sha256')
        Write-Host "Built $Archive"
    } finally { if ($StagePath -and (Test-Path $StagePath)) { Remove-Item -Recurse -Force $StagePath } }
} finally { Pop-Location }
