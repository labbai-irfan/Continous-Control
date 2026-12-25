#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | shared helpers (a library, not a command)
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# _c2_branches_worktree_of BRANCH: print the worktree that has BRANCH checked
# out; return 1 when none has.
_c2_branches_worktree_of() {
    local line="" path=""
    while IFS= read -r line; do
        case "$line" in
            "worktree "*) path="${line#worktree }" ;;
            "branch refs/heads/$1") printf '%s' "$path"; return 0 ;;
        esac
    done < <(git worktree list --porcelain 2>/dev/null)
    return 1
}
