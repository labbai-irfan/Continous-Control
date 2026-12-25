#!/usr/bin/env bash
# ==============================================================================
# C2 — clone support | ui
# File: lib/clone/ui.sh
# Load: c2_load_module clone ui
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_CLONE_UI_LOADED:-}" ]]; then return 0; fi
_C2_CLONE_UI_LOADED=1

C2_CLONE_LAST_ERROR=""

c2_clone_error() {
    local kind="${1:-general}" detail="${2:-}"
    C2_CLONE_LAST_ERROR="$kind"
    case "$kind" in
        invalid_url|empty_url)
            c2_error "C2 could not use that repository URL."
            ;;
        auth_failed)
            c2_error "C2 could not access the repository (authentication)."
            printf '  • Try SSH or a personal access token\n' >&2
            printf '  • Or sign in: c2 github auth   (when available)\n' >&2
            ;;
        not_found)
            c2_error "Repository not found."
            ;;
        network|remote_unreachable)
            c2_error "C2 could not reach the remote."
            ;;
        dest_not_empty|dest_exists)
            c2_error "Destination is not available for a fresh clone."
            ;;
        branch_missing)
            c2_error "That branch does not exist on the remote."
            ;;
        clone_failed)
            c2_error "Clone failed."
            ;;
        *)
            c2_error "Clone stopped ($kind)."
            ;;
    esac
    [[ -n "$detail" ]] && c2_debug "$detail"
    if c2_is_interactive && c2_confirm "Try again?"; then
        return 2
    fi
    return 1
}

c2_clone_summary() {
    local url="${1:-}" dest="${2:-}" branch="${3:-}" label="${4:-}"
    c2_section "Confirm clone"
    c2_kv "Repository" "$(c2_redact_url "$url")"
    [[ -n "$label" ]] && c2_kv "Project" "$label"
    c2_kv "Location" "$(c2_display_path "$dest")"
    c2_kv "Branch" "${branch:-default}"
}

c2_clone_success() {
    local name="${1:-}" label="${2:-}" dest="${3:-}" branch="${4:-}"
    c2_divider
    c2_panel "C2 READY" \
        "Project" "$name" \
        "Type" "$label" \
        "Location" "$(c2_display_path "$dest")" \
        "Branch" "$branch"
    c2_section "NEXT"
    printf '  c2 status\n'
    printf '\n%sReady to code.%s\n' "$C_MUTED" "$C_RESET"
}