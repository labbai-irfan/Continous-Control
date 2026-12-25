#!/usr/bin/env bash
# ==============================================================================
# C2 — project | gitignore helpers (read-only checks + safe append patterns)
# Load: c2_load_module project gitignore
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_PROJECT_GITIGNORE_LOADED:-}" ]]; then return 0; fi
_C2_PROJECT_GITIGNORE_LOADED=1

readonly _C2_PROJECT_GITIGNORE_MARKER="# Added by C2"

# Returns 0 if Git (or .gitignore text) would ignore relpath under root.
c2_project_gitignore_covers() {
    local root="${1:-}" relpath="${2:-}" gi=""
    root="$(c2_abs_dir "$root")"
    [[ -n "$relpath" ]] || return 1
    if [[ -d "$root/.git" ]]; then
        git -C "$root" check-ignore -q -- "$relpath" 2>/dev/null && return 0
    fi
    gi="$root/.gitignore"
    [[ -f "$gi" ]] || return 1
    case "$relpath" in
        .env)
            grep -qE '^\.env[[:space:]]*$|^\.env/\*|^\.env\*' "$gi" 2>/dev/null && return 0
            grep -qF '.env' "$gi" 2>/dev/null && return 0
            ;;
        node_modules)
            grep -qE '^node_modules/?[[:space:]]*$' "$gi" 2>/dev/null && return 0
            ;;
        .venv | venv)
            grep -qE '^\.venv/?[[:space:]]*$|^venv/?[[:space:]]*$' "$gi" 2>/dev/null && return 0
            ;;
    esac
    return 1
}
_c2_project_gitignore_has_c2_block() {
    local gi="${1:-}"
    [[ -f "$gi" ]] || return 1
    grep -qF "$_C2_PROJECT_GITIGNORE_MARKER" "$gi" 2>/dev/null
}

_c2_project_gitignore_line_present() {
    local gi="${1:-}" line="${2:-}"
    [[ -f "$gi" && -n "$line" ]] || return 1
    grep -qF "$line" "$gi" 2>/dev/null
}
