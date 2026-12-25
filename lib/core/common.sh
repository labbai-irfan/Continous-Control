#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/common.sh
#
# PURPOSE
#   Shared library used by every command module. Not dispatched from c2.sh directly.
#
# GROUP CONTEXT
#   Shared foundation (not a routed command group).
#
# WHEN EDITING CORE
#   - No business logic for a single command — only reusable primitives.
#   - Mutations: c2_run / c2_git. Reads: c2_run_read / c2_git_read.
#   - See BLUEPRINT.md section 3 (Core API contract).
#
# IMPLEMENTATION STATUS
#   Maintained core file — see inline HOW TO USE comments below.
# ==============================================================================
#
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# Bash version check. Written in Bash 3 compatible syntax on purpose, so an
# old Bash (macOS ships 3.2) gets this message instead of a syntax error.
if [ -z "${BASH_VERSINFO:-}" ] || [ "${BASH_VERSINFO[0]}" -lt 4 ] ||
    { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -lt 2 ]; }; then
    echo "ERROR: C2 requires Bash 4.2 or newer (found ${BASH_VERSION:-unknown})." >&2
    echo "  macOS: brew install bash   (then make sure the new bash is first in PATH)" >&2
    return 3
fi

if [[ -n "${_C2_COMMON_LOADED:-}" ]]; then return 0; fi
_C2_COMMON_LOADED=1

# ==============================================================================
# VERSION AND IDENTITY (single source of truth)
# ==============================================================================
readonly C2_VERSION="0.1.0"
readonly C2_PROG="c2"

# ==============================================================================
# PROJECT PATHS
# ==============================================================================
# C2_ROOT is normally set by c2.sh (which resolves symlinks).
# Fallback: this file lives in <root>/lib/core, so the root is two levels up.
if [[ -z "${C2_ROOT:-}" ]]; then
    C2_ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
else
    C2_ROOT="$(cd -P "$C2_ROOT" && pwd)"
fi
C2_LIB_DIR="$C2_ROOT/lib"
C2_CORE_DIR="$C2_LIB_DIR/core"
C2_TEMPLATES_DIR="$C2_ROOT/templates"
C2_CONFIG_DIR="$C2_ROOT/config"

# ==============================================================================
# CONSTANTS
# ==============================================================================

# Commands the tool cannot work without.
readonly -a C2_REQUIRED_COMMANDS=(git awk sed grep sort mktemp)

# Modules already sourced by c2_load_module ("group/action" -> 1).
declare -gA _C2_LOADED_MODULES=()

# Platform name, set by c2_detect_platform.
C2_OS="unknown"

# ==============================================================================
# LOAD CORE LIBRARIES (dependency order)
# ==============================================================================
# colors  -> no dependencies
# logger  -> colors
# errors  -> colors, logger (optional at call time)
# ui, picker, validation, confirmation, command -> all of the above
# git, github -> wrappers built on command (c2_git*, c2_gh*)
# settings -> install-wide settings (c2_load_settings); uses c2_is_true at call time
# shellcheck source=lib/core/colors.sh
source "$C2_CORE_DIR/colors.sh"
# shellcheck source=lib/core/logger.sh
source "$C2_CORE_DIR/logger.sh"
# shellcheck source=lib/core/errors.sh
source "$C2_CORE_DIR/errors.sh"
# shellcheck source=lib/core/ui.sh
source "$C2_CORE_DIR/ui.sh"
# shellcheck source=lib/core/picker.sh
source "$C2_CORE_DIR/picker.sh"
# shellcheck source=lib/core/spinner.sh
source "$C2_CORE_DIR/spinner.sh"
# shellcheck source=lib/core/progress.sh
source "$C2_CORE_DIR/progress.sh"
# shellcheck source=lib/core/validation.sh
source "$C2_CORE_DIR/validation.sh"
# shellcheck source=lib/core/confirmation.sh
source "$C2_CORE_DIR/confirmation.sh"
# shellcheck source=lib/core/command.sh
source "$C2_CORE_DIR/command.sh"
# shellcheck source=lib/core/git.sh
source "$C2_CORE_DIR/git.sh"
# shellcheck source=lib/core/github.sh
source "$C2_CORE_DIR/github.sh"
# shellcheck source=lib/core/settings.sh
source "$C2_CORE_DIR/settings.sh"

# ==============================================================================
# GENERAL HELPERS
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_is_true
#   What:    Tests whether a value means "yes".
#   Why:     Config files and env vars may say true/yes/1/on/y in any case.
#   Args:    $1 - value to test
#   Returns: 0 for true|yes|y|1|on (case-insensitive), 1 otherwise.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_true() {
    case "${1,,}" in
        true | yes | y | 1 | on) return 0 ;;
        *) return 1 ;;
    esac
}

# ------------------------------------------------------------------------------
# c2_has_command
#   What:    Checks whether a command is available on PATH.
#   Why:     Optional tools (gh, git-lfs, du) must be detected, not assumed.
#   Args:    $1 - command name
#   Returns: 0 if found, 1 otherwise. Prints nothing.
#   Runs:    command -v (builtin).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_has_command() {
    if [[ -z "${1:-}" ]]; then return 1; fi
    command -v "$1" >/dev/null 2>&1
}

# ------------------------------------------------------------------------------
# c2_missing_dependencies
#   What:    Lists required commands that are not installed.
#   Why:     Used by doctor and at startup to give a clear install message.
#   Args:    None.
#   Returns: Prints one missing command per line (nothing if all present);
#            always returns 0.
#   Runs:    command -v (builtin).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_missing_dependencies() {
    local cmd
    for cmd in "${C2_REQUIRED_COMMANDS[@]}"; do
        if ! c2_has_command "$cmd"; then
            printf '%s\n' "$cmd"
        fi
    done
}

# ------------------------------------------------------------------------------
# c2_cwd
#   What:    Prints the current working directory.
#   Why:     One helper for error messages ("Current directory: ...").
#   Args:    None.
#   Returns: Prints $PWD; returns 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_cwd() {
    printf '%s\n' "$PWD"
}

# ------------------------------------------------------------------------------
# c2_display_path
#   What:    Prints a path for people: the home folder is shown as "~".
#   Why:     Summaries and panels read better without the full home prefix.
#   Args:    $1 - path
#   Returns: Prints the path; returns 0. Only the folder itself and paths below
#            it are shortened (/home/ann2 is not inside /home/ann).
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_display_path() {
    local p="${1:-}" home="${HOME:-}"
    home="${home%/}"
    if [[ -n "$home" && ("$p" == "$home" || "$p" == "$home"/*) ]]; then
        printf '~%s' "${p#"$home"}"
    else
        printf '%s' "$p"
    fi
}

# ------------------------------------------------------------------------------
# c2_abs_dir
#   What:    Prints the physical (symlink-resolved) absolute path of a directory.
#   Why:     Several modules compare or store project roots; one helper keeps the
#            result identical everywhere.
#   Args:    $1 - directory path
#   Returns: Prints the path and returns 0; returns 1 (prints nothing) if the
#            directory cannot be entered.
#   Runs:    cd, pwd (builtins).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_abs_dir() {
    [[ -n "${1:-}" ]] || return 1
    (cd -- "$1" 2>/dev/null && pwd -P)
}

# ------------------------------------------------------------------------------
# c2_detect_platform
#   What:    Sets C2_OS to gitbash | wsl | linux | macos | cygwin | unknown.
#   Why:     A few behaviours (install hints, path handling) differ per OS.
#   Args:    None.
#   Returns: 0. Result in the global C2_OS.
#   Runs:    uname -s; reads /proc/version on Linux (WSL detection).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_detect_platform() {
    local kernel
    kernel="$(uname -s 2>/dev/null || echo unknown)"

    # Git for Windows always exports MSYSTEM (MINGW64, UCRT64, ...).
    if [[ -n "${MSYSTEM:-}" ]]; then
        C2_OS="gitbash"
        return 0
    fi

    case "$kernel" in
        Linux*)
            if [[ -n "${WSL_DISTRO_NAME:-}" ]] ||
                grep -qi microsoft /proc/version 2>/dev/null; then
                C2_OS="wsl"
            else
                C2_OS="linux"
            fi
            ;;
        Darwin*) C2_OS="macos" ;;
        MINGW* | MSYS*) C2_OS="gitbash" ;;
        CYGWIN*) C2_OS="cygwin" ;;
        *) C2_OS="unknown" ;;
    esac
}

# ------------------------------------------------------------------------------
# c2_bootstrap
#   What:    Initialises the application: platform, config, traps, colors,
#            logger (in that order).
#   Why:     Single start-up call for c2.sh and for tests.
#   Args:    None.
#   Returns: 0.
#   Runs:    uname (via c2_detect_platform).
#   Danger:  Installs ERR/EXIT/INT/TERM traps in the calling shell.
# ------------------------------------------------------------------------------
c2_bootstrap() {
    c2_detect_platform
    c2_load_settings
    c2_errors_init
    c2_colors_init
    c2_logger_init
}

# ==============================================================================
# MODULE LOADING
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_module_function
#   What:    Prints the function name for a module action.
#   Why:     One naming rule everywhere: c2_<group>_<action>, with "-" in the
#            group and the action replaced by "_"
#            (cherry-pick -> c2_recovery_cherry_pick,
#             git-config show -> c2_git_config_show).
#   Args:    $1 - group, $2 - action
#   Returns: Prints the function name; returns 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_module_function() {
    local group="${1:-}" action="${2:-}"
    printf 'c2_%s_%s\n' "${group//-/_}" "${action//-/_}"
}

# ------------------------------------------------------------------------------
# c2_load_module
#   What:    Sources lib/<group>/<action>.sh once.
#   Why:     Modules are loaded lazily, so startup stays fast and a broken
#            module only affects its own command.
#   Args:    $1 - group (e.g. branches), $2 - action (e.g. create)
#   Returns: 0 on success; exits E_GENERAL if the name is invalid or the file
#            does not exist.
#   Runs:    source (builtin).
#   Danger:  Executes the module file (project code only; names are
#            validated so no path outside lib/ can be loaded).
# ------------------------------------------------------------------------------
c2_load_module() {
    local group="${1:-}" action="${2:-}"
    local key="$group/$action"
    local file="$C2_LIB_DIR/$group/$action.sh"

    # Strict names prevent path traversal such as "../../something".
    if [[ ! "$group" =~ ^[a-z][a-z-]*$ || ! "$action" =~ ^[a-z][a-z-]*$ ]]; then
        c2_die "$E_GENERAL" "Internal error: invalid module name '$key'."
    fi
    if [[ -n "${_C2_LOADED_MODULES[$key]:-}" ]]; then
        return 0
    fi
    if [[ ! -f "$file" ]]; then
        c2_die "$E_GENERAL" "Module not found: $key" \
            "  Expected file: $file" \
            "" "The installation may be incomplete. Re-clone or re-download the project."
    fi

    # shellcheck source=/dev/null
    source "$file"
    _C2_LOADED_MODULES[$key]=1
}

# ==============================================================================
# GIT REPOSITORY DETECTION
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_is_git_repo
#   What:    Checks whether the current directory is inside a Git work tree.
#   Why:     Most commands require a repository (see c2_require_repo).
#   Args:    None.
#   Returns: 0 inside a work tree, 1 otherwise (including inside .git/).
#   Runs:    git rev-parse --is-inside-work-tree
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_git_repo() {
    local inside
    inside="$(git rev-parse --is-inside-work-tree 2>/dev/null)" || return 1
    [[ "$inside" == "true" ]]
}

# ------------------------------------------------------------------------------
# c2_repo_root
#   What:    Prints the top-level directory of the current work tree.
#   Args:    None.
#   Returns: Prints the path, or "" outside a repository; returns 0.
#   Runs:    git rev-parse --show-toplevel
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_repo_root() {
    git rev-parse --show-toplevel 2>/dev/null || true
}

# ------------------------------------------------------------------------------
# c2_git_dir
#   What:    Prints the absolute path of the .git directory.
#   Why:     Needed to detect merge/rebase state files. For linked worktrees
#            this is the worktree-specific directory, which is where
#            MERGE_HEAD etc. live.
#   Args:    None.
#   Returns: Prints the path, or "" outside a repository; returns 0.
#   Runs:    git rev-parse --absolute-git-dir
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_git_dir() {
    git rev-parse --absolute-git-dir 2>/dev/null || true
}

# ------------------------------------------------------------------------------
# c2_repo_identity
#   What:    One Git call for the three facts a "where am I" probe needs: the
#            absolute git dir, whether the repository is bare, and whether the
#            current directory is inside a work tree. Fills three namerefs.
#   Why:     c2 status and c2 info both need this and both must tell a genuine
#            "not a repository" apart from a real Git failure. Keeping that one
#            locale-pinned string check here means a single place depends on
#            Git's wording instead of two copies.
#   Args:    $1 - name of the var for the absolute git dir
#            $2 - name of the var for "true"/"false" (bare)
#            $3 - name of the var for "true"/"false" (inside work tree)
#   Returns: 0  success; the three vars are set.
#            2  not a Git repository (vars untouched).
#            1  another Git failure; message left in C2_REPO_IDENTITY_ERR.
#            Callers keep their own policy (status rejects a bare repo; info
#            classifies it) and print their own messages.
#   Runs:    git rev-parse --absolute-git-dir --is-bare-repository
#            --is-inside-work-tree  (plus, only on failure, git rev-parse
#            --git-dir to read the error text).
#   Danger:  None (read-only).
# ------------------------------------------------------------------------------
c2_repo_identity() {
    local -n _ri_gitdir=$1 _ri_bare=$2 _ri_inside=$3
    local out=""
    local -a lines=()
    C2_REPO_IDENTITY_ERR=""

    if ! out="$(git rev-parse --absolute-git-dir --is-bare-repository --is-inside-work-tree 2>/dev/null)"; then
        # Fixed locale so Git's wording can be recognised.
        C2_REPO_IDENTITY_ERR="$(LC_ALL=C git rev-parse --git-dir 2>&1)" || true
        if [[ "$C2_REPO_IDENTITY_ERR" == *"not a git repository"* ]]; then
            return 2
        fi
        if [[ -z "$C2_REPO_IDENTITY_ERR" ]]; then
            C2_REPO_IDENTITY_ERR="git rev-parse failed while locating the repository."
        fi
        return 1
    fi

    mapfile -t lines <<<"$out"
    _ri_gitdir="${lines[0]:-}"
    _ri_bare="${lines[1]:-}"
    _ri_inside="${lines[2]:-}"
    return 0
}

# ------------------------------------------------------------------------------
# c2_has_commits
#   What:    Checks whether HEAD points to a commit.
#   Why:     A freshly initialised repository has no commits; many commands
#            (log, amend, reset, tag) make no sense there.
#   Args:    None.
#   Returns: 0 if HEAD resolves to a commit, 1 otherwise.
#   Runs:    git rev-parse --verify --quiet HEAD
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_has_commits() {
    git rev-parse --verify --quiet HEAD >/dev/null 2>&1
}

# ==============================================================================
# GIT STATE QUERIES
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_current_branch
#   What:    Prints the current branch name.
#   Args:    $1 - optional repository directory (default: the current one)
#   Returns: Prints the name, or "" when HEAD is detached / outside a repo;
#            returns 0. Works before the first commit too.
#   Runs:    git [-C dir] symbolic-ref --quiet --short HEAD
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_current_branch() {
    # Not --short: that prints "heads/x" when a tag is called x as well.
    local ref=""
    if [[ -n "${1:-}" ]]; then
        ref="$(git -C "$1" symbolic-ref --quiet HEAD 2>/dev/null)" || return 0
    else
        ref="$(git symbolic-ref --quiet HEAD 2>/dev/null)" || return 0
    fi
    printf '%s\n' "${ref#refs/heads/}"
}

# ------------------------------------------------------------------------------
# c2_head_short
#   What:    Prints the abbreviated SHA of HEAD.
#   Why:     Used for "detached at <sha>" messages and recovery hints.
#   Args:    None.
#   Returns: Prints the SHA, or "" if there are no commits; returns 0.
#   Runs:    git rev-parse --short HEAD
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_head_short() {
    git rev-parse --short HEAD 2>/dev/null || true
}

# ------------------------------------------------------------------------------
# c2_upstream
#   What:    Prints the upstream of the current branch (e.g. origin/main).
#   Args:    None.
#   Returns: Prints the upstream, or "" if none is configured; returns 0.
#   Runs:    git rev-parse --abbrev-ref --symbolic-full-name @{upstream}
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_upstream() {
    git rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true
}

# ------------------------------------------------------------------------------
# c2_upstream_parts
#   What:    Splits the upstream of the current branch into remote and branch.
#   Why:     "team/a/b" does not say where the remote name ends, and the upstream
#            can be a local branch (remote "."). Git's configuration knows.
#   Args:    None.
#   Returns: 0 and sets C2_UPSTREAM_REMOTE and C2_UPSTREAM_BRANCH; 1 when there is
#            no upstream.
#   Runs:    git rev-parse, git config
#   Danger:  The branch name was chosen by whoever controls the remote: pass it
#            through c2_require_ref_arg before giving it to git push or git pull.
# ------------------------------------------------------------------------------
c2_upstream_parts() {
    local current=""
    C2_UPSTREAM_REMOTE=""
    C2_UPSTREAM_BRANCH=""
    current="$(c2_current_branch)"
    if [[ -z "$current" || -z "$(c2_upstream)" ]]; then return 1; fi
    C2_UPSTREAM_REMOTE="$(git config --get "branch.$current.remote")"
    C2_UPSTREAM_BRANCH="$(git config --get "branch.$current.merge")"
    C2_UPSTREAM_BRANCH="${C2_UPSTREAM_BRANCH#refs/heads/}"
}

# ------------------------------------------------------------------------------
# c2_ahead_behind
#   What:    Prints how many commits HEAD is ahead of / behind a ref.
#   Why:     Drives status headers, sync decisions and push safety checks.
#   Args:    $1 - optional ref (default: @{upstream})
#   Returns: Prints "<ahead> <behind>", or "" if the ref does not exist;
#            returns 0.
#            Usage: read -r ahead behind <<<"$(c2_ahead_behind)"
#   Runs:    git rev-list --left-right --count HEAD...<ref>
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_ahead_behind() {
    local ref="${1:-}" counts
    # '@{upstream}' is kept in a variable: inside ${1:-...} its braces would
    # be parsed as part of the parameter expansion.
    if [[ -z "$ref" ]]; then ref='@{upstream}'; fi
    counts="$(git rev-list --left-right --count "HEAD...${ref}" 2>/dev/null)" || return 0
    # Output is "<left>\t<right>"; left = only in HEAD, right = only in ref.
    printf '%s %s\n' "${counts%%[[:space:]]*}" "${counts##*[[:space:]]}"
}

# ------------------------------------------------------------------------------
# c2_is_dirty
#   What:    Checks for uncommitted changes.
#   Args:    $1 - optional "--no-untracked" to ignore untracked files
#   Returns: 0 if there are changes, 1 if the tree is clean (or no repo).
#   Runs:    git status --porcelain [--untracked-files=no]
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_dirty() {
    local -a args=(status --porcelain)
    local out
    case "${1:-}" in
        "") ;; # no-op, just fall through to default case
        -na | --no-untracked) args+=(--untracked-files=no);;
        -p | --porcelain) ;;
        *) c2_die "$E_USAGE" "Unknown option: $1"
        ;;
        esac
    out="$(git "${args[@]}" 2>/dev/null)" || return 1
    [[ -n "$out" ]]
}

# ------------------------------------------------------------------------------
# c2_branch_exists / c2_remote_branch_exists / c2_tag_exists / c2_remote_exists
#   What:    Existence checks for a local branch, remote-tracking branch,
#            tag or remote.
#   Args:    c2_branch_exists <name>
#            c2_remote_branch_exists <remote> <name>
#            c2_tag_exists <name>
#            c2_remote_exists <remote>
#   Returns: 0 if it exists, 1 otherwise.
#   Runs:    git show-ref --verify --quiet <full ref> | git remote get-url
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_branch_exists() {
    if [[ -z "${1:-}" ]]; then return 1; fi
    git show-ref --verify --quiet "refs/heads/$1" 2>/dev/null
}

c2_remote_branch_exists() {
    if [[ -z "${1:-}" || -z "${2:-}" ]]; then return 1; fi
    git show-ref --verify --quiet "refs/remotes/$1/$2" 2>/dev/null
}

c2_tag_exists() {
    if [[ -z "${1:-}" ]]; then return 1; fi
    git show-ref --verify --quiet "refs/tags/$1" 2>/dev/null
}

c2_remote_exists() {
    if [[ -z "${1:-}" ]]; then return 1; fi
    git remote get-url "$1" >/dev/null 2>&1
}

# ------------------------------------------------------------------------------
# c2_operation_in_progress
#   What:    Detects an unfinished multi-step Git operation.
#   Why:     Starting a new merge/rebase/commit on top of an unfinished one is
#            a common source of confusion; modules refuse or guide instead.
#   Args:    [git-dir] (default: this work tree's Git directory).
#   Returns: Prints the first of: rebase | am | merge | cherry-pick | revert |
#            bisect, or "" if none; returns 0. c2_operations_in_progress prints
#            every active one, one per line.
#   Runs:    git rev-parse --absolute-git-dir; file tests in that directory.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_operation_in_progress() {
    local ops="" first=""
    ops="$(c2_operations_in_progress "$@")"
    first="${ops%%$'\n'*}"
    if [[ -n "$first" ]]; then
        printf '%s\n' "$first"
    fi
    return 0
}

# ------------------------------------------------------------------------------
# c2_operations_in_progress
#   What:    Lists EVERY unfinished multi-step Git operation (an operation such
#            as a bisect can run alongside a merge, so the first match alone is
#            not the whole truth).
#   Args:    $1 - optional absolute Git directory (default: c2_git_dir). Pass
#            the one you already know to save a Git call.
#   Returns: Prints one name per line, in this order: rebase | am | merge |
#            cherry-pick | revert | bisect. Prints nothing when none; returns 0.
#   Runs:    File tests in the Git directory (the per-worktree one for linked
#            worktrees, which is where these state files live).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_operations_in_progress() {
    local gd="${1:-}"
    if [[ -z "$gd" ]]; then gd="$(c2_git_dir)"; fi
    if [[ -z "$gd" ]]; then return 0; fi

    if [[ -d "$gd/rebase-merge" || -d "$gd/rebase-apply" ]]; then
        # rebase-apply/applying exists only for `git am`.
        if [[ -f "$gd/rebase-apply/applying" ]]; then
            echo "am"
        else
            echo "rebase"
        fi
    fi
    if [[ -f "$gd/MERGE_HEAD" ]]; then echo "merge"; fi
    if [[ -f "$gd/CHERRY_PICK_HEAD" ]]; then echo "cherry-pick"; fi
    if [[ -f "$gd/REVERT_HEAD" ]]; then echo "revert"; fi
    if [[ -f "$gd/BISECT_LOG" ]]; then echo "bisect"; fi
    return 0
}

# ------------------------------------------------------------------------------
# c2_conflicted_files
#   What:    Lists files with unresolved merge conflicts.
#   Args:    None.
#   Returns: Prints one path per line ("" if none); returns 0.
#   Runs:    git diff --name-only --diff-filter=U
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_conflicted_files() {
    git diff --name-only --diff-filter=U 2>/dev/null || true
}

# ------------------------------------------------------------------------------
# c2_is_protected_branch
#   What:    Checks whether a branch is listed in PROTECTED_BRANCHES.
#   Why:     Protected branches are never auto-deleted and get extra warnings
#            for force pushes and history rewrites.
#   Args:    $1 - branch name
#   Returns: 0 if protected, 1 otherwise.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_protected_branch() {
    local -a protected=()
    local name
    # read -a splits on whitespace without glob expansion.
    read -r -a protected <<<"${PROTECTED_BRANCHES:-}"
    for name in "${protected[@]+"${protected[@]}"}"; do
        if [[ "$name" == "${1:-}" ]]; then return 0; fi
    done
    return 1
}

# ------------------------------------------------------------------------------
# c2_default_base_branch
#   What:    Determines the base branch for features, comparisons, cleanup
#            and releases.
#   Why:     Repositories differ (main, master, develop); guessing wrong
#            silently would be worse than a clear fallback order.
#   Args:    None.
#   Returns: Prints a branch name; returns 0. Order:
#              1. DEFAULT_BASE_BRANCH if it exists locally or on DEFAULT_REMOTE
#              2. the remote's default branch (refs/remotes/<remote>/HEAD)
#              3. DEFAULT_BASE_BRANCH as configured (even if missing)
#   Runs:    git show-ref; git symbolic-ref refs/remotes/<remote>/HEAD
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_default_base_branch() {
    local configured="${DEFAULT_BASE_BRANCH:-main}"
    local remote="${DEFAULT_REMOTE:-origin}"
    local remote_head

    if c2_branch_exists "$configured" || c2_remote_branch_exists "$remote" "$configured"; then
        printf '%s\n' "$configured"
        return 0
    fi

    remote_head="$(git symbolic-ref --quiet --short "refs/remotes/$remote/HEAD" 2>/dev/null || true)"
    if [[ -n "$remote_head" ]]; then
        printf '%s\n' "${remote_head#"$remote"/}"
        return 0
    fi

    printf '%s\n' "$configured"
}
