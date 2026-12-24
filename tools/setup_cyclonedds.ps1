<#
.SYNOPSIS
    Builds CycloneDDS (C) and CycloneDDS-CXX in BOTH Debug and Release and installs them into ONE prefix.

.DESCRIPTION
    Debug libraries get a "d" postfix (ddscd.dll, ddscxxd.dll), so a single install serves Debug and Release
    builds of this project without clashing. Run it once per machine, from any PowerShell window
    (no admin rights needed unless -Prefix points somewhere protected).

    The default is the unreleased CycloneDDS master snapshot (version string 0.11.0, late 2025) that the generated
    Unitree types in this repo were made with, and that the first working version of this project used.
    -CRef / -CxxRef take any git tag or commit; -Version must then match what that source reports.

    Build Cyclone with the OLDEST Visual Studio you will use for this project (e.g. VS 2022 if you use both
    VS 2022 and VS 2026): binaries built by an older toolset can be consumed by a newer one, not the other way round.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\setup_cyclonedds.ps1
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\setup_cyclonedds.ps1 -Prefix D:\sdk\cyclonedds-0.11.0-e358ae2 -Generator "Visual Studio 17 2022"
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\setup_cyclonedds.ps1 -Version 11.0.1 -CRef 11.0.1 -CxxRef 11.0.1 -Prefix C:\sdk\cyclonedds-11.0.1
#>
param(
    # Version the sources report; must equal CYCLONEDDS_REQUIRED_VERSION in CMakeLists.txt.
    [string]$Version = "0.11.0",
    # Git tag or commit of cyclonedds (C). Default: master as of 25 Nov 2025.
    [string]$CRef = "e358ae2ae0cef467643e1c2bcbe44ce801e4228c",
    # Git tag or commit of cyclonedds-cxx (C++). Default: master as of 25 Nov 2025.
    [string]$CxxRef = "a1260f0735251a11a0dbe3da04c96d3e06411828",
    # Install prefix. Point the CYCLONEDDS_ROOT environment variable (or CMake cache variable) here.
    [string]$Prefix = $(if ($env:CYCLONEDDS_ROOT) { $env:CYCLONEDDS_ROOT } else { Join-Path $env:USERPROFILE "cyclonedds-0.11.0-e358ae2" }),
    # Where sources are cloned and built.
    [string]$WorkDir = $(Join-Path $env:USERPROFILE "cyclonedds-build"),
    # CMake generator. Empty = CMake picks the newest installed Visual Studio.
    [string]$Generator = ""
)

$ErrorActionPreference = "Stop"

function Invoke-Checked {
    param([string]$Exe, [string[]]$Arguments)
    Write-Host ">> $Exe $($Arguments -join ' ')" -ForegroundColor Cyan
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "'$Exe' failed with exit code $LASTEXITCODE" }
}

$genArgs = @()
if ($Generator) { $genArgs = @("-G", $Generator) }

# Deterministic, dependency-free Cyclone: no OpenSSL/DDS-Security (not used by the Unitree Go2), no LTO.
$common = @(
    "-A", "x64",
    "-DCMAKE_INSTALL_PREFIX=$Prefix",
    "-DCMAKE_PREFIX_PATH=$Prefix",
    "-DCMAKE_DEBUG_POSTFIX=d",
    "-DBUILD_EXAMPLES=OFF",
    "-DBUILD_TESTING=OFF",
    "-DENABLE_LTO=OFF"
)

New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null

foreach ($repo in @("cyclonedds", "cyclonedds-cxx")) {
    $ref = if ($repo -eq "cyclonedds") { $CRef } else { $CxxRef }
    # Short name for commits, full name for tags
    $refName = if ($ref -match '^[0-9a-f]{40}$') { $ref.Substring(0, 8) } else { $ref }
    $src = Join-Path $WorkDir "$repo-$refName"
    $bld = Join-Path $WorkDir "$repo-$refName-build"

    if (-not (Test-Path $src)) {
        # Fetching one ref works for tags and for commit hashes (git clone --branch only takes tags/branches)
        Invoke-Checked git @("init", "--quiet", $src)
        Invoke-Checked git @("-C", $src, "fetch", "--quiet", "--depth", "1", "https://github.com/eclipse-cyclonedds/$repo.git", $ref)
        Invoke-Checked git @("-C", $src, "-c", "advice.detachedHead=false", "checkout", "--quiet", "FETCH_HEAD")
    }

    $extra = @()
    if ($repo -eq "cyclonedds") {
        $extra = @("-DENABLE_SSL=OFF", "-DENABLE_SECURITY=OFF", "-DBUILD_DDSPERF=OFF")
    }

    Invoke-Checked cmake (@("-S", $src, "-B", $bld) + $genArgs + $common + $extra)

    # Release last, so the single (un-postfixed) idlc.exe left in <prefix>/bin is the Release one.
    foreach ($cfg in @("Debug", "Release")) {
        Invoke-Checked cmake @("--build", $bld, "--config", $cfg, "--target", "install", "--parallel")
    }
}

Write-Host ""
Write-Host "CycloneDDS $Version ($CRef / $CxxRef, Debug + Release) installed to: $Prefix" -ForegroundColor Green
if ($env:CYCLONEDDS_ROOT -ne $Prefix) {
    Write-Host "Tell the project where it is, e.g. (then restart Visual Studio):" -ForegroundColor Yellow
    Write-Host "    setx CYCLONEDDS_ROOT `"$Prefix`""
}
