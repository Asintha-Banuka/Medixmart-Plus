<#
.SYNOPSIS
    Builds and packages a versioned Windows x64 release of Medixmart Plus.

.DESCRIPTION
    Reads the semantic version and build number from medixmart_app/pubspec.yaml,
    optionally runs static analysis and unit/widget tests, compiles the release
    Windows executable (MedixmartPlus.exe), packages a self-contained portable
    ZIP archive, compiles the Inno Setup installer EXE when ISCC.exe is
    available, and writes SHA256SUMS.txt into the output directory.

.PARAMETER DefaultApiHost
    Optional pharmacy server LAN IP or URL baked into the build via
    --dart-define=MEDIXMART_API_HOST (e.g., 192.168.1.100 or 192.168.1.100:3000).
    When omitted, Windows builds default to http://127.0.0.1:3000/api and remain
    configurable at runtime in Settings -> Client Server Connection.

.PARAMETER OutputDir
    Target folder for packaged release artifacts (default: output/releases/windows).

.PARAMETER SkipChecks
    Skip `flutter analyze` and `flutter test` before building.

.PARAMETER SkipInstaller
    Skip Inno Setup installer compilation even if ISCC.exe is installed.
#>
[CmdletBinding()]
param(
    [string]$DefaultApiHost = '',
    [string]$OutputDir = '',
    [switch]$SkipChecks,
    [switch]$SkipInstaller
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Invoke-CheckedCommand {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory
    )

    Write-Host ">> $FilePath $($Arguments -join ' ')" -ForegroundColor Cyan
    Push-Location $WorkingDirectory
    try {
        & $FilePath @Arguments
        if ($LASTEXITCODE -ne 0) {
            throw "Command failed with exit code ${LASTEXITCODE}: $FilePath $($Arguments -join ' ')"
        }
    }
    finally {
        Pop-Location
    }
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = (Resolve-Path (Join-Path $scriptDir '..\..')).Path
$appDir = Join-Path $repoRoot 'medixmart_app'
$pubspecPath = Join-Path $appDir 'pubspec.yaml'

if (-not (Test-Path $pubspecPath)) {
    throw "Could not locate pubspec.yaml at $pubspecPath"
}

$pubspecText = Get-Content -Path $pubspecPath -Raw
$versionMatch = [regex]::Match($pubspecText, '(?m)^\s*version:\s*([0-9]+\.[0-9]+\.[0-9]+)(?:\+([0-9]+))?')
if (-not $versionMatch.Success) {
    throw "Could not parse 'version: X.Y.Z+N' from $pubspecPath"
}

$appVersion = $versionMatch.Groups[1].Value
$buildNumber = if ($versionMatch.Groups[2].Success) { $versionMatch.Groups[2].Value } else { '1' }
$versionTag = "v$appVersion-build$buildNumber"

$trimmedHost = $DefaultApiHost.Trim()
if ($trimmedHost -ne '' -and $trimmedHost -match '\s') {
    throw "DefaultApiHost cannot contain whitespace: '$DefaultApiHost'"
}

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $OutputDir = Join-Path $repoRoot 'output\releases\windows'
}
elseif (-not [System.IO.Path]::IsPathRooted($OutputDir)) {
    $OutputDir = Join-Path $repoRoot $OutputDir
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
$OutputDir = (Resolve-Path $OutputDir).Path

Write-Host "============================================================" -ForegroundColor Green
Write-Host "Medixmart Plus — Windows x64 Release Packaging ($versionTag)" -ForegroundColor Green
Write-Host "Output directory : $OutputDir"
if ($trimmedHost -ne '') {
    Write-Host "Default API host : $trimmedHost"
}
else {
    Write-Host "Default API host : platform default (http://127.0.0.1:3000/api)"
}
Write-Host "============================================================" -ForegroundColor Green

if (-not $SkipChecks) {
    Invoke-CheckedCommand -FilePath 'flutter' -Arguments @('analyze', '--no-fatal-infos') -WorkingDirectory $appDir
    Invoke-CheckedCommand -FilePath 'flutter' -Arguments @('test') -WorkingDirectory $appDir
}

$buildArgs = @(
    'build', 'windows', '--release',
    "--dart-define=MEDIXMART_APP_VERSION=$appVersion",
    "--dart-define=MEDIXMART_BUILD_NUMBER=$buildNumber",
    '--dart-define=MEDIXMART_BUILD_CHANNEL=release'
)
if ($trimmedHost -ne '') {
    $buildArgs += "--dart-define=MEDIXMART_API_HOST=$trimmedHost"
}

Invoke-CheckedCommand -FilePath 'flutter' -Arguments $buildArgs -WorkingDirectory $appDir

$releaseDir = Join-Path $appDir 'build\windows\x64\runner\Release'
$exePath = Join-Path $releaseDir 'MedixmartPlus.exe'
if (-not (Test-Path $exePath)) {
    throw "Expected release executable not found at $exePath"
}

$versionInfo = (Get-Item $exePath).VersionInfo
Write-Host "Verified EXE metadata: Product='$($versionInfo.ProductName)', Company='$($versionInfo.CompanyName)', FileVersion='$($versionInfo.FileVersion)'" -ForegroundColor Green

$artifacts = New-Object System.Collections.Generic.List[string]

# 1. Portable self-contained ZIP bundle
$portableName = "MedixmartPlus-$versionTag-windows-x64-portable.zip"
$portablePath = Join-Path $OutputDir $portableName
if (Test-Path $portablePath) {
    Remove-Item -Path $portablePath -Force
}

$stagingDir = Join-Path $OutputDir "_staging_$versionTag"
if (Test-Path $stagingDir) {
    Remove-Item -Path $stagingDir -Recurse -Force
}
$bundleRoot = Join-Path $stagingDir "MedixmartPlus-$versionTag"
New-Item -ItemType Directory -Path $bundleRoot -Force | Out-Null
Copy-Item -Path (Join-Path $releaseDir '*') -Destination $bundleRoot -Recurse -Force

Compress-Archive -Path $bundleRoot -DestinationPath $portablePath -CompressionLevel Optimal
Remove-Item -Path $stagingDir -Recurse -Force
$artifacts.Add($portablePath)
Write-Host "Created portable bundle: $portablePath" -ForegroundColor Green

# 2. Inno Setup installer EXE (when ISCC.exe is installed)
if (-not $SkipInstaller) {
    $isccPath = $null
    $isccCmd = Get-Command 'iscc' -ErrorAction SilentlyContinue
    if ($null -ne $isccCmd) {
        $isccPath = $isccCmd.Source
    }
    else {
        $candidates = @(
            'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
            'C:\Program Files\Inno Setup 6\ISCC.exe',
            (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
        )
        foreach ($candidate in $candidates) {
            if ($candidate -and (Test-Path $candidate)) {
                $isccPath = $candidate
                break
            }
        }
    }

    if ($null -ne $isccPath) {
        $issScript = Join-Path $scriptDir 'medixmart-plus.iss'
        $iconPath = Join-Path $appDir 'windows\runner\resources\app_icon.ico'
        $isccArgs = @(
            "/DMyAppVersion=$appVersion",
            "/DMyAppBuild=$buildNumber",
            "/DBuildOutputDir=$releaseDir",
            "/DOutputDir=$OutputDir",
            "/DIconFile=$iconPath",
            $issScript
        )
        Invoke-CheckedCommand -FilePath $isccPath -Arguments $isccArgs -WorkingDirectory $scriptDir

        $installerPath = Join-Path $OutputDir "MedixmartPlus-Setup-$versionTag-x64.exe"
        if (Test-Path $installerPath) {
            $artifacts.Add($installerPath)
            Write-Host "Created Windows installer: $installerPath" -ForegroundColor Green
        }
    }
    else {
        Write-Warning "Inno Setup 6 (ISCC.exe) was not found. Portable ZIP created successfully."
        Write-Host "Install Inno Setup 6 and re-run this script (or compile deployment\windows\medixmart-plus.iss) to produce the Setup EXE." -ForegroundColor Yellow
    }
}

# 3. SHA-256 Checksums
$checksumPath = Join-Path $OutputDir "SHA256SUMS-$versionTag.txt"
$checksumLines = foreach ($artifact in $artifacts) {
    $hash = (Get-FileHash -Path $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $(Split-Path -Leaf $artifact)"
}
Set-Content -Path $checksumPath -Value $checksumLines -Encoding ASCII

Write-Host ""
Write-Host "Release packaging complete:" -ForegroundColor Green
foreach ($artifact in $artifacts) {
    $sizeMb = [math]::Round((Get-Item $artifact).Length / 1MB, 2)
    Write-Host "  - $(Split-Path -Leaf $artifact) ($sizeMb MB)"
}
Write-Host "  - $(Split-Path -Leaf $checksumPath)"
