#!/usr/bin/env bash
# ==============================================================================
# C2 — Staging group
# File: lib/staging/stage.sh
#
# USER COMMAND
#   c2 stage [paths...] [--all] [--select]
#   Shortcuts / aliases (router): add -> stage
#
# PLAIN ENGLISH
#   "Prepare files for your next save (commit)." Does not delete work.
#
# ROUTER CONTRACT
#   Function: c2_staging_stage "$@"
#   Help:     c2_staging_stage_help
#   Group:    staging   Action: stage
#
# DEPENDENCIES
#   Git; lib/core/*; lib/staging/common.sh (c2_load_module staging common)
#
# DANGER
#   Low — only updates the staging area (index).
#
# FULL FLOW (execution order)
#   1. c2_staging_parse_args: -a/--all, -p/--select/--patch, paths, "--".
#   2. c2_require_repo
#   3. If worktree clean -> c2_info, exit 0
#   4. c2_staging_dispatch (shared with unstage):
#        --select       -> advanced hunks (git add -p)
#        paths given    -> git add for those paths only
#        --all          -> git add -A for whole repo (pathspec :/)
#        no args        -> interactive guide (TTY required):
#                          list changed files, then menu:
#                          everything | pick by number | advanced hunks
#   5. _c2_staging_stage_show_summary: cached stat + "Next: c2 commit"
#
# GIT COMMANDS USED
#   git status --porcelain     (list changes)
#   git add -A -- :/           (stage entire repo)
#   git add -- <paths>         (stage specific paths)
#   git add -p -- [paths]      (--select only)
#   git diff --cached          (summary / before-after for -p)
#
# EDGE CASES
#   - No TTY, no args, no --all -> E_USAGE with hint to pass paths or --all
#   - --dry-run -> c2_git prints, no mutation; summary if already staged
#   - Subfolder cwd -> :/ still stages whole repo
#   - Deleted / new / renamed files -> included in numbered list
#
# PRIVATE HELPERS (callbacks used by c2_staging_dispatch / c2_staging_guide)
#   _c2_staging_stage_interactive_guide
#   _c2_staging_stage_select_hunks
#   _c2_staging_stage_pathspecs
#   _c2_staging_stage_show_summary
#   _c2_staging_stage_count
#
# RELATED COMMANDS
#   c2 unstage   — remove from preparation list
#   c2 diff      — view changes
#   c2 commit    — save prepared changes
#   c2 restore   — discard uncommitted edits (destructive)
#
# MANUAL TESTS
#   touch a b; echo x >> README; c2 stage
#   c2 stage --all; c2 stage --select
#   c2 --dry-run stage
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module staging common

# ============================================================
# HELP
# ============================================================

c2_staging_stage_help() {
    cat <<'HELP'
Usage: c2 stage [paths...] [--all] [--select]

Prepare changes for your next save (commit).
With no paths and no --all, an interactive guide lists your changed
files and asks what to include.

Options:
  -a, -A, --all          Prepare every change without asking
  -u, --update           Only files that Git already knows; no new files
  -N, --intent-to-add    Show new files in c2 diff, without preparing them yet
  -f, --force            Also prepare files that .gitignore leaves out
  -p, --select, --patch  Advanced: choose parts inside a file (line by line)
  -h, --help             Show this help

Examples:
  c2 stage                    # interactive guide (recommended)
  c2 stage src/app.js         # prepare one file
  c2 stage src/ docs/         # prepare folders
  c2 stage --all              # prepare everything without asking
  c2 stage --select           # advanced: parts of files only
  c2 stage --select src/      # advanced: parts of files under src/

Interactive guide:
  1. Everything listed        — all changed files
  2. Pick specific files      — all, one (Up/Down), or several (Enter for all / numbers)
  3. Advanced: parts of a file — same as --select (for experts)

Advanced selection (--select):
  Git shows each chunk of changes and asks y/n/a/d/q.
  New files are not shown there; pick them by number in the guide or by path.

Warnings:
  None. Preparing files does not delete or discard your work.
HELP
}

# ============================================================
# STAGE (main entry)
# ============================================================

c2_staging_stage() {
    local arg="" special="" end=false
    local -a rest=()
    for arg in "$@"; do
        if [[ "$end" == true ]]; then rest+=("$arg"); continue; fi
        case "$arg" in
            --) end=true; rest+=("$arg") ;;
            -A) rest+=(--all) ;;
            -u | --update | -N | --intent-to-add | -f | --force)
                [[ -z "$special" ]] || c2_die "$E_USAGE" "Use only one of -u, -N and -f." "Run: c2 stage --help"
                special="$arg"
                ;;
            *) rest+=("$arg") ;;
        esac
    done
    c2_staging_parse_args stage "${rest[@]+"${rest[@]}"}"
    set -- "${_C2_STAGING_PATHS[@]+"${_C2_STAGING_PATHS[@]}"}"

    c2_require_repo
    if [[ -n "$special" ]]; then
        _c2_staging_stage_special "$special" "$@"
        return 0
    fi

    if ! c2_is_dirty; then
        c2_info "No changes to prepare."
        return 0
    fi

    c2_staging_dispatch stage "$_C2_STAGING_ALL" "$_C2_STAGING_PATCH" "$@"
}

# ------------------------------------------------------------------------------
# _c2_staging_stage_special OPTION [paths...]
#   Git's own variants of add: -u (known files), -N (only announce), -f (ignored).
# ------------------------------------------------------------------------------
_c2_staging_stage_special() {
    local option="$1"
    shift
    if [[ "$_C2_STAGING_PATCH" == true ]]; then
        c2_die "$E_USAGE" "$option cannot be used with --select." "Run: c2 stage --help"
    fi
    case "$option" in
        -u | --update)
            if (($# == 0)); then set -- ":/"; fi
            c2_git add -u -- "$@"
            ;;
        -N | --intent-to-add)
            (($# > 0)) || c2_die "$E_USAGE" "$option needs the names of the new files." "Run: c2 stage --help"
            c2_git add -N -- "$@"
            if ! c2_is_dry_run; then c2_success "Now visible in c2 diff. Not prepared yet:  c2 stage"; fi
            return 0
            ;;
        *)
            (($# > 0)) || c2_die "$E_USAGE" "$option needs the names of the ignored files." "Run: c2 stage --help"
            c2_git add -f -- "$@"
            ;;
    esac
    if ! c2_is_dry_run; then _c2_staging_stage_show_summary; fi
}

# ------------------------------------------------------------------------------
# _c2_staging_stage_interactive_guide
# ------------------------------------------------------------------------------
_c2_staging_stage_interactive_guide() {
    c2_staging_guide stage _c2_changes_refresh_worktree \
        "No changes to prepare." \
        "Changed files" \
        "These files differ from your last save." \
        "What should go into the next save?" \
        "Nothing was prepared."
}

# ------------------------------------------------------------------------------
# _c2_staging_stage_select_hunks
# ------------------------------------------------------------------------------
_c2_staging_stage_select_hunks() {
    c2_staging_require_hunk_terminal "--select"
    c2_section "Advanced: parts of a file"
    c2_info "For experts: Git will ask about each chunk inside a file."
    c2_info "y = include   n = skip   a = include rest of file   d = skip rest   q = stop"
    c2_info "New files are not listed here — pick them by number in the main guide."

    c2_staging_run_hunks "No changes were prepared." "Prepared the selected parts." \
        add -p -- "$@"
}

# ------------------------------------------------------------------------------
# _c2_staging_stage_pathspecs
# ------------------------------------------------------------------------------
_c2_staging_stage_pathspecs() {
    local count=0 files="files"
    local whole_repo=false

    if (($# == 1)) && [[ "$1" == ":/" ]]; then
        whole_repo=true
    fi

    count="$(_c2_staging_stage_count "$@")"
    files="$(c2_staging_noun "$count")"
    if ((count == 0)); then
        c2_info "No changes to prepare in: $*"
        return 0
    fi

    if [[ "$whole_repo" == "true" ]]; then
        c2_git add -A -- "$@"
    else
        c2_git add -- "$@"
    fi

    if c2_is_dry_run; then
        if [[ "$whole_repo" == "true" ]]; then
            c2_info "[dry-run] Would prepare all changes ($count $files). Nothing was changed."
        else
            c2_info "[dry-run] Would prepare $count $files. Nothing was changed."
        fi
        return 0
    fi
    if [[ "${C2_PART_OF_SAVE:-false}" == true ]]; then return 0; fi
    if [[ "$whole_repo" == "true" ]]; then
        c2_success "Prepared all changes ($count $files) for the next save."
    else
        c2_success "Prepared $count $files for the next save."
    fi
}

# ------------------------------------------------------------------------------
# _c2_staging_stage_show_summary
# ------------------------------------------------------------------------------
_c2_staging_stage_show_summary() {
    if [[ "${C2_PART_OF_SAVE:-false}" == true ]]; then return 0; fi
    c2_staging_print_summary "Ready for the next save" \
        "1 file is ready. Next step: c2 commit" \
        "%s files are ready. Next step: c2 commit" || true
}

# ------------------------------------------------------------------------------
# _c2_staging_stage_count
# ------------------------------------------------------------------------------
_c2_staging_stage_count() {
    {
        git diff --name-only -- "$@" 2>/dev/null
        git ls-files --others --exclude-standard -- "$@" 2>/dev/null
    } | sort -u | grep -c . || true
}
