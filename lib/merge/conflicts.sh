#!/usr/bin/env bash
# ==============================================================================
# C2 — merge group | c2 merge conflicts [--list | --tool]
# Router: c2_merge_conflicts
# Lists files with conflicts (from a merge, rebase, cherry-pick, revert or stash)
# and how many conflict blocks each has. On a terminal it then goes through them
# one by one (lib/merge/resolve.sh). --list only lists. --tool opens the configured merge tool (git mergetool).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module merge resolve

c2_merge_conflicts_help() {
    cat <<'HELP'
Usage:
  c2 merge conflicts [--list | --tool]

List the files with conflicts, then go through them one by one: keep mine, keep
theirs, or edit. Works for a merge, rebase, cherry-pick, revert or stash.

"Mine" is your own work, also in a rebase. Keeping one side only decides the
places that clash; other changes in the file stay.

Options:
  --list      Only list the files (always so without a terminal)
  --tool      Open your configured merge tool (git mergetool)
  -h, --help  Show this help

Examples:
  c2 merge conflicts
  c2 merge conflicts --list
  c2 merge conflicts --tool

Warnings:
  Keeping one side replaces the file on disk. It asks first if you edited it.
  Bring a solved conflict back with:  git checkout -m -- <file>
HELP
}

c2_merge_conflicts() {
    local tool=false list=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --tool) tool=true; shift ;;
            --list) list=true; shift ;;
            -h | --help) c2_merge_conflicts_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 merge conflicts --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 merge conflicts --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 merge conflicts --help" ;;
        esac
    done

    c2_require_repo

    if [[ "$tool" == true && "$list" == true ]]; then
        c2_die "$E_USAGE" "Use --list or --tool, not both." "Run: c2 merge conflicts --help"
    fi
    _c2_resolve_load || c2_die "$E_GIT" "Could not read the conflicted files."

    c2_section "Merge conflicts"
    if ((${#_C2_RESOLVE_FILES[@]} == 0)); then
        c2_info "No conflicted files."
        return 0
    fi

    local f="" what=""
    for f in "${_C2_RESOLVE_FILES[@]}"; do
        what="$(_c2_resolve_describe "$f")"
        c2_display_escape "$f"
        c2_kv "$C2_DISPLAY_OUT" "$what"
    done

    if [[ "$tool" == true ]]; then
        if c2_is_dry_run; then
            c2_info "[dry-run] Would run: git mergetool"
            return 0
        fi
        c2_git_try mergetool || c2_warn "The merge tool exited non-zero; resolve the files by hand if needed."
        return 0
    fi

    if [[ "$list" == false ]] && c2_interaction_may_prompt && ! c2_is_dry_run &&
        ! c2_is_true "${ASSUME_YES:-false}"; then
        _c2_resolve_guide
        return
    fi

    local op="" next="" stop=""
    op="$(c2_operation_in_progress)"
    case "$op" in
        merge | rebase) next="c2 $op continue" stop="c2 $op abort" ;;
        cherry-pick | revert) next="c2 $op --continue" stop="c2 $op --abort" ;;
        am) next="git am --continue" stop="git am --abort" ;;
        *) next="c2 save" ;;
    esac
    c2_info "Edit each file, stage it with c2 stage, then:  $next"
    if [[ -n "$stop" ]]; then c2_info "Or cancel the $op:  $stop"; fi
}
