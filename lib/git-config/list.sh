#!/usr/bin/env bash
# ==============================================================================
# C2 — git-config group | c2 git-config list
# Router: c2 git-config list → c2_git_config_list
#
# Lists every Git setting Git knows about, one per line, with its scope.
# Read-only; secret-looking values are hidden.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module git-config common

c2_git_config_list_help() {
    cat <<'HELP'
Usage:
  c2 git-config list [--local | --global | --system] [--origin] [--path DIR]

List every Git setting, one per line, as "scope  name=value" in the order Git
reads them (later lines win). Read-only.

Options:
  --local, --global, --system   List only that scope
  --origin                      Add the file each value comes from
  --path DIR                    Repository directory (default: current directory)
  -h, --help                    Show this help

Secret-looking settings (names containing token, password, secret, ...) show
*** instead of the value, and credentials inside URLs are hidden.

Examples:
  c2 git-config list
  c2 git-config list --global
  c2 git-config list --origin
HELP
}

c2_git_config_list() {
    c2_git_config_parse_args "scope path origin" "$@"
    if [[ "$C2_GC_HELP" == true ]]; then
        c2_git_config_list_help
        return 0
    fi
    if ((${#C2_GC_ARGS[@]} > 0)); then
        c2_die "$E_USAGE" "c2 git-config list does not take a setting name: ${C2_GC_ARGS[0]}" \
            "" "Read one setting:  c2 git-config get ${C2_GC_ARGS[0]}"
    fi
    c2_git_config_prepare read

    local scope_flag="" i=0 n=0 shown="" line=""
    scope_flag="$(c2_git_config_scope_flag)"
    c2_git_config_collect "$scope_flag"
    n=${#C2_GC_KEYS[@]}

    if ((n == 0)); then
        c2_info "No Git settings found${C2_GC_SCOPE:+ in the $C2_GC_SCOPE configuration}."
        return 0
    fi

    for ((i = 0; i < n; i++)); do
        shown="$(c2_git_config_display_value "${C2_GC_KEYS[$i]}" "${C2_GC_VALUES[$i]}")"
        printf -v line '%-7s %s=%s' "${C2_GC_SCOPES[$i]}" "${C2_GC_KEYS[$i]}" "$shown"
        if [[ "$C2_GC_ORIGIN" == true ]]; then
            line+="  ($(c2_display_path "${C2_GC_ORIGINS[$i]}"))"
        fi
        printf '%s\n' "$line"
    done
    return 0
}
