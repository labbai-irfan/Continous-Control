#!/usr/bin/env bash
# ==============================================================================
# C2 — workflows group | save
# Router: c2 save / c2 workflow save → c2_workflows_save
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module init bootstrap
c2_load_module staging stage
c2_load_module commits commit

c2_workflows_save_help() {
    cat <<'HELP'
Usage:
  c2 save [-m MSG]
  c2 workflow save [-m MSG]

Quickly save your work: ensure C2 project configuration, show status,
stage changes, and commit.

Options:
  -m, --message MSG  Commit message (required in non-interactive mode)
  -h, --help         Show this help

Examples:
  c2 save
  c2 save -m "WIP: login form"
  c2 save --yes -m "automated save"

Notes:
  If .c2/config is missing, C2 initializes the project automatically
  before continuing (same workflow as c2 init, in-process).
HELP
}

c2_workflows_save() {
    local msg=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                c2_workflows_save_help
                return 0
                ;;
            -m)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for -m" "Run: c2 save --help"
                msg="$2"
                shift 2
                ;;
            -y | --yes)
                ASSUME_YES=true
                shift
                ;;
            *)
                c2_die_unknown_option "$1" "c2 save --help"
                ;;
        esac
    done

    c2_require_repo
    c2_init_ensure_project "save" || return $?

    c2_section "C2 save"

    if ! c2_is_dirty; then
        c2_info "No changes to save."
        return 0
    fi
    c2_require_no_operation merge
    c2_commits_require_no_conflicts

    # Fail before touching the index: if we cannot ask (direct mode, --yes, or no
    # terminal) a message must have been supplied.
    if [[ -z "$msg" ]] && ! c2_interaction_may_prompt; then
        c2_die "$E_USAGE" "Commit message required." "Use: c2 save -m \"message\""
    fi

    # Guide the staging only when prompts are allowed and the user did not ask to
    # assume yes; otherwise stage everything non-interactively.
    if c2_interaction_may_prompt && ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_staging_stage
    else
        c2_staging_stage --all
    fi

    if [[ -z "$msg" ]]; then
        c2_prompt msg "Commit message" ""
        [[ -n "$msg" ]] || {
            c2_warn "No commit message; save cancelled."
            return "$E_CANCELLED"
        }
    fi

    # The one commit implementation (lib/commits/commit.sh), shared with c2 commit.
    c2_commits_commit -m "$msg"
}
