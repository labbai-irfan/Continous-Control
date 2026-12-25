#!/usr/bin/env bash
# ==============================================================================
# C2 — hooks group | c2 hooks status  (read-only)
# Router: c2 hooks status  ->  c2_hooks_status
# Shows which of the standard hooks are installed, executable, c2-managed, or
# disabled. Reads .git/hooks; never changes anything.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# The hooks C2 ships templates for.
_C2_HOOK_NAMES="pre-commit commit-msg pre-push"

c2_hooks_status_help() {
    cat <<'HELP'
Usage:
  c2 hooks status

Show which hooks are installed, executable, managed by c2 or disabled.

Options:
  -h, --help  Show this help

Examples:
  c2 hooks status

Warnings:
  None (read-only).
HELP
}

c2_hooks_status() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_hooks_status_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 hooks status --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 hooks status --help" ;;
        esac
    done

    c2_require_repo
    local hooksdir=""
    hooksdir="$(git rev-parse --git-path hooks 2>/dev/null)"

    c2_section "Hooks"
    local name="" active="" disabled=""
    for name in $_C2_HOOK_NAMES; do
        active="$hooksdir/$name"
        disabled="$hooksdir/$name.disabled"
        if [[ -f "$active" ]]; then
            local managed="no" exe="no"
            grep -q 'managed-by: c2' "$active" 2>/dev/null && managed="yes"
            [[ -x "$active" ]] && exe="yes"
            c2_kv "$name" "installed  (executable: $exe, c2-managed: $managed)"
        elif [[ -f "$disabled" ]]; then
            c2_kv "$name" "disabled  (kept as $name.disabled)"
        else
            c2_kv "$name" "not installed"
        fi
    done
    c2_info "Install:  c2 hooks install --all     Skip once:  git commit --no-verify"
}
