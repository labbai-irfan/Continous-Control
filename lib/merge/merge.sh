#!/usr/bin/env bash
# ==============================================================================
# C2 — merge group | c2 merge <branch> [--no-ff|--ff-only|--squash]
# Router: c2 merge <branch>  ->  c2_merge_merge  (group default action)
#
# Merges another branch into the current one. Shows the incoming commits first,
# asks before merging (on a terminal), and on conflicts stops with the files and
# the next steps — it never aborts or force-resolves on your behalf. Local only;
# no network, no Git-config change.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_merge_merge_help() {
    cat <<'HELP'
Usage:
  c2 merge <branch> [--no-ff | --ff-only | --squash] [-m MSG]
  c2 merge --continue | --abort

Merge another branch into the current branch. The incoming commits are
shown before anything changes.

Options:
  --no-ff            Always create a merge commit
  --ff-only          Only merge if no merge commit is needed
  --squash           Combine all changes into one staged change (then run c2 commit)
  -m, --message MSG  Message of the merge commit
  --no-commit        Stop before the merge commit, so that you can look first
  --allow-unrelated-histories
                     Join two projects that have no commit in common
  --continue         The same as c2 merge continue
  --abort            The same as c2 merge abort
  -h, --help         Show this help

Examples:
  c2 merge feature/login
  c2 merge main --ff-only
  c2 merge feature/x --squash

Warnings:
  Asks first on a terminal; without one it merges without asking.
  On conflicts, lists the files and the next steps.
HELP
}

c2_merge_merge() {
    local branch="" mode="" no_commit=false
    local -a extra=()
    _c2_merge_set_mode() {
        [[ -z "$mode" ]] || c2_die "$E_USAGE" "Choose only one of --no-ff, --ff-only, --squash." "Run: c2 merge --help"
        mode="$1"
    }
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-ff) _c2_merge_set_mode no-ff; shift ;;
            --ff-only) _c2_merge_set_mode ff-only; shift ;;
            --squash) _c2_merge_set_mode squash; shift ;;
            -m | --message)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 merge --help"
                extra+=(-m "$2")
                shift 2
                ;;
            --message=*) extra+=(-m "${1#--message=}"); shift ;;
            --no-commit) no_commit=true; extra+=(--no-commit); shift ;;
            --allow-unrelated-histories) extra+=("$1"); shift ;;
            --continue) shift; c2_load_module merge continue; c2_merge_continue "$@"; return 0 ;;
            --abort) shift; c2_load_module merge abort; c2_merge_abort "$@"; return 0 ;;
            -h | --help) c2_merge_merge_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { branch="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Merge one branch at a time: unexpected '$1'." "Run: c2 merge --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 merge --help" ;;
            *)
                if [[ -z "$branch" ]]; then branch="$1"
                else c2_die "$E_USAGE" "Merge one branch at a time: unexpected '$1'." "Run: c2 merge --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$branch" ]] || c2_die "$E_USAGE" "Name a branch to merge." "Use: c2 merge <branch>"

    c2_require_repo
    c2_require_no_operation
    c2_require_branch
    local current=""
    current="$(c2_current_branch)"

    [[ "$branch" != "$current" ]] || c2_die "$E_USAGE" "'$branch' is the current branch; nothing to merge into itself."
    git rev-parse -q --verify "$branch" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such branch or ref: $branch" "" "List branches with:  c2 branch list"

    local incoming=""
    incoming="$(git --no-pager log --oneline "$current..$branch" 2>/dev/null | c2_sanitize_stream || true)"

    c2_section "Merge"
    c2_kv "Into" "$current"
    c2_kv "From" "$branch"
    if [[ -z "$incoming" ]]; then
        c2_info "'$current' already contains '$branch'. Nothing to merge."
        return 0
    fi
    c2_info "Incoming commits:"
    printf '%s\n' "$incoming"

    local -a gargs=(merge)
    case "$mode" in
        no-ff) gargs+=(--no-ff) ;;
        ff-only) gargs+=(--ff-only) ;;
        squash) gargs+=(--squash) ;;
    esac
    # A merge without a merge commit would ignore --no-commit.
    if [[ "$no_commit" == true && -z "$mode" ]]; then gargs+=(--no-ff); fi
    gargs+=("${extra[@]+"${extra[@]}"}" "$branch")

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]}"
        return 0
    fi

    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Merge $branch into $current now?" "Y"
    fi

    local rc=0
    c2_git_try "${gargs[@]}" || rc=$?
    if ((rc == 0)); then
        if [[ "$mode" == "squash" ]]; then
            c2_success "Squashed '$branch' into the staging area. Review, then:  c2 commit -m \"Merge $branch\""
        elif [[ "$no_commit" == true ]]; then
            c2_success "'$branch' is merged but not committed. Look at it:  c2 diff --staged"
            c2_info "Finish:  c2 merge continue     Cancel:  c2 merge abort"
        else
            c2_success "Merged '$branch' into '$current'."
        fi
        return 0
    fi

    # Conflicts leave a merge in progress (MERGE_HEAD set); a plain failure
    # (e.g. --ff-only that is not a fast-forward) does not.
    if git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1; then
        c2_die "$E_REPO_STATE" "Merge stopped on conflicts; nothing was committed." \
            "" "See the conflicted files:  c2 merge conflicts" \
            "Edit each, stage with c2 stage, then:  c2 merge continue" \
            "Or cancel and go back:  c2 merge abort"
    fi
    if [[ "$mode" == "ff-only" ]]; then
        c2_die "$E_GIT" "'$branch' is not a fast-forward of '$current', so --ff-only did nothing." \
            "" "Make a merge commit instead:  c2 merge $branch" \
            "Or rebase your work first (later), then fast-forward."
    fi
    c2_die "$E_GIT" "Merge failed (git exit $rc); nothing was changed."
}
