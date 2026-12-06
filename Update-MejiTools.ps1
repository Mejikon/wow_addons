#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$WowPath
)

$ErrorActionPreference = 'Stop'
$archiveUrl = 'https://codeload.github.com/Mejikon/wow_addons/zip/refs/heads/main'
$addonSubpath = '_retail_/Interface/AddOns'

if (-not $WowPath) {
    $candidates = @($PSScriptRoot, (Get-Location).Path)
    foreach ($base in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) {
        if ($base) {
            $candidates += Join-Path $base 'World of Warcraft'
        }
    }
    if ($env:SystemDrive) {
        $candidates += Join-Path "$env:SystemDrive\" 'World of Warcraft'
    }
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath (Join-Path $candidate $addonSubpath) -PathType Container) {
            $WowPath = $candidate
            break
        }
    }
    if (-not $WowPath) {
        $WowPath = Read-Host 'Enter the path to your World of Warcraft folder'
    }
}

$WowPath = $WowPath.Trim().Trim('"')
if (-not $WowPath) {
    throw 'No World of Warcraft folder was provided.'
}
$addons = Join-Path $WowPath $addonSubpath
if (-not (Test-Path -LiteralPath $addons -PathType Container)) {
    throw "Retail AddOns folder not found: $addons"
}

$addons = (Get-Item -LiteralPath $addons).FullName
$installed = Join-Path $addons 'MejiTools'
if (Test-Path -LiteralPath $installed) {
    $existing = Get-Item -LiteralPath $installed -Force
    if (-not $existing.PSIsContainer -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular addon folder: $installed"
    }
}

# Keep staging and the backup next to AddOns so installation uses a same-volume move.
$staging = Join-Path (Split-Path -Parent $addons) 'MejiTools-update'
$backup = Join-Path $staging 'previous'
$archive = Join-Path $staging 'main.zip'
$extracted = Join-Path $staging 'extracted'
$preserveStaging = $false
New-Item -ItemType Directory -Path $staging | Out-Null

try {
    Write-Host 'Downloading MejiTools from GitHub...'
    Invoke-WebRequest -Uri $archiveUrl -OutFile $archive -UseBasicParsing -TimeoutSec 60
    Expand-Archive -LiteralPath $archive -DestinationPath $extracted
    $downloaded = Join-Path $extracted 'wow_addons-main/MejiTools'
    $manifest = Join-Path $downloaded 'MejiTools.toc'
    if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) {
        throw 'The downloaded archive does not contain MejiTools.toc.'
    }
    foreach ($line in Get-Content -LiteralPath $manifest) {
        $entry = $line.Trim()
        if ($entry -and -not $entry.StartsWith('#') -and
            -not (Test-Path -LiteralPath (Join-Path $downloaded $entry) -PathType Leaf)) {
            throw "The downloaded addon is missing a file from its manifest: $entry"
        }
    }

    if (Test-Path -LiteralPath $installed) {
        Move-Item -LiteralPath $installed -Destination $backup
    }
    try {
        Move-Item -LiteralPath $downloaded -Destination $installed
    } catch {
        if (Test-Path -LiteralPath $backup) {
            $preserveStaging = $true
            if (Test-Path -LiteralPath $installed) {
                throw "Installation failed. The previous version is available at: $backup"
            }
            Move-Item -LiteralPath $backup -Destination $installed
            $preserveStaging = $false
        }
        throw
    }
    Write-Host "MejiTools installed: $installed"
} finally {
    if (-not $preserveStaging) {
        Remove-Item -LiteralPath $staging -Recurse -Force
    }
}
