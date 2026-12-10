<#
.SYNOPSIS
    Installs omp-wt in Windows (PowerShell, Command Prompt, Windows Terminal, and Git Bash).
#>

$ErrorActionPreference = "Stop"

function Normalize-Path ([string]$path) {
    if (-not $path) { return "" }
    try {
        return [System.IO.Path]::GetFullPath($path).TrimEnd('\', '/')
    } catch {
        return $path.Replace('/', '\').TrimEnd('\', '/')
    }
}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SourcePs1 = Join-Path $ScriptDir "omp-wt.ps1"
$SourceCmd = Join-Path $ScriptDir "omp-wt.cmd"
$SourceSh  = Join-Path $ScriptDir "omp-wt.sh"

$TargetDir = if ($env:OMP_WT_INSTALL_DIR) {
    $env:OMP_WT_INSTALL_DIR
} else {
    Join-Path $HOME ".local\bin"
}

if (-not (Test-Path $TargetDir)) {
    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
}

$TargetPs1 = Join-Path $TargetDir "omp-wt.ps1"
$TargetCmd = Join-Path $TargetDir "omp-wt.cmd"
$TargetSh  = Join-Path $TargetDir "omp-wt"

# Copy PowerShell script with UTF-8 BOM
if (Test-Path $SourcePs1) {
    $ps1Content = [System.IO.File]::ReadAllText($SourcePs1, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText($TargetPs1, $ps1Content, [System.Text.Encoding]::UTF8)
    Write-Host "✓ Installed PowerShell script: $TargetPs1" -ForegroundColor Green
}

# Copy CMD wrapper
if (Test-Path $SourceCmd) {
    Copy-Item -Path $SourceCmd -Destination $TargetCmd -Force
    Write-Host "✓ Installed Command wrapper:   $TargetCmd" -ForegroundColor Green
}

# Copy Bash script for Git Bash / MSYS2 / WSL users
if (Test-Path $SourceSh) {
    Copy-Item -Path $SourceSh -Destination $TargetSh -Force
    Write-Host "✓ Installed Git Bash wrapper:  $TargetSh" -ForegroundColor Green
}

# Ensure TargetDir is in User Environment PATH
$normTarget = Normalize-Path $TargetDir
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$pathParts = if ($userPath) { $userPath -split ';' } else { @() }
$inUserPath = $false

foreach ($part in $pathParts) {
    if ($part -and (Normalize-Path $part) -eq $normTarget) {
        $inUserPath = $true
        break
    }
}

if (-not $inUserPath) {
    $newUserPath = if ($userPath) { "$userPath;$normTarget" } else { $normTarget }
    [Environment]::SetEnvironmentVariable("Path", $newUserPath, "User")
    Write-Host "✓ Added $normTarget to persistent User PATH environment variable." -ForegroundColor Green
} else {
    Write-Host "✓ $normTarget is already in User PATH." -ForegroundColor Cyan
}

# Update current session PATH if not present
$currentParts = $env:PATH -split ';'
$inCurrentPath = $false
foreach ($part in $currentParts) {
    if ($part -and (Normalize-Path $part) -eq $normTarget) {
        $inCurrentPath = $true
        break
    }
}
if (-not $inCurrentPath) {
    $env:PATH = "$normTarget;$env:PATH"
}

# Configure PowerShell profiles (Windows PowerShell 5.1 & PowerShell Core 7+)
$profileTargets = @()
if ($PROFILE) {
    $profileTargets += $PROFILE
}

# Windows PowerShell profile path
$winPsProfile = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "WindowsPowerShell\Microsoft.PowerShell_profile.ps1"
if ($winPsProfile -notin $profileTargets) { $profileTargets += $winPsProfile }

# PowerShell Core (7+) profile path
$pwshProfile = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "PowerShell\Microsoft.PowerShell_profile.ps1"
if ($pwshProfile -notin $profileTargets) { $profileTargets += $pwshProfile }

$functionSnippet = @"

# OMP Git Worktree Launcher
function Invoke-OmpWt { & "$TargetPs1" @args }
Set-Alias -Name omp-wt -Value Invoke-OmpWt -Scope Global -ErrorAction SilentlyContinue
"@

foreach ($prof in $profileTargets) {
    $pDir = Split-Path -Parent $prof
    if (-not (Test-Path $pDir)) {
        try { New-Item -ItemType Directory -Path $pDir -Force | Out-Null } catch {}
    }
    if (-not (Test-Path $prof)) {
        try { New-Item -ItemType File -Path $prof -Force | Out-Null } catch {}
    }
    if (Test-Path $prof) {
        $content = Get-Content $prof -Raw 2>$null
        if ($content -notmatch "omp-wt\.ps1") {
            Add-Content -Path $prof -Value $functionSnippet
            Write-Host "✓ Configured profile: $prof" -ForegroundColor Green
        } else {
            Write-Host "✓ Profile already configured: $prof" -ForegroundColor Cyan
        }
    }
}

# Check execution policy note
try {
    $currPolicy = Get-ExecutionPolicy -Scope CurrentUser -ErrorAction SilentlyContinue
    if (-not $currPolicy -or $currPolicy -eq "Restricted" -or $currPolicy -eq "Undefined") {
        $machinePolicy = Get-ExecutionPolicy -ErrorAction SilentlyContinue
        if ($machinePolicy -eq "Restricted") {
            Write-Host "`nNote on PowerShell Execution Policy:" -ForegroundColor Yellow
            Write-Host "  • 'omp-wt' works immediately via omp-wt.cmd in any shell (PowerShell, CMD, Windows Terminal)." -ForegroundColor White
            Write-Host "  • To enable direct .ps1 execution in PowerShell, you can run:" -ForegroundColor DarkGray
            Write-Host "      Set-ExecutionPolicy -Scope CurrentUser RemoteSigned" -ForegroundColor DarkGray
        }
    }
} catch {
    # Non-fatal check
}
Write-Host "================================================================================" -ForegroundColor Green
Write-Host @"
You can now run:
  omp-wt --help          # Show usage information
  omp-wt list            # List active worktrees
  omp-wt guide           # Read the beginner's visual guide
  omp-wt                 # Launch interactive wizard

Works out of the box in:
  • PowerShell (Windows PowerShell 5.1 & pwsh 7+)
  • Windows Terminal
  • Command Prompt (cmd.exe)
  • Git Bash & MSYS2
"@
