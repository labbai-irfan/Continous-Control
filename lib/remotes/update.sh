#!/usr/bin/env bash
# ==============================================================================
# C2 — remotes group | c2 remote update  (change a remote's URL)
# Router: c2 remote update <name> <new-url>  ->  c2_remotes_update
# Changes where a remote points, after confirmation. (To download updates, use
# c2 fetch; this command only edits the URL.)
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_remotes_update_help() {
    cat <<'HELP'
Usage:
  c2 remote update <name> <new-url>

Change where a remote points. Asks before changing it.

Options:
  -h, --help  Show this help

Examples:
  c2 remote update origin git@github.com:owner/new-repo.git

Note:
  To download updates from a remote, use  c2 fetch  (this only edits the URL).

Warnings:
  A URL containing a password is stored in plain text. Prefer SSH URLs.
HELP
}

c2_remotes_update() {
    local name="" url=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_remotes_update_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$name" ]]; then name="$1"; elif [[ -z "$url" ]]; then url="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 remote update --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 remote update --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"; elif [[ -z "$url" ]]; then url="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 remote update --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$name" ]] || c2_die "$E_USAGE" "A remote name is required." "Use: c2 remote update <name> <new-url>"
    if [[ -z "$url" ]]; then
        c2_die "$E_USAGE" "A new URL is required." \
            "" "To download updates, use:  c2 fetch${name:+ $name}" \
            "To change the URL, pass it:  c2 remote update $name <new-url>"
    fi

    c2_require_repo
    local old=""
    old="$(git remote get-url "$name" 2>/dev/null)" ||
        c2_die "$E_VALIDATION" "No such remote: $name" "" "List them with:  c2 remote list"

    c2_section "Update remote"
    c2_kv "Remote" "$name"
    c2_kv "From" "$(c2_redact_url "$old")"
    c2_kv "To" "$(c2_redact_url "$url")"

    c2_confirm_or_cancel "Change the URL of '$name'?" "Y"
    if c2_is_dry_run; then c2_info "[dry-run] Would run: git remote set-url $name <url>"; return 0; fi

    c2_git remote set-url "$name" "$url"
    c2_success "Updated remote '$name' -> $(c2_redact_url "$url")."
}
