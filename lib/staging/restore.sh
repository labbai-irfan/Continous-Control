#!/usr/bin/env bash
# ==============================================================================
# C2 — Staging group
# File: lib/staging/restore.sh
#
# USER COMMAND
#   c2 restore [paths...] [--all] [--include-staged] [--source REF]
#                 [--untracked] [--patch]
#
# PLAIN ENGLISH
#   "Throw away uncommitted edits" (and optionally delete new untracked files).
#   This is the dangerous command in the staging group — always preview + confirm.
#
# ROUTER CONTRACT
#   Function: c2_staging_restore "$@"
#   Help:     c2_staging_restore_help
#   Group:    staging   Action: restore
#
# DEPENDENCIES
#   Git; lib/core/*; lib/changes/files.sh
#
# DANGER
#   DESTRUCTIVE — lost edits cannot be recovered. Uses c2_confirm_destructive.
#
# FULL FLOW
#   1. Parse options: --all, --patch, --untracked, --include-staged, --source
#   2. c2_require_repo; validate REF if --source
#   3. Early exit if nothing to discard (with hint for --untracked)
#   4. Choose paths:
#        - CLI paths / --all / --patch -> pathspec :/ or given paths
#        - else interactive guide (TTY): numbered list + menu
#   5. Build restore mode wording (unstaged vs include-staged vs --source)
#   6. Branch:
#        --patch  -> git restore -p (experts)
#        else     -> preview diff --stat, c2_confirm_destructive, git restore
#   7. Optional --untracked: preview git clean -nd, confirm, git clean -fd
#   8. Result status + _c2_staging_restore_report
#
# GIT COMMANDS
#   git restore [--source=REF] [--staged --worktree] -p -- <paths>
#   git clean -nd / -fd -- <paths>
#   git diff --stat (preview)
#
# INTERACTIVE GUIDE (no paths, not --all, not --patch at entry)
#   1. Discard unstaged edits in all listed files
#   2. Pick files by number (unstaged only)
#   3. Discard everything uncommitted (back to last commit) — include-staged
#   4. Advanced: choose pieces (--patch)
#
# EDGE CASES
#   --include-staged requires commits
#   --source replaces file contents from another ref
#   Staged kept after plain restore — message tells user about --include-staged
#   --dry-run: report uses "Would ..."
#
# PRIVATE HELPERS
#   _c2_staging_restore_interactive_paths
#   _c2_staging_restore_report
#
# RELATED
#   c2 stage, c2 unstage, c2 diff, c2 stash create (safer than discard)
#
# MANUAL TESTS
#   echo x >> file; c2 restore (pick one file)
#   c2 --dry-run restore --all
#   c2 restore --all --untracked
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module staging common

# ============================================================
# HELP
# ============================================================

c2_staging_restore_help() {
    cat <<'HELP'
Usage:
  c2 restore [paths...] [options]
  c2 restore --all [options]

Discard uncommitted changes. By default only unstaged edits are removed;
prepared (staged) changes are kept unless you use --include-staged.

With no paths and no --all, an interactive guide lists changed files.

Options:
  -a, --all             Apply to the whole repository
  -s, --source REF      Replace files with the version from REF (branch/tag/commit)
      --include-staged  Also discard prepared changes (back to the last commit)
  -S, --staged          Only take files out of the next commit; edits are kept
                        (the same as c2 unstage)
  -u, --untracked       Also delete new, untracked files and folders
  -p, --patch           Advanced: choose which pieces to discard
  -h, --help            Show this help

Examples:
  c2 restore                             # interactive guide
  c2 restore src/app.js                  # discard edits in one file
  c2 restore --all                       # all unstaged edits in the repo
  c2 restore --all --include-staged      # back to the last commit
  c2 restore config.yml --source main    # copy main's version of the file
  c2 restore --all --untracked           # also delete new files
  c2 restore -p src/                     # advanced: pick pieces

Warnings:
  DESTRUCTIVE: discarded work cannot be recovered. You always see a preview
  and must confirm. Try safely with: c2 --dry-run restore ...
HELP
}

# ============================================================
# RESTORE (main entry)
# ============================================================

c2_staging_restore() {
    local all=false patch=false untracked=false include_staged=false source=""
    local -a paths=() restore_args=() diff_args=()
    local preview="" untracked_list=""

    # "git restore --staged" does not touch the files: that is c2 unstage.
    local arg="" end=false staged=false
    local -a rest=()
    for arg in "$@"; do
        if [[ "$end" == false && ( "$arg" == -S || "$arg" == --staged ) ]]; then staged=true; continue; fi
        if [[ "$arg" == -- ]]; then end=true; fi
        rest+=("$arg")
    done
    if [[ "$staged" == true ]]; then
        c2_load_module staging unstage
        c2_staging_unstage "${rest[@]+"${rest[@]}"}"
        return 0
    fi

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -a | --all)
                all=true
                shift
                ;;
            -p | --patch)
                patch=true
                shift
                ;;
            -u | --untracked)
                untracked=true
                shift
                ;;
            --include-staged)
                include_staged=true
                shift
                ;;
            -s | --source)
                if [[ $# -lt 2 || -z "$2" ]]; then
                    c2_die "$E_USAGE" "Option $1 needs a value (a branch, tag or commit)." \
                        "Example: c2 restore config.yml --source main"
                fi
                source="$2"
                shift 2
                ;;
            --source=*)
                source="${1#*=}"
                shift
                ;;
            --)
                shift
                paths+=("$@")
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 restore --help"
                ;;
            *)
                paths+=("$1")
                shift
                ;;
        esac
    done
    set -- "${paths[@]+"${paths[@]}"}"
    paths=()

    c2_require_repo

    if [[ -n "$source" ]] && ! git rev-parse --verify --quiet "${source}^{commit}" >/dev/null; then
        c2_die "$E_VALIDATION" "Unknown branch, tag or commit: $source"
    fi
    if [[ "$include_staged" == "true" ]] && ! c2_has_commits; then
        c2_die "$E_REPO_STATE" "--include-staged needs at least one commit to go back to."
    fi

    if [[ -z "$source" ]] && ! c2_is_dirty --no-untracked &&
        { [[ "$untracked" != "true" ]] || [[ -z "$(git ls-files --others --exclude-standard)" ]]; }; then
        c2_info "No changes to discard."
        if [[ "$untracked" != "true" ]] && c2_is_dirty; then
            c2_info "Only new (untracked) files exist. To delete them: c2 restore --all --untracked"
        fi
        return 0
    fi

    if (($# > 0)); then
        paths=("$@")
    elif [[ "$all" == "true" || "$patch" == "true" ]]; then
        paths=(":/")
    elif c2_interaction_may_prompt; then
        _c2_staging_restore_interactive_paths paths include_staged patch
        if ((${#paths[@]} == 0)); then
            return 0
        fi
    else
        c2_staging_require_terminal restore
    fi

    local what title warning
    if [[ -n "$source" ]]; then
        restore_args+=("--source=$source")
        diff_args+=("$source")
    fi
    if [[ "$include_staged" == "true" ]]; then
        restore_args+=(--staged --worktree)
        if [[ -z "$source" ]]; then diff_args+=(HEAD); fi
    fi

    if [[ -n "$source" ]]; then
        what="changes"
        title="Files that will be replaced with the version from $source"
        warning="Uncommitted changes in these files will be replaced by the version from $source and cannot be recovered."
    elif [[ "$include_staged" == "true" ]]; then
        what="staged and unstaged changes"
        title="All uncommitted work that will be discarded"
        warning="Prepared and unprepared changes will be lost and cannot be recovered."
    else
        what="unstaged changes"
        title="Unstaged changes that will be discarded"
        warning="These unstaged changes will be lost and cannot be recovered."
    fi

    local -a changed_files=()
    local restored_count=0 deleted_count=0 patch_changed=false before="" after=""

    if [[ "$patch" == "true" ]]; then
        c2_staging_require_hunk_terminal "--patch"
        c2_section "Advanced: parts to discard"
        c2_warn "Every chunk you accept with 'y' is discarded permanently."
        c2_info "y = discard   n = keep   q = stop"
        before="$(git diff "${diff_args[@]}" -- "${paths[@]}")"
        c2_git restore -p "${restore_args[@]}" -- "${paths[@]}"
        after="$(git diff "${diff_args[@]}" -- "${paths[@]}")"
        if [[ "$before" != "$after" ]]; then patch_changed=true; fi
    else
        mapfile -t changed_files < <(git diff --name-only "${diff_args[@]}" -- "${paths[@]}")
        if ((${#changed_files[@]} > 0)); then
            preview="$(c2_git_read diff --stat "${diff_args[@]}" -- "${paths[@]}")"
            c2_section "$title"
            printf '%s\n' "$preview"
            c2_confirm_destructive "$warning" \
                "$(c2_format_cmd git restore "${restore_args[@]}" -- "${paths[@]}")"
            c2_git restore "${restore_args[@]}" -- "${paths[@]}"
            restored_count=${#changed_files[@]}
        elif [[ "$untracked" != "true" ]]; then
            if [[ -n "$source" ]]; then
                c2_info "Nothing to restore: these files already match $source."
            else
                c2_info "No $what to discard in: ${paths[*]}"
                c2_info "New (untracked) files are only deleted with --untracked."
            fi
            return 0
        fi
    fi

    if [[ "$untracked" == "true" ]]; then
        untracked_list="$(c2_git_read clean -nd -- "${paths[@]}")"
        if [[ -n "$untracked_list" ]]; then
            c2_section "Untracked files and folders that will be deleted"
            printf '%s\n' "$untracked_list"
            c2_confirm_destructive \
                "These untracked files and folders will be deleted permanently." \
                "$(c2_format_cmd git clean -fd -- "${paths[@]}")"
            c2_git clean -fd -- "${paths[@]}"
            deleted_count=$(printf '%s\n' "$untracked_list" | grep -c .)
        else
            c2_info "No untracked files or folders to delete."
        fi
    fi

    c2_section "Result"
    if c2_is_dirty; then
        c2_git_read status --short
    else
        c2_info "Working tree is clean."
    fi

    _c2_staging_restore_report "$restored_count" "$deleted_count" "$patch_changed" \
        "$patch" "$what" "$source" "$include_staged"

    if [[ "$restored_count" -gt 0 && -z "$source" && "$include_staged" != "true" ]] &&
        ! c2_is_dry_run && ! git diff --cached --quiet -- "${paths[@]}"; then
        c2_info "Prepared changes were kept. To discard them too: c2 restore --all --include-staged"
    fi
}

# ------------------------------------------------------------------------------
# _c2_staging_restore_interactive_paths
#   Sets paths[], may set include_staged and patch via namerefs.
#   Args: $1=paths array name, $2=include_staged var name, $3=patch var name
# ------------------------------------------------------------------------------
_c2_staging_restore_interactive_paths() {
    local -n _out_paths=$1
    local -n _out_inc=$2
    local -n _out_patch=$3
    local choice="" inc=false pt=false
    local -a _paths=()

    while true; do
        _c2_changes_refresh_unstaged
        if ((${#_C2_CHANGES_FILES[@]} == 0)) && ! c2_is_dirty; then
            c2_info "No changes to discard."
            return 0
        fi

        c2_section "Changes you can discard"
        c2_warn "Discarding cannot be undone. Use c2 stash create to save work first."
        if ((${#_C2_CHANGES_FILES[@]} > 0)); then
            c2_info "Files with unstaged edits (default restore only affects these):"
            _c2_changes_print_numbered_list
        else
            c2_git_read status --short
        fi

        c2_menu choice "What do you want to discard?" \
            "Unstaged edits in all listed files" \
            "Pick specific files (unstaged only)" \
            "All uncommitted work (back to last commit)" \
            "Advanced: only parts inside a file"

        case "$choice" in
            1)
                _paths=(":/")
                inc=false
                pt=false
                break
                ;;
            2)
                if ! _c2_changes_pick_files_interactive \
                    "How do you want to pick files?" 1; then
                    c2_info "No files selected. Back to the menu."
                    continue
                fi
                _paths=("${_C2_CHANGES_PICKED[@]}")
                inc=false
                pt=false
                break
                ;;
            3)
                if ! c2_has_commits; then
                    c2_warn "There is no commit yet — cannot reset to last save."
                    continue
                fi
                if ! c2_confirm "Discard ALL uncommitted work, including prepared files?"; then
                    continue
                fi
                _paths=(":/")
                inc=true
                pt=false
                break
                ;;
            4)
                pt=true
                inc=false
                _paths=(":/")
                break
                ;;
            *)
                c2_cancelled "Nothing was discarded."
                ;;
        esac
    done

    _out_paths=("${_paths[@]}")
    _out_inc=$inc
    _out_patch=$pt
}

# ------------------------------------------------------------------------------
# _c2_staging_restore_report
# ------------------------------------------------------------------------------
_c2_staging_restore_report() {
    local restored="$1" deleted="$2" patch_changed="$3" patch="$4" what="$5"
    local source="$6" include_staged="$7"
    local files="files" items="files or folders" msg
    local discard="Discarded" restore="Restored" delete="Deleted"
    local -a lines=()

    if ((restored == 1)); then files="file"; fi
    if ((deleted == 1)); then items="file or folder"; fi
    if c2_is_dry_run; then
        discard="Would discard" restore="Would restore" delete="Would delete"
    fi

    if [[ "$patch" == "true" ]]; then
        if [[ "$patch_changed" == "true" ]]; then
            lines+=("$discard the selected $what.")
        fi
    elif ((restored > 0)); then
        if [[ -n "$source" && "$include_staged" == "true" ]]; then
            lines+=("$restore $restored $files from $source (working tree and staging area).")
        elif [[ -n "$source" ]]; then
            lines+=("$restore $restored $files from $source (working tree only; not staged).")
        elif [[ "$include_staged" == "true" ]]; then
            lines+=("$discard $what in $restored $files (back to the last commit).")
        else
            lines+=("$discard $what in $restored $files.")
        fi
    fi
    if ((deleted > 0)); then
        lines+=("$delete $deleted untracked $items.")
    fi

    if c2_is_dry_run; then
        for msg in "${lines[@]+"${lines[@]}"}"; do
            c2_info "[dry-run] $msg"
        done
        c2_info "[dry-run] Nothing was changed."
        return 0
    fi
    if ((${#lines[@]} == 0)); then
        c2_info "Nothing was changed."
        return 0
    fi
    for msg in "${lines[@]}"; do
        c2_success "$msg"
    done
}
