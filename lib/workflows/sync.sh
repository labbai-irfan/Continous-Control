#!/usr/bin/env bash
# ==============================================================================
# C2 — workflows group | c2 sync  (bring your branch level with its remote)
# Router: c2 sync [remote] [branch] [--rebase|--merge|--ff-only] [--no-push]
#         -> c2_workflows_sync
#
# Sync is a thin orchestrator over the sync OPERATIONS — it calls c2_sync_pull
# then c2_sync_push, and reimplements neither. It authorizes the network ONCE
# (confirm, or --yes; no terminal and no --yes exits 2), then runs the steps:
#
#   1. pull  (SYNC_STRATEGY, fast-forward only unless changed; the flags
#      --rebase / --merge / --ff-only override it for one run)
#   2. push  (normal push; sync never force-pushes)
#
# It stops at the first step that fails and leaves that operation's own guidance
# on screen — a diverged branch or a conflict stops before push, and nothing is
# force-pushed or auto-aborted. It never changes Git config.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module sync pull
c2_load_module sync push

c2_workflows_sync_help() {
    cat <<'HELP'
Usage:
  c2 sync [remote] [branch] [--rebase | --merge | --ff-only] [--no-push]

Bring your current branch level with its remote: pull the remote's commits in,
then push yours. Reuses c2 pull and c2 push, so the same safety rules apply.

Options:
  --ff-only    Pull by fast-forward only; stop if diverged
  --rebase     Pull by replaying your commits on top of the remote ones
  --merge      Pull by merging the two histories
  --no-push    Pull only; do not push afterwards
  -h, --help   Show this help

Without a strategy option, the SYNC_STRATEGY setting decides (ff-only unless you
changed it; see docs/configuration.md).

Syncing contacts the network, so C2 asks once. With no terminal or in --direct
mode, pass --yes (before the command) to allow it; otherwise it exits with a
usage error and contacts nothing.

Examples:
  c2 sync
  c2 sync --rebase
  c2 --yes sync
  c2 --dry-run sync

Warnings:
  May rebase or merge (your choice). NEVER force-pushes. Stops on a conflict or
  a divergence and shows the next command; nothing is aborted for you.
HELP
}

c2_workflows_sync() {
    local strategy="" remote="" branch="" no_push=false

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --rebase) strategy="rebase"; shift ;;
            --merge) strategy="merge"; shift ;;
            --ff-only) strategy="ff-only"; shift ;;
            --no-push) no_push=true; shift ;;
            -h | --help) c2_workflows_sync_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$remote" ]]; then remote="$1"
                    elif [[ -z "$branch" ]]; then branch="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 sync --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 sync --help" ;;
            *)
                if [[ -z "$remote" ]]; then remote="$1"
                elif [[ -z "$branch" ]]; then branch="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 sync --help"; fi
                shift
                ;;
        esac
    done
    [[ -n "$strategy" ]] || strategy="${SYNC_STRATEGY:-ff-only}"

    c2_require_repo
    c2_require_no_operation
    c2_require_branch
    local current=""
    current="$(c2_current_branch)"

    if [[ -z "$remote" ]]; then
        if ! c2_upstream_parts; then
            if [[ "$no_push" == true ]]; then
                c2_die "$E_REPO_STATE" "'$current' is on no remote yet, so there is nothing to pull." \
                    "" "Publish it:  c2 push"
            fi
            # Nothing to pull yet: syncing a new branch means publishing it.
            _c2_sync_offer_publish "$current" sync
            (export ASSUME_YES=true; c2_sync_push -u "$C2_PUBLISH_REMOTE" "$current")
            return $?
        fi
        remote="$C2_UPSTREAM_REMOTE"
        branch="$C2_UPSTREAM_BRANCH"
        if [[ "$remote" == . ]]; then
            c2_die "$E_REPO_STATE" "The upstream of '$current' is the local branch '$branch', not a remote." \
                "" "Publish it as its own branch:  c2 push -u ${DEFAULT_REMOTE:-origin} $current"
        fi
    else
        [[ -n "$branch" ]] || branch="$current"
    fi

    c2_require_ref_arg remote "$remote"
    c2_require_ref_arg branch "$branch"

    c2_section "Sync"
    c2_kv "Branch" "$current"
    c2_kv "With" "$remote/$branch"
    c2_kv "Plan" "pull ($strategy)$([[ "$no_push" == true ]] || echo ', then push')"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would pull ($strategy) from $remote/$branch$([[ "$no_push" == true ]] || echo ', then push') — nothing changed."
        return 0
    fi

    # Authorize the network once; the steps below run without re-prompting.
    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Sync $current with $remote/$branch now?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "Syncing contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes sync"
    fi

    local -a pull_strat=()
    case "$strategy" in
        rebase) pull_strat=(--rebase) ;;
        merge) pull_strat=(--merge) ;;
        ff-only) pull_strat=(--ff-only) ;;
    esac

    # Step 1: pull. Run with ASSUME_YES so the already-authorized operation does
    # not prompt again; a subshell keeps its c2_die from ending this workflow, so
    # we can add a summary line. The git changes it makes persist.
    local rc=0
    (export ASSUME_YES=true; c2_sync_pull "${pull_strat[@]}" "$remote" "$branch") || rc=$?
    if ((rc != 0)); then
        c2_warn "Sync stopped during pull (see the message above); nothing was pushed."
        return "$rc"
    fi

    if [[ "$no_push" == true ]]; then
        c2_success "Synced $current with $remote/$branch (pull only; push skipped)."
        return 0
    fi

    # Step 2: push (normal; sync never force-pushes).
    rc=0
    (export ASSUME_YES=true; c2_sync_push "$remote" "$branch") || rc=$?
    if ((rc != 0)); then
        c2_warn "Sync pulled successfully but the push failed (see the message above)."
        return "$rc"
    fi

    c2_success "Synced $current with $remote/$branch."
}
