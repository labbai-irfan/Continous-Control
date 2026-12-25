#!/usr/bin/env bash
# ==============================================================================
# C2 — Staging group
# File: lib/staging/unstage.sh
#
# USER COMMAND
#   c2 unstage [paths...] [--all] [--select]
#
# PLAIN ENGLISH
#   "Remove files from the next save list." Your edits stay on disk; only the
#   preparation (staging area) changes.
#
# ROUTER CONTRACT
#   Function: c2_staging_unstage "$@"
#   Help:     c2_staging_unstage_help
#   Group:    staging   Action: unstage
#
# DEPENDENCIES
#   Git; lib/core/*; lib/staging/common.sh (c2_load_module staging common)
#
# DANGER
#   Low — working tree is never modified.
#
# FULL FLOW
#   1. c2_staging_parse_args: -a/--all, -p/--select/--patch, paths, "--".
#   2. c2_require_repo
#   3. If index empty (git diff --cached --quiet) -> c2_info, exit 0
#   4. c2_staging_dispatch (shared with stage):
#        --select       -> git restore --staged -p (needs commits)
#        paths given    -> unstage those pathspecs
#        --all          -> unstage whole repo (:/)
#        no args        -> interactive guide (TTY): numbered list of PREPARED
#                          (staged) files only, then menu:
#                          everything | pick by number | advanced hunks
#   5. Unstage implementation:
#        - has commits: git restore --staged -- <paths>
#        - no commits yet: git rm -r --cached -q -- <paths>
#   6. Summary: what remains staged + hint c2 stage / c2 commit
#
# GIT COMMANDS USED
#   git diff --cached --name-status
#   git restore --staged -- <paths>
#   git restore --staged -p -- [paths]
#   git rm -r --cached -q -- <paths>   (empty repo / no HEAD)
#
# EDGE CASES
#   --select without commits -> E_REPO_STATE (use whole-file unstage)
#   --dry-run, non-TTY — same rules as stage.sh
#
# PRIVATE HELPERS (callbacks used by c2_staging_dispatch / c2_staging_guide)
#   _c2_staging_unstage_interactive_guide
#   _c2_staging_unstage_select_hunks
#   _c2_staging_unstage_pathspecs
#   _c2_staging_unstage_show_summary
#   _c2_staging_unstage_count
#
# RELATED
#   c2 stage, c2 diff --staged, c2 commit
#
# MANUAL TESTS
#   c2 stage --all; c2 unstage; pick one file by number
#   first commit absent: stage then unstage uses rm --cached
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module staging common

# ============================================================
# HELP
# ============================================================

c2_staging_unstage_help() {
    cat <<'HELP'
Usage: c2 unstage [paths...] [--all] [--select]

Remove files from the next save list (staging area).
Your files on disk are not changed — only what is prepared for commit.

With no paths and no --all, an interactive guide lists prepared files
and asks what to remove from that list.

Options:
  -a, --all              Remove everything from the list without asking
  -p, --select, --patch  Advanced: remove parts inside a file (line by line)
  -h, --help             Show this help

Examples:
  c2 unstage                    # interactive guide (recommended)
  c2 unstage src/app.js         # unprepare one file
  c2 unstage --all              # clear the whole list
  c2 unstage --select           # advanced: parts of files only

Interactive guide:
  1. Everything in the list     — all prepared files
  2. Pick specific files       — all, one (Up/Down), or several (Enter for all / numbers)
  3. Advanced: parts of a file   — same as --select

Warnings:
  None. Your edits are kept on disk.
HELP
}

# ============================================================
# UNSTAGE (main entry)
# ============================================================

c2_staging_unstage() {
    c2_staging_parse_args unstage "$@"
    set -- "${_C2_STAGING_PATHS[@]+"${_C2_STAGING_PATHS[@]}"}"

    c2_require_repo

    if git diff --cached --quiet 2>/dev/null; then
        c2_info "Nothing is prepared for the next save."
        return 0
    fi

    c2_staging_dispatch unstage "$_C2_STAGING_ALL" "$_C2_STAGING_PATCH" "$@"
}

# ------------------------------------------------------------------------------
# _c2_staging_unstage_interactive_guide
# ------------------------------------------------------------------------------
_c2_staging_unstage_interactive_guide() {
    c2_staging_guide unstage _c2_changes_refresh_staged \
        "Nothing is prepared for the next save." \
        "Prepared for the next save" \
        "These files are in the save list. Removing them keeps your edits on disk." \
        "What should be removed from the save list?" \
        "Nothing was changed."
}

# ------------------------------------------------------------------------------
# _c2_staging_unstage_select_hunks
# ------------------------------------------------------------------------------
_c2_staging_unstage_select_hunks() {
    c2_staging_require_hunk_terminal "--select"
    if ! c2_has_commits; then
        c2_die "$E_REPO_STATE" "--select needs at least one commit." \
            "Unprepare whole files instead: c2 unstage <paths>"
    fi
    c2_section "Advanced: parts of a file"
    c2_info "Git will ask about each prepared chunk."
    c2_info "y = remove from list   n = keep   q = stop"

    c2_staging_run_hunks "Nothing was removed from the save list." \
        "Removed the selected parts from the save list. Your files were not changed." \
        restore --staged -p -- "${@:-:/}"
}

# ------------------------------------------------------------------------------
# _c2_staging_unstage_pathspecs
# ------------------------------------------------------------------------------
_c2_staging_unstage_pathspecs() {
    local count=0 files="files"
    local whole_repo=false

    if (($# == 1)) && [[ "$1" == ":/" ]]; then
        whole_repo=true
    fi

    count="$(_c2_staging_unstage_count "$@")"
    files="$(c2_staging_noun "$count")"
    if ((count == 0)); then
        c2_info "Nothing prepared in: $*"
        return 0
    fi

    if c2_has_commits; then
        c2_git restore --staged -- "$@"
    else
        c2_git rm -r --cached -q -- "$@"
    fi

    if c2_is_dry_run; then
        if [[ "$whole_repo" == "true" ]]; then
            c2_info "[dry-run] Would clear the save list ($count $files). Nothing was changed."
        else
            c2_info "[dry-run] Would unprepare $count $files. Nothing was changed."
        fi
        return 0
    fi
    if [[ "$whole_repo" == "true" ]]; then
        c2_success "Cleared the save list ($count $files). Your files were not changed."
    else
        c2_success "Removed $count $files from the save list. Your edits were kept."
    fi
}

# ------------------------------------------------------------------------------
# _c2_staging_unstage_show_summary
# ------------------------------------------------------------------------------
_c2_staging_unstage_show_summary() {
    if ! c2_staging_print_summary "Still prepared for the next save" \
        "1 file still prepared. Next: c2 commit or c2 unstage" \
        "%s files still prepared. Next: c2 commit or c2 unstage"; then
        c2_info "Nothing is prepared now. To prepare again: c2 stage"
    fi
}

# ------------------------------------------------------------------------------
# _c2_staging_unstage_count
# ------------------------------------------------------------------------------
_c2_staging_unstage_count() {
    c2_changes_count_staged "$@"
}
