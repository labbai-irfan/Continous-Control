#!/usr/bin/env bash
# ==============================================================================
# C2 — project | detect (run detectors into the project profile)
# Load: c2_load_module project detect
#
# c2_project_detect <root>            — silent detection
# c2_project_detect_checklist <root>  — detection + "Analyzing project" checklist
# c2_project_detect_pick_package_manager <root> <automation>
#                                     — ask when several lockfiles exist
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_PROJECT_DETECT_LOADED:-}" ]]; then return 0; fi
_C2_PROJECT_DETECT_LOADED=1

c2_load_module project profile
c2_load_module detectors common

c2_project_detect() {
    local root="${1:-}"
    c2_require_arg "Project root" "$root"
    c2_detector_run_all "$root"
}

# One checklist row: ok with the detected value, or skip when empty.
_c2_project_detect_row() {
    local title="${1:-}" value="${2:-}"
    if [[ -n "$value" ]]; then
        c2_status ok "$title" "$value"
    else
        c2_status skip "$title"
    fi
}

c2_project_detect_checklist() {
    local root="${1:-}"
    c2_section "Analyzing project"
    c2_project_detect "$root"
    c2_status ok "Git repository"
    _c2_project_detect_row "Languages" "$(c2_project_profile_get language)"
    _c2_project_detect_row "Runtime" "$(c2_project_profile_get runtime)"
    _c2_project_detect_row "Frameworks" "$(c2_project_profile_get framework)"
    _c2_project_detect_row "Package manager" "$(c2_project_profile_get package_manager)"
    _c2_project_detect_row "Build" "$(c2_project_profile_get build_tool)"
    _c2_project_detect_row "Containers" "$(c2_project_profile_get docker)"
    _c2_project_detect_row "Infrastructure" "$(c2_project_profile_get infrastructure)"
    _c2_project_detect_row "CI/CD" "$(c2_project_profile_get cicd)"
    _c2_project_detect_row "Environment" "$(c2_project_profile_get environment_file)"
    c2_success "Project analysis complete"
}

# Several lockfiles: ask in an interactive session; automation keeps the
# detector's deterministic choice (pnpm > yarn > bun > npm).
c2_project_detect_pick_package_manager() {
    local root="${1:-}" automation="${2:-false}" choice=0
    local -a managers=()
    [[ -f "$root/package.json" ]] || return 0
    [[ -f "$root/pnpm-lock.yaml" ]] && managers+=("pnpm")
    [[ -f "$root/yarn.lock" ]] && managers+=("yarn")
    [[ -f "$root/bun.lock" || -f "$root/bun.lockb" ]] && managers+=("bun")
    [[ -f "$root/package-lock.json" ]] && managers+=("npm")
    ((${#managers[@]} > 1)) || return 0
    if c2_is_true "$automation" || ! c2_is_interactive; then
        c2_info "Multiple package managers detected. Using $(c2_project_profile_get package_manager)."
        return 0
    fi
    c2_menu choice "Which package manager should C2 record?" "${managers[@]}"
    if [[ "$choice" -eq 0 ]]; then
        return "$E_CANCELLED"
    fi
    c2_project_profile_set package_manager "${managers[$((choice - 1))]}"
    return 0
}
