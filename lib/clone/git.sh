#!/usr/bin/env bash
# ==============================================================================
# C2 — clone support | git
# File: lib/clone/git.sh
# Load: c2_load_module clone git
# API: c2_clone_git <url> <dest> [branch] [depth]
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_CLONE_GIT_LOADED:-}" ]]; then return 0; fi
_C2_CLONE_GIT_LOADED=1

c2_clone_git() {
    local url="${1:-}" dest="${2:-}" branch="${3:-}" depth="${4:-}"
    local -a args=(clone)

    c2_require_arg "Repository URL" "$url"
    c2_require_arg "Destination" "$dest"

    if [[ -n "$branch" ]]; then
        c2_require_ref_arg branch "$branch"
        args+=(--branch "$branch")
    fi
    if [[ -n "$depth" && "$depth" =~ ^[1-9][0-9]*$ ]]; then
        args+=(--depth "$depth")
    fi
    args+=(-- "$url" "$dest")

    # The core runner already logs the command, honours --dry-run and shows the
    # spinner or progress bar (PROGRESS_STYLE). It returns Git's status so the
    # workflow can report the failure itself.
    c2_git_try "${args[@]}"
}