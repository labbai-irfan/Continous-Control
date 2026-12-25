#!/usr/bin/env bash
# ==============================================================================
# C2 — Staging group
# File: lib/staging/diff.sh
#
# USER COMMAND
#   c2 diff [--staged] [--stat] [REF] [-- paths]
#
# PLAIN ENGLISH
#   "Show what changed" — read-only, never modifies files.
#
# ROUTER CONTRACT
#   Function: c2_staging_diff "$@"
#   Help:     c2_staging_diff_help
#   Group:    staging   Action: diff
#
# DEPENDENCIES
#   Git; lib/core/*; lib/changes/files.sh
#
# DANGER
#   None (read-only via c2_git_read_safe).
#
# FULL FLOW
#   1. Parse --staged, --stat, optional REF, paths after "--"
#   2. c2_require_repo
#   3. If no flags, no REF, no paths, and TTY -> interactive guide:
#        - Show unprepared changes (git diff)
#        - Show prepared changes (git diff --cached)
#        - Summary only (--stat) for each
#        - Pick one file by number from changed list
#   4. Build git diff argument array (never one string)
#   5. git diff --quiet; if no output -> c2_info
#   6. c2_git_read_safe page diff ... (filtered, then Git's pager)
#
# GIT COMMANDS
#   git diff [--cached] [--stat] [REF] [-- paths]
#
# EDGE CASES
#   Invalid REF -> E_VALIDATION
#   Pager: the one Git would use (pager.diff, GIT_PAGER, core.pager, PAGER)
#
# PRIVATE HELPERS
#   _c2_staging_diff_interactive_guide
#   _c2_staging_diff_run
#   _c2_staging_diff_quiet
#
# RELATED
#   c2 stage, c2 unstage, c2 status, c2 commit
#
# MANUAL TESTS
#   c2 diff; c2 diff --staged; c2 diff --stat main
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module changes files

# ============================================================
# HELP
# ============================================================

c2_staging_diff_help() {
    cat <<'HELP'
Usage:
  c2 diff [--staged] [--stat] [REF [REF2]] [-- paths]

Show what changed (read-only).

With no options and no paths, an interactive guide lets you choose
what to view.

Options:
  --staged, --cached  Show changes prepared for the next save
  --stat              Short summary per file instead of full line-by-line diff
  --name-only         Only the names of the changed files
  --name-status       The names, with A (added), M (modified) or D (deleted)
  --word-diff         Mark changed words instead of whole lines
  -w                  Ignore changes in spaces
  -h, --help          Show this help

Examples:
  c2 diff                         # interactive guide
  c2 diff --staged                # prepared changes only
  c2 diff --stat                  # summary of unprepared changes
  c2 diff --stat main             # compare current branch to main
  c2 diff v1.0.0 v1.1.0           # compare two versions (or v1.0.0..v1.1.0)
  c2 diff -- src/                 # only under src/

Warnings:
  None (read-only).
HELP
}

# ============================================================
# DIFF (main entry)
# ============================================================

c2_staging_diff() {
    local staged=false stat=false ref=""
    local -a paths=() args=() view=()
    local saw_ref=false

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --staged | --cached)
                staged=true
                shift
                ;;
            --stat)
                stat=true
                shift
                ;;
            --name-only | --name-status | --word-diff | -w)
                view+=("$1")
                shift
                ;;
            -h | --help)
                c2_staging_diff_help
                return 0
                ;;
            --)
                shift
                paths+=("$@")
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 diff --help"
                ;;
            *)
                if [[ "$saw_ref" == "false" && ${#paths[@]} -eq 0 ]]; then
                    ref="$1"
                    saw_ref=true
                else
                    paths+=("$1")
                fi
                shift
                ;;
        esac
    done

    c2_require_repo

    if [[ "$staged" == "false" && "$stat" == "false" && -z "$ref" ]] &&
        ((${#paths[@]} + ${#view[@]} == 0)) && c2_is_interactive; then
        _c2_staging_diff_interactive_guide
        return 0
    fi

    if [[ "$staged" == "true" ]]; then args+=(--cached); fi
    if [[ "$stat" == "true" ]]; then args+=(--stat); fi
    args+=("${view[@]+"${view[@]}"}")
    if [[ -n "$ref" ]]; then
        if [[ "$ref" == *..* ]]; then
            git rev-parse --quiet "$ref" -- >/dev/null 2>&1 || c2_die "$E_VALIDATION" "Unknown range: $ref"
        elif ! git rev-parse --verify --quiet "${ref}^{commit}" >/dev/null; then
            c2_die "$E_VALIDATION" "Unknown branch, tag or commit: $ref"
        fi
        args+=("$ref")
        # A second version, unless a file has that name.
        if ((${#paths[@]} > 0)) && [[ "$ref" != *..* && ! -e "${paths[0]}" ]] &&
            git rev-parse --verify --quiet "${paths[0]}^{commit}" >/dev/null; then
            args+=("${paths[0]}")
            paths=("${paths[@]:1}")
        fi
    fi
    if ((${#paths[@]} > 0)); then
        args+=(-- "${paths[@]}")
    fi

    _c2_staging_diff_run "${args[@]}"
}

# ------------------------------------------------------------------------------
# _c2_staging_diff_interactive_guide
# ------------------------------------------------------------------------------
_c2_staging_diff_interactive_guide() {
    local choice="" file=""

    while true; do
        c2_menu choice "What changes do you want to see?" \
            "Not yet prepared for save (unstaged)" \
            "Prepared for the next save (staged)" \
            "Short summary — unstaged" \
            "Short summary — staged" \
            "One file from the changed list"

        case "$choice" in
            1)
                _c2_staging_diff_run
                return 0
                ;;
            2)
                _c2_staging_diff_run --cached
                return 0
                ;;
            3)
                _c2_staging_diff_run --stat
                return 0
                ;;
            4)
                _c2_staging_diff_run --cached --stat
                return 0
                ;;
            5)
                _c2_changes_refresh_worktree
                if ((${#_C2_CHANGES_FILES[@]} == 0)); then
                    c2_info "No changed files to show."
                    continue
                fi
                if ! _c2_changes_pick_one_file "Pick a file to diff"; then
                    c2_info "No file selected. Back to the menu."
                    continue
                fi
                file="${_C2_CHANGES_PICKED[0]}"
                _c2_staging_diff_run -- "$file"
                return 0
                ;;
            *)
                c2_cancelled
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# _c2_staging_diff_quiet
#   Returns 0 if git diff would print nothing.
# ------------------------------------------------------------------------------
_c2_staging_diff_quiet() {
    # Options first: after "-- paths" it would be taken as one more path.
    git diff --quiet "$@" 2>/dev/null
}

# ------------------------------------------------------------------------------
# _c2_staging_diff_run
# ------------------------------------------------------------------------------
_c2_staging_diff_run() {
    local label="changes"

    if [[ "${1:-}" == "--cached" ]]; then
        label="prepared changes"
    fi
    if _c2_staging_diff_quiet "$@"; then
        c2_info "No $label to show."
        return 0
    fi
    c2_section "Diff"
    # File contents may hold control characters, so not straight to the terminal.
    c2_git_read_safe page diff "$@"
}
