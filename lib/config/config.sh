#!/usr/bin/env bash
# ==============================================================================
# C2 — config group | c2 config (show / get / set / validate)
# Router: c2 config → c2_config_config
#
# Works with the configuration already stored in .c2/config.
# First-time initialization is c2 init (lib/init/), not this command.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module config validation
c2_load_module config state
c2_load_module project profile

c2_config_config_help() {
    cat <<'HELP'
Usage:
  c2 config [path] [show]
  c2 config get KEY
  c2 config set KEY VALUE
  c2 config validate

Show or change the C2 configuration stored for this repository (.c2/config).

This command does not initialize a project. To detect the stack and create
.c2/config for the first time, run: c2 init

This is not git init. For Git settings (user.name, user.email, ...) use
c2 git-config; this command never reads or changes Git configuration.

Options:
  --path DIR     Repository directory (default: current directory)
  -h, --help     Show this help

Examples:
  c2 config
  c2 config show
  c2 config get languages
  c2 config set package_managers pnpm
  c2 config validate

Related:
  c2 init        Initialize the project and write .c2/config
  c2 git-init    Create a Git repository
  c2 git-config  Git settings: user.name, user.email, ... (separate command)
HELP
}

_c2_config_require_root() {
    local __out="${1:-}" start="${2:-.}" resolved=""
    if ! c2_config_resolve_root_into resolved "$start"; then
        c2_die_not_repo "No Git repository found." \
            "" "Run this inside a Git repository, or pass --path DIR."
    fi
    if c2_config_is_bare_repo "$resolved"; then
        c2_die "$E_REPO_STATE" "C2 configuration requires a working tree." \
            "" "This repository is bare."
    fi
    printf -v "$__out" '%s' "$resolved"
}

_c2_config_require_stored() {
    local root="${1:-}" state=""
    state="$(c2_config_state "$root")"
    [[ "$state" == configured ]] && return 0
    c2_config_state_error "$state"
    if [[ "$state" == not_configured ]]; then
        c2_info "Initialize it first: c2 init"
    else
        c2_info "C2 will not replace it automatically. Fix the file, then run: c2 config validate"
    fi
    return "$E_VALIDATION"
}

c2_config_config() {
    local start="." action="show" key="" value="" root=""
    if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
        c2_config_config_help
        return 0
    fi
    if [[ "${1:-}" == "init" ]]; then
        c2_die "$E_USAGE" "c2 config does not initialize a project." \
            "" "Use: c2 init"
    fi
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --path)
                start="${2:-}"
                c2_require_option_value --path "$start" "c2 config --help"
                shift 2
                ;;
            show | get | set | validate)
                action="$1"
                shift
                ;;
            -h | --help)
                c2_config_config_help
                return 0
                ;;
            --)
                shift
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 config --help"
                ;;
            *)
                if [[ "$action" == "get" && -z "$key" ]]; then
                    key="$1"
                elif [[ "$action" == "set" && -z "$key" ]]; then
                    key="$1"
                elif [[ "$action" == "set" && -z "$value" ]]; then
                    value="$1"
                elif [[ "$action" == "show" && "$start" == "." ]]; then
                    start="$1"
                else
                    c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 config --help"
                fi
                shift
                ;;
        esac
    done

    _c2_config_require_root root "$start"
    _c2_config_require_stored "$root" || return $?

    case "$action" in
        show)
            c2_config_store_hydrate_profile "$root"
            # Display only: keep escape sequences in the file off the terminal.
            local field=""
            for field in runtime language framework package_manager database docker cicd \
                infrastructure build_tool cloud structure platform environment_file confidence; do
                c2_display_escape "$(c2_project_profile_get "$field")"
                c2_project_profile_set "$field" "$C2_DISPLAY_OUT"
            done
            c2_project_profile_panel "$root"
            c2_config_store_print "$root"
            return 0
            ;;
        get)
            [[ -n "$key" ]] || c2_die "$E_USAGE" "Missing key." "Use: c2 config get KEY"
            if ! c2_config_has "$key" "$root"; then
                c2_die "$E_VALIDATION" "Configuration key is not set: $key"
            fi
            c2_display_escape "$(c2_config_get "$key" "$root")"
            printf '%s\n' "$C2_DISPLAY_OUT"
            return 0
            ;;
        set)
            [[ -n "$key" && -n "$value" ]] || c2_die "$E_USAGE" "Missing key or value." \
                "Use: c2 config set KEY VALUE"
            local profile_key=""
            profile_key="$(c2_config_store_editable_profile_key "$key")" || \
                c2_die "$E_USAGE" "Unknown configuration key: $key" "Run: c2 config --help"
            if c2_is_dry_run; then
                c2_display_escape "$value"
                c2_info "[dry-run] Would set $key = $C2_DISPLAY_OUT in .c2/config"
                return 0
            fi
            c2_config_store_hydrate_profile "$root"
            c2_project_profile_set "$profile_key" "$value"
            if ! c2_config_store_write_profile "$root"; then
                c2_die "$E_GENERAL" "Failed to update .c2/config"
            fi
            c2_success "Updated $key"
            return 0
            ;;
        validate)
            c2_config_validate "$root" || return "$E_VALIDATION"
            c2_success "Configuration is valid"
            return 0
            ;;
        *)
            c2_die "$E_USAGE" "Unknown config action: $action" "Run: c2 config --help"
            ;;
    esac
}
