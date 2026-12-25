#!/usr/bin/env bash
# ==============================================================================
# C2 — github group | c2 github auth [status | login | logout | setup-git]
# Router: c2 github auth  ->  c2_github_auth
#
# A thin layer over `gh auth`. Logging in is gh's own flow; C2 never sees, asks
# for or prints a token. logout and setup-git ask first (setup-git changes the
# global Git configuration).
#
# Exit codes: 0; 2 usage, login without a terminal, or logout / setup-git without
# a terminal and --yes; 3 gh missing; 6 not logged in, or gh failed; 7 declined.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_github_auth_help() {
    cat <<'HELP'
Usage:
  c2 github auth [status | login | logout | setup-git]

Check or manage your GitHub CLI login. You log in through gh's own
browser flow; c2 never asks you to paste a token.

Actions:
  status      Show who is logged in (default); exit 6 when nobody is
  login       Log in (needs a terminal)
  logout      Log out (asks first)
  setup-git   Let git use your gh login for GitHub (asks first; changes your
              global Git configuration)

Options:
  -h, --help  Show this help

Examples:
  c2 github auth            # show login status
  c2 github auth login
  c2 github auth setup-git  # let git use your gh login

Warnings:
  Requires the GitHub CLI (gh).
HELP
}

c2_github_auth() {
    local action=""
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_github_auth_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 github auth --help" ;;
            *)
                [[ -z "$action" ]] || c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 github auth --help"
                action="$1"
                shift
                ;;
        esac
    done
    case "${action:=status}" in
        status | login | logout | setup-git) ;;
        *) c2_die "$E_USAGE" "Unknown action: $action" "Use: status, login, logout or setup-git" ;;
    esac

    c2_gh_require --no-auth
    # gh may ask questions here; a spinner would draw over them.
    # shellcheck disable=SC2034 # read by c2_run
    local SHOW_SPINNER=false

    case "$action" in
        status)
            c2_run_read gh auth status ||
                c2_die "$E_GITHUB" "Not logged in to GitHub, or the login has a problem (see above)." \
                    "" "Log in with:  c2 github auth login"
            return 0
            ;;
        login)
            if ! c2_is_dry_run && ! c2_interaction_may_prompt; then
                c2_die "$E_USAGE" "Logging in needs a terminal." \
                    "" "In scripts and CI, set the GH_TOKEN environment variable instead; gh reads it."
            fi
            ;;
        logout | setup-git)
            if ! c2_is_dry_run && ! c2_interaction_may_prompt && ! c2_is_true "${ASSUME_YES:-false}"; then
                c2_die "$E_USAGE" "This needs a confirmation, and there is no terminal to ask." \
                    "" "Re-run allowing it (the flag goes before the command):  c2 --yes github auth $action"
            fi
            ;;&
        logout) c2_confirm_or_cancel "Log out of GitHub on this computer?" "N" ;;
        setup-git) c2_confirm_or_cancel "Let git use your gh login? This changes your global Git configuration." "Y" ;;
    esac

    c2_run gh auth "$action" || c2_die "$E_GITHUB" "gh auth $action did not finish (see above)."
    if c2_is_dry_run; then return 0; fi
    case "$action" in
        login) c2_success "Logged in to GitHub." ;;
        logout) c2_success "Logged out of GitHub." ;;
        setup-git) c2_success "git now uses your gh login for GitHub." ;;
    esac
}
