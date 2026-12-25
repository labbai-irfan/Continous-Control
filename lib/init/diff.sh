#!/usr/bin/env bash
# ==============================================================================
# C2 — init | diff (stored .c2/config vs freshly detected profile)
# Load: c2_load_module init diff
#
# Used when c2 init runs again on an initialized project.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_INIT_DIFF_LOADED:-}" ]]; then return 0; fi
_C2_INIT_DIFF_LOADED=1

c2_load_module config store
c2_load_module project profile

_c2_init_diff_norm() {
    local v="${1:-}"
    v="${v//, /,}"
    v="${v// ,/,}"
    printf '%s' "$v"
}

# Prints change lines to stderr; sets C2_INIT_DIFF_COUNT.
c2_init_diff_print() {
    local root="${1:-}" field="" label="" stored="" detected="" n=0
    C2_INIT_DIFF_COUNT=0
    [[ -n "$root" ]] || return 1
    if ! c2_config_store_is_initialized "$root"; then
        return 0
    fi
    local -a pairs=(
        "type_id:Type"
        "runtime:Runtime"
        "language:Languages"
        "framework:Frameworks"
        "package_manager:Package manager"
        "database:Database"
        "docker:Docker"
        "cicd:CI/CD"
        "infrastructure:Infrastructure"
        "build_tool:Build"
        "cloud:Cloud"
        "structure:Structure"
        "platform:Platform"
        "environment_file:Environment"
    )
    local pair="" key="" 
    for pair in "${pairs[@]}"; do
        key="${pair%%:*}"
        label="${pair#*:}"
        stored="$(_c2_config_store_unquote "$(c2_config_store_get "$root" "$key" 2>/dev/null || true)")"
        detected="$(c2_project_profile_get "$key")"
        stored="$(_c2_init_diff_norm "$stored")"
        detected="$(_c2_init_diff_norm "$detected")"
        [[ "$stored" == "$detected" ]] && continue
        ((n++)) || true
        c2_display_escape "$stored"
        stored="$C2_DISPLAY_OUT"
        printf '\n  %s\n' "$label" >&2
        if [[ -n "$stored" ]]; then
            printf '    %s\n' "$stored" >&2
            printf '      ↓\n' >&2
        else
            printf '    %s\n' "(not set)" >&2
            printf '      ↓\n' >&2
        fi
        if [[ -n "$detected" ]]; then
            printf '    %s\n' "$detected" >&2
        else
            printf '    %s\n' "(removed)" >&2
        fi
    done
    C2_INIT_DIFF_COUNT=$n
    return 0
}

c2_init_diff_has_changes() {
    local root="${1:-}"
    c2_init_diff_print "$root" >/dev/null 2>&1
    ((C2_INIT_DIFF_COUNT > 0))
}
