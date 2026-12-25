#!/usr/bin/env bash
# ==============================================================================
# C2 — config | state (query API for the stored .c2/config)
# Load: c2_load_module config state
#
# c2_config_state <root>        — configured | not_configured | invalid
#                                  | unsupported | inaccessible
# c2_config_state_error <state> — prints the matching error for a bad state
# c2_config_exists / load / validate / get / has
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_CONFIG_STATE_LOADED:-}" ]]; then return 0; fi
_C2_CONFIG_STATE_LOADED=1

c2_load_module config store

# Process-local: avoid re-reading .c2/config after a successful load.
C2_CONFIG_LOADED_ROOT="${C2_CONFIG_LOADED_ROOT:-}"

c2_config_exists() {
    local root="${1:-}"
    if [[ -z "$root" ]]; then
        root="$(c2_repo_root)"
    fi
    [[ -n "$root" ]] || return 1
    [[ -f "$(c2_config_store_path "$root")" ]]
}

c2_config_load() {
    local root="${1:-}"
    [[ -n "$root" ]] || return 1
    if [[ "$C2_CONFIG_LOADED_ROOT" == "$root" ]]; then
        return 0
    fi
    if ! c2_config_store_is_initialized "$root"; then
        return 1
    fi
    c2_config_store_hydrate_profile "$root"
    C2_CONFIG_LOADED_ROOT="$root"
    return 0
}

c2_config_validate() {
    local root="${1:-}"
    [[ -n "$root" ]] || return 1
    if ! c2_config_exists "$root"; then
        return 1
    fi
    c2_config_store_validate "$root"
}

c2_config_get() {
    local key="${1:-}" root="${2:-}"
    [[ -n "$key" ]] || return 1
    if [[ -z "$root" ]]; then
        root="$(c2_repo_root)"
    fi
    [[ -n "$root" ]] || return 1
    c2_config_store_get "$root" "$key"
}

c2_config_has() {
    local key="${1:-}" root="${2:-}" val=""
    val="$(c2_config_get "$key" "$root" 2>/dev/null || true)"
    [[ -n "$val" ]]
}

c2_config_state() {
    local root="${1:-}" rc=0
    [[ -n "$root" ]] || { printf 'not_configured'; return 0; }
    if ! c2_config_exists "$root"; then
        printf 'not_configured'
        return 0
    fi
    _c2_config_store_validate_file "$root" true || rc=$?
    case "$rc" in
        0) printf 'configured' ;;
        2) printf 'unsupported' ;;
        3) printf 'inaccessible' ;;
        *) printf 'invalid' ;;
    esac
}

# Returns 0 for states C2 must never overwrite automatically.
c2_config_state_is_bad() {
    case "${1:-}" in
        invalid | unsupported | inaccessible) return 0 ;;
        *) return 1 ;;
    esac
}

# Prints why .c2/config is not valid, as one plain line (no color, no prefix),
# for example "Missing configuration version". Prints nothing when the file is
# valid or absent. Read-only. Always returns 0.
c2_config_state_reason() {
    local root="${1:-}" out="" line=""
    c2_config_exists "$root" || return 0
    # LOG_FILE is cleared so this inspection does not write to the user's log.
    out="$(LOG_FILE="" _c2_config_store_validate_file "$root" false 2>&1)" || true
    # The validator reports through c2_error: strip colors and the symbol prefix.
    out="$(printf '%s' "$out" | sed -E $'s/\x1b\\[[0-9;]*m//g')"
    while IFS= read -r line; do
        line="${line#"${line%%[![:space:]]*}"}"
        [[ -n "$line" ]] || continue
        printf '%s' "${line#* }"
        return 0
    done <<<"$out"
    return 0
}

c2_config_state_error() {
    case "${1:-}" in
        unsupported) c2_error "C2 configuration version is unsupported (.c2/config)." ;;
        inaccessible) c2_error "C2 configuration is not readable (.c2/config)." ;;
        invalid) c2_error "C2 configuration exists but is invalid (.c2/config)." ;;
        not_configured) c2_error "This project has no C2 configuration." ;;
        *) c2_error "C2 configuration state is unknown (.c2/config)." ;;
    esac
}
