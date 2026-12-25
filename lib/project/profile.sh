#!/usr/bin/env bash
# ==============================================================================
# C2 — project | profile (in-memory description of the project stack)
# Load: c2_load_module project profile
#
# Filled by detection (project detect) or by the user (project select),
# persisted by config store, shown with c2_project_profile_panel.
#
# Single-value keys: type_id, package_manager, source, confidence, environment_file
# Multi-value keys (comma-separated, unique): language, runtime, framework,
#   build_tool, database, docker, cloud, cicd, infrastructure, structure, platform
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_PROJECT_PROFILE_LOADED:-}" ]]; then return 0; fi
_C2_PROJECT_PROFILE_LOADED=1

declare -gA _C2_PROJECT_PROFILE=()

c2_project_profile_reset() {
    _C2_PROJECT_PROFILE=()
    _C2_PROJECT_PROFILE[confidence]=0
    _C2_PROJECT_PROFILE[source]=auto
    _C2_PROJECT_PROFILE[type_id]=generic
}

c2_project_profile_set() {
    local key="${1:-}" value="${2:-}"
    [[ -n "$key" ]] || return 0
    _C2_PROJECT_PROFILE["$key"]="$value"
}

c2_project_profile_get() {
    local key="${1:-}"
    printf '%s' "${_C2_PROJECT_PROFILE[$key]:-}"
}

# Append unique value to a comma-separated list field (idempotent).
c2_project_profile_add() {
    local key="${1:-}" value="${2:-}" cur="" part=""
    [[ -n "$key" && -n "$value" ]] || return 0
    cur="$(c2_project_profile_get "$key")"
    if [[ -z "$cur" ]]; then
        c2_project_profile_set "$key" "$value"
        return 0
    fi
    local IFS=','
    for part in $cur; do
        part="${part#"${part%%[![:space:]]*}"}"
        part="${part%"${part##*[![:space:]]}"}"
        if [[ "$part" == "$value" ]]; then
            return 0
        fi
    done
    c2_project_profile_set "$key" "${cur}, ${value}"
}

c2_project_profile_bump_confidence() {
    local add="${1:-0}" cur
    cur="$(c2_project_profile_get confidence)"
    cur="${cur:-0}"
    if ((cur + add > 100)); then
        cur=100
    else
        cur=$((cur + add))
    fi
    c2_project_profile_set confidence "$cur"
}

c2_project_profile_merge_manual() {
    local type_id="${1:-generic}"
    c2_project_profile_set source manual
    c2_project_profile_set type_id "$type_id"
    c2_project_profile_set confidence 100
}

# Returns 0 when nothing beyond the generic type was detected.
c2_project_profile_is_generic() {
    [[ "$(c2_project_profile_get type_id)" == "generic" \
        && -z "$(c2_project_profile_get runtime)" \
        && -z "$(c2_project_profile_get language)" \
        && -z "$(c2_project_profile_get framework)" ]]
}

c2_project_profile_display_label() {
    local -a parts=()
    local fw lang bt pm
    fw="$(c2_project_profile_get framework)"
    lang="$(c2_project_profile_get language)"
    bt="$(c2_project_profile_get build_tool)"
    pm="$(c2_project_profile_get package_manager)"
    [[ -n "$fw" ]] && parts+=("${fw%%,*}")
    [[ -n "$lang" && "$lang" != "$fw" ]] && parts+=("${lang%%,*}")
    [[ -n "$bt" ]] && parts+=("${bt%%,*}")
    [[ -n "$pm" ]] && parts+=("$pm")
    if ((${#parts[@]} == 0)); then
        printf '%s' "$(c2_project_profile_get type_id)"
        return 0
    fi
    local IFS=' + '
    printf '%s' "${parts[*]}"
}

# PROJECT PROFILE panel: only fields that have a value.
c2_project_profile_panel() {
    local root="${1:-}" conf="" val="" pair="" key="" label="" meaningful=false
    local -a rows=("Project" "$(basename -- "$root")")
    local -a fields=(
        "runtime:Runtime"
        "language:Languages"
        "framework:Frameworks"
        "package_manager:Package Manager"
        "database:Databases"
        "docker:Containers"
        "cicd:CI/CD"
        "infrastructure:Infrastructure"
        "build_tool:Build"
        "cloud:Cloud"
        "structure:Structure"
        "platform:Platform"
        "environment_file:Environment"
    )
    for pair in "${fields[@]}"; do
        key="${pair%%:*}"
        label="${pair#*:}"
        val="$(c2_project_profile_get "$key")"
        [[ -n "$val" ]] || continue
        meaningful=true
        rows+=("$label" "$val")
    done
    if [[ "$meaningful" != true ]]; then
        rows+=("Profile" "Generic project")
        rows+=("Detection" "No application stack detected")
    else
        conf="$(c2_project_profile_get confidence)"
        if [[ "$conf" =~ ^[0-9]+$ ]]; then
            rows+=("Detection" "${conf}%")
        fi
    fi
    c2_panel "PROJECT PROFILE" "${rows[@]}"
}
