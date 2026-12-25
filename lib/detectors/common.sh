#!/usr/bin/env bash
# ==============================================================================
# C2 — detectors coordinator + shared helpers
# File: lib/detectors/common.sh
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_DETECTORS_COMMON_LOADED:-}" ]]; then return 0; fi
_C2_DETECTORS_COMMON_LOADED=1

c2_load_module project profile

_C2_DETECTOR_ROOT=""

# All ecosystem detectors run; order is not winner-takes-all.
readonly _C2_DETECTOR_ORDER=(
    node python java flutter dotnet php ruby go rust cpp swift android
    docker kubernetes terraform ansible helm
    database cloud cicd
)

readonly _C2_DETECTOR_SKIP_DIRS=(
    node_modules .git dist build target vendor .venv venv .terraform .next .nuxt
)

_c2_detector_set_root() {
    local root="${1:-}" abs=""
    [[ -d "$root" ]] || return 1
    abs="$(c2_abs_dir "$root")" || return 1
    _C2_DETECTOR_ROOT="$abs"
}

_c2_detector_root() {
    printf '%s' "$_C2_DETECTOR_ROOT"
}

_c2_detector_path() {
    local rel="${1:-}"
    printf '%s/%s' "$(_c2_detector_root)" "$rel"
}

_c2_detector_has_file() {
    [[ -f "$(_c2_detector_path "${1:-}")" ]]
}

_c2_detector_has_dir() {
    [[ -d "$(_c2_detector_path "${1:-}")" ]]
}

_c2_detector_has_glob() {
    local pattern="${1:-}" root=""
    root="$(_c2_detector_root)"
    shopt -s nullglob
    # shellcheck disable=SC2206 # the pattern must expand here
    local -a matches=("$root"/$pattern)
    shopt -u nullglob
    ((${#matches[@]} > 0))
}

_c2_detector_has_any_file() {
    local f=""
    for f in "$@"; do
        _c2_detector_has_file "$f" && return 0
    done
    return 1
}

_c2_detector_read_file() {
    local rel="${1:-}"
    local path=""
    path="$(_c2_detector_path "$rel")"
    [[ -f "$path" ]] || return 1
    cat -- "$path"
}

_c2_detector_find_file() {
    local name="${1:-}" maxdepth="${2:-4}" root=""
    root="$(_c2_detector_root)"
    command -v find >/dev/null 2>&1 || return 1
    # Portable prune: skip known heavy dirs
    find "$root" -maxdepth "$maxdepth" \
        \( -name node_modules -o -name .git -o -name dist -o -name build \
        -o -name target -o -name vendor -o -name .venv -o -name .terraform \) -prune \
        -o -name "$name" -print -quit 2>/dev/null | grep -q .
}

_c2_detector_json_has_key() {
    local file="${1:-}" key="${2:-}" path=""
    path="$(_c2_detector_path "$file")"
    [[ -f "$path" ]] || return 1
    if command -v jq >/dev/null 2>&1; then
        jq -e --arg k "$key" '
            .. | objects | select(has($k)) | .[$k]
        ' "$path" >/dev/null 2>&1 && return 0
    fi
    grep -qE "\"${key}\"[[:space:]]*:" "$path" 2>/dev/null
}

_c2_detector_json_dep() {
    local file="${1:-}" dep="${2:-}" path=""
    path="$(_c2_detector_path "$file")"
    [[ -f "$path" ]] || return 1
    if command -v jq >/dev/null 2>&1; then
        jq -e --arg d "$dep" '
            (.dependencies // {} | has($d)) or
            (.devDependencies // {} | has($d)) or
            (.peerDependencies // {} | has($d))
        ' "$path" >/dev/null 2>&1 && return 0
    fi
    grep -qE "\"${dep}\"[[:space:]]*:" "$path" 2>/dev/null
}

_c2_detector_grep_file() {
    local file="${1:-}" pattern="${2:-}"
    local path=""
    path="$(_c2_detector_path "$file")"
    [[ -f "$path" ]] || return 1
    grep -qE "$pattern" "$path" 2>/dev/null
}

_c2_detector_run_one() {
    local det="${1:-}" fn=""
    fn="_c2_detector_${det}_run"
    if ! declare -F "$fn" >/dev/null 2>&1; then
        return 0
    fi
    if ! "$fn"; then
        c2_debug "Detector ${det} returned non-zero (continuing)."
    fi
    return 0
}

_c2_detector_note_env_template() {
    local f="" root=""
    root="$(_c2_detector_root)"
    c2_load_module project env
    if f="$(c2_project_env_find_template "$root")"; then
        c2_project_profile_set environment_file "$f"
        c2_project_profile_bump_confidence 5
    fi
}

_c2_detector_note_monorepo() {
    if _c2_detector_has_any_file pnpm-workspace.yaml turbo.json nx.json lerna.json; then
        c2_project_profile_add structure "monorepo"
        c2_project_profile_bump_confidence 10
    fi
    if _c2_detector_has_dir apps && _c2_detector_has_dir packages; then
        c2_project_profile_add structure "monorepo"
        c2_project_profile_bump_confidence 5
    fi
}

c2_detector_run_all() {
    local root="${1:-}" mod=""
    c2_project_profile_reset
    if ! _c2_detector_set_root "$root"; then
        return 1
    fi
    for mod in "${_C2_DETECTOR_ORDER[@]}"; do
        # Detectors are a fixed, required set. c2_load_module aborts with a clear
        # installation error if a file is missing (it does not return non-zero),
        # so there is no "tolerate missing" branch to handle here.
        c2_load_module detectors "$mod"
        _c2_detector_run_one "$mod"
    done
    _c2_detector_note_env_template
    _c2_detector_note_monorepo
    if [[ "$(c2_project_profile_get type_id)" == generic ]]; then
        local primary=""
        primary="$(c2_project_profile_get framework)"
        primary="${primary%%,*}"
        if [[ -n "$primary" ]]; then
            c2_project_profile_set type_id "$(echo "$primary" | tr '[:upper:]' '[:lower:]' | tr ' ' '-')"
        elif [[ -n "$(c2_project_profile_get runtime)" ]]; then
            primary="$(c2_project_profile_get runtime)"
            c2_project_profile_set type_id "$(echo "${primary%%,*}" | tr '[:upper:]' '[:lower:]' | tr ' ' '-')"
        fi
    fi
    return 0
}
