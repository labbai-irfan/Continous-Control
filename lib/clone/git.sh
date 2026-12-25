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

# More options for git clone, set by the command line.
C2_CLONE_GIT_OPTIONS=()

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
    args+=("${C2_CLONE_GIT_OPTIONS[@]+"${C2_CLONE_GIT_OPTIONS[@]}"}" -- "$url" "$dest")

    # The core runner logs the command and honours --dry-run. Git shows its own
    # progress. The status is returned so the workflow can report the failure.
    c2_git_progress_args "${args[@]}"
    c2_run_redacted c2_git_try "${C2_GIT_ARGS[@]}"
}