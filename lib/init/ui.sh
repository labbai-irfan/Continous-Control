#!/usr/bin/env bash
# ==============================================================================
# C2 — init | ui (screens of the c2 init journey)
# Load: c2_load_module init ui
#
# The profile panel is shared: c2_project_profile_panel (lib/project/profile.sh).
# The stored file view is shared: c2_config_store_print (lib/config/store.sh).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_INIT_UI_LOADED:-}" ]]; then return 0; fi
_C2_INIT_UI_LOADED=1

c2_load_module config store
c2_load_module project profile
c2_load_module project health

c2_init_ui_header() {
    c2_section "C2  PROJECT INITIALIZATION"
}

c2_init_ui_no_git() {
    c2_section "C2 INIT"
    c2_error "No Git repository found."
    c2_info "Run this command inside an existing Git repository."
    c2_not_repo_options >&2
}

c2_init_ui_bare_repo() {
    local root="${1:-}"
    c2_section "C2 INIT"
    c2_error "Cannot initialize this repository."
    c2_info "C2 initialization requires a working tree."
    c2_info "This repository is bare."
    c2_kv "Repository" "$root"
}

c2_init_ui_entry_panel() {
    local root="${1:-}" branch=""
    branch="$(c2_current_branch "$root")"
    [[ -z "$branch" ]] && branch="detached or empty"
    c2_panel "Project" \
        "Project" "$(basename -- "$root")" \
        "Repository" "$root" \
        "Branch" "$branch" \
        "Status" "Git repository"
}

# state: new | changes | unchanged
c2_init_ui_config_state() {
    local root="${1:-}" state="${2:-}" label=""
    label="$(c2_config_store_status_label "$root")"
    case "$state" in
        changes) label="${label} · Changes detected" ;;
        unchanged) label="${label} · up to date" ;;
        new) label="Not configured" ;;
    esac
    c2_kv "C2 Configuration" "$label"
}

c2_init_ui_health_summary() {
    local root="${1:-}"
    c2_project_health_check "$root"
    local p="${C2_HEALTH_PASSED:-0}" w="${C2_HEALTH_WARN:-0}" f="${C2_HEALTH_FAIL:-0}" s="${C2_HEALTH_SKIP:-0}"
    c2_divider
    printf '  %s passed · %s warnings · %s failed · %s skipped\n' "$p" "$w" "$f" "$s" >&2
    if ((f > 0)); then
        c2_warn "Project requires attention."
        return 1
    fi
    if ((w > 0)); then
        c2_warn "Project is usable; review warnings above."
        return 0
    fi
    c2_success "Project is ready."
    return 0
}

# Final panel. $2 = health exit status, $3 = skipped | completed | failed | not_applicable
c2_init_ui_finish() {
    local root="${1:-}" health_rc="${2:-0}" setup_label="${3:-skipped}"
    local ver="" health_label="Passed" profile_label="Valid"
    ver="$(c2_config_store_get "$root" version 2>/dev/null || echo "?")"
    ver="$(_c2_config_store_unquote "$ver")"
    case "$setup_label" in
        completed) setup_label="Completed" ;;
        failed) setup_label="Failed" ;;
        not_applicable) setup_label="Not applicable" ;;
        *) setup_label="Skipped" ;;
    esac
    if ((health_rc != 0)); then
        health_label="Failed"
    elif ((${C2_HEALTH_WARN:-0} > 0)); then
        health_label="Warnings"
    fi
    c2_project_profile_is_generic && profile_label="Generic"
    c2_divider
    if ((health_rc != 0)); then
        c2_panel "C2 INIT FAILED" \
            "Project" "$(basename -- "$root")" \
            "Configuration" ".c2/config" \
            "Profile" "$profile_label" \
            "Setup" "$setup_label" \
            "Health" "$health_label"
        c2_error "Configuration was saved, but a blocking health check failed."
        return 1
    fi
    c2_panel "C2 INIT COMPLETE" \
        "Project" "$(basename -- "$root")" \
        "Configuration" ".c2/config · v${ver}" \
        "Profile" "$profile_label" \
        "Setup" "$setup_label" \
        "Health" "$health_label"
    if [[ "$setup_label" == "Failed" ]]; then
        c2_warn "Configuration saved. Setup did not complete."
        return 1
    fi
    c2_success "Project initialized successfully."
    return 0
}
