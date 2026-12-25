#!/usr/bin/env bash
# ==============================================================================
# C2 — repository | info
# File: lib/repository/info.sh
#
# USER COMMAND
#   c2 info [--verbose] [--json]      (also: c2 repository info)
#
# WHAT IT DOES
#   Answers "what is this repository?": its identity and location, the current
#   revision, the latest commit, the configured remotes and a few cheap counts.
#   It does not report working-tree state (c2 status) or environment health
#   (c2 doctor), and it needs no .c2/config.
#
# ORDER OF WORK
#   1. Parse options.                4. Collect remotes (local config only).
#   2. Detect the repository.        5. Collect the statistics.
#   3. Collect revision and commit.  6. Print text or JSON.
#
# READ-ONLY
#   Only local, read-only Git queries run: rev-parse, symbolic-ref, log -1,
#   remote get-url, config --get-all, for-each-ref, show-ref, rev-list. Nothing
#   is written, nothing contacts a remote, no project code runs, and the index
#   is never refreshed (no `git status`).
#
# RESULT STORE
#   Everything is collected into _C2_INFO_* variables first. An EMPTY value
#   means "unavailable", never "zero" and never an invented default.
#
# EXIT STATUS
#   0            success (an optional detail that could not be read is reported
#                as unavailable and does not fail the command)
#   E_USAGE      unknown option or unexpected argument
#   E_DEPENDENCY Git is not installed
#   E_REPO_STATE not inside a Git repository
#   E_GIT        Git failed for another reason (permissions, corrupt metadata)
#
# REMOTE URLS
#   Credentials are never printed: see c2_redact_url (lib/core/logger.sh).
#
# FILES
#   lib/repository/info.sh   this file: options, order of work, exit status
#   lib/info/collect.sh      reads the facts from Git (read-only)
#   lib/info/render.sh       prints them as text or JSON
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_REPOSITORY_INFO_LOADED:-}" ]]; then return 0; fi
_C2_REPOSITORY_INFO_LOADED=1

# ==============================================================================
# HELP
# ==============================================================================

c2_repository_info_help() {
    cat <<'HELP'
Usage:
  c2 info [options]

Show what this repository is: where it lives, its current branch and commit,
the configured remotes, and the number of commits, tags and stashes.

It does not show changed files (use c2 status) or check your setup
(use c2 doctor). It never changes anything and never uses the network.

Options:
  -v, --verbose  Add the full commit id, paths, repository flags and notes
  --json         Print everything as one JSON object on stdout
  -h, --help     Show this help

What the numbers mean:
  Commits  commits reachable from HEAD, local branches, tags and remote-tracking
           branches that exist in this repository. In a shallow clone this is
           the local history only.
  Tags     local tags (refs/tags)
  Stashes  local stash entries

Remote URLs come from your local Git configuration. Credentials inside a URL
(user:password@, tokens) are replaced by *** and are never printed.

Exit status: 0 on success; 2 for a bad option; 3 if Git is missing;
5 if Git cannot read the repository; 8 if this is not a Git repository.

Examples:
  c2 info
  c2 info --verbose
  c2 info --json
HELP
}


# The work is split like the other multi-file commands (lib/info/README.md).
c2_load_module info collect
c2_load_module info render

C2_INFO_OPT_VERBOSE=false
C2_INFO_OPT_JSON=false

# ==============================================================================
# COMMAND
# ==============================================================================

c2_repository_info() {
    # Many small Git reads: never animate them.
    local SHOW_SPINNER=false
    local arg=""

    C2_INFO_OPT_VERBOSE=false
    C2_INFO_OPT_JSON=false
    # `c2 -v info` (global flag) also asks for detail.
    if [[ "${LOG_LEVEL:-}" == "debug" ]]; then
        C2_INFO_OPT_VERBOSE=true
    fi

    while [[ $# -gt 0 ]]; do
        arg="$1"
        shift
        case "$arg" in
            -h | --help)
                c2_repository_info_help
                return 0
                ;;
            -v | --verbose) C2_INFO_OPT_VERBOSE=true ;;
            --json) C2_INFO_OPT_JSON=true ;;
            --)
                if [[ $# -gt 0 ]]; then
                    c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 info --help"
                fi
                ;;
            -*) c2_die_unknown_option "$arg" "c2 info --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $arg" "Run: c2 info --help" ;;
        esac
    done

    c2_require_command git \
        "macOS: brew install git" \
        "Debian/Ubuntu/WSL: sudo apt install git" \
        "Windows: winget install --id Git.Git"

    c2_info_collect

    if [[ "$C2_INFO_OPT_JSON" == true ]]; then
        c2_info_print_json
    else
        c2_info_print_text
    fi
    c2_info_print_warnings
    return 0
}
