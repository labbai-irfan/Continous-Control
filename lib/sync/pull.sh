#!/usr/bin/env bash
# ==============================================================================
# C2 — sync group | c2 pull  (bring remote commits into the current branch)
# Router: c2 pull [remote] [branch] [--rebase|--merge|--ff-only]  ->  c2_sync_pull
#
# Pull fetches and then integrates. By default it only FAST-FORWARDS, so your
# history is never rewritten or merged silently: if the branches have diverged
# it stops and tells you to choose --rebase or --merge. It contacts the network,
# so it authorizes first (confirm, or --yes; no terminal and no --yes exits 2).
# On a conflict it STOPS and prints the next commands — it never auto-aborts.
# It never changes Git config (the strategy is passed on the command line, so
# pull.rebase is left untouched).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_sync_pull_help() {
    cat <<'HELP'
Usage:
  c2 pull [remote] [branch] [--rebase | --merge | --ff-only] [--autostash]

Get the latest commits for the current branch. By default it only
fast-forwards, so your history is never changed silently.

Options:
  --ff-only     Only fast-forward (the default); stop if the branches diverged
  -r, --rebase  Replay your local commits on top of the remote ones
  --merge       Combine both with a merge commit (Git: --no-rebase)
  --autostash   Put local changes aside and bring them back afterwards
  -h, --help    Show this help

Fetching/integrating contacts the network, so C2 asks first. With no terminal
or in --direct mode, pass --yes (before the command) to allow it; otherwise it
exits with a usage error and does not contact the remote.

Examples:
  c2 pull
  c2 pull --rebase
  c2 pull origin main
  c2 --yes pull --rebase

Warnings:
  If your branch and the remote diverged, plain "c2 pull" stops and explains
  the options. On a conflict, pull stops and shows how to finish or cancel.
HELP
}

c2_sync_pull() {
    local strategy="" remote="" branch="" autostash=false

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -r | --rebase) strategy="rebase"; shift ;;
            --merge | --no-rebase) strategy="merge"; shift ;;
            --autostash) autostash=true; shift ;;
            --ff-only) strategy="ff-only"; shift ;;
            -h | --help) c2_sync_pull_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$remote" ]]; then remote="$1"
                    elif [[ -z "$branch" ]]; then branch="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 pull --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 pull --help" ;;
            *)
                if [[ -z "$remote" ]]; then remote="$1"
                elif [[ -z "$branch" ]]; then branch="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 pull --help"; fi
                shift
                ;;
        esac
    done
    [[ -n "$strategy" ]] || strategy="ff-only"

    c2_require_repo
    c2_require_no_operation
    c2_require_branch
    # Git would refuse before fetching, leaving an old FETCH_HEAD behind.
    if [[ -n "$(git ls-files -u 2>/dev/null)" ]]; then
        c2_die "$E_REPO_STATE" "There are unresolved conflicts, so nothing can be pulled." \
            "" "See them:  c2 merge conflicts" "Resolve them, stage them (c2 stage) and commit."
    fi
    local current=""
    current="$(c2_current_branch)"

    # Resolve remote + branch: explicit args, else the configured upstream.
    if [[ -z "$remote" ]]; then
        if ! c2_upstream_parts; then
            c2_die "$E_REPO_STATE" "No upstream is set for '$current'." \
                "" "Set one and push:   c2 push -u origin $current" \
                "Or pull explicitly:  c2 pull <remote> <branch>"
        fi
        remote="$C2_UPSTREAM_REMOTE"
        branch="$C2_UPSTREAM_BRANCH"
        if [[ "$remote" == . ]]; then
            c2_die "$E_REPO_STATE" "The upstream of '$current' is the local branch '$branch', not a remote." \
                "" "Take its commits with:  c2 merge $branch   or   c2 rebase $branch"
        fi
    else
        [[ -n "$branch" ]] || branch="$current"
        if ! git remote get-url "$remote" >/dev/null 2>&1; then
            if [[ -z "$(git remote)" ]]; then
                c2_die "$E_REPO_STATE" "No remotes are configured." \
                    "" "Add one with:  c2 remote add $remote <url>"
            fi
            c2_die "$E_VALIDATION" "Unknown remote: $remote" \
                "" "Configured remotes: $(git remote | tr '\n' ' ')"
        fi
    fi

    c2_require_ref_arg remote "$remote"
    c2_require_ref_arg branch "$branch"

    local -a gargs=(pull)
    case "$strategy" in
        rebase) gargs+=(--rebase) ;;
        merge) gargs+=(--no-rebase) ;;
        ff-only) gargs+=(--ff-only) ;;
    esac
    [[ "$autostash" == true ]] && gargs+=(--autostash)
    # The full name, so that a tag with the same name is never pulled instead.
    if git rev-parse -q --verify "refs/remotes/$remote/$branch" >/dev/null; then
        gargs+=("$remote" "refs/heads/$branch")
    else
        gargs+=("$remote" "$branch")
    fi

    c2_section "Pull"
    c2_kv "Branch" "$current"
    c2_kv "From" "$remote/$branch"
    c2_kv "Strategy" "$strategy"
    c2_kv "Command" "git ${gargs[*]}"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]} (nothing pulled)"
        return 0
    fi

    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Pull $remote/$branch into $current now?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "Pulling contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes pull"
    fi

    local rc=0
    c2_git_non_interactive "${gargs[@]}" || rc=$?
    if ((rc == 0)); then
        c2_success "Pulled $remote/$branch into $current."
        return 0
    fi

    # A conflict leaves a merge or rebase half-done: stop and guide, never abort.
    local op=""
    op="$(c2_operation_in_progress)"
    if [[ -n "$op" ]]; then
        c2_die "$E_REPO_STATE" "Pull stopped with conflicts during the $op." \
            "" "Solve them step by step:  c2 merge conflicts" \
            "Or by hand, then stage them:  c2 stage <files>" \
            "Finish:  c2 $op continue" \
            "Cancel:  c2 $op abort  (restores the state before the pull)"
    fi
    if [[ "$strategy" == "ff-only" ]]; then
        # A fetch empties FETCH_HEAD first, so it resolves only if the fetch worked.
        if git rev-parse -q --verify FETCH_HEAD >/dev/null 2>&1; then
            if ! git merge-base --is-ancestor HEAD FETCH_HEAD &&
                ! git merge-base --is-ancestor FETCH_HEAD HEAD; then
                c2_die "$E_REPO_STATE" "Your branch and $remote/$branch have diverged; a fast-forward is not possible." \
                    "" "Replay your commits on top:  c2 pull --rebase" \
                    "Or merge the two histories:   c2 pull --merge"
            fi
            c2_die "$E_GIT" "Fetched $remote/$branch, but Git could not update your branch (git exit $rc)." \
                "" "Git's message above says why." \
                "If local changes are in the way, commit them or set them aside:  c2 stash create"
        fi
        c2_die "$E_GIT" "Could not fetch $branch from $remote (git exit $rc)." \
            "" "Check the branch name, the remote, your network, and your credentials."
    fi
    c2_die "$E_GIT" "Pull failed (git exit $rc)." \
        "" "Git's message above says why." \
        "Check local changes, the remote, your network, and your credentials."
}
