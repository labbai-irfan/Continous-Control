#!/usr/bin/env bash
# ==============================================================================
# C2 — status | collect (repository facts)
# File: lib/status/collect.sh
# Load: c2_load_module status collect
#
# c2_status_collect   checks this is a work tree, reads `git status` once through
# lib/changes/files.sh, then adds the facts `git status` does not carry: root,
# HEAD, operations in progress, and the relation to the upstream.
#
# Result store: _C2_STATUS_* here; the change records and counts are _C2_CHANGES_*.
# Unknown stays unknown: a relation that cannot be known is "unknown", never 0.
#
# READ-ONLY: no write, no fetch, no network, no `.c2/config`. `git status` runs
# with GIT_OPTIONAL_LOCKS=0 (see lib/changes/files.sh).
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_STATUS_COLLECT_LOADED:-}" ]]; then return 0; fi
_C2_STATUS_COLLECT_LOADED=1

c2_load_module changes files

_C2_STATUS_ROOT=""
_C2_STATUS_GIT_DIR=""
_C2_STATUS_HAS_COMMIT=false
_C2_STATUS_HEAD_FULL=""
_C2_STATUS_HEAD_SHORT=""
_C2_STATUS_OPS=""          # newline-separated names from c2_operations_in_progress
_C2_STATUS_HAS_REMOTE=false
_C2_STATUS_RELATION=""     # up_to_date | ahead | behind | diverged | unknown
_C2_STATUS_RELATION_TEXT=""

# ==============================================================================
# SNAPSHOT: repository facts that `git status` does not carry
# ==============================================================================

# Exits E_REPO_STATE for "not a repository" and for a bare repository (which
# has no working tree), E_GIT when Git cannot read the repository at all.
_c2_status_require_work_tree() {
    local git_dir="" bare="" inside="" rc=0

    c2_repo_identity git_dir bare inside || rc=$?
    if ((rc == 2)); then
        c2_require_repo # prints the usual guidance and exits E_REPO_STATE
    elif ((rc != 0)); then
        c2_die "$E_GIT" "Git could not read this repository." \
            "" "$(c2_redact "$C2_REPO_IDENTITY_ERR")" "" "Nothing was changed."
    fi
    _C2_STATUS_GIT_DIR="$git_dir"

    if [[ "$bare" == true ]]; then
        c2_die "$E_REPO_STATE" "This is a bare repository." \
            "" "A bare repository has no working tree, so there are no changes to show." \
            "Run c2 status inside a checkout of the project."
    fi
    if [[ "$inside" != true ]]; then
        c2_require_repo # inside the .git folder: same guidance as elsewhere
    fi
}

_c2_status_snapshot() {
    _C2_STATUS_ROOT="$(c2_repo_root)"
    _C2_STATUS_HAS_COMMIT=false
    _C2_STATUS_HEAD_FULL=""
    _C2_STATUS_HEAD_SHORT=""

    # `git status --branch` already told us whether the branch is unborn.
    if [[ "$_C2_CHANGES_INITIAL" != true ]]; then
        _C2_STATUS_HEAD_FULL="$(git rev-parse --verify --quiet HEAD 2>/dev/null)" || _C2_STATUS_HEAD_FULL=""
        if [[ -n "$_C2_STATUS_HEAD_FULL" ]]; then
            _C2_STATUS_HAS_COMMIT=true
            _C2_STATUS_HEAD_SHORT="$(c2_head_short)"
        fi
    fi

    _C2_STATUS_OPS="$(c2_operations_in_progress "$_C2_STATUS_GIT_DIR")"

    _C2_STATUS_HAS_REMOTE=false
    if [[ -n "$(git remote 2>/dev/null)" ]]; then _C2_STATUS_HAS_REMOTE=true; fi

    # Relation to the upstream. Unknown stays unknown: never reported as 0.
    _C2_STATUS_RELATION="unknown"
    if [[ "$_C2_CHANGES_DETACHED" == true ]]; then
        _C2_STATUS_RELATION_TEXT="Unknown (HEAD is detached)"
    elif [[ -z "$_C2_CHANGES_UPSTREAM" ]]; then
        _C2_STATUS_RELATION_TEXT="Unknown (no upstream configured)"
    elif [[ "$_C2_CHANGES_UPSTREAM_GONE" == true ]]; then
        _C2_STATUS_RELATION_TEXT="Unknown (the upstream branch no longer exists)"
    elif [[ -z "$_C2_CHANGES_AHEAD" || -z "$_C2_CHANGES_BEHIND" ]]; then
        _C2_STATUS_RELATION_TEXT="Unknown (counts could not be read)"
    else
        if ((_C2_CHANGES_AHEAD == 0 && _C2_CHANGES_BEHIND == 0)); then
            _C2_STATUS_RELATION="up_to_date"
            _C2_STATUS_RELATION_TEXT="Up to date"
        elif ((_C2_CHANGES_AHEAD > 0 && _C2_CHANGES_BEHIND > 0)); then
            _C2_STATUS_RELATION="diverged"
            _C2_STATUS_RELATION_TEXT="Ahead ${_C2_CHANGES_AHEAD}, behind ${_C2_CHANGES_BEHIND} (diverged)"
        elif ((_C2_CHANGES_AHEAD > 0)); then
            _C2_STATUS_RELATION="ahead"
            _C2_STATUS_RELATION_TEXT="Ahead ${_C2_CHANGES_AHEAD}, behind 0"
        else
            _C2_STATUS_RELATION="behind"
            _C2_STATUS_RELATION_TEXT="Ahead 0, behind ${_C2_CHANGES_BEHIND}"
        fi
    fi
}

# Everything the renderers need, or an exit: E_REPO_STATE (not a repository, or
# a bare one), E_GIT (Git cannot read the status).
c2_status_collect() {
    _c2_status_require_work_tree
    _c2_changes_collect_or_die
    _c2_status_snapshot
}
