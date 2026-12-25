#!/usr/bin/env bash
# ==============================================================================
# C2 — init group | c2 init
# First-time project initialization: detect the stack, write .c2/config,
# optional setup, and health checks.
#
# Stored configuration after that is c2 config (show / get / set / validate).
# Creating the Git repository is c2 git-init.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module init workflow

c2_init_init_help() {
    cat <<'HELP'
Usage:
  c2 init [path] [options]

Initialize the current Git project for C2.

Inspects the repository, detects technologies, and writes .c2/config.
Optional setup and a health check can follow.

This does not create a Git repository (that is c2 git-init).
After initialization, view or change the saved settings with c2 config.

Options:
  --path DIR       Start from directory (default: current directory)
  --setup          Non-interactive: run env + gitignore setup after save
  --no-setup       Skip optional setup (default for automation)
  -y, --yes        Non-interactive: save detected configuration
  --redetect       Non-interactive: replace a valid configuration with detection
  -v, --verbose    Show detailed detector checklist
  -h, --help       Show this help

Examples:
  c2 init
  c2 init --path ~/Projects/my-app
  c2 init --yes --no-setup

Related:
  c2 config      Show or edit the saved .c2/config
  c2 git-init    Create a Git repository
HELP
}

c2_init_init() {
    local start="." setup_mode="skip" automation=false redetect=false verbose=false
    if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
        c2_init_init_help
        return 0
    fi
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                c2_init_init_help
                return 0
                ;;
            --path)
                start="${2:-}"
                c2_require_option_value --path "$start" "c2 init --help"
                shift 2
                ;;
            --setup)
                setup_mode="auto"
                shift
                ;;
            --no-setup)
                setup_mode="skip"
                shift
                ;;
            --redetect)
                redetect=true
                shift
                ;;
            -y | --yes)
                ASSUME_YES=true
                shift
                ;;
            -v | --verbose)
                verbose=true
                shift
                ;;
            --)
                shift
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 init --help"
                ;;
            *)
                start="$1"
                shift
                ;;
        esac
    done
    if c2_is_automation; then
        automation=true
    fi
    [[ "${LOG_LEVEL:-}" == "debug" ]] && verbose=true
    C2_SKIP_INIT_BOOTSTRAP=true
    c2_init_workflow_run "$start" "$setup_mode" "$automation" "$redetect" "$verbose"
}
