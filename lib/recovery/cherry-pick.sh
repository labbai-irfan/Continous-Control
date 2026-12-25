#!/usr/bin/env bash
# ==============================================================================
# C2 — recovery group | c2 cherry-pick <commit...> [-x] [--no-commit]
#                       c2 cherry-pick --continue | --abort | --skip
# Router: c2 cherry-pick  ->  c2_recovery_cherry_pick
#
# Copies one or more commits onto the current branch. Shows them first and asks
# before applying. On conflicts it STOPS with the next steps; the sub-commands
# finish, cancel, or skip an in-progress cherry-pick. Uses git cherry-pick (never
# git commit) so lib/commits/commit.sh stays the one commit path. Local only.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_recovery_cherry_pick_help() {
    cat <<'HELP'
Usage:
  c2 cherry-pick <commit...> [-x] [--no-commit]
  c2 cherry-pick --continue | --abort | --skip

Copy commits from another branch onto the current branch.

Options:
  -x                Record the original commit ID in the message
  -n, --no-commit   Apply the changes but do not commit yet
  -m, --mainline N  Parent to compare with when copying a merge commit (usually 1)
  --continue        Continue after resolving conflicts
  --abort           Cancel and return to the previous state
  --skip            Skip the current commit
  -h, --help        Show this help

Examples:
  c2 cherry-pick 3f2a9c1
  c2 cherry-pick a1b2c3 d4e5f6 -x
  c2 cherry-pick --abort

Warnings:
  Asks first on a terminal; without one it copies the commits without asking.
  --abort discards in-progress work (asks first).
HELP
}

_c2_cherry_pick_in_progress() {
    git rev-parse -q --verify CHERRY_PICK_HEAD >/dev/null 2>&1 ||
        [[ -d "$(git rev-parse --git-path sequencer 2>/dev/null)" ]]
}

c2_recovery_cherry_pick() {
    local state="" record=false no_commit=false mainline=""
    local -a commits=()
    _c2_cp_set_state() {
        [[ -z "$state" ]] || c2_die "$E_USAGE" "Choose only one of --continue, --abort, --skip." "Run: c2 cherry-pick --help"
        state="$1"
    }
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -x) record=true; shift ;;
            -n | --no-commit) no_commit=true; shift ;;
            -m | --mainline) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--mainline needs a number." "Run: c2 cherry-pick --help"
                mainline="$1"; shift ;;
            --mainline=*) mainline="${1#--mainline=}"; shift ;;
            --continue) _c2_cp_set_state continue; shift ;;
            --abort) _c2_cp_set_state abort; shift ;;
            --skip) _c2_cp_set_state skip; shift ;;
            -h | --help) c2_recovery_cherry_pick_help; return 0 ;;
            --) shift; commits+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 cherry-pick --help" ;;
            *) commits+=("$1"); shift ;;
        esac
    done

    c2_require_repo

    # --- continue / abort / skip an in-progress cherry-pick -------------------
    if [[ -n "$state" ]]; then
        ((${#commits[@]} == 0)) || c2_die "$E_USAGE" "--$state takes no commit arguments." "Run: c2 cherry-pick --help"
        _c2_cherry_pick_in_progress ||
            c2_die "$E_REPO_STATE" "No cherry-pick is in progress." "" "Start one with:  c2 cherry-pick <commit>"

        case "$state" in
            abort)
                c2_section "Abort cherry-pick"
                c2_confirm_destructive "Cancel the cherry-pick and discard any progress." \
                    "$(c2_format_cmd git cherry-pick --abort)"
                if c2_is_dry_run; then c2_info "[dry-run] Would run: git cherry-pick --abort"; return 0; fi
                c2_run_sanitized c2_git cherry-pick --abort || exit $?
                c2_success "Cherry-pick aborted; back to the state before it started."
                ;;
            continue)
                if [[ -n "$(git diff --name-only --diff-filter=U 2>/dev/null)" ]]; then
                    c2_die "$E_REPO_STATE" "There are still unresolved conflicts." \
                        "" "See them:  c2 merge conflicts" \
                        "Edit and stage each (c2 stage), then run this again."
                fi
                if c2_is_dry_run; then c2_info "[dry-run] Would run: git cherry-pick --continue"; return 0; fi
                GIT_EDITOR=true c2_run_sanitized c2_git cherry-pick --continue || exit $?
                c2_success "Cherry-pick continued."
                ;;
            skip)
                if c2_is_dry_run; then c2_info "[dry-run] Would run: git cherry-pick --skip"; return 0; fi
                GIT_EDITOR=true c2_run_sanitized c2_git cherry-pick --skip || exit $?
                c2_success "Skipped the current commit."
                ;;
        esac
        return 0
    fi

    # --- apply one or more commits -------------------------------------------
    ((${#commits[@]} > 0)) || c2_die "$E_USAGE" "Name at least one commit to copy." \
        "" "Example:  c2 cherry-pick <commit>"
    if [[ -n "$mainline" ]] && ! c2_is_positive_int "$mainline"; then
        c2_die "$E_USAGE" "--mainline takes a positive number (usually 1)." "Run: c2 cherry-pick --help"
    fi
    c2_require_no_operation
    c2_require_branch

    local c=""
    for c in "${commits[@]}"; do
        git rev-parse -q --verify "$c^{commit}" >/dev/null 2>&1 ||
            c2_die "$E_VALIDATION" "No such commit: $c" "" "Find one with:  c2 log  |  c2 search"
    done

    local -a gargs=(cherry-pick)
    [[ "$record" == true ]] && gargs+=(-x)
    [[ "$no_commit" == true ]] && gargs+=(--no-commit)
    [[ -n "$mainline" ]] && gargs+=("--mainline=$mainline")
    gargs+=("${commits[@]}")

    c2_section "Cherry-pick"
    c2_kv "Onto" "$(c2_current_branch)"
    c2_kv "Commits" "${#commits[@]}"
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
        c2_confirm_or_cancel "Copy ${#commits[@]} commit(s) onto $(c2_current_branch) now?" "Y"
    fi

    local rc=0
    GIT_EDITOR=true c2_run_sanitized c2_git_try "${gargs[@]}" || rc=$?
    if ((rc == 0)); then
        if [[ "$no_commit" == true ]]; then
            c2_success "Applied ${#commits[@]} commit(s) to the staging area. Review, then:  c2 commit"
        else
            c2_success "Cherry-picked ${#commits[@]} commit(s) onto $(c2_current_branch)."
        fi
        return 0
    fi

    if _c2_cherry_pick_in_progress; then
        c2_die "$E_REPO_STATE" "Cherry-pick stopped on conflicts; nothing was committed for the current commit." \
            "" "See the conflicted files:  c2 merge conflicts" \
            "Edit each, stage with c2 stage, then:  c2 cherry-pick --continue" \
            "Or skip it:  c2 cherry-pick --skip    |    cancel all:  c2 cherry-pick --abort"
    fi
    c2_die "$E_GIT" "Cherry-pick failed (git exit $rc); nothing was changed."
}
