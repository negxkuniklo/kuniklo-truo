param(
    [string]$VaultPath = (Join-Path ([Environment]::GetFolderPath("MyDocuments")) "ObsidianThemeSandbox"),
    [switch]$Watch,
    [int]$IntervalMs = 400
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$ManifestSrc = Join-Path $RepoRoot "manifest.json"
$CssSrc = Join-Path $RepoRoot "theme.css"

function Get-ThemeName {
    if (-not (Test-Path $ManifestSrc)) {
        throw "manifest.json not found: $ManifestSrc"
    }
    $manifest = Get-Content -Path $ManifestSrc -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]::IsNullOrWhiteSpace($manifest.name)) {
        throw "manifest.json does not contain a valid 'name' field."
    }
    return $manifest.name
}

function Copy-WithRetry {
    param(
        [string]$Source,
        [string]$Destination,
        [int]$Retries = 5
    )
    for ($i = 0; $i -lt $Retries; $i++) {
        try {
            Copy-Item -Path $Source -Destination $Destination -Force
            return
        } catch {
            if ($i -eq ($Retries - 1)) { throw }
            Start-Sleep -Milliseconds 100
        }
    }
}

function Sync-Theme {
    $themeName = Get-ThemeName
    $themeDir = Join-Path $VaultPath ".obsidian\themes\$themeName"
    if (-not (Test-Path $themeDir)) {
        New-Item -ItemType Directory -Force -Path $themeDir | Out-Null
    }

    Copy-WithRetry -Source $ManifestSrc -Destination (Join-Path $themeDir "manifest.json")
    Copy-WithRetry -Source $CssSrc -Destination (Join-Path $themeDir "theme.css")

    $time = Get-Date -Format "HH:mm:ss"
    Write-Host "[$time] Synced '$themeName' -> $themeDir" -ForegroundColor Green
}

function Get-FileSignature {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return "" }
    $item = Get-Item -Path $Path
    return "$($item.LastWriteTimeUtc.Ticks):$($item.Length)"
}

if (-not (Test-Path $VaultPath)) {
    throw "Vault directory not found: $VaultPath"
}

Sync-Theme

if (-not $Watch) {
    exit 0
}

Write-Host "Watching manifest.json and theme.css (Ctrl+C to stop)..." -ForegroundColor Cyan
$lastManifest = Get-FileSignature $ManifestSrc
$lastCss = Get-FileSignature $CssSrc

while ($true) {
    Start-Sleep -Milliseconds $IntervalMs
    $curManifest = Get-FileSignature $ManifestSrc
    $curCss = Get-FileSignature $CssSrc

    if ($curManifest -ne $lastManifest -or $curCss -ne $lastCss) {
        $lastManifest = $curManifest
        $lastCss = $curCss
        try {
            Sync-Theme
        } catch {
            $time = Get-Date -Format "HH:mm:ss"
            Write-Host "[$time] Sync error: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
}
