<#
.SYNOPSIS
    Automated test suite for omp-wt on Windows.
#>
$ErrorActionPreference = "Continue"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ompWtCmd = Join-Path $scriptDir "omp-wt.cmd"
$ompWtPs1 = Join-Path $scriptDir "omp-wt.ps1"

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "                Running omp-wt Windows Test Suite" -ForegroundColor Magenta
Write-Host "================================================================================" -ForegroundColor Cyan

$testTmp = Join-Path ([System.IO.Path]::GetTempPath()) ("omp-wt-test-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $testTmp -Force | Out-Null

$failed = 0
$passed = 0

function Assert-Condition ([string]$testName, [bool]$condition, [string]$details = "") {
    if ($condition) {
        Write-Host "  [PASS] $testName" -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host "  [FAIL] $testName - $details" -ForegroundColor Red
        $script:failed++
    }
}

try {
    Push-Location $testTmp

    # 1. Initialize temporary Git repository
    git init -b main 2>$null
    if ($LASTEXITCODE -ne 0) {
        git init 2>$null
        git checkout -b main 2>$null
    }
    git config user.email "test@example.com"
    git config user.name "Test User"
    "Initial content" | Set-Content "README.md"
    git add README.md
    git commit -m "feat: initial commit" 2>$null

    # Create dummy .env file in main repo root
    "SECRET_KEY=12345" | Set-Content ".env"
    git status --porcelain | Out-Null

    # Test 1: Help and Guide
    $helpOutput = & cmd.exe /c "$ompWtCmd --help" 2>&1 | Out-String
    Assert-Condition "Help Command" ($helpOutput -match "omp-wt - Launch OMP in an isolated Git Worktree")

    $guideOutput = & cmd.exe /c "$ompWtCmd guide" 2>&1 | Out-String
    Assert-Condition "Guide Command" ($guideOutput -match "WHAT IS A GIT WORKTREE\?")

    # Test 2: Path calculation
    $pathNested = (& cmd.exe /c "$ompWtCmd path spike-1").Trim()
    $expectedNested = Join-Path (Get-Location).Path ".worktrees\spike-1"
    Assert-Condition "Nested Path Resolver" ($pathNested -eq $expectedNested) "Expected $expectedNested, got $pathNested"

    $pathSibling = (& cmd.exe /c "$ompWtCmd --sibling path spike-1").Trim()
    $repoLeaf = Split-Path -Leaf (Get-Location).Path
    $expectedSibling = Join-Path (Split-Path -Parent (Get-Location).Path) "$repoLeaf-spike-1"
    Assert-Condition "Sibling Path Resolver" ($pathSibling -eq $expectedSibling) "Expected $expectedSibling, got $pathSibling"

    # Test 3: List (Initial state)
    $listInitial = & cmd.exe /c "$ompWtCmd list" 2>&1 | Out-String
    Assert-Condition "List main root badge" ($listInitial -match "\[main root\]" -and $listInitial -match "main")

    # Test 4: Create worktree with --copy-env and -y
    # Skip launching interactive session during test
    $env:OMP_WT_NO_LAUNCH = "1"
    $createOutput = & cmd.exe /c "$ompWtCmd spike-auth -y --copy-env" 2>&1 | Out-String
    $wtDir = Join-Path (Get-Location).Path ".worktrees\spike-auth"
    Assert-Condition "Create Worktree Directory" (Test-Path $wtDir)
    Assert-Condition "Branch Created in Git" ((git branch --list spike-auth).Trim() -match "spike-auth")
    
    # Verify .env copied
    $copiedEnv = Join-Path $wtDir ".env"
    Assert-Condition "Config File Copied (.env)" (Test-Path $copiedEnv)

    # Test 5: List includes new worktree
    $listActive = & cmd.exe /c "$ompWtCmd list" 2>&1 | Out-String
    Assert-Condition "List includes worktree" ($listActive -match "spike-auth" -and $listActive -match "\[worktree\]")

    # Test 6: Remove a dirty worktree (copied .env) without prompts via --force
    $rmOutput = & cmd.exe /c "$ompWtCmd rm spike-auth --force" 2>&1 | Out-String
    Assert-Condition "Remove worktree directory" (-not (Test-Path $wtDir))
    # Test 7: Typo detection
    $typoOutput = & cmd.exe /c "$ompWtCmd lsit" 2>&1 | Out-String
    Assert-Condition "Typo Suggestion" ($typoOutput -match "Did you mean 'omp-wt list'\?")

} finally {
    Pop-Location
    Remove-Item -Path $testTmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "`n================================================================================" -ForegroundColor Cyan
Write-Host "Test Results: $passed Passed, $failed Failed" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })
Write-Host "================================================================================" -ForegroundColor Cyan

if ($failed -gt 0) {
    exit 1
} else {
    exit 0
}
