#!/usr/bin/env bash
# ==============================================================================
# C2 — init | workflow (inspect → detect → profile → save → setup → health)
# Load: c2_load_module init workflow
#
# c2_init_workflow_run        — full c2 init journey (interactive or automation)
# c2_init_workflow_bootstrap  — short in-process init used by c2 save & co.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_INIT_WORKFLOW_LOADED:-}" ]]; then return 0; fi
_C2_INIT_WORKFLOW_LOADED=1

c2_load_module config validation
c2_load_module config state
c2_load_module project detect
c2_load_module project select
c2_load_module project setup
c2_load_module project health
c2_load_module init diff
c2_load_module init ui

# Fresh detection into the profile. Quiet in automation unless verbose.
_c2_init_workflow_detect() {
    local root="${1:-}" automation="${2:-false}" verbose="${3:-false}"
    c2_project_profile_reset
    if c2_is_true "$automation" && ! c2_is_true "$verbose"; then
        c2_project_detect "$root"
    else
        c2_project_detect_checklist "$root"
    fi
    c2_project_detect_pick_package_manager "$root" "$automation"
}

c2_init_workflow_review() {
    local root="${1:-}" choice=0
    while true; do
        c2_menu choice "Review configuration" \
            "Project type" \
            "View .c2/config file" \
            "Back"
        case "$choice" in
            1)
                if ! c2_is_automation; then
                    c2_project_select_type
                fi
                ;;
            2) c2_config_store_print "$root" ;;
            0 | 3) return 0 ;;
        esac
    done
}

# mode: interactive | auto. Result in C2_SETUP_RESULT (skipped | completed | failed).
c2_init_workflow_setup() {
    local root="${1:-}" mode="${2:-interactive}"
    C2_SETUP_RESULT="skipped"
    if [[ "$mode" == auto ]]; then
        c2_project_setup_basic "$root"
        return $?
    fi
    if c2_is_automation; then
        c2_info "Setup skipped."
        return 0
    fi
    c2_project_setup_interactive "$root"
}

# 0 proceed, 1 stop (validation), 2 user chose to replace, 3 cancelled.
_c2_init_workflow_block_bad_file() {
    local root="${1:-}" automation="${2:-false}" state="" choice=0
    state="$(c2_config_state "$root")"
    c2_config_state_is_bad "$state" || return 0
    c2_config_state_error "$state"
    if [[ "$state" == unsupported ]]; then
        c2_info "C2 will not reinterpret this file as a different schema."
    fi
    if c2_is_true "$automation" || [[ "$state" == inaccessible ]]; then
        c2_info "Refusing to replace it automatically."
        return 1
    fi
    c2_menu choice "Replace the invalid configuration?" \
        "Replace with the detected profile" \
        "Exit"
    if [[ "$choice" -eq 1 ]]; then
        return 2
    fi
    return 3
}

c2_init_workflow_save() {
    local root="${1:-}"
    if ! c2_config_store_write_profile "$root"; then
        c2_error "Failed to write .c2/config"
        return "$E_GENERAL"
    fi
    c2_success "Configuration saved"
    return 0
}

# In-process initialization requested by another command ($2 = its name).
c2_init_workflow_bootstrap() {
    local root="${1:-}" context="${2:-}" choice=0 automation=false
    [[ -n "$root" ]] || return 1
    c2_require_dependencies

    if c2_config_is_bare_repo "$root"; then
        c2_init_ui_bare_repo "$root"
        return "$E_REPO_STATE"
    fi
    if ! c2_config_require_writable_c2_dir "$root"; then
        return "$E_VALIDATION"
    fi
    if c2_is_automation; then
        automation=true
    fi

    if [[ -n "$context" ]]; then
        c2_section "C2 $(printf '%s' "$context" | tr '[:lower:]' '[:upper:]')"
        c2_info "This project has not been initialized for C2."
        c2_info "C2 needs to analyze the project before continuing (same as c2 init)."
        printf '\n' >&2
    fi

    c2_init_ui_header
    c2_init_ui_entry_panel "$root"
    _c2_init_workflow_detect "$root" false false || return $?
    c2_project_profile_panel "$root"
    c2_init_ui_config_state "$root" "new"

    if ! c2_is_true "$automation"; then
        c2_menu choice "Initialize project to continue?" \
            "Save configuration and continue" \
            "Review configuration" \
            "Cancel"
        case "$choice" in
            1) ;;
            2)
                c2_init_workflow_review "$root"
                c2_menu choice "Save configuration now?" "Save and continue" "Cancel"
                [[ "$choice" -eq 1 ]] || return "$E_CANCELLED"
                ;;
            *) return "$E_CANCELLED" ;;
        esac
    fi

    c2_init_workflow_save "$root" || return "$E_GENERAL"
    if [[ -n "$context" ]]; then
        c2_info "Continuing: c2 ${context}"
    fi
    return 0
}

# c2 --dry-run init: detect and report, write nothing, ask nothing further.
_c2_init_workflow_preview() {
    local root="${1:-}" automation="${2:-false}" redetect="${3:-false}" verbose="${4:-false}" \
        replace_invalid="${5:-false}" setup_mode="${6:-skip}"
    local stored=false
    if [[ "$replace_invalid" != true ]] && c2_config_store_is_initialized "$root"; then
        stored=true
    fi
    if [[ "$stored" == true && "$automation" == true && "$redetect" != true ]]; then
        c2_info "[dry-run] Would keep the existing .c2/config."
    else
        _c2_init_workflow_detect "$root" "$automation" "$verbose" || return $?
        c2_project_profile_panel "$root"
        if [[ "$stored" == true && "$automation" != true ]]; then
            if c2_init_diff_has_changes "$root"; then
                c2_init_diff_print "$root"
                c2_info "[dry-run] Would offer to apply these changes to .c2/config."
            else
                c2_info "[dry-run] No configuration changes detected."
            fi
        else
            c2_info "[dry-run] Would write .c2/config in $root"
        fi
    fi
    if [[ "$setup_mode" == auto ]]; then
        c2_info "[dry-run] Would run the env and .gitignore setup."
    fi
    c2_info "Dry run: nothing was changed."
    return 0
}

# Non-interactive c2 init: load or write, optional basic setup, health, finish.
_c2_init_workflow_automation() {
    local root="${1:-}" setup_mode="${2:-skip}" redetect="${3:-false}" verbose="${4:-false}" \
        replace_invalid="${5:-false}"
    local setup_rc=0 health_rc=0

    c2_status ok "Repository validated"
    if c2_config_store_is_initialized "$root" && ! c2_is_true "$redetect" && ! c2_is_true "$replace_invalid"; then
        c2_config_store_hydrate_profile "$root"
        c2_status ok "Configuration loaded"
    else
        _c2_init_workflow_detect "$root" true "$verbose" || return $?
        c2_init_workflow_save "$root" || return "$E_GENERAL"
        c2_status ok "Configuration written"
    fi

    if [[ "$setup_mode" == auto ]]; then
        c2_init_workflow_setup "$root" auto || setup_rc=1
    else
        C2_SETUP_RESULT="skipped"
        c2_status skip "Setup skipped"
    fi

    c2_project_health_check "$root" || health_rc=1
    if ((health_rc != 0)); then
        c2_status fail "Health check failed"
        return "$E_GENERAL"
    fi
    if ((C2_HEALTH_WARN > 0)); then
        c2_status warn "Health check passed with warnings"
    else
        c2_status ok "Health check passed"
    fi
    ((setup_rc == 0)) || return "$E_GENERAL"
    c2_init_ui_finish "$root" 0 "$C2_SETUP_RESULT" || return "$E_GENERAL"
    return 0
}

# Interactive menu for a project without .c2/config. Returns when finished.
_c2_init_workflow_menu_new() {
    local root="${1:-}" choice=0 health_rc=0
    while true; do
        c2_menu choice "What would you like to do?" \
            "Save configuration" \
            "Review project profile" \
            "Edit project metadata" \
            "Project setup" \
            "Health check" \
            "Exit"
        case "$choice" in
            1)
                c2_init_workflow_save "$root" || continue
                c2_init_ui_health_summary "$root" || health_rc=1
                c2_init_ui_finish "$root" "$health_rc" "$C2_SETUP_RESULT" || return "$E_GENERAL"
                return 0
                ;;
            2) c2_init_workflow_review "$root" ;;
            3)
                c2_project_select_type
                c2_project_profile_panel "$root"
                ;;
            4) c2_init_workflow_setup "$root" interactive || true ;;
            5) c2_init_ui_health_summary "$root" || true ;;
            0 | 6) return "$E_CANCELLED" ;;
        esac
    done
}

# Interactive menu for an initialized project. $2 = true when detection differs.
_c2_init_workflow_menu_existing() {
    local root="${1:-}" diff="${2:-false}" choice=0
    while true; do
        if [[ "$diff" == true ]]; then
            c2_section "Configuration changes detected"
            c2_init_diff_print "$root"
            c2_menu choice "Apply detected changes?" \
                "Apply changes" \
                "Review configuration" \
                "Keep existing configuration" \
                "Project setup" \
                "Exit"
            case "$choice" in
                1)
                    c2_init_workflow_save "$root" || continue
                    diff=false
                    c2_success "Configuration updated"
                    ;;
                2) c2_init_workflow_review "$root" ;;
                3) diff=false ;;
                4) c2_init_workflow_setup "$root" interactive || true ;;
                0 | 5) return "$E_CANCELLED" ;;
            esac
        else
            c2_info "No configuration changes detected."
            c2_menu choice "What would you like to do?" \
                "View configuration" \
                "Re-detect project" \
                "Review configuration" \
                "Project setup" \
                "Run health check" \
                "Exit"
            case "$choice" in
                1) c2_config_store_print "$root" ;;
                2)
                    _c2_init_workflow_detect "$root" false false || continue
                    c2_init_diff_has_changes "$root" && diff=true || diff=false
                    c2_project_profile_panel "$root"
                    ;;
                3) c2_init_workflow_review "$root" ;;
                4) c2_init_workflow_setup "$root" interactive || true ;;
                5) c2_init_ui_health_summary "$root" || true ;;
                0 | 6) return "$E_CANCELLED" ;;
            esac
        fi
    done
}

c2_init_workflow_run() {
    local start="${1:-.}" setup_mode="${2:-skip}" automation="${3:-false}" redetect="${4:-false}" verbose="${5:-false}"
    local root="" block_rc=0 replace_invalid=false diff=false health_rc=0

    [[ "${LOG_LEVEL:-}" == "debug" ]] && verbose=true
    c2_project_setup_reset_flags
    c2_require_dependencies

    if ! c2_config_resolve_root_into root "$start"; then
        if c2_is_true "$automation"; then
            c2_status fail "Repository validation failed"
        else
            c2_init_ui_no_git
        fi
        return "$E_REPO_STATE"
    fi
    if c2_config_is_bare_repo "$root"; then
        if c2_is_true "$automation"; then
            c2_status fail "Bare repository not supported"
        else
            c2_init_ui_bare_repo "$root"
        fi
        return "$E_REPO_STATE"
    fi
    if ! c2_config_require_writable_c2_dir "$root"; then
        return "$E_VALIDATION"
    fi

    _c2_init_workflow_block_bad_file "$root" "$automation" || block_rc=$?
    case "$block_rc" in
        1) return "$E_VALIDATION" ;;
        2) replace_invalid=true ;;
        3) return "$E_CANCELLED" ;;
    esac

    if c2_is_dry_run; then
        _c2_init_workflow_preview "$root" "$automation" "$redetect" "$verbose" "$replace_invalid" "$setup_mode"
        return $?
    fi

    if c2_is_true "$automation"; then
        _c2_init_workflow_automation "$root" "$setup_mode" "$redetect" "$verbose" "$replace_invalid"
        return $?
    fi

    c2_init_ui_header
    c2_init_ui_entry_panel "$root"
    _c2_init_workflow_detect "$root" false "$verbose" || return $?

    if [[ "$replace_invalid" == true ]]; then
        c2_init_workflow_save "$root" || return "$E_GENERAL"
        c2_project_profile_panel "$root"
        c2_init_ui_health_summary "$root" || health_rc=1
        c2_init_ui_finish "$root" "$health_rc" "$C2_SETUP_RESULT" || return "$E_GENERAL"
        return 0
    fi

    c2_project_profile_panel "$root"
    if ! c2_config_store_is_initialized "$root"; then
        c2_init_ui_config_state "$root" "new"
        _c2_init_workflow_menu_new "$root"
        return $?
    fi
    c2_init_diff_has_changes "$root" && diff=true
    if [[ "$diff" == true ]]; then
        c2_init_ui_config_state "$root" "changes"
    else
        c2_init_ui_config_state "$root" "unchanged"
    fi
    _c2_init_workflow_menu_existing "$root" "$diff"
}
