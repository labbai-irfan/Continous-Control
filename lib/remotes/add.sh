#!/usr/bin/env bash
# ==============================================================================
# C2 — remotes group | c2 remote add
# Router: c2 remote add <name> <url>  ->  c2_remotes_add
# Adds a remote after a basic name check. The URL is not fetched here; Git
# validates it on the first fetch/pull/push.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_remotes_add_help() {
    cat <<'HELP'
Usage:
  c2 remote add <name> <url>

Add a remote.

Options:
  -h, --help  Show this help

Examples:
  c2 remote add origin git@github.com:owner/repo.git
  c2 remote add upstream https://github.com/original/repo.git

Warnings:
  A URL containing a password is stored in plain text. Prefer SSH URLs.
HELP
}

c2_remotes_add() {
    local name="" url=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_remotes_add_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$name" ]]; then name="$1"; elif [[ -z "$url" ]]; then url="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 remote add --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 remote add --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"; elif [[ -z "$url" ]]; then url="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 remote add --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$name" && -n "$url" ]] || c2_die "$E_USAGE" "A name and a URL are required." \
        "Use: c2 remote add <name> <url>"
    [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]] ||
        c2_die "$E_VALIDATION" "Invalid remote name: $name" "" "Use letters, digits, '.', '_', '-'."

    c2_require_repo
    if git remote get-url "$name" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "A remote named '$name' already exists." \
            "" "Change its URL with:  c2 remote update $name <url>"
    fi

    c2_git remote add "$name" "$url"
    c2_is_dry_run || c2_success "Added remote '$name' -> $(c2_redact_url "$url")."
}
