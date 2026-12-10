<#
.SYNOPSIS
    omp-wt: Git Worktree Manager for OMP (Oh My Pi) for Windows.
.DESCRIPTION
    Creates and manages isolated Git worktrees for parallel OMP sessions.
    Supports interactive mode, human-readable listing, untracked config detection (.env, keystores),
    cleanup, and seamless execution across PowerShell, CMD, Windows Terminal, and Git Bash.
#>
$ErrorActionPreference = "Continue"

function Normalize-Path ([string]$path) {
    if (-not $path) { return "" }
    try {
        return [System.IO.Path]::GetFullPath($path).TrimEnd('\', '/')
    } catch {
        return $path.Replace('/', '\').TrimEnd('\', '/')
    }
}

function Show-IntroGuide {
    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host "                Git Worktrees & OMP: The Beginner's Guide" -ForegroundColor Magenta
    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host @"

1. WHAT IS A GIT WORKTREE?
   Normally, Git gives you ONE folder for your project. When you switch branches,
   Git changes the files inside that one folder. If you have uncommitted edits or
   running servers/tests, switching branches can be messy or cause conflicts.

   A Git Worktree allows you to have MULTIPLE folders for the same project open
   simultaneously on your disk, all connected to the same Git history:

      ┌────────────────────────────────────────────────────────┐
      │               Shared Git Database (.git)               │
      │         (all commits, branches, stashes, history)      │
      └───────────┬───────────────────┬───────────────────┬────┘
                  │                   │                   │
        ┌─────────┴─────────┐ ┌───────┴─────────┐ ┌───────┴─────────┐
        │   Main Directory  │ │ Worktree: exp-1 │ │ Worktree: exp-2 │
        │   (branch: main)  │ │ (branch: exp-1) │ │ (branch: exp-2) │
        └───────────────────┘ └─────────────────┘ └─────────────────┘

2. WHY USE IT WITH OMP?
   • Zero file conflicts: Let OMP rewrite files, run tests, or install packages
     in an isolated worktree while your main code remains 100% untouched.
   • Parallel investigations: Run multiple OMP agents in parallel on different
     ideas or bug investigations without switching back and forth.
   • Fast & lightweight: Creating a worktree takes 0.1 seconds because it uses
     the local Git database already on your computer (no re-cloning).

3. WORKFLOW: STARTING, RETURNING, & MERGING:
   • Start a new investigation:
     > omp-wt investigate-auth
     (Creates .worktrees\investigate-auth, sets up branch, copies configs, starts OMP)

   • Re-enter an EXISTING worktree with OMP (from project root):
     > omp-wt investigate-auth
     (If it already exists, omp-wt detects it and opens OMP right inside it!)
     (Or run 'omp-wt' with no arguments to see your worktree list and select it)

   • Just open a terminal in that worktree (without OMP):
     > cd .worktrees\investigate-auth

   • Merge completed work into your main branch:
     > git merge investigate-auth

   • Clean up when finished:
     > omp-wt rm investigate-auth

4. IMPORTANT THINGS TO KNOW:
   • One branch per worktree: Git will not let two worktrees checkout the same
     branch at the same time. This prevents conflicting changes.
   • Local files (.env, keystores): Files ignored by Git are not copied
     automatically. omp-wt will detect common local files and ask to copy them.
================================================================================
"@
}

function Show-HelpMessage {
    Write-Host @"
omp-wt - Launch OMP in an isolated Git Worktree (Windows)

USAGE:
    omp-wt                      Interactive wizard (prompts for a name)
    omp-wt <name>               Create/open worktree <name> and launch OMP
    omp-wt <name> <base-ref>    Create worktree <name> starting from <base-ref>
    omp-wt <name> -- [args...]  Pass arguments directly to OMP (e.g. --model smol)

COMMANDS:
    omp-wt list, ls             List all active worktrees with status & age
    omp-wt rm, remove <name>    Delete a worktree and clean up git references
                                (-f, --force: force-remove a dirty worktree and delete its branch without prompts)
    omp-wt prune                Clean up stale worktree metadata
    omp-wt path <name>          Print the absolute worktree path
    omp-wt guide, intro         Show beginner visual guide to worktrees
    omp-wt help, -h, --help     Show this help screen

OPTIONS:
    --copy-env, -CopyEnv        Automatically copy detected local config (.env, keystores)
    --no-copy-env, -NoCopyEnv   Skip copying local configuration files
    --sibling, -Sibling         Create worktree as a sibling directory (..\<repo>-<name>)
    --nested, -Nested           Create worktree inside project (.worktrees\<name>) [Default]
    -y, --yes, -Yes             Skip new-worktree confirmation
    -f, --force                 With rm: skip the force-remove and delete-branch prompts

ENVIRONMENT VARIABLES:
    OMP_WT_MODE                 "nested" (default) or "sibling"
    OMP_BIN                     Explicit path to omp executable
    OMP_WT_NO_LAUNCH            "1" creates/prepares the worktree but does not launch OMP

EXAMPLES:
    omp-wt                      # Interactive mode
    omp-wt fix-login            # Quick create & launch
    omp-wt spike-db main        # Branch from main
    omp-wt fix-auth -- --model smol # Pass flags to OMP
    omp-wt list                 # See all active worktrees
    omp-wt rm fix-login         # Clean up when done
    omp-wt guide                # Read the beginner's guide
"@
}

function Get-CommandTypo ([string]$inputStr) {
    if (-not $inputStr) { return $null }
    $clean = $inputStr.TrimStart('-', '/').ToLower()

    switch ($clean) {
        { $_ -in 'intor','itnro','inrto','intr','introo','introd','into','inro' } { return 'intro' }
        { $_ -in 'gudie','gide','guied','gude','giude','guid','giud','guie' } { return 'guide' }
        { $_ -in 'explian','explan','expln','exlpain','xplain' } { return 'explain' }
        { $_ -in 'lsit','listt','lis','lists','lit','lst','sl','lits' } { return 'list' }
        { $_ -in 'purne','prun','pruen','pune','prunne','pruner','pru' } { return 'prune' }
        { $_ -in 'remov','remvoe','rmv','del','delet','dlete','delt','remoev' } { return 'remove' }
        { $_ -in 'hepl','hlp','hlep','halp','hellp','hep','hel' } { return 'help' }
        { $_ -in 'pth','paht','ptah' } { return 'path' }
        default { return $null }
    }
}

# Parse CLI arguments flexibly
$Action = "Default"
$Name = $null
$BaseRef = $null
$CopyEnv = $false
$NoCopyEnv = $false
$Sibling = $false
$Nested = $false
$Yes = $false
$Force = $false
$OmpArgs = @()

$rawArgs = @($args)
$afterDashDash = $false
$positional = @()

for ($i = 0; $i -lt $rawArgs.Count; $i++) {
    $curr = $rawArgs[$i]
    if ($afterDashDash) {
        $OmpArgs += $curr
        continue
    }
    if ($curr -eq "--") {
        $afterDashDash = $true
        continue
    }

    # Flags
    if ($curr -match '^--?copy-?env$') {
        $CopyEnv = $true
        continue
    }
    if ($curr -match '^--?no-?copy-?env$') {
        $NoCopyEnv = $true
        continue
    }
    if ($curr -match '^--?sibling$') {
        $Sibling = $true
        continue
    }
    if ($curr -match '^--?nested$') {
        $Nested = $true
        continue
    }
    if ($curr -match '^--?y(es)?$') {
        $Yes = $true
        continue
    }
    if ($curr -match '^--?(f|force)$') {
        $Force = $true
        continue
    }

    # Help / Guide flags
    if ($curr -match '^--?(h|help|\?)$' -or $curr -eq 'help') {
        Show-HelpMessage
        exit 0
    }
    if ($curr -match '^--?(guide|intro|explain)$' -or $curr -in 'guide', 'intro', 'explain') {
        Show-IntroGuide
        exit 0
    }

    # Subcommands
    if ($curr -match '^--?(list|ls)$' -or $curr -in 'list', 'ls') {
        $Action = "List"
        continue
    }
    if ($curr -match '^--?prune$' -or $curr -eq 'prune') {
        $Action = "Prune"
        continue
    }
    if ($curr -match '^--?(rm|remove|delete)$' -or $curr -in 'rm', 'remove', 'delete') {
        $Action = "Remove"
        continue
    }
    if ($curr -match '^--?path$' -or $curr -eq 'path') {
        $Action = "Path"
        continue
    }
    if ($curr -in 'new', 'create', 'add') {
        continue
    }

    # Unknown flags
    if ($curr.StartsWith("-")) {
        $flagTypo = Get-CommandTypo $curr
        if ($flagTypo) {
            Write-Host "Error: Unrecognized option '$curr'. Did you mean 'omp-wt $flagTypo'?" -ForegroundColor Red
        } else {
            Write-Host "Error: Unrecognized option '$curr'." -ForegroundColor Red
        }
        Write-Host "Run 'omp-wt --help' to see valid options." -ForegroundColor DarkGray
        exit 1
    }

    $positional += $curr
}

# Assign positional values based on action
if ($Action -eq "Remove" -or $Action -eq "Path") {
    if ($positional.Count -gt 0) {
        $Name = $positional[0]
    }
} elseif ($Action -eq "Default") {
    if ($positional.Count -gt 0) {
        $Name = $positional[0]
    }
    if ($positional.Count -gt 1) {
        $BaseRef = $positional[1]
    }
    if ($positional.Count -gt 2) {
        for ($k = 2; $k -lt $positional.Count; $k++) {
            $OmpArgs += $positional[$k]
        }
    }
}

# Check for typo if action is Default and Name is given
if ($Action -eq "Default" -and $Name) {
    $typo = Get-CommandTypo $Name
    if ($typo) {
        Write-Host "Error: Unknown command '$Name'. Did you mean 'omp-wt $typo'?" -ForegroundColor Red
        Write-Host "Run 'omp-wt --help' for usage, or 'omp-wt guide' for an introduction." -ForegroundColor DarkGray
        exit 1
    }
}

# Verify Git repository
$isGit = git rev-parse --is-inside-work-tree 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Error: Not inside a Git repository." -ForegroundColor Red
    exit 1
}

# Enable Git long paths support on Windows if not enabled
try {
    $longPaths = (git config --get core.longpaths 2>$null)
    if ($longPaths -ne "true") {
        git config --local core.longpaths true 2>$null
    }
} catch {}

# Locate Git dirs and repository root
$commonGitDir = (git rev-parse --git-common-dir 2>$null).Trim()
if (-not $commonGitDir) {
    $commonGitDir = (git rev-parse --git-dir 2>$null).Trim()
}
if ($commonGitDir) {
    $commonGitDir = Normalize-Path $commonGitDir
}

if ($commonGitDir -and (Split-Path -Leaf $commonGitDir) -eq ".git") {
    $mainRepoRoot = Normalize-Path (Split-Path -Parent $commonGitDir)
} else {
    $mainRepoRoot = Normalize-Path (git rev-parse --show-toplevel 2>$null).Trim()
}

$repoName = Split-Path -Leaf $mainRepoRoot

function Get-DefaultBranch {
    $remoteHead = (git symbolic-ref refs/remotes/origin/HEAD 2>$null)
    if ($remoteHead) { return ($remoteHead -replace '^refs/remotes/origin/', '').Trim() }
    foreach ($b in @('main', 'master', 'trunk', 'development', 'dev')) {
        git show-ref --verify --quiet "refs/heads/$b"
        if ($LASTEXITCODE -eq 0) { return $b }
    }
    $curr = (git branch --show-current 2>$null).Trim()
    if ($curr) { return $curr }
    return "HEAD"
}

function Get-WorktreePath ([string]$worktreeName) {
    $isSiblingMode = if ($Nested) { $false } elseif ($Sibling) { $true } else { $env:OMP_WT_MODE -eq "sibling" }
    if ($isSiblingMode) {
        return Normalize-Path (Join-Path (Split-Path -Parent $mainRepoRoot) "$repoName-$worktreeName")
    }
    return Normalize-Path (Join-Path $mainRepoRoot ".worktrees\$worktreeName")
}

# Command: Path
if ($Action -eq "Path") {
    if (-not $Name) {
        Write-Host "Error: Specify worktree name." -ForegroundColor Red
        Write-Host "Usage: omp-wt path <name>" -ForegroundColor DarkGray
        exit 1
    }
    Write-Output (Get-WorktreePath $Name)
    exit 0
}

# Command: Prune
if ($Action -eq "Prune") {
    Write-Host "Pruning stale worktrees..." -ForegroundColor Cyan
    git worktree prune -v
    exit 0
}

# Command: List
if ($Action -eq "List") {
    Write-Host "`nGit Worktrees for " -NoNewline -ForegroundColor Cyan
    Write-Host $repoName -ForegroundColor Green
    Write-Host ""

    $porcelain = git worktree list --porcelain
    $currentWt = $null
    $currentHead = $null
    $currentBranch = $null

    function Print-WorktreeItem ($rawPath, $branch, $head, $root) {
        if (-not $rawPath) { return }
        $normPath = Normalize-Path $rawPath
        $normRoot = Normalize-Path $root
        $isMain = ($normPath -eq $normRoot)

        if ($isMain) {
            $displayName = "main"
            $badge = "[main root]"
            $badgeColor = "Magenta"
        } else {
            $nestedPrefix = (Normalize-Path (Join-Path $normRoot ".worktrees")) + "\"
            if ($normPath.StartsWith($nestedPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                $displayName = $normPath.Substring($nestedPrefix.Length)
            } else {
                $displayName = Split-Path -Leaf $normPath
            }
            $badge = "[worktree]"
            $badgeColor = "Blue"
        }

        $lastLog = git -C $normPath log -1 --format="%cr|%s (%h)" 2>$null
        if ($lastLog) {
            $parts = $lastLog -split '\|', 2
            $timeAgo = $parts[0]
            $commitMsg = $parts[1]
        } else {
            $timeAgo = "unknown"
            $commitMsg = "no commits"
        }

        $dirtyFiles = @(git -C $normPath status --porcelain 2>$null)
        $dirtyCount = $dirtyFiles.Count

        Write-Host "  • $displayName " -NoNewline -ForegroundColor White
        Write-Host "$badge " -NoNewline -ForegroundColor $badgeColor
        $displayBranch = if ($branch) { $branch } else { "HEAD" }
        Write-Host "(branch: $displayBranch)" -ForegroundColor Cyan

        if (-not (Test-Path $normPath)) {
            Write-Host "    Status: " -NoNewline
            Write-Host "✗ directory missing (stale)" -ForegroundColor Red
        } elseif ($dirtyCount -eq 0) {
            Write-Host "    Status: " -NoNewline
            Write-Host "✓ clean" -ForegroundColor Green
        } else {
            Write-Host "    Status: " -NoNewline
            Write-Host "● $dirtyCount uncommitted file(s)" -ForegroundColor Yellow
        }
        Write-Host "    Latest: $commitMsg ($timeAgo)" -ForegroundColor DarkGray
        Write-Host "    Path:   $normPath`n" -ForegroundColor DarkGray
    }

    foreach ($line in $porcelain) {
        if ($line -match '^worktree\s+(.*)') {
            if ($currentWt) {
                Print-WorktreeItem $currentWt $currentBranch $currentHead $mainRepoRoot
            }
            $currentWt = $matches[1]
            $currentHead = $null
            $currentBranch = $null
        } elseif ($line -match '^HEAD\s+(.*)') {
            $currentHead = $matches[1].Substring(0, [Math]::Min(7, $matches[1].Length))
        } elseif ($line -match '^branch\s+refs/heads/(.*)') {
            $currentBranch = $matches[1]
        } elseif ($line -eq 'detached') {
            $currentBranch = '(detached HEAD)'
        }
    }
    if ($currentWt) {
        Print-WorktreeItem $currentWt $currentBranch $currentHead $mainRepoRoot
    }

    Write-Host "Next Actions:" -ForegroundColor White
    Write-Host "  omp-wt <name>          " -NoNewline -ForegroundColor Cyan
    Write-Host "Launch OMP in that worktree"
    Write-Host "  omp-wt rm <name>       " -NoNewline -ForegroundColor Yellow
    Write-Host "Delete worktree and its branch"
    Write-Host "  git merge <branch>     " -NoNewline -ForegroundColor Green
    Write-Host "Merge changes into your current branch`n"
    exit 0
}

# Command: Remove
if ($Action -eq "Remove") {
    if (-not $Name) {
        Write-Host "Error: Please specify the worktree name to remove." -ForegroundColor Red
        Write-Host "Usage: omp-wt rm <name>" -ForegroundColor DarkGray
        exit 1
    }

    $expectedPath = Get-WorktreePath $Name
    $foundPath = $null
    $foundBranch = $null

    $porcelain = git worktree list --porcelain
    $currWt = $null
    $currBr = $null

    foreach ($line in $porcelain) {
        if ($line -match '^worktree\s+(.*)') {
            $currWt = $matches[1]
            $currBr = $null
        } elseif ($line -match '^branch\s+refs/heads/(.*)') {
            $currBr = $matches[1]
            $normCurr = Normalize-Path $currWt
            if ($normCurr -eq $expectedPath -or (Split-Path -Leaf $normCurr) -eq $Name -or $currBr -eq $Name) {
                $foundPath = $normCurr
                $foundBranch = $currBr
                break
            }
        } elseif ($line -eq 'detached') {
            $normCurr = Normalize-Path $currWt
            if ($normCurr -eq $expectedPath -or (Split-Path -Leaf $normCurr) -eq $Name) {
                $foundPath = $normCurr
                $foundBranch = $null
                break
            }
        }
    }

    $targetPath = if ($foundPath) { $foundPath } else { $expectedPath }

    if (-not (Test-Path $targetPath) -and -not $foundPath) {
        Write-Host "Error: Worktree '$Name' not found at $targetPath." -ForegroundColor Red
        exit 1
    }

    if ($targetPath -eq $mainRepoRoot) {
        Write-Host "Error: Cannot remove the main repository root." -ForegroundColor Red
        exit 1
    }

    Write-Host "Removing worktree: $targetPath" -ForegroundColor Yellow
    git worktree remove $targetPath 2>$null
    if ($LASTEXITCODE -ne 0) {
        $doForce = $Force
        if (-not $doForce) {
            $confirm = Read-Host "Standard remove failed. Force remove? [y/N]"
            if ($confirm -match "^[yY]$") {
                $doForce = $true
            }
        }
        if ($doForce) {
            git worktree remove --force $targetPath 2>$null
            if ($LASTEXITCODE -ne 0) {
                git worktree remove --force --force $targetPath 2>$null
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "Error: Failed to force-remove worktree. Try 'git worktree unlock ""$targetPath""'." -ForegroundColor Red
                    exit 1
                }
            }
            Write-Host "✓ Worktree force-removed." -ForegroundColor Green
        } else {
            Write-Host "Aborted." -ForegroundColor DarkGray
            exit 1
        }
    } else {
        Write-Host "✓ Worktree removed." -ForegroundColor Green
    }

    $branchToDelete = if ($foundBranch) { $foundBranch } else { $Name }
    if ($branchToDelete) {
        git show-ref --verify --quiet "refs/heads/$branchToDelete"
        if ($LASTEXITCODE -eq 0) {
            $doDelBranch = $Force
            if (-not $doDelBranch) {
                $delBranch = Read-Host "Delete branch '$branchToDelete' too? [y/N]"
                if ($delBranch -match "^[yY]$") {
                    $doDelBranch = $true
                }
            }
            if ($doDelBranch) {
                git branch -D $branchToDelete 2>$null
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "✓ Branch '$branchToDelete' deleted." -ForegroundColor Green
                } else {
                    Write-Host "Warning: Could not delete branch '$branchToDelete'." -ForegroundColor Yellow
                }
            }
        }
    }
    exit 0
}

# Interactive mode if name not provided
if (-not $Name) {
    $currBranch = (git branch --show-current 2>$null).Trim()
    if (-not $currBranch) { $currBranch = "HEAD" }

    Write-Host "=== OMP Git Worktree Launcher (Windows) ===" -ForegroundColor Cyan
    Write-Host "Repository:     $mainRepoRoot ($repoName)" -ForegroundColor DarkGray
    Write-Host "Current branch: $currBranch" -ForegroundColor Yellow
    Write-Host "(Type 'omp-wt guide' anytime for an introduction to worktrees)`n" -ForegroundColor DarkGray

    $activeCount = @(git worktree list).Count
    if ($activeCount -gt 1) {
        Write-Host "Active worktrees:" -ForegroundColor White
        git worktree list
        Write-Host ""
    }

    while (-not $Name) {
        $Name = Read-Host "Enter worktree/branch name (e.g. fix-auth, test-speed)"
        if ($Name) { $Name = $Name.Trim() }

        $inputTypo = Get-CommandTypo $Name
        if ($Name -in "guide", "intro", "explain" -or $inputTypo -in "guide", "intro") {
            Show-IntroGuide
            $Name = $null
        } elseif ($Name -eq "help" -or $inputTypo -eq "help") {
            Show-HelpMessage
            $Name = $null
        } elseif ($Name -in "list", "ls" -or $inputTypo -eq "list") {
            git worktree list
            $Name = $null
        }
    }
}

# Sanitize worktree name
$Name = $Name.TrimStart('/', '\').TrimEnd('/', '\')
git check-ref-format --branch "$Name" 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Error: Invalid branch/worktree name '$Name'." -ForegroundColor Red
    exit 1
}

$isSibling = if ($Nested) { $false } elseif ($Sibling) { $true } else { $env:OMP_WT_MODE -eq "sibling" }
$wtPath = Get-WorktreePath $Name

# Auto-exclude .worktrees if nested
if (-not $isSibling -and $commonGitDir) {
    $excludeFile = Join-Path $commonGitDir "info\exclude"
    $excludeDir = Split-Path -Parent $excludeFile
    if (-not (Test-Path $excludeDir)) { New-Item -ItemType Directory -Path $excludeDir -Force | Out-Null }
    if (Test-Path $excludeFile) {
        $excludeContent = Get-Content $excludeFile -Raw 2>$null
        if ($excludeContent -notmatch "\.worktrees") {
            Add-Content $excludeFile ".worktrees/"
        }
    } else {
        Set-Content $excludeFile ".worktrees/"
    }
}

# Check if worktree is already registered
$isRegistered = $false
$porcelain = git worktree list --porcelain
foreach ($line in $porcelain) {
    if ($line -match '^worktree\s+(.*)') {
        if ((Normalize-Path $matches[1]) -eq $wtPath) {
            $isRegistered = $true
            break
        }
    }
}

if ($isRegistered) {
    if (Test-Path $wtPath) {
        Write-Host "→ Opening existing worktree: $wtPath" -ForegroundColor Cyan
    } else {
        Write-Host "Warning: Worktree is registered in Git but missing from disk at $wtPath." -ForegroundColor Yellow
        Write-Host "Run 'omp-wt prune' or 'omp-wt rm $Name' to clean up stale metadata." -ForegroundColor DarkGray
        exit 1
    }
} elseif (Test-Path $wtPath) {
    # Check if directory is already a worktree
    $isWtDir = $false
    $wtCommon = (git -C $wtPath rev-parse --git-common-dir 2>$null).Trim()
    if ($wtCommon) {
        $wtCommon = Normalize-Path $wtCommon
        if ($wtCommon -eq $commonGitDir) {
            $isWtDir = $true
        }
    }
    if ($isWtDir) {
        Write-Host "→ Opening existing worktree: $wtPath" -ForegroundColor Cyan
    } else {
        Write-Host "Error: Directory '$wtPath' already exists but is not a registered worktree of this repository." -ForegroundColor Red
        Write-Host "Please remove or rename the existing directory first." -ForegroundColor DarkGray
        exit 1
    }
} else {
    Write-Host "→ Creating worktree: $Name" -ForegroundColor Cyan
    Write-Host "  Location: $wtPath" -ForegroundColor DarkGray

    $parentTarget = Split-Path -Parent $wtPath
    if (-not (Test-Path $parentTarget)) { New-Item -ItemType Directory -Path $parentTarget -Force | Out-Null }

    git show-ref --verify --quiet "refs/heads/$Name"
    $branchExists = ($LASTEXITCODE -eq 0)

    if ($branchExists) {
        Write-Host "  Branch '$Name' already exists, checking it out..." -ForegroundColor DarkGray
        git worktree add $wtPath $Name
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } else {
        $defaultBranch = Get-DefaultBranch
        $currentBranch = (git branch --show-current 2>$null).Trim()
        if (-not $currentBranch) { $currentBranch = "HEAD" }

        $autoConfirmed = $false
        if (-not $BaseRef) {
            if (-not $Yes -and $currentBranch -and $currentBranch -ne $defaultBranch) {
                Write-Host "Base branch for '$Name':" -ForegroundColor White
                Write-Host "  [1] $defaultBranch (clean repository default) [Default]" -ForegroundColor Green
                Write-Host "  [2] $currentBranch (your current branch)" -ForegroundColor Yellow
                $baseChoice = Read-Host "Select base [1/2, or 'n' to cancel]"
                switch ($baseChoice) {
                    "2" { $BaseRef = $currentBranch }
                    { $_ -in "n", "q", "abort", "cancel" } { Write-Host "Aborted." -ForegroundColor DarkGray; exit 0 }
                    "" { $BaseRef = $defaultBranch }
                    "1" { $BaseRef = $defaultBranch }
                    default { $BaseRef = $baseChoice }
                }
                $autoConfirmed = $true
            } else {
                $BaseRef = $defaultBranch
            }
        }

        if (-not $Yes -and -not $autoConfirmed) {
            $confirm = Read-Host "Create new worktree and branch '$Name' from $BaseRef? [Y/n]"
            if ($confirm -and $confirm -notmatch "^[yY]$") {
                Write-Host "Aborted." -ForegroundColor DarkGray
                exit 0
            }
        }
        Write-Host "  Creating new branch '$Name' from $BaseRef..." -ForegroundColor DarkGray
        git worktree add -b $Name $wtPath $BaseRef
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
    Write-Host "✓ Worktree ready!`n" -ForegroundColor Green

    # Untracked config files detection
    $patterns = @(
        ".env", ".env.local", ".env.development", ".env.development.local",
        ".env.production", ".env.production.local", ".env.test", ".env.staging",
        ".npmrc", ".yarnrc", ".yarnrc.yml",
        "local.properties", "android\local.properties",
        "*.keystore", "*.jks", "android\*.keystore", "android\*.jks",
        "android\app\*.keystore", "android\app\*.jks",
        "google-services.json", "android\app\google-services.json",
        "android\secrets.properties", "secrets.properties",
        "GoogleService-Info.plist", "ios\GoogleService-Info.plist", "ios\Runner\GoogleService-Info.plist",
        "secrets.yaml", "secrets.json", "config.local.json", "local_settings.py"
    )

    $foundConfigs = [System.Collections.Generic.List[string]]::new()
    foreach ($pat in $patterns) {
        $searchPath = Join-Path $mainRepoRoot $pat
        $items = Get-ChildItem -Path $searchPath -File -ErrorAction SilentlyContinue
        foreach ($item in $items) {
            $rel = $item.FullName.Substring($mainRepoRoot.Length).TrimStart('\', '/')
            # Check if tracked by Git
            git -C $mainRepoRoot ls-files --error-unmatch -- $rel 2>$null
            if ($LASTEXITCODE -eq 0) { continue }

            $destFile = Join-Path $wtPath $rel
            if (-not (Test-Path $destFile) -and -not $foundConfigs.Contains($rel)) {
                $foundConfigs.Add($rel)
            }
        }
    }

    if ($foundConfigs.Count -gt 0) {
        Write-Host "Notice: Local configuration files detected in main repository:" -ForegroundColor Yellow
        foreach ($cf in $foundConfigs) {
            Write-Host "  • $cf" -ForegroundColor DarkGray
        }
        Write-Host "(These files are ignored by Git and not automatically in the worktree)" -ForegroundColor DarkGray

        $doCopy = $false
        if ($CopyEnv) {
            $doCopy = $true
        } elseif (-not $NoCopyEnv) {
            $reply = Read-Host "Copy these files to the new worktree? [Y/n]"
            if (-not $reply -or $reply -match "^[yY]$") {
                $doCopy = $true
            }
        }

        if ($doCopy) {
            $copiedCount = 0
            foreach ($cf in $foundConfigs) {
                $src = Join-Path $mainRepoRoot $cf
                $dst = Join-Path $wtPath $cf
                $dstDir = Split-Path -Parent $dst
                if (-not (Test-Path $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
                Copy-Item -Path $src -Destination $dst -Force
                $copiedCount++
            }
            Write-Host "✓ Copied $copiedCount config file(s) to worktree.`n" -ForegroundColor Green
        } else {
            Write-Host "Skipped copying config files.`n" -ForegroundColor DarkGray
        }
    }
}

# Check if launch is bypassed via environment variable
if ($env:OMP_WT_NO_LAUNCH -eq "1") {
    Write-Host "Worktree ready at: $wtPath (launch skipped by OMP_WT_NO_LAUNCH)" -ForegroundColor Green
    exit 0
}

# Resolve OMP executable
$ompExecutable = $null
if ($env:OMP_BIN -and (Test-Path $env:OMP_BIN)) {
    $ompExecutable = $env:OMP_BIN
}

if (-not $ompExecutable) {
    $cmd = Get-Command omp -ErrorAction SilentlyContinue
    if ($cmd) {
        $ompExecutable = $cmd.Source
    }
}

if (-not $ompExecutable) {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "omp\omp.exe"),
        (Join-Path $HOME ".local\bin\omp.exe"),
        (Join-Path $HOME ".local\bin\omp.cmd"),
        (Join-Path $HOME ".local\bin\omp"),
        "C:\Program Files\omp\omp.exe"
    )
    foreach ($cand in $candidates) {
        if ($cand -and (Test-Path $cand)) {
            $ompExecutable = $cand
            break
        }
    }
}

# Launch OMP or drop into shell
if ($ompExecutable) {
    Write-Host "Launching OMP in: $wtPath`n" -ForegroundColor Green
    Push-Location $wtPath
    try {
        if ($OmpArgs -and $OmpArgs.Count -gt 0) {
            & $ompExecutable @OmpArgs
        } else {
            & $ompExecutable
        }
    } finally {
        Pop-Location
    }
} else {
    Write-Host "Warning: 'omp' command not found or not in PATH." -ForegroundColor Yellow
    Write-Host "Entering worktree directory: $wtPath`n" -ForegroundColor DarkGray
    Push-Location $wtPath
    try {
        powershell.exe -NoLogo
    } finally {
        Pop-Location
    }
}
