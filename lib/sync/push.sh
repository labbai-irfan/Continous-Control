#!/usr/bin/env bash
# ==============================================================================
# C2 — sync group | c2 push  (publish local commits to a remote)
# Router: c2 push [remote] [branch] [-u] [--force] [--tags]  ->  c2_sync_push
#
# Push publishes commits. It is SAFE BY DEFAULT:
#   - never a plain `git push --force`; --force maps to --force-with-lease, which
#     refuses if the remote moved in a way you have not seen;
#   - a force push always goes through c2_confirm_force (type the branch name),
#     with an extra warning on a PROTECTED_BRANCHES branch;
#   - a normal push that is rejected (the remote has commits you lack) STOPS and
#     tells you to pull first — it never force-pushes on your behalf;
#   - with no upstream it refuses and shows how to set one (-u);
#   - it contacts the network, so it authorizes first (confirm, or --yes; no
#     terminal and no --yes exits 2 for a normal push).
# It never changes Git config.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_sync_push_help() {
    cat <<'HELP'
Usage:
  c2 push [remote] [branch] [-u] [--force] [--tags] [options]
  c2 push [remote] --delete <branch or tag>

Publish the commits on your current branch to a remote.

Options:
  -u, --set-upstream  Set the upstream while pushing (first push of a branch)
  -f, --force         Overwrite the remote branch (uses --force-with-lease and
                      asks you to type the branch name; refuses if the remote
                      moved unexpectedly). Never a plain --force.
                      --force-with-lease is the same here
  --tags              Also push tags
  --follow-tags       Also push the tags that belong to these commits
  --all               Push every local branch
  -d, --delete        Delete a branch or tag on the remote (type its name to confirm)
  --no-verify         Skip the pre-push hook
  -n, --dry-run       Only show what would be pushed
  -h, --help          Show this help

Pushing contacts the network, so C2 asks first. With no terminal or in --direct
mode, pass --yes (before the command) to allow a normal push; a force push
always requires its own confirmation (or --yes).

Examples:
  c2 push
  c2 push -u origin main          # first push of a new branch
  c2 --yes push                   # no prompt (CI)
  c2 push --force                 # overwrite (force-with-lease, confirmed)
  c2 push origin --delete old     # delete the branch "old" on origin

Warnings:
  A force push can discard commits other people rely on. Prefer c2 pull --rebase
  then a normal push. Force-pushing a protected branch warns you first.
  A branch is never pushed onto a protected branch with a different name.
HELP
}

# _c2_sync_offer_publish BRANCH COMMAND: BRANCH is on no remote yet. On a terminal,
# offer to publish it and set C2_PUBLISH_REMOTE; otherwise stop and say how.
C2_PUBLISH_REMOTE=""
_c2_sync_offer_publish() {
    local branch="$1" command="$2" remote="${DEFAULT_REMOTE:-origin}" names=""
    C2_PUBLISH_REMOTE=""
    names="$(git remote)"
    if [[ -z "$names" ]]; then
        c2_die "$E_REPO_STATE" "This repository has no remote, so there is nowhere to send '$branch'." \
            "" "Create an empty repository on GitHub or elsewhere, then connect it:" \
            "  c2 remote add $remote <url>" "  c2 push -u $remote $branch"
    fi
    if ! git remote get-url "$remote" >/dev/null 2>&1 && [[ "$names" != *$'\n'* ]]; then remote="$names"; fi
    if git remote get-url "$remote" >/dev/null 2>&1 && c2_interaction_may_prompt &&
        ! c2_is_dry_run && ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_confirm_or_cancel "'$branch' is not on $remote yet. Publish it now?" "Y"
        C2_PUBLISH_REMOTE="$remote"
        return 0
    fi
    c2_die "$E_REPO_STATE" "No upstream on a remote is set for '$branch'." \
        "" "Publish and set it:  c2 push -u $remote $branch" \
        "Or name them:        c2 $command <remote> <branch>"
}

# _c2_sync_push_delete REMOTE NAME [OPTION...]: delete a branch or tag on the remote.
_c2_sync_push_delete() {
    local remote="$1" name="$2" w="" warn=""
    shift 2
    c2_require_repo
    c2_require_ref_arg remote "$remote"
    c2_require_ref_arg branch "$name"
    git remote get-url "$remote" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "Unknown remote: $remote" "" "List them with:  c2 remote list"

    warn="This deletes '$name' on $remote for everybody."
    for w in ${PROTECTED_BRANCHES:-}; do
        if [[ "$w" == "$name" ]]; then warn+="  '$name' is a PROTECTED branch."; fi
    done
    local -a gargs=(push "$@" "$remote" --delete "$name")
    c2_section "Delete on the remote"
    c2_kv "Remote" "$remote"
    c2_kv "Delete" "$name"
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]} (nothing deleted)"
        return 0
    fi
    c2_confirm_force "$warn" "$(c2_format_cmd git "${gargs[@]}")" "$name"
    c2_git_non_interactive "${gargs[@]}" ||
        c2_die "$E_GIT" "'$name' was not deleted (see above)." \
            "" "Check the name (c2 branch list --remote), your network and your access."
    c2_success "Deleted '$name' on $remote. Your local branch or tag is still here."
}

c2_sync_push() {
    local force=false publish=false setup=false tags=false remote="" branch="" delete=false all=false
    local DRY_RUN="${DRY_RUN:-false}"
    local -a extra=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -f | --force | --force-with-lease) force=true; shift ;;
            -d | --delete) delete=true; shift ;;
            --all) all=true; shift ;;
            --follow-tags | --no-verify) extra+=("$1"); shift ;;
            -n | --dry-run) DRY_RUN=true; shift ;;
            -u | --set-upstream) setup=true; shift ;;
            --tags) tags=true; shift ;;
            -h | --help) c2_sync_push_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$remote" ]]; then remote="$1"
                    elif [[ -z "$branch" ]]; then branch="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 push --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 push --help" ;;
            *)
                if [[ -z "$remote" ]]; then remote="$1"
                elif [[ -z "$branch" ]]; then branch="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 push --help"; fi
                shift
                ;;
        esac
    done

    if [[ "$delete" == true ]]; then
        if [[ "$force$setup$tags$all" == *true* ]]; then
            c2_die "$E_USAGE" "Use --delete on its own." "Use: c2 push origin --delete <name>"
        fi
        # "c2 push --delete old": one word is the name, not the remote.
        if [[ -n "$remote" && -z "$branch" ]]; then branch="$remote"; remote="${DEFAULT_REMOTE:-origin}"; fi
        [[ -n "$branch" ]] || c2_die "$E_USAGE" "Name the branch or tag to delete." "Use: c2 push origin --delete <name>"
        _c2_sync_push_delete "$remote" "$branch" "${extra[@]+"${extra[@]}"}"
        return 0
    fi
    # "git push origin HEAD" means the current branch, not a branch called HEAD.
    if [[ "$branch" == HEAD ]]; then branch=""; fi
    if [[ "$all" == true && -n "$branch" ]]; then
        c2_die "$E_USAGE" "--all pushes every branch, so do not name one." "Use: c2 push --all [remote]"
    fi

    c2_require_repo
    c2_require_no_operation
    if [[ "$all" == true ]]; then
        : "${remote:=${DEFAULT_REMOTE:-origin}}"
        branch=all
    else
        c2_require_branch
    fi
    local current=""
    current="$(c2_current_branch)"

    # Resolve remote + branch: explicit args, else the upstream. With no upstream
    # a normal push refuses; -u names DEFAULT_REMOTE and the current branch.
    if [[ -z "$remote" ]]; then
        if c2_upstream_parts && [[ "$C2_UPSTREAM_REMOTE" != . ]]; then
            remote="$C2_UPSTREAM_REMOTE"
            branch="$C2_UPSTREAM_BRANCH"
        elif [[ "$setup" == true ]]; then
            remote="${DEFAULT_REMOTE:-origin}"
            branch="$current"
        else
            _c2_sync_offer_publish "$current" push
            remote="$C2_PUBLISH_REMOTE"
            branch="$current"
            setup=true
            publish=true
        fi
    else
        [[ -n "$branch" ]] || branch="$current"
    fi

    if ! git remote get-url "$remote" >/dev/null 2>&1; then
        if [[ -z "$(git remote)" ]]; then
            c2_die "$E_REPO_STATE" "No remotes are configured." \
                "" "Add one with:  c2 remote add $remote <url>"
        fi
        c2_die "$E_VALIDATION" "Unknown remote: $remote" \
            "" "Configured remotes: $(git remote | tr '\n' ' ')"
    fi

    c2_require_ref_arg remote "$remote"
    c2_require_ref_arg branch "$branch"
    c2_require_ref_arg branch "$current"

    local protected=false w=""
    for w in ${PROTECTED_BRANCHES:-}; do [[ "$w" == "$branch" ]] && protected=true; done
    if [[ "$all" == true ]]; then
        [[ -n "$(git for-each-ref --count=1 refs/heads)" ]] || c2_die "$E_REPO_STATE" "There are no branches to push."
        current="all branches"
    fi

    # Full names: a bare <name> pushes the LOCAL branch or tag called <name>, which
    # is not always the current branch. Name both sides when they differ.
    local refspec="refs/heads/$current"
    # Not "--all": Git does not take that together with --tags.
    if [[ "$all" == true ]]; then
        refspec="refs/heads/*:refs/heads/*"
    elif [[ "$branch" != "$current" ]]; then
        # Typical cause: a branch started from origin/main tracks main. Never put
        # its commits on a protected branch as a side effect.
        if [[ "$protected" == true ]]; then
            c2_die "$E_REPO_STATE" "Refusing to push '$current' onto the protected branch $remote/$branch." \
                "" "Publish it as its own branch:  c2 push -u $remote $current" \
                "To update $branch, switch to it and merge first:  c2 switch $branch"
        fi
        refspec="refs/heads/$current:refs/heads/$branch"
    fi

    local -a gargs=(push)
    [[ "$setup" == true ]] && gargs+=(--set-upstream)
    [[ "$force" == true ]] && gargs+=(--force-with-lease)
    [[ "$tags" == true ]] && gargs+=(--tags)
    gargs+=("${extra[@]+"${extra[@]}"}" "$remote" "$refspec")
    local to="$remote/$branch"
    if [[ "$all" == true ]]; then to="$remote"; fi

    c2_section "Push"
    c2_kv "Branch" "$current"
    c2_kv "To" "$to"
    c2_kv "Mode" "$([[ "$force" == true ]] && echo 'force (with lease)' || echo normal)"
    c2_kv "Command" "git ${gargs[*]}"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]} (nothing pushed)"
        return 0
    fi

    # Authorize. A force push always uses the strong, type-the-branch-name
    # confirmation; a normal push uses the network gate (confirm, or --yes).
    if [[ "$force" == true ]]; then
        local warn="Force-pushing rewrites $to and can discard commits other people rely on."
        [[ "$protected" == true ]] && warn="$warn  '$branch' is a PROTECTED branch."
        c2_confirm_force "$warn" "$(c2_format_cmd git "${gargs[@]}")" "$branch"
    elif [[ "$publish" == true ]]; then
        : # already asked above
    elif c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Push $current to $to now?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "Pushing contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes push"
    fi

    local rc=0
    c2_git_non_interactive "${gargs[@]}" || rc=$?
    if ((rc == 0)); then
        c2_success "Pushed $current to $to."
        return 0
    fi

    # The usual cause is a non-fast-forward rejection: the remote has commits you
    # do not have. Never force on the user's behalf — guide them.
    if [[ "$force" != true ]]; then
        c2_die "$E_GIT" "Push rejected or failed (git exit $rc)." \
            "" "If the remote has new commits, integrate them first:  c2 pull --rebase" \
            "Then push again:  c2 push" \
            "To overwrite the remote on purpose:  c2 push --force" \
            "(Otherwise check the remote URL, your network, and your credentials.)"
    fi
    c2_die "$E_GIT" "Force push failed (git exit $rc)." \
        "" "--force-with-lease refuses when the remote moved unexpectedly." \
        "Run c2 fetch, review the remote, then try again."
}
