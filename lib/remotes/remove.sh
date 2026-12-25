#!/usr/bin/env bash
# ==============================================================================
# C2 — remotes group | c2 remote remove  (DESTRUCTIVE: removes config)
# Router: c2 remote remove <name>  ->  c2_remotes_remove
# Removes a remote and its remote-tracking refs after confirmation. No commits
# are lost; branches that tracked it lose their upstream.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_remotes_remove_help() {
    cat <<'HELP'
Usage:
  c2 remote remove <name>

Remove a remote and its remote-tracking branches.

Options:
  -h, --help  Show this help

Examples:
  c2 remote remove upstream

Warnings:
  Asks first. Branches tracking this remote lose their upstream. No commits are
  lost, and you can add the remote back at any time.
HELP
}

c2_remotes_remove() {
    local name=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_remotes_remove_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && name="$1"; break ;;
            -*) c2_die_unknown_option "$1" "c2 remote remove --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"
                else c2_die "$E_USAGE" "Remove one remote at a time: unexpected '$1'." \
                    "Run: c2 remote remove --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$name" ]] || c2_die "$E_USAGE" "A remote name is required." "Use: c2 remote remove <name>"
    c2_require_repo
    git remote get-url "$name" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such remote: $name" "" "List them with:  c2 remote list"

    c2_section "Remove remote"
    c2_kv "Remote" "$name"
    c2_kv "URL" "$(c2_redact_url "$(git remote get-url "$name" 2>/dev/null || true)")"

    c2_confirm_destructive "Remove remote '$name' and its remote-tracking branches." \
        "$(c2_format_cmd git remote remove "$name")"
    if c2_is_dry_run; then c2_info "[dry-run] Would run: git remote remove $name"; return 0; fi

    c2_git remote remove "$name"
    c2_success "Removed remote '$name'. (Re-add it with:  c2 remote add $name <url>)"
}
