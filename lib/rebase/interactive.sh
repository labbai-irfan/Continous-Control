#!/usr/bin/env bash
# ==============================================================================
# C2 — rebase group | c2 rebase interactive [BASE | -n N]
# Router: c2_rebase_interactive
#
# git rebase -i, with the commits listed first, a confirmation (typed "yes" when
# any of them is on a remote) and the way back printed afterwards. Without a
# terminal it only runs when GIT_SEQUENCE_EDITOR says how to edit the list.
#
# Exit codes: 0 done, paused at an "edit" step, or nothing to edit; 2 usage or no
# terminal; 4 unknown base or too few commits; 5 git failed; 7 declined; 8 dirty,
# an operation in progress, or stopped on a conflict.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module rebase common

c2_rebase_interactive_help() {
    cat <<'HELP'
Usage:
  c2 rebase interactive [BASE | -n N] [--autosquash]

Edit, reorder, squash or drop recent commits in your editor.
Without BASE or -n: the commits that are not in the upstream yet.
With a branch as BASE, your commits also move on top of that branch.

Options:
  -n N          Work on the last N commits
  --autosquash  Put commits made with c2 commit --fixup where they belong
  -h, --help    Show this help

Examples:
  c2 rebase interactive -n 3
  c2 rebase interactive main

Warnings:
  Rewrites history and needs a terminal. Asks first. If any of the commits are
  already pushed you must type "yes" and use "c2 push --force" afterwards.
HELP
}

c2_rebase_interactive() {
    local base="" count="" autosquash=false
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_rebase_interactive_help; return 0 ;;
            -n)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for -n" "Run: c2 rebase interactive --help"
                c2_is_positive_int "$2" || c2_die "$E_USAGE" "-n needs a number above 0: $2"
                count="$2"
                shift 2
                ;;
            --autosquash) autosquash=true; shift ;;
            -*) c2_die_unknown_option "$1" "c2 rebase interactive --help" ;;
            *)
                [[ -z "$base" ]] || c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 rebase interactive --help"
                base="$1"
                shift
                ;;
        esac
    done
    if [[ -n "$base" && -n "$count" ]]; then
        c2_die "$E_USAGE" "Use either BASE or -n, not both." "Run: c2 rebase interactive --help"
    fi

    c2_require_repo
    c2_require_no_operation
    c2_require_branch
    c2_require_commits

    local range="" total=""
    local -a gargs=(rebase -i)
    if [[ "$autosquash" == true ]]; then gargs+=(--autosquash); fi
    if [[ -n "$count" ]]; then
        total="$(git rev-list --count --first-parent HEAD)"
        if ((count > total)); then
            c2_die "$E_VALIDATION" "This branch only has $total commit(s)."
        elif ((count == total)); then
            range="HEAD"
            gargs+=(--root)
        else
            base="HEAD~$count"
        fi
    elif [[ -z "$base" ]]; then
        base="$(c2_upstream)"
        [[ -n "$base" ]] || c2_die "$E_USAGE" "Which commits? This branch has no upstream to compare with." \
            "Example: c2 rebase interactive -n 3"
    fi
    if [[ -z "$range" ]]; then
        git rev-parse -q --verify "$base^{commit}" >/dev/null 2>&1 ||
            c2_die "$E_VALIDATION" "No such branch or commit: $base" "" "See recent commits with:  c2 log"
        range="$base..HEAD"
        gargs+=("$base")
    fi

    total="$(git rev-list --count "$range")"
    if ((total == 0)); then
        c2_info "There are no commits to edit: everything is already in $base."
        return 0
    fi
    c2_require_clean_worktree --allow-untracked
    if ! c2_is_dry_run && ! c2_is_interactive && [[ -z "${GIT_SEQUENCE_EDITOR:-}" ]]; then
        c2_die "$E_USAGE" "This opens an editor, so it needs a terminal." \
            "" "In a script, set GIT_SEQUENCE_EDITOR to a command that edits the list."
    fi

    local current="" old="" pushed=""
    current="$(c2_current_branch)"
    old="$(git rev-parse HEAD)"
    c2_section "Interactive rebase"
    c2_kv "Branch" "$current"
    c2_kv "Commits" "$total"
    git --no-pager log --max-count=20 --format='  %h %s' "$range" | c2_sanitize_stream
    if ((total > 20)); then echo "  ... and $((total - 20)) more"; fi
    if [[ -n "$(git rev-list --merges --max-count=1 "$range")" ]]; then
        c2_warn "There are merge commits here. A rebase removes them and puts all commits in one line."
    fi

    if (($(git rev-list --count "$range" --not --remotes) < total)); then pushed=true; fi
    if [[ -n "$pushed" ]]; then
        c2_confirm_force \
            "Some of these commits are already pushed. Rewriting them means that people who have them will get a diverged branch, and you will need: c2 push --force" \
            "$(c2_format_cmd git "${gargs[@]}")" "yes"
    else
        c2_confirm_or_cancel "Open the list of commits in your editor?" "Y"
    fi
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: $(c2_format_cmd git "${gargs[@]}")"
        return 0
    fi

    # shellcheck disable=SC2034 # read by c2_run; a spinner would draw over the editor
    local SHOW_SPINNER=false rc=0
    # On a terminal the editor needs Git's output streams, so only scripts are filtered.
    if c2_is_interactive; then
        c2_git_try "${gargs[@]}" || rc=$?
    else
        c2_run_sanitized c2_git_try "${gargs[@]}" || rc=$?
    fi
    if _c2_rebase_in_progress; then
        _c2_rebase_stopped "$rc" "Rebase stopped on conflicts."
        return 0
    fi
    if ((rc != 0)); then
        c2_die "$E_GIT" "Nothing was rebased (git exit $rc); the branch is unchanged." \
            "" "That is also what happens when you empty the list to cancel."
    fi
    if [[ "$(git rev-parse HEAD)" == "$old" ]]; then
        c2_info "Nothing changed."
        return 0
    fi
    c2_success "Rebased $current."
    c2_info "Undo:  git reset --keep ${old:0:12}"
    if [[ -n "$pushed" ]]; then c2_info "Update the remote when ready:  c2 push --force"; fi
}
