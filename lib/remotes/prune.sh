#!/usr/bin/env bash
# ==============================================================================
# C2 — remotes group | c2 remote prune  (forget branches deleted on the server)
# Router: c2 remote prune  ->  c2_remotes_prune
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_remotes_prune_help() {
    cat <<'HELP'
Usage:
  c2 remote prune [name]

Forget remote branches that were deleted on the server, such as origin/old-feature.
Your own branches stay.

Options:
  -h, --help  Show this help

Examples:
  c2 remote prune
  c2 remote prune upstream

Warnings:
  Contacts the network, so it asks first; without a terminal pass --yes.
HELP
}

c2_remotes_prune() {
    local name=""
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_remotes_prune_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 remote prune --help" ;;
            *)
                [[ -z "$name" ]] || c2_die "$E_USAGE" "One remote at a time: unexpected '$1'." "Run: c2 remote prune --help"
                name="$1"
                shift
                ;;
        esac
    done
    [[ -n "$name" ]] || name="${DEFAULT_REMOTE:-origin}"
    c2_require_repo
    git remote get-url "$name" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such remote: $name" "" "List them with:  c2 remote list"
    if c2_is_dry_run; then c2_info "[dry-run] Would run: git remote prune $name"; return 0; fi
    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Ask $name which branches were deleted, and forget those?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "This contacts the network, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes remote prune $name"
    fi
    c2_git_non_interactive remote prune "$name" ||
        c2_die "$E_GIT" "Could not ask $name." "" "Check the remote URL, your network, and your credentials."
    c2_success "The list of branches on $name is up to date."
}
