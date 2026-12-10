#!/usr/bin/env bash
# ==============================================================================
# omp-wt: Git Worktree Manager for OMP (Oh My Pi)
# Works on Linux, macOS, Meta Quest (Termux), and Windows (Git Bash / WSL)
# ==============================================================================

set -eo pipefail

# Visual styling
if [ -t 1 ]; then
    BOLD=$'\e[1m'
    GREEN=$'\e[32m'
    YELLOW=$'\e[33m'
    CYAN=$'\e[36m'
    BLUE=$'\e[34m'
    MAGENTA=$'\e[35m'
    DIM=$'\e[2m'
    RED=$'\e[31m'
    RESET=$'\e[0m'
else
    BOLD="" GREEN="" YELLOW="" CYAN="" BLUE="" MAGENTA="" DIM="" RED="" RESET=""
fi

show_intro_guide() {
    cat << EOF
${BOLD}${CYAN}================================================================================${RESET}
${BOLD}${MAGENTA}                Git Worktrees & OMP: The Beginner's Guide${RESET}
${BOLD}${CYAN}================================================================================${RESET}

${BOLD}1. WHAT IS A GIT WORKTREE?${RESET}
   Normally, Git gives you ${BOLD}one${RESET} folder for your project. When you switch branches,
   Git changes the files inside that one folder. If you have uncommitted edits or
   running servers/tests, switching branches can be messy or cause conflicts.

   A ${BOLD}Git Worktree${RESET} allows you to have ${GREEN}multiple folders for the same project${RESET} open
   simultaneously on your disk, all connected to the ${CYAN}same Git history${RESET}:

      ┌────────────────────────────────────────────────────────┐
      │               Shared Git Database (.git)               │
      │         (all commits, branches, stashes, history)      │
      └───────────┬───────────────────┬───────────────────┬────┘
                  │                   │                   │
        ┌─────────┴─────────┐ ┌───────┴─────────┐ ┌───────┴─────────┐
        │   Main Directory  │ │ Worktree: exp-1 │ │ Worktree: exp-2 │
        │   (branch: main)  │ │ (branch: exp-1) │ │ (branch: exp-2) │
        └───────────────────┘ └─────────────────┘ └─────────────────┘

${BOLD}2. WHY USE IT WITH OMP?${RESET}
   • ${GREEN}Zero file conflicts:${RESET} Let OMP rewrite files, run tests, or install packages
     in an isolated worktree while your main code remains 100% untouched.
   • ${GREEN}Parallel investigations:${RESET} Run multiple OMP agents in parallel on different
     ideas or bug investigations without switching back and forth.
   • ${GREEN}Fast & lightweight:${RESET} Creating a worktree takes 0.1 seconds because it uses
     the local Git database already on your computer (no re-cloning).

${BOLD}3. WORKFLOW: STARTING, RETURNING, & MERGING:${RESET}
   ${CYAN}• Start a new investigation:${RESET}
     $ omp-wt investigate-auth
     (Creates .worktrees/investigate-auth, sets up branch, copies configs, starts OMP)

   ${CYAN}• Re-enter an EXISTING worktree with OMP (from project root):${RESET}
     $ omp-wt investigate-auth
     ${DIM}If the worktree already exists, omp-wt detects it and opens OMP right inside it!${RESET}
     ${DIM}Or just run 'omp-wt' with no arguments to see your worktree list and select it.${RESET}

   ${CYAN}• Just open a shell/terminal in that worktree (without OMP):${RESET}
     $ cd .worktrees/investigate-auth

   ${CYAN}• Merge completed work into your main branch:${RESET}
     $ git merge investigate-auth

   ${CYAN}• Clean up when finished:${RESET}
     $ omp-wt rm investigate-auth

${BOLD}4. IMPORTANT THINGS TO KNOW:${RESET}
   • ${YELLOW}One branch per worktree:${RESET} Git will not let two worktrees checkout the same
     branch at the same time. This prevents conflicting changes.
   • ${YELLOW}Local files (.env, keystores):${RESET} Files ignored by Git are not copied
     automatically. omp-wt will detect common local files and ask to copy them for you.
${BOLD}${CYAN}================================================================================${RESET}
EOF
}

show_help() {
    cat << EOF
${BOLD}omp-wt${RESET} - Launch OMP in an isolated Git Worktree

${BOLD}USAGE:${RESET}
    ${CYAN}omp-wt${RESET}                      Interactive wizard (prompts for name)
    ${CYAN}omp-wt <name>${RESET}               Create/open worktree <name> and launch OMP
    ${CYAN}omp-wt <name> <base-ref>${RESET}    Create worktree <name> starting from <base-ref>
    ${CYAN}omp-wt <name> -- [args...]${RESET}  Pass extra flags to OMP (e.g. --model smol)

${BOLD}COMMANDS:${RESET}
    ${GREEN}omp-wt list, ls${RESET}             List all active worktrees with status & age
    ${GREEN}omp-wt rm, remove <name>${RESET}    Delete a worktree and clean up git references
    ${GREEN}omp-wt prune${RESET}                Clean up stale worktree metadata
    ${GREEN}omp-wt path <name>${RESET}          Print the absolute path to a worktree
    ${GREEN}omp-wt guide, intro${RESET}         Show beginner visual guide to worktrees
    ${GREEN}omp-wt help, -h, --help${RESET}     Show this help screen

${BOLD}OPTIONS & FLAGS:${RESET}
    ${YELLOW}--copy-env${RESET}                  Automatically copy detected local config (.env, keystores)
    ${YELLOW}--no-copy-env${RESET}               Skip copying local configuration files
    ${YELLOW}--sibling${RESET}                   Create worktree as a sibling directory (../<repo>-<name>)
    ${YELLOW}--nested${RESET}                    Create worktree inside project (.worktrees/<name>) [Default]
    ${YELLOW}-y, --yes${RESET}                   Skip new-worktree confirmation
    ${YELLOW}-f, --force${RESET}                 With rm: skip the force-remove and delete-branch prompts

${BOLD}ENVIRONMENT VARIABLES:${RESET}
    ${DIM}OMP_WT_MODE${RESET}                 "nested" (default) or "sibling"

    ${DIM}OMP_BIN${RESET}                     Path to omp binary (default: auto-detected in PATH)

    ${DIM}OMP_WT_NO_LAUNCH${RESET}            "1" creates/prepares the worktree but does not launch OMP

${BOLD}EXAMPLES:${RESET}
    omp-wt                      # Interactive mode
    omp-wt fix-login            # Quick create & launch
    omp-wt spike-db main        # Branch from main
    omp-wt list                 # See all active worktrees
    omp-wt rm fix-login         # Clean up when done
    omp-wt guide                # Read the beginner's guide
EOF
}

# Identify the repository's primary default branch (main, master, etc.)
get_default_branch() {
    local remote_head
    remote_head="$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null || true)"
    if [ -n "$remote_head" ]; then
        local short_ref="${remote_head#refs/remotes/origin/}"
        if [ -n "$short_ref" ]; then
            echo "$short_ref"
            return
        fi
    fi
    for b in main master trunk development dev; do
        if git show-ref --verify --quiet "refs/heads/$b"; then
            echo "$b"
            return
        fi
    done
    local cur
    cur="$(git branch --show-current 2>/dev/null || true)"
    if [ -n "$cur" ]; then
        echo "$cur"
    else
        echo "HEAD"
    fi
}

# Verify Git repository
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo -e "${RED}Error:${RESET} Not inside a Git repository." >&2
    exit 1
fi

# Locate common/main git directory and project root
normalize_path() {
    local p="$1"
    if [ -z "$p" ]; then echo ""; return; fi
    if command -v cygpath >/dev/null 2>&1; then
        cygpath -u "$p" | sed 's|/\+$||'
    else
        echo "${p%/}"
    fi
}

COMMON_GIT_DIR="$(git rev-parse --git-common-dir 2>/dev/null || git rev-parse --git-dir)"
if [[ "$COMMON_GIT_DIR" != /* ]] && ! [[ "$COMMON_GIT_DIR" =~ ^[a-zA-Z]: ]]; then
    COMMON_GIT_DIR="$(cd "$COMMON_GIT_DIR" && pwd)"
fi
COMMON_GIT_DIR="$(normalize_path "$COMMON_GIT_DIR")"

if [ -d "$COMMON_GIT_DIR" ] && [ "$(basename "$COMMON_GIT_DIR")" = ".git" ]; then
    MAIN_REPO_ROOT="$(dirname "$COMMON_GIT_DIR")"
else
    MAIN_REPO_ROOT="$(normalize_path "$(git rev-parse --show-toplevel)")"
fi
MAIN_REPO_ROOT="$(normalize_path "$MAIN_REPO_ROOT")"

REPO_NAME="$(basename "$MAIN_REPO_ROOT")"

# Ensure OMP binary is found
if [ -n "${OMP_BIN:-}" ]; then
    OMP_EXEC="$OMP_BIN"
else
    OMP_EXEC="$(command -v omp 2>/dev/null || type -P omp 2>/dev/null || echo "")"
    if [ -z "$OMP_EXEC" ] || [ ! -x "$OMP_EXEC" ]; then
        if [ -x "$HOME/.local/bin/omp" ]; then
            OMP_EXEC="$HOME/.local/bin/omp"
        elif [ -x "$HOME/.local/bin/omp.exe" ]; then
            OMP_EXEC="$HOME/.local/bin/omp.exe"
        elif [ -n "${LOCALAPPDATA:-}" ] && [ -x "$LOCALAPPDATA/omp/omp.exe" ]; then
            OMP_EXEC="$LOCALAPPDATA/omp/omp.exe"
        elif [ -x "/c/Users/$(whoami)/AppData/Local/omp/omp.exe" ]; then
            OMP_EXEC="/c/Users/$(whoami)/AppData/Local/omp/omp.exe"
        elif [ -x "/opt/homebrew/bin/omp" ]; then
            OMP_EXEC="/opt/homebrew/bin/omp"
        elif [ -x "/usr/local/bin/omp" ]; then
            OMP_EXEC="/usr/local/bin/omp"
        fi
    fi
fi

# Worktree location resolver
get_worktree_path() {
    local name="$1"
    local mode="${OMP_WT_MODE:-nested}"
    if [ "$mode" = "sibling" ]; then
        echo "$(dirname "$MAIN_REPO_ROOT")/${REPO_NAME}-${name}"
    else
        echo "${MAIN_REPO_ROOT}/.worktrees/${name}"
    fi
}

# Auto-exclude .worktrees from git status if nested
ensure_exclude() {
    local exclude_file="${COMMON_GIT_DIR}/info/exclude"
    mkdir -p "$(dirname "$exclude_file")" 2>/dev/null || true
    if [ -f "$exclude_file" ]; then
        if ! grep -qxF ".worktrees" "$exclude_file" 2>/dev/null && ! grep -qxF ".worktrees/" "$exclude_file" 2>/dev/null; then
            echo ".worktrees/" >> "$exclude_file"
        fi
    else
        echo ".worktrees/" > "$exclude_file"
    fi
}

# Human-readable worktree listing
print_wt_item() {
    local path="$(normalize_path "$1")"
    local branch="$2"
    local head="$3"
    local main_root="$(normalize_path "$4")"
    local name
    local tag
    if [ "$path" = "$main_root" ]; then
        name="main"
        tag="${MAGENTA}[main root]${RESET}"
    else
        if [[ "$path" == "${main_root}/.worktrees/"* ]]; then
            name="${path#"${main_root}/.worktrees/"}"
        else
            name="$(basename "$path")"
        fi
        tag="${BLUE}[worktree]${RESET}"
    fi
    
    local last_info
    last_info="$(git -C "$path" log -1 --format="%cr|%s (%h)" 2>/dev/null || echo "no commits|no commits")"
    local time_ago="${last_info%%|*}"
    local commit_msg="${last_info#*|}"
    
    local dirty_count=0
    local raw_dirty
    if raw_dirty="$(git -C "$path" status --porcelain 2>/dev/null | wc -l)"; then
        dirty_count="$(echo "$raw_dirty" | tr -d '[:space:]')"
    fi
    dirty_count="${dirty_count:-0}"

    local status_badge
    if [ ! -d "$path" ]; then
        status_badge="${RED}✗ directory missing (stale)${RESET}"
    elif [ "$dirty_count" -eq 0 ]; then
        status_badge="${GREEN}✓ clean${RESET}"
    else
        status_badge="${YELLOW}● $dirty_count uncommitted file(s)${RESET}"
    fi

    echo -e "  ${BOLD}• ${name}${RESET} ${tag} ${CYAN}(branch: ${branch:-HEAD})${RESET}"
    echo -e "    Status: ${status_badge}"
    echo -e "    Latest: ${commit_msg} ${DIM}(${time_ago})${RESET}"
    echo -e "    Path:   ${DIM}${path}${RESET}"
    echo ""
}

list_worktrees() {
    echo -e "${BOLD}${CYAN}Git Worktrees for ${GREEN}${REPO_NAME}${RESET}:"
    echo ""

    local current_wt=""
    local current_head=""
    local current_branch=""
    
    while IFS= read -r line || [ -n "$line" ]; do
        if [[ "$line" =~ ^worktree\ (.*) ]]; then
            if [ -n "$current_wt" ]; then
                print_wt_item "$current_wt" "$current_branch" "$current_head" "$MAIN_REPO_ROOT"
            fi
            current_wt="${BASH_REMATCH[1]}"
            current_head=""
            current_branch=""
        elif [[ "$line" =~ ^HEAD\ (.*) ]]; then
            current_head="${BASH_REMATCH[1]:0:7}"
        elif [[ "$line" =~ ^branch\ refs/heads/(.*) ]]; then
            current_branch="${BASH_REMATCH[1]}"
        elif [[ "$line" == "detached" ]]; then
            current_branch="(detached HEAD)"
        fi
    done < <(git worktree list --porcelain)

    if [ -n "$current_wt" ]; then
        print_wt_item "$current_wt" "$current_branch" "$current_head" "$MAIN_REPO_ROOT"
    fi

    echo -e "${BOLD}Next Actions:${RESET}"
    echo -e "  ${CYAN}omp-wt <name>${RESET}          Launch OMP in that worktree"
    echo -e "  ${YELLOW}omp-wt rm <name>${RESET}       Delete worktree and its branch"
    echo -e "  ${GREEN}git merge <branch>${RESET}     Merge changes into your current branch"
    echo ""
}

# Scan for untracked config and secrets in main repo
handle_untracked_configs() {
    local target_wt="$1"
    local auto_copy="$2" # "yes", "no", or "prompt"

    # Known untracked config patterns across Web, Android, iOS, Python, etc.
    local check_patterns=(
        ".env" ".env.local" ".env.development" ".env.development.local"
        ".env.production" ".env.production.local" ".env.test" ".env.staging"
        ".npmrc" ".yarnrc" ".yarnrc.yml"
        "local.properties" "android/local.properties"
        "*.keystore" "*.jks" "android/*.keystore" "android/*.jks"
        "android/app/*.keystore" "android/app/*.jks"
        "google-services.json" "android/app/google-services.json"
        "android/secrets.properties" "secrets.properties"
        "GoogleService-Info.plist" "ios/GoogleService-Info.plist" "ios/Runner/GoogleService-Info.plist"
        "secrets.yaml" "secrets.json" "config.local.json" "local_settings.py"
    )

    shopt -s nullglob
    local found_configs=()
    for pat in "${check_patterns[@]}"; do
        for f in "$MAIN_REPO_ROOT"/$pat; do
            if [ -f "$f" ]; then
                local rel="${f#$MAIN_REPO_ROOT/}"
                # Exclude files already tracked by Git in main repo
                if git -C "$MAIN_REPO_ROOT" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1; then
                    continue
                fi
                # Check if it's already in destination
                if [ ! -f "$target_wt/$rel" ]; then
                    found_configs+=("$rel")
                fi
            fi
        done
    done
    shopt -u nullglob
    if [ ${#found_configs[@]} -eq 0 ]; then
        return 0
    fi

    echo -e "${YELLOW}Notice:${RESET} Local configuration files detected in main repository:"
    for cf in "${found_configs[@]}"; do
        echo -e "  ${DIM}•${RESET} ${cf}"
    done
    echo -e "${DIM}(These files are ignored by Git and not automatically in the worktree)${RESET}"

    local do_copy="n"
    if [ "$auto_copy" = "yes" ]; then
        do_copy="y"
    elif [ "$auto_copy" = "no" ]; then
        do_copy="n"
    else
        echo -ne "${BOLD}Copy these files to the new worktree? [Y/n]: ${RESET}"
        read -r CONFIRM_COPY || true
        if [[ -z "$CONFIRM_COPY" || "$CONFIRM_COPY" =~ ^[Yy]$ ]]; then
            do_copy="y"
        fi
    fi

    if [ "$do_copy" = "y" ]; then
        local copied_count=0
        for cf in "${found_configs[@]}"; do
            mkdir -p "$(dirname "$target_wt/$cf")"
            if cp -p "$MAIN_REPO_ROOT/$cf" "$target_wt/$cf" 2>/dev/null; then
                copied_count=$((copied_count + 1))
            fi
        done
        echo -e "${GREEN}✓ Copied ${copied_count} config file(s) to worktree.${RESET}\n"
    else
        echo -e "${DIM}Skipped copying. If needed, copy manually with:${RESET}"
        for cf in "${found_configs[@]}"; do
            echo -e "  cp \"${MAIN_REPO_ROOT}/${cf}\" \"${target_wt}/${cf}\""
        done
        echo ""
    fi
}

# Levenshtein distance calculation for typo detection
levenshtein() {
    local s1="$1" s2="$2"
    local len1=${#s1} len2=${#s2}
    local diff=$(( len1 > len2 ? len1 - len2 : len2 - len1 ))
    if [ "$diff" -gt 2 ]; then
        echo 99
        return
    fi
    local prev=()
    local curr=()
    for ((j=0; j<=len2; j++)); do
        prev[j]=$j
    done
    for ((i=1; i<=len1; i++)); do
        curr[0]=$i
        local c1="${s1:i-1:1}"
        for ((j=1; j<=len2; j++)); do
            local c2="${s2:j-1:1}"
            local cost=1
            [ "$c1" = "$c2" ] && cost=0
            local del=$(( prev[j] + 1 ))
            local ins=$(( curr[j-1] + 1 ))
            local sub=$(( prev[j-1] + cost ))
            local min=$del
            [ "$ins" -lt "$min" ] && min=$ins
            [ "$sub" -lt "$min" ] && min=$sub
            curr[j]=$min
        done
        for ((j=0; j<=len2; j++)); do
            prev[j]=${curr[j]}
        done
    done
    echo "${prev[len2]}"
}

suggest_command_typo() {
    local input="$1"
    local clean="${input#--}"
    clean="${clean#-}"
    clean="$(echo "$clean" | tr '[:upper:]' '[:lower:]')"

    # Common mistypes table
    case "$clean" in
        intor|itnro|inrto|intr|introo|introd|into|inro) echo "intro"; return ;;
        gudie|gide|guied|gude|giude|guid|giud|guie) echo "guide"; return ;;
        explian|explan|expln|exlpain|xplain) echo "explain"; return ;;
        lsit|listt|lis|lists|lit|lst|sl|lits) echo "list"; return ;;
        purne|prun|pruen|pune|prunne|pruner|pru) echo "prune"; return ;;
        remov|remvoe|rmv|del|delet|dlete|delt|remoev) echo "remove"; return ;;
        hepl|hlp|hlep|halp|hellp|hep|hel) echo "help"; return ;;
        pth|paht|ptah) echo "path"; return ;;
    esac

    # Fuzzy match with length-sensitive threshold
    local commands=("intro" "guide" "explain" "help" "list" "prune" "remove" "delete" "path")
    local best_match=""
    local min_dist=99
    local len=${#clean}
    local max_allowed=2
    if [ "$len" -le 4 ]; then
        max_allowed=1
    fi

    for cmd in "${commands[@]}"; do
        local dist=$(levenshtein "$clean" "$cmd")
        if [ "$dist" -le "$max_allowed" ] && [ "$dist" -lt "$min_dist" ]; then
            min_dist=$dist
            best_match="$cmd"
        fi
    done
    echo "$best_match"
}

# Subcommands
case "${1:-}" in
    -h|--help|help)
        show_help
        exit 0
        ;;
    guide|intro|explain)
        show_intro_guide
        exit 0
        ;;
    list|ls)
        list_worktrees
        exit 0
        ;;
    prune)
        echo -e "${CYAN}Pruning stale worktrees...${RESET}"
        git worktree prune -v
        exit 0
        ;;
    rm|remove|delete)
        shift
        TARGET_NAME=""
        FORCE_REMOVE="no"
        for arg in "$@"; do
            case "$arg" in
                -f|--force) FORCE_REMOVE="yes" ;;
                *) if [ -z "$TARGET_NAME" ]; then TARGET_NAME="$arg"; fi ;;
            esac
        done
        if [ -z "$TARGET_NAME" ]; then
            echo -e "${RED}Error:${RESET} Please specify the worktree name to remove." >&2
            echo -e "Usage: ${BOLD}omp-wt rm <name> [--force]${RESET}" >&2
            exit 1
        fi
        TARGET_PATH="$(get_worktree_path "$TARGET_NAME")"

        # Search for registered worktree matching path, relative name, or branch
        FOUND_PATH=""
        FOUND_BRANCH=""
        CURRENT_WT=""
        CURRENT_BR=""

        while IFS= read -r line || [ -n "$line" ]; do
            if [[ "$line" =~ ^worktree\ (.*) ]]; then
                CURRENT_WT="${BASH_REMATCH[1]}"
                CURRENT_BR=""
            elif [[ "$line" =~ ^branch\ refs/heads/(.*) ]]; then
                CURRENT_BR="${BASH_REMATCH[1]}"
                if [ "$CURRENT_WT" = "$TARGET_PATH" ] || \
                   [ "$CURRENT_WT" = "$MAIN_REPO_ROOT/.worktrees/$TARGET_NAME" ] || \
                   [ "$(basename "$CURRENT_WT")" = "$TARGET_NAME" ] || \
                   [ "$CURRENT_BR" = "$TARGET_NAME" ]; then
                    FOUND_PATH="$CURRENT_WT"
                    FOUND_BRANCH="$CURRENT_BR"
                    break
                fi
            elif [[ "$line" == "detached" ]]; then
                if [ "$CURRENT_WT" = "$TARGET_PATH" ] || \
                   [ "$CURRENT_WT" = "$MAIN_REPO_ROOT/.worktrees/$TARGET_NAME" ] || \
                   [ "$(basename "$CURRENT_WT")" = "$TARGET_NAME" ]; then
                    FOUND_PATH="$CURRENT_WT"
                    FOUND_BRANCH=""
                    break
                fi
            fi
        done < <(git worktree list --porcelain)

        if [ -n "$FOUND_PATH" ]; then
            TARGET_PATH="$FOUND_PATH"
        fi

        if [ ! -d "$TARGET_PATH" ] && [ -z "$FOUND_PATH" ]; then
            echo -e "${RED}Error:${RESET} Worktree '${TARGET_NAME}' not found at ${TARGET_PATH}." >&2
            exit 1
        fi

        if [ "$TARGET_PATH" = "$MAIN_REPO_ROOT" ]; then
            echo -e "${RED}Error:${RESET} Cannot remove the main repository root." >&2
            exit 1
        fi

        echo -e "${YELLOW}Removing worktree:${RESET} ${TARGET_PATH}"
        remove_err=""
        if remove_err="$(git worktree remove "$TARGET_PATH" 2>&1)"; then
            echo -e "${GREEN}✓ Worktree directory removed.${RESET}"
        else
            echo -e "${YELLOW}Standard remove failed:${RESET} ${remove_err}"
            if [ "$FORCE_REMOVE" = "yes" ]; then
                CONFIRM="y"
            else
                echo -ne "${BOLD}Force remove? [y/N]${RESET} "
                read -r CONFIRM || true
            fi
            if [[ "$CONFIRM" =~ ^[Yy]$ ]]; then
                if ! git worktree remove --force "$TARGET_PATH" 2>/dev/null; then
                    if git worktree remove --force --force "$TARGET_PATH" 2>/dev/null; then
                        echo -e "${GREEN}✓ Worktree force-removed (unlocked).${RESET}"
                    else
                        echo -e "${RED}Error:${RESET} Failed to force-remove worktree. Try 'git worktree unlock \"$TARGET_PATH\"'." >&2
                        exit 1
                    fi
                else
                    echo -e "${GREEN}✓ Worktree force-removed.${RESET}"
                fi
            else
                echo -e "${DIM}Aborted.${RESET}"
                exit 1
            fi
        fi

        branch_to_delete="${FOUND_BRANCH:-$TARGET_NAME}"
        if [ -n "$branch_to_delete" ] && git show-ref --verify --quiet "refs/heads/${branch_to_delete}"; then
            if [ "$FORCE_REMOVE" = "yes" ]; then
                DEL_BRANCH="y"
            else
                echo -ne "${YELLOW}Delete branch '${branch_to_delete}' too? [y/N]${RESET} "
                read -r DEL_BRANCH || true
            fi
            if [[ "$DEL_BRANCH" =~ ^[Yy]$ ]]; then
                if git branch -D "$branch_to_delete" 2>/dev/null; then
                    echo -e "${GREEN}✓ Branch '${branch_to_delete}' deleted.${RESET}"
                else
                    echo -e "${RED}Warning:${RESET} Could not delete branch '${branch_to_delete}'."
                fi
            fi
        fi
        exit 0
        ;;
    path)
        if [ -z "${2:-}" ]; then
            echo -e "${RED}Error:${RESET} Specify worktree name." >&2
            exit 1
        fi
        get_worktree_path "$2"
        exit 0
        ;;
esac

# Check if $1 is a mistyped command
if [ -n "${1:-}" ]; then
    TYPO_SUGGESTION="$(suggest_command_typo "$1")"
    if [ -n "$TYPO_SUGGESTION" ]; then
        echo -e "${RED}Error:${RESET} Unknown command '${1}'. Did you mean '${CYAN}omp-wt ${TYPO_SUGGESTION}${RESET}'?" >&2
        echo -e "${DIM}Run 'omp-wt --help' for usage, or 'omp-wt guide' for an introduction.${RESET}" >&2
        exit 1
    fi
fi

# Collect arguments
WT_NAME=""
BASE_REF=""
AUTO_COPY_ENV="prompt"
AUTO_CONFIRM="no"
EXTRA_OMP_ARGS=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --)
            shift
            EXTRA_OMP_ARGS=("$@")
            break
            ;;
        --sibling)
            OMP_WT_MODE="sibling"
            shift
            ;;
        --nested)
            OMP_WT_MODE="nested"
            shift
            ;;
        --copy-env)
            AUTO_COPY_ENV="yes"
            shift
            ;;
        --no-copy-env)
            AUTO_COPY_ENV="no"
            shift
            ;;
        -y|--yes)
            AUTO_CONFIRM="yes"
            shift
            ;;
        new|create|add)
            # Optional explicit verb (e.g. omp-wt new my-feat)
            shift
            ;;
        -*|--*)
            FLAG_SUGGESTION="$(suggest_command_typo "$1")"
            if [ -n "$FLAG_SUGGESTION" ]; then
                echo -e "${RED}Error:${RESET} Unrecognized option '${1}'. Did you mean '${CYAN}omp-wt ${FLAG_SUGGESTION}${RESET}'?" >&2
            else
                echo -e "${RED}Error:${RESET} Unrecognized option '${1}'." >&2
            fi
            echo -e "${DIM}Run 'omp-wt --help' to see valid options.${RESET}" >&2
            exit 1
            ;;
        *)
            if [ -z "$WT_NAME" ]; then
                WT_NAME="$1"
            elif [ -z "$BASE_REF" ]; then
                BASE_REF="$1"
            else
                EXTRA_OMP_ARGS+=("$1")
            fi
            shift
            ;;
    esac
done

# Interactive mode if name not provided
if [ -z "$WT_NAME" ]; then
    CURRENT_BRANCH="$(git branch --show-current 2>/dev/null || echo "HEAD")"
    
    echo -e "${BOLD}${CYAN}=== OMP Git Worktree Launcher ===${RESET}"
    echo -e "${DIM}Repository:${RESET}     ${GREEN}${MAIN_REPO_ROOT}${RESET} (${CYAN}${REPO_NAME}${RESET})"
    echo -e "${DIM}Current branch:${RESET} ${YELLOW}${CURRENT_BRANCH}${RESET}"
    echo -e "${DIM}(Type 'omp-wt guide' anytime for an introduction to worktrees)${RESET}\n"
    
    ACTIVE_COUNT="$(git worktree list | wc -l | tr -d '[:space:]')"
    if [ "$ACTIVE_COUNT" -gt 1 ]; then
        echo -e "${BOLD}Active worktrees:${RESET}"
        list_worktrees
    fi

    while [ -z "$WT_NAME" ]; do
        echo -ne "${BOLD}Enter worktree/branch name (e.g. fix-auth, test-speed): ${RESET}"
        read -r WT_NAME || true
        WT_NAME="$(echo "$WT_NAME" | tr -d '[:space:]')"

        INTERACTIVE_TYPO="$(suggest_command_typo "$WT_NAME")"
        if [ "$WT_NAME" = "guide" ] || [ "$WT_NAME" = "intro" ] || [ "$WT_NAME" = "explain" ] || [ "$INTERACTIVE_TYPO" = "intro" ] || [ "$INTERACTIVE_TYPO" = "guide" ]; then
            echo -e "\n${YELLOW}Note:${RESET} '${WT_NAME}' detected. Showing guide...\n"
            show_intro_guide
            WT_NAME=""
        elif [ "$WT_NAME" = "help" ] || [ "$INTERACTIVE_TYPO" = "help" ]; then
            show_help
            WT_NAME=""
        elif [ "$WT_NAME" = "list" ] || [ "$WT_NAME" = "ls" ] || [ "$INTERACTIVE_TYPO" = "list" ]; then
            list_worktrees
            WT_NAME=""
        fi
    done
fi

# Clean / sanitize worktree name
WT_NAME="$(echo "$WT_NAME" | sed 's|^/||; s|/$||')"
if ! git check-ref-format --branch "$WT_NAME" >/dev/null 2>&1; then
    echo -e "${RED}Error:${RESET} Invalid branch/worktree name '${WT_NAME}'." >&2
    exit 1
fi
WT_PATH="$(get_worktree_path "$WT_NAME")"

# Ensure .worktrees/ is excluded only if nested
if [ "${OMP_WT_MODE:-nested}" != "sibling" ]; then
    ensure_exclude
fi

# Check if worktree is registered in Git
IS_REGISTERED=0
if git worktree list --porcelain | grep -qxF "worktree ${WT_PATH}"; then
    IS_REGISTERED=1
fi

if [ "$IS_REGISTERED" -eq 1 ]; then
    if [ -d "$WT_PATH" ]; then
        echo -e "${CYAN}→ Opening existing worktree:${RESET} ${WT_PATH}"
    else
        echo -e "${YELLOW}Warning:${RESET} Worktree is registered in Git but missing from disk at ${WT_PATH}."
        echo -e "Run '${CYAN}omp-wt prune${RESET}' or '${CYAN}omp-wt rm ${WT_NAME}${RESET}' to clean up stale metadata."
        exit 1
    fi
elif [ -d "$WT_PATH" ]; then
    if git -C "$WT_PATH" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        WT_COMMON="$(git -C "$WT_PATH" rev-parse --git-common-dir 2>/dev/null || true)"
        if [[ "$WT_COMMON" != /* ]]; then
            WT_COMMON="$(cd "$WT_PATH/$WT_COMMON" 2>/dev/null && pwd || echo "")"
        fi
        if [ "$WT_COMMON" = "$COMMON_GIT_DIR" ]; then
            echo -e "${CYAN}→ Opening existing worktree:${RESET} ${WT_PATH}"
            IS_REGISTERED=1
        fi
    fi
    if [ "$IS_REGISTERED" -eq 0 ]; then
        echo -e "${RED}Error:${RESET} Directory '${WT_PATH}' already exists but is not a registered worktree of this repository." >&2
        echo -e "Please remove or rename the existing directory first." >&2
        exit 1
    fi
else
    echo -e "${CYAN}→ Creating worktree:${RESET} ${BOLD}${WT_NAME}${RESET}"
    echo -e "${DIM}  Location:${RESET} ${WT_PATH}"
    
    mkdir -p "$(dirname "$WT_PATH")"

    if git show-ref --verify --quiet "refs/heads/${WT_NAME}"; then
        echo -e "${DIM}  Branch '${WT_NAME}' already exists, checking it out...${RESET}"
        if ! git worktree add "$WT_PATH" "$WT_NAME"; then
            echo -e "${RED}Error:${RESET} Failed to checkout existing branch '${WT_NAME}' in worktree." >&2
            exit 1
        fi
    else
        DEFAULT_BRANCH="$(get_default_branch)"
        CURRENT_BRANCH="$(git branch --show-current 2>/dev/null || true)"
        if [ -z "$CURRENT_BRANCH" ]; then
            CURRENT_BRANCH="HEAD"
        fi

        # If BASE_REF wasn't passed as a CLI arg, determine the base branch
        if [ -z "$BASE_REF" ]; then
            if [ "$AUTO_CONFIRM" != "yes" ] && [ -n "$CURRENT_BRANCH" ] && [ "$CURRENT_BRANCH" != "$DEFAULT_BRANCH" ]; then
                echo -e "${BOLD}Base branch for '${CYAN}${WT_NAME}${RESET}${BOLD}':${RESET}"
                echo -e "  [1] ${GREEN}${DEFAULT_BRANCH}${RESET} (clean repository default) ${DIM}[Default]${RESET}"
                echo -e "  [2] ${YELLOW}${CURRENT_BRANCH}${RESET} (your current branch)"
                echo -ne "${BOLD}Select base [1/2, or 'n' to cancel]: ${RESET}"
                read -r BASE_CHOICE || true
                case "$BASE_CHOICE" in
                    2)
                        BASE_REF="$CURRENT_BRANCH"
                        ;;
                    ""|1)
                        BASE_REF="$DEFAULT_BRANCH"
                        ;;
                    [Nn]|[Qq]|abort|cancel)
                        echo -e "${DIM}Aborted.${RESET}"
                        exit 0
                        ;;
                    *)
                        BASE_REF="$BASE_CHOICE"
                        ;;
                esac
                AUTO_CONFIRM="yes"
            else
                BASE_REF="$DEFAULT_BRANCH"
            fi
        fi

        # Confirmation if on default branch and not already confirmed
        if [ "$AUTO_CONFIRM" != "yes" ]; then
            echo -ne "${BOLD}Create new worktree and branch '${CYAN}${WT_NAME}${RESET}${BOLD}' from ${YELLOW}${BASE_REF}${RESET}${BOLD}? [Y/n]: ${RESET}"
            read -r CONFIRM_CREATE || true
            if [[ -n "$CONFIRM_CREATE" && ! "$CONFIRM_CREATE" =~ ^[Yy]$ ]]; then
                echo -e "${DIM}Aborted.${RESET}"
                exit 0
            fi
        fi
        echo -e "${DIM}  Creating new branch '${WT_NAME}' from ${BASE_REF}...${RESET}"
        if ! git worktree add -b "$WT_NAME" "$WT_PATH" "$BASE_REF"; then
            echo -e "${RED}Error:${RESET} Failed to create worktree." >&2
            exit 1
        fi
    fi
    echo -e "${GREEN}✓ Worktree ready!${RESET}\n"

    # Handle local configs & secrets
    handle_untracked_configs "$WT_PATH" "$AUTO_COPY_ENV"
fi

# Check if launch is bypassed via environment variable
if [ "${OMP_WT_NO_LAUNCH:-}" = "1" ]; then
    echo -e "${GREEN}Worktree ready at:${RESET} ${WT_PATH} ${DIM}(launch skipped by OMP_WT_NO_LAUNCH)${RESET}"
    exit 0
fi

# Launch OMP in the worktree directory
if [ -z "$OMP_EXEC" ] || [ ! -x "$OMP_EXEC" ]; then
    echo -e "${YELLOW}Warning:${RESET} 'omp' command not found or not executable in PATH or ~/.local/bin/omp."
    echo -e "Entering directory: ${WT_PATH}"
    cd "$WT_PATH"
    exec "${SHELL:-/bin/bash}"
else
    echo -e "${GREEN}Launching OMP in:${RESET} ${WT_PATH}\n"
    cd "$WT_PATH"
    exec "$OMP_EXEC" "${EXTRA_OMP_ARGS[@]}"
fi
