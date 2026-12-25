#!/usr/bin/env bash
# ==============================================================================
# C2 — project | environment template discovery (read-only)
# Load: c2_load_module project env
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_PROJECT_ENV_LOADED:-}" ]]; then return 0; fi
_C2_PROJECT_ENV_LOADED=1

readonly _C2_PROJECT_ENV_TEMPLATES=(.env.example .env.sample .env.template)

# Prints relative filename of first env template found under root, or return 1.
c2_project_env_find_template() {
    local root="${1:-}" f=""
    root="$(c2_abs_dir "$root")"
    for f in "${_C2_PROJECT_ENV_TEMPLATES[@]}"; do
        if [[ -f "$root/$f" ]]; then
            printf '%s' "$f"
            return 0
        fi
    done
    return 1
}
