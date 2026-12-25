#!/usr/bin/env bash
# ==============================================================================
# C2 — config | validation (where .c2/config lives and whether it can be written)
# Load: c2_load_module config validation
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_CONFIG_VALIDATION_LOADED:-}" ]]; then return 0; fi
_C2_CONFIG_VALIDATION_LOADED=1

c2_config_resolve_git_root() {
    local start="${1:-.}" root=""
    start="$(c2_abs_dir "$start")" || return 1
    if ! git -C "$start" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        return 1
    fi
    root="$(git -C "$start" rev-parse --show-toplevel 2>/dev/null)" || return 1
    [[ -d "$root" ]] || return 1
    printf '%s' "$root"
}

# Sets variable name in $1; avoids set -e ERR noise from failed $(...).
c2_config_resolve_root_into() {
    local __out="${1:-}" start="${2:-.}" _root=""
    [[ -n "$__out" ]] || return 1
    _root="$(c2_config_resolve_git_root "$start")" || return "$E_REPO_STATE"
    printf -v "$__out" '%s' "$_root"
    return 0
}

c2_config_is_bare_repo() {
    local root="${1:-}"
    git -C "$root" rev-parse --is-bare-repository 2>/dev/null | grep -q true
}

c2_config_require_writable_c2_dir() {
    local root="${1:-}" c2dir=""
    [[ -n "$root" ]] || return 1
    c2dir="$root/.c2"
    if [[ -L "$c2dir" ]]; then
        c2_error "Refusing to use a symlinked .c2 directory."
        return "$E_VALIDATION"
    fi
    if [[ -e "$c2dir" && ! -d "$c2dir" ]]; then
        c2_error ".c2 exists but is not a directory."
        return "$E_VALIDATION"
    fi
    if [[ ! -d "$c2dir" ]]; then
        c2_is_dry_run && return 0
        mkdir -p "$c2dir" 2>/dev/null || {
            c2_error "Cannot create .c2 directory (permission denied)."
            return "$E_VALIDATION"
        }
    fi
    [[ -w "$c2dir" ]] || {
        c2_error ".c2 is not writable."
        return "$E_VALIDATION"
    }
    return 0
}
