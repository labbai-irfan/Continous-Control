#!/usr/bin/env bash
# ==============================================================================
# C2 — recovery group | c2 revert <commit...> [--no-commit] [--mainline N]
#                       c2 revert --continue | --abort | --skip
# Router: c2 revert  ->  c2_recovery_revert
#
# Creates NEW commits that undo earlier ones — safe for history others already
# have. Shows them first and asks. On conflicts it STOPS with next steps; the
# sub-commands finish, cancel, or skip. Uses git revert (never git commit), with
# the editor suppressed. Local only.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_recovery_revert_help() {
    cat <<'HELP'
Usage:
  c2 revert <commit...> [--no-commit] [--mainline N]
  c2 revert --continue | --abort | --skip

Create new commits that undo earlier ones. Safe for pushed history.

Options:
  -n, --no-commit   Apply the undo but do not commit yet
  -m, --mainline N  Parent to keep when reverting a merge commit (usually 1)
  --continue        Continue after resolving conflicts
  --abort           Cancel and return to the previous state
  --skip            Skip the current commit
  -h, --help        Show this help

Examples:
  c2 revert 3f2a9c1
  c2 revert HEAD
  c2 revert a1b2c3 --mainline 1

Warnings:
  Asks first on a terminal; without one it reverts without asking.
  On conflicts, explains how to continue or abort.
HELP
}

_c2_revert_in_progress() {
    git rev-parse -q --verify REVERT_HEAD >/dev/null 2>&1 ||
        [[ -d "$(git rev-parse --git-path sequencer 2>/dev/null)" ]]
}

c2_recovery_revert() {
    local state="" no_commit=false mainline=""
    local -a commits=()
    _c2_rv_set_state() {
        [[ -z "$state" ]] || c2_die "$E_USAGE" "Choose only one of --continue, --abort, --skip." "Run: c2 revert --help"
        state="$1"
    }
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -n | --no-commit) no_commit=true; shift ;;
            -m | --mainline) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--mainline needs a number." "Run: c2 revert --help"
                mainline="$1"; shift ;;
            --mainline=*) mainline="${1#--mainline=}"; shift ;;
            --continue) _c2_rv_set_state continue; shift ;;
            --abort) _c2_rv_set_state abort; shift ;;
            --skip) _c2_rv_set_state skip; shift ;;
            -h | --help) c2_recovery_revert_help; return 0 ;;
            --) shift; commits+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 revert --help" ;;
            *) commits+=("$1"); shift ;;
        esac
    done

    c2_require_repo

    # --- continue / abort / skip an in-progress revert -----------------------
    if [[ -n "$state" ]]; then
        ((${#commits[@]} == 0)) || c2_die "$E_USAGE" "--$state takes no commit arguments." "Run: c2 revert --help"
        _c2_revert_in_progress ||
            c2_die "$E_REPO_STATE" "No revert is in progress." "" "Start one with:  c2 revert <commit>"

        case "$state" in
            abort)
                c2_section "Abort revert"
                c2_confirm_destructive "Cancel the revert and discard any progress." \
                    "$(c2_format_cmd git revert --abort)"
                if c2_is_dry_run; then c2_info "[dry-run] Would run: git revert --abort"; return 0; fi
                c2_run_sanitized c2_git revert --abort || exit $?
                c2_success "Revert aborted; back to the state before it started."
                ;;
            continue)
                if [[ -n "$(git diff --name-only --diff-filter=U 2>/dev/null)" ]]; then
                    c2_die "$E_REPO_STATE" "There are still unresolved conflicts." \
                        "" "See them:  c2 merge conflicts" \
                        "Edit and stage each (c2 stage), then run this again."
                fi
                if c2_is_dry_run; then c2_info "[dry-run] Would run: git revert --continue"; return 0; fi
                GIT_EDITOR=true c2_run_sanitized c2_git revert --continue || exit $?
                c2_success "Revert continued."
                ;;
            skip)
                if c2_is_dry_run; then c2_info "[dry-run] Would run: git revert --skip"; return 0; fi
                GIT_EDITOR=true c2_run_sanitized c2_git revert --skip || exit $?
                c2_success "Skipped the current commit."
                ;;
        esac
        return 0
    fi

    # --- revert one or more commits ------------------------------------------
    ((${#commits[@]} > 0)) || c2_die "$E_USAGE" "Name at least one commit to undo." \
        "" "Example:  c2 revert HEAD"
    if [[ -n "$mainline" && ! "$mainline" =~ ^[1-9][0-9]*$ ]]; then
        c2_die "$E_USAGE" "--mainline takes a positive number (usually 1)." "Run: c2 revert --help"
    fi
    c2_require_no_operation
    c2_require_branch

    local c=""
    for c in "${commits[@]}"; do
        git rev-parse -q --verify "$c^{commit}" >/dev/null 2>&1 ||
            c2_die "$E_VALIDATION" "No such commit: $c" "" "Find one with:  c2 log"
    done

    local -a gargs=(revert --no-edit)
    [[ "$no_commit" == true ]] && gargs+=(--no-commit)
    [[ -n "$mainline" ]] && gargs+=("--mainline=$mainline")
    gargs+=("${commits[@]}")

    c2_section "Revert"
    c2_kv "On" "$(c2_current_branch)"
    c2_kv "Undoing" "${#commits[@]} commit(s)"
    local sub=""
    for c in "${commits[@]}"; do
        sub="$(git --no-pager log -1 --format='%h %s' "$c" 2>/dev/null | c2_sanitize_stream || true)"
        c2_info "  $sub"
    done

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]}"
        return 0
    fi

    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Create commit(s) undoing ${#commits[@]} commit(s) now?" "Y"
    fi

    local rc=0
    GIT_EDITOR=true c2_run_sanitized c2_git_try "${gargs[@]}" || rc=$?
    if ((rc == 0)); then
        if [[ "$no_commit" == true ]]; then
            c2_success "Applied the undo to the staging area. Review, then:  c2 commit"
        else
            c2_success "Reverted ${#commits[@]} commit(s) with new commit(s)."
        fi
        return 0
    fi

    if _c2_revert_in_progress; then
        c2_die "$E_REPO_STATE" "Revert stopped on conflicts; nothing was committed for the current commit." \
            "" "See the conflicted files:  c2 merge conflicts" \
            "Edit each, stage with c2 stage, then:  c2 revert --continue" \
            "Or skip it:  c2 revert --skip    |    cancel all:  c2 revert --abort"
    fi
    c2_die "$E_GIT" "Revert failed (git exit $rc); nothing was changed." \
        "" "Reverting a merge commit needs --mainline N (the parent to keep)."
}
