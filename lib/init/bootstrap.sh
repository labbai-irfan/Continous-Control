#!/usr/bin/env bash
# ==============================================================================
# C2 — init | bootstrap (auto-initialize before project-aware commands)
# Load: c2_load_module init bootstrap
#
# c2_init_router_bootstrap <group> <action> — called by c2.sh before dispatch
# c2_init_ensure_project [context]          — load .c2/config, or run the
#                                              init workflow in-process when it
#                                              is missing, then continue
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi
if [[ -n "${_C2_INIT_BOOTSTRAP_LOADED:-}" ]]; then return 0; fi
_C2_INIT_BOOTSTRAP_LOADED=1

c2_load_module config state
c2_load_module init workflow

C2_INIT_BOOTSTRAP_DEPTH=0
C2_INIT_BOOTSTRAP_RAN=false
_C2_INIT_DRY_RUN_NOTED=false

# Commands that need project metadata. Everything else (init, config,
# git-config, clone, git-init, status, info, Git-only commands) never
# auto-initializes.
c2_init_command_requires_bootstrap() {
    local group="${1:-}" action="${2:-}"
    case "${group}/${action}" in
        workflows/save | workflows/sync | workflows/doctor)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

c2_init_ensure_project() {
    # $2 = report-only: a bad .c2/config is left for the command to report
    #      (c2 doctor) instead of stopping here.
    local context="${1:-}" mode="${2:-}" root="" state="" rc=0
    if c2_is_true "${C2_SKIP_INIT_BOOTSTRAP:-false}"; then
        return 0
    fi
    if ((C2_INIT_BOOTSTRAP_DEPTH > 0)); then
        return 0
    fi
    c2_require_repo
    root="$(c2_repo_root)"
    [[ -n "$root" ]] || return "$E_REPO_STATE"

    state="$(c2_config_state "$root")"
    if [[ "$state" == configured ]]; then
        c2_config_load "$root" || return "$E_GENERAL"
        return 0
    fi
    if c2_config_state_is_bad "$state"; then
        if [[ "$mode" == report-only ]]; then
            return 0
        fi
        c2_config_state_error "$state"
        c2_info "C2 will not replace it automatically. Fix the file, or re-run: c2 init"
        return "$E_VALIDATION"
    fi

    # A dry run writes nothing. Say what would happen (once: c2 save asks twice)
    # and let the command show its own preview.
    if c2_is_dry_run; then
        if [[ "$_C2_INIT_DRY_RUN_NOTED" != true ]]; then
            c2_info "[dry-run] This project is not set up for C2; would set it up first (write .c2/config)."
            _C2_INIT_DRY_RUN_NOTED=true
        fi
        return 0
    fi

    ((C2_INIT_BOOTSTRAP_DEPTH++)) || true
    C2_INIT_BOOTSTRAP_RAN=true
    c2_init_workflow_bootstrap "$root" "$context" || rc=$?
    ((C2_INIT_BOOTSTRAP_DEPTH--)) || true

    if ((rc != 0)); then
        if [[ -n "$context" ]]; then
            c2_error "C2 initialization failed."
            c2_info "Cannot continue with: c2 ${context}"
        fi
        return "$rc"
    fi
    c2_config_load "$root" || return "$E_GENERAL"
    return 0
}

# c2 doctor must be able to diagnose a broken setup, so it differs from save and
# sync in three ways:
#   - a missing Git, missing required tool or non-repository folder is not a
#     reason to stop here: doctor reports it;
#   - an invalid .c2/config is reported by doctor, not by this step;
#   - with --json, the setup messages go to stderr so stdout stays valid JSON.
# A missing .c2/config is still created here, once, exactly like for c2 save.
_c2_init_bootstrap_doctor() {
    local missing=""
    c2_load_module workflows doctor
    # Bad arguments and --help are the command's business, not a reason to
    # create files.
    c2_workflows_doctor_parse_args "$@" || return 0
    [[ "$C2_DOCTOR_OPT_HELP" == true ]] && return 0
    c2_has_command git || return 0
    c2_is_git_repo || return 0
    missing="$(c2_missing_dependencies)"
    [[ -z "$missing" ]] || return 0

    if [[ "$C2_DOCTOR_OPT_JSON" == true ]]; then
        c2_init_ensure_project doctor report-only >&2
    else
        c2_init_ensure_project doctor report-only
    fi
}

c2_init_router_bootstrap() {
    local group="${1:-}" action="${2:-}"
    shift 2 || true
    if ! c2_router_action_implemented "$group" "$action"; then
        return 0
    fi
    if ! c2_init_command_requires_bootstrap "$group" "$action"; then
        return 0
    fi
    if [[ "${group}/${action}" == workflows/doctor ]]; then
        _c2_init_bootstrap_doctor "$@"
        return $?
    fi
    c2_init_ensure_project "$action"
}
