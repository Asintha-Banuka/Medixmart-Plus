<#
.SYNOPSIS
    Builds and packages a signed Android release APK of Medixmart Plus.

.DESCRIPTION
    Reads the semantic version and build number from medixmart_app/pubspec.yaml,
    validates medixmart_app/android/key.properties and its referenced release
    keystore, optionally runs flutter analyze and flutter test, builds the
    release APK with compile-time version and optional pharmacy LAN host, copies
    the versioned APK into output/releases/android, and writes SHA256SUMS.txt.

.PARAMETER DefaultApiHost
    Optional pharmacy server LAN IP or URL baked into the APK via
    --dart-define=MEDIXMART_API_HOST (e.g., 192.168.1.100 or 192.168.1.100:3000).
    Recommended for pharmacy Android tablets so the app connects out of the box
    while still allowing runtime overrides in Settings -> Client Server Connection.

.PARAMETER OutputDir
    Target folder for packaged APK artifacts (default: output/releases/android).

.PARAMETER SkipChecks
    Skip `flutter analyze` and `flutter test` before building.

.PARAMETER AllowDebugSigningForSmokeTest
    Explicitly opt into debug signing for local non-production build verification
    when android/key.properties is not yet configured. Outputs a clearly labeled
    `-debug-signed-smoke.apk` filename so it cannot be mistaken for a release APK.
#>
[CmdletBinding()]
param(
    [string]$DefaultApiHost = '',
    [string]$OutputDir = '',
    [switch]$SkipChecks,
    [switch]$AllowDebugSigningForSmokeTest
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
$androidDir = Join-Path $appDir 'android'
$pubspecPath = Join-Path $appDir 'pubspec.yaml'
$keyPropsPath = Join-Path $androidDir 'key.properties'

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

# Validate private signing configuration before invoking Flutter/Gradle
$hasValidKeystore = $false
if (Test-Path $keyPropsPath) {
    $props = @{}
    foreach ($line in Get-Content -Path $keyPropsPath) {
        $trimmed = $line.Trim()
        if ($trimmed -eq '' -or $trimmed.StartsWith('#')) { continue }
        $idx = $trimmed.IndexOf('=')
        if ($idx -gt 0) {
            $k = $trimmed.Substring(0, $idx).Trim()
            $v = $trimmed.Substring($idx + 1).Trim()
            $props[$k] = $v
        }
    }

    $requiredKeys = @('storeFile', 'storePassword', 'keyAlias', 'keyPassword')
    $missingKeys = @($requiredKeys | Where-Object { -not $props.ContainsKey($_) -or [string]::IsNullOrWhiteSpace($props[$_]) })

    if ($missingKeys.Count -eq 0) {
        $storeFileRaw = $props['storeFile']
        $resolvedStore = if ([System.IO.Path]::IsPathRooted($storeFileRaw)) {
            $storeFileRaw
        }
        else {
            Join-Path $androidDir $storeFileRaw
        }
        if (Test-Path $resolvedStore) {
            $hasValidKeystore = $true
            Write-Host "Verified release signing config: $keyPropsPath -> $resolvedStore" -ForegroundColor Green
        }
        else {
            Write-Warning "key.properties references a keystore that does not exist: $resolvedStore"
        }
    }
    else {
        Write-Warning "key.properties is missing required keys: $($missingKeys -join ', ')"
    }
}

if (-not $hasValidKeystore -and -not $AllowDebugSigningForSmokeTest) {
    Write-Host ""
    Write-Host "ERROR: Android release signing is not configured." -ForegroundColor Red
    Write-Host "Create a private release keystore outside this repository and configure:" -ForegroundColor Yellow
    Write-Host "  $keyPropsPath" -ForegroundColor Yellow
    Write-Host "See deployment\android\README.md for exact keytool and key.properties instructions." -ForegroundColor Yellow
    Write-Host "(For local non-production smoke tests only, pass -AllowDebugSigningForSmokeTest.)" -ForegroundColor DarkGray
    exit 1
}

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $OutputDir = Join-Path $repoRoot 'output\releases\android'
}
elseif (-not [System.IO.Path]::IsPathRooted($OutputDir)) {
    $OutputDir = Join-Path $repoRoot $OutputDir
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
$OutputDir = (Resolve-Path $OutputDir).Path

$signingLabel = if ($hasValidKeystore) { 'release keystore' } else { 'DEBUG-SIGNED SMOKE TEST (NOT FOR PRODUCTION)' }
$channel = if ($hasValidKeystore) { 'release' } else { 'smoke' }

Write-Host "============================================================" -ForegroundColor Green
Write-Host "Medixmart Plus — Android Release APK Packaging ($versionTag)" -ForegroundColor Green
Write-Host "Application ID   : lk.medixmart.plus"
Write-Host "Signing mode     : $signingLabel"
Write-Host "Output directory : $OutputDir"
if ($trimmedHost -ne '') {
    Write-Host "Default API host : $trimmedHost"
}
else {
    Write-Host "Default API host : platform default (http://10.0.2.2:3000/api)"
}
Write-Host "============================================================" -ForegroundColor Green

if (-not $SkipChecks) {
    Invoke-CheckedCommand -FilePath 'flutter' -Arguments @('analyze', '--no-fatal-infos') -WorkingDirectory $appDir
    Invoke-CheckedCommand -FilePath 'flutter' -Arguments @('test') -WorkingDirectory $appDir
}

$buildArgs = @(
    'build', 'apk', '--release',
    "--dart-define=MEDIXMART_APP_VERSION=$appVersion",
    "--dart-define=MEDIXMART_BUILD_NUMBER=$buildNumber",
    "--dart-define=MEDIXMART_BUILD_CHANNEL=$channel"
)
if ($trimmedHost -ne '') {
    $buildArgs += "--dart-define=MEDIXMART_API_HOST=$trimmedHost"
}

$previousGradleFlag = $env:ORG_GRADLE_PROJECT_allowUnsignedDebugSigning
try {
    if (-not $hasValidKeystore -and $AllowDebugSigningForSmokeTest) {
        Write-Warning "Building with debug signing for local smoke test ONLY. Do NOT distribute to pharmacy devices."
        $env:ORG_GRADLE_PROJECT_allowUnsignedDebugSigning = 'true'
    }
    else {
        Remove-Item Env:ORG_GRADLE_PROJECT_allowUnsignedDebugSigning -ErrorAction SilentlyContinue
    }

    Invoke-CheckedCommand -FilePath 'flutter' -Arguments $buildArgs -WorkingDirectory $appDir
}
finally {
    if ($null -eq $previousGradleFlag) {
        Remove-Item Env:ORG_GRADLE_PROJECT_allowUnsignedDebugSigning -ErrorAction SilentlyContinue
    }
    else {
        $env:ORG_GRADLE_PROJECT_allowUnsignedDebugSigning = $previousGradleFlag
    }
}

$sourceApk = Join-Path $appDir 'build\app\outputs\flutter-apk\app-release.apk'
if (-not (Test-Path $sourceApk)) {
    throw "Expected release APK not found at $sourceApk"
}

$apkFileName = if ($hasValidKeystore) {
    "MedixmartPlus-$versionTag-android-release.apk"
}
else {
    "MedixmartPlus-$versionTag-android-debug-signed-smoke.apk"
}
$destApk = Join-Path $OutputDir $apkFileName
Copy-Item -Path $sourceApk -Destination $destApk -Force

$checksumName = if ($hasValidKeystore) {
    "SHA256SUMS-$versionTag.txt"
}
else {
    "SHA256SUMS-$versionTag-smoke.txt"
}
$checksumPath = Join-Path $OutputDir $checksumName
$hash = (Get-FileHash -Path $destApk -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -Path $checksumPath -Value "$hash  $apkFileName" -Encoding ASCII

$sizeMb = [math]::Round((Get-Item $destApk).Length / 1MB, 2)
Write-Host ""
Write-Host "Android APK packaging complete:" -ForegroundColor Green
Write-Host "  - $apkFileName ($sizeMb MB)"
Write-Host "  - $checksumName"
