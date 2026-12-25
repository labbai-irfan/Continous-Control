#!/usr/bin/env bash
# ==============================================================================
# C2 — repository group
# File: lib/repository/init.sh
#
# USER COMMAND
#   c2 repository init  (see --help for flags)
#
# PLAIN ENGLISH
#   Open, inspect, and configure the local Git repository. Command: init.
#
# GROUP CONTEXT
#   Open, inspect, and configure the local Git repository.
#
# ROUTER CONTRACT
#   Function: c2_repository_init "$@"
#   Help:     c2_repository_init_help
#   Loaded by: c2_load_module repository init
#
# DEPENDENCIES
#   Git; lib/core/*; support libraries per lib/LIBRARY.md when needed.
#
# DANGER
#   See BLUEPRINT.md section 5 (danger level).
#
# FULL FLOW (implement in c2_repository_init)
#   1. Parse flags and positional args (-- ends option parsing; paths after).
#   2. c2_require_repo (+ c2_require_branch / c2_require_no_operation as needed).
#   3. If nothing to do -> c2_info and return 0.
#   4. CLI args present -> run without menus; else interactive guide if TTY.
#   5. Use c2_git / c2_git_try for mutations; c2_git_read for output.
#   6. Destructive steps -> c2_confirm / c2_confirm_destructive / c2_confirm_force.
#   7. Print plain-language summary and suggested next command.
#   Details: BLUEPRINT.md section 5 — repository / init.
#
# INTERACTIVE UX (recommended for non-coders)
#   - Default: c2 sync / c2 workflow sync for "stay up to date".
#   - Advanced: fetch, pull, push separately (this module).
#   - Use c2_menu; multi-pick: lib/core/picker.sh; domain lists: see lib/LIBRARY.md (e.g. changes/files.sh).
#
# EDGE CASES
#   - Non-TTY without args: E_USAGE with hints (--yes, paths, --all).
#   - --dry-run: c2_git prints [dry-run], no changes.
#   - Merge/rebase in progress: c2_require_no_operation.
#   - No upstream: suggest c2 push --set-upstream or c2 workflow save.
#
# IMPLEMENTATION STATUS
#   Implemented: see c2_repository_init below (c2 git-init).
#
# RELATED COMMANDS
#   c2 --help repository   |   c2 workflow sync   |   c2 status
#
# MANUAL TESTS
#   Playground repo; c2 --dry-run repository
#   See tests/repository/ when available.
# ==============================================================================
#
# Implementation notes:
#   - Library guard below — never execute this file directly.
#   - Use only lib/core helpers (MODULE-GUIDE.md).
#
# ------------------------------------------------------------------------------
# c2_repository_init
#   See FULL FLOW in the header above.
# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
# c2_repository_init_help
#   Router calls this for -h / --help.
# ------------------------------------------------------------------------------
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# ==============================================================================
# HELP  (shown by: c2 ... --help)
# ==============================================================================

c2_repository_init_help() {
    cat <<'HELP'
Usage:
  c2 repository init [dir] [--branch NAME] [--gitignore TEMPLATE]

Create a new Git repository, optionally with a .gitignore template.

To adopt an existing repo into C2 (detect, .c2/config), use: c2 init

Options:
  -b, --branch NAME     Name of the first branch (default: DEFAULT_BASE_BRANCH)
  --gitignore TEMPLATE  Add a .gitignore: nodejs, python, react, flutter, java, generic
  -h, --help            Show this help

Examples:
  c2 repository init                 # new repository in the current folder
  c2 repository init my-app --gitignore nodejs
  c2 repository init --branch develop

Warnings:
  Refuses if the folder is already a repository.
  Asks before overwriting an existing .gitignore.
HELP
}

_c2_repository_init_gitignore_template_path() {
    local name="${1:-}"
    local file="$C2_TEMPLATES_DIR/gitignore/${name}.gitignore"
    [[ -f "$file" ]] || return 1
    printf '%s' "$file"
}

c2_repository_init() {
    local dir="." branch="" tpl="" gi_dest="" tpl_path=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                c2_repository_init_help
                return 0
                ;;
            -b | --branch | --initial-branch)
                branch="${2:-}"
                c2_require_option_value --branch "$branch" "c2 repository init --help"
                shift 2
                ;;
            --gitignore)
                tpl="${2:-}"
                c2_require_option_value --gitignore "$tpl" "c2 repository init --help"
                shift 2
                ;;
            --)
                shift
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 repository init --help"
                ;;
            *)
                dir="$1"
                shift
                ;;
        esac
    done

    c2_require_dependencies
    dir="$(cd -- "$dir" 2>/dev/null && pwd -P || printf '%s' "$dir")"

    if [[ -d "$dir/.git" ]]; then
        c2_die "$E_VALIDATION" "Already a Git repository: $dir"
    fi

    if [[ -n "$branch" ]]; then
        c2_validate_branch_name "$branch"
    else
        branch="${DEFAULT_BASE_BRANCH:-main}"
    fi

    if [[ -n "$tpl" ]]; then
        case "$tpl" in
            nodejs | python | react | flutter | java | generic) ;;
            *)
                c2_die "$E_USAGE" "Unknown gitignore template: $tpl" \
                    "Use: nodejs, python, react, flutter, java, generic"
                ;;
        esac
    fi

    # `git init -b <branch>` (set the initial branch) needs Git 2.28+. On older
    # Git, create the repo then name the still-unborn branch. c2_git centralizes
    # dry-run printing and E_GIT handling; the rename is tolerant because it is a
    # no-op when the default branch already matches.
    if c2_git_version_ge 2 28; then
        c2_git init -b "$branch" "$dir"
    else
        c2_git init "$dir"
        c2_git_try -C "$dir" checkout -b "$branch" >/dev/null 2>&1 || true
    fi

    if [[ -n "$tpl" ]]; then
        tpl_path="$(_c2_repository_init_gitignore_template_path "$tpl")" \
            || c2_die "$E_GENERAL" "Template missing: $tpl"
        gi_dest="$dir/.gitignore"
        if [[ -f "$gi_dest" ]]; then
            c2_confirm "Overwrite existing .gitignore?" || return 0
        fi
        if c2_is_dry_run; then
            c2_info "[dry-run] copy $tpl_path -> $gi_dest"
        else
            cp -- "$tpl_path" "$gi_dest" || c2_die "$E_GENERAL" "Could not write $gi_dest" \
                "The repository was created, but without the .gitignore template."
            c2_success "Added .gitignore ($tpl template)"
        fi
    fi

    if c2_is_dry_run; then
        c2_info "Dry run: no repository was created."
        return 0
    fi
    c2_success "Repository initialized at $dir (branch: $branch)"
    return 0
}
