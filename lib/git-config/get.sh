#!/usr/bin/env bash
# ==============================================================================
# C2 — git-config group | c2 git-config get KEY
# Router: c2 git-config get → c2_git_config_get
#
# Reads one Git setting through `git config --get`. Prints only the value so it
# works in scripts. A setting that is not set exits E_VALIDATION (4); a real Git
# failure exits E_GIT (5), so callers can tell them apart.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module git-config common

c2_git_config_get_help() {
    cat <<'HELP'
Usage:
  c2 git-config get [--local | --global | --system] [--all] [--origin] [--path DIR] KEY

Print the value of one Git setting. Read-only. Any setting name works.

Without a scope flag, the value Git actually uses is printed (local beats
global beats system).

Options:
  --local, --global, --system   Read only from that scope
  --all                         Print every value of a multi-valued setting
  --origin                      Print "scope<TAB>file<TAB>value" instead of the value
  --path DIR                    Repository directory (default: current directory)
  -h, --help                    Show this help

Exit codes:
  0  value printed
  4  the setting is not set (nothing is printed)
  5  Git failed to read its configuration
  2  bad usage (for example an invalid setting name)

Secret-looking settings (names containing token, password, secret, ...) print
*** instead of the value, and credentials inside URLs are hidden.

Examples:
  c2 git-config get user.email
  c2 git-config get --global user.name
  c2 git-config get --origin init.defaultBranch
  c2 git-config get --all remote.origin.fetch
HELP
}

c2_git_config_get() {
    c2_git_config_parse_args "scope path origin all" "$@"
    if [[ "$C2_GC_HELP" == true ]]; then
        c2_git_config_get_help
        return 0
    fi
    if ((${#C2_GC_ARGS[@]} != 1)); then
        c2_die "$E_USAGE" "c2 git-config get needs exactly one setting name." \
            "Use: c2 git-config get KEY"
    fi
    local key="${C2_GC_ARGS[0]}"
    c2_git_config_require_key "$key"
    c2_git_config_prepare read

    local scope_flag="" mode="--get" scope="" origin="" value=""
    local rc=0 err="" found=0
    local -a args=()
    scope_flag="$(c2_git_config_scope_flag)"
    [[ "$C2_GC_ALL" == true ]] && mode="--get-all"
    [[ -n "$scope_flag" ]] && args+=("$scope_flag")
    args+=(-z)
    [[ "$C2_GC_ORIGIN" == true ]] && args+=(--show-scope --show-origin)
    args+=("$mode" -- "$key")

    c2_git_config_exec "${args[@]}"
    rc="$C2_GC_RC"
    err="$C2_GC_ERR"

    if ((rc == 0)); then
        if [[ "$C2_GC_ORIGIN" == true ]]; then
            while IFS= read -r -d '' scope && IFS= read -r -d '' origin && IFS= read -r -d '' value; do
                found=1
                printf '%s\t%s\t%s\n' "$scope" "${origin#file:}" "$(c2_git_config_display_value "$key" "$value")"
            done <"$C2_GC_OUTFILE"
        else
            while IFS= read -r -d '' value; do
                found=1
                printf '%s\n' "$(c2_git_config_display_value "$key" "$value")"
            done <"$C2_GC_OUTFILE"
        fi
        c2_git_config_exec_done
        ((found)) && return 0
        # Exit 0 with no output cannot happen for --get; treat it as unset.
        rc=1
    else
        c2_git_config_exec_done
    fi

    if ((rc == 1)); then
        # The name was validated above, so exit 1 means "not set" (not "invalid").
        local where="" other=""
        if [[ -n "$C2_GC_SCOPE" ]]; then
            where=" in the $C2_GC_SCOPE configuration"
            other="$(c2_git_config_scope_of "$key")"
            if [[ -n "$other" ]]; then
                c2_die "$E_VALIDATION" "Git setting is not set${where}: $key" \
                    "" "It is set in the $other configuration. Try without a scope flag:" \
                    "  c2 git-config get $key"
            fi
        fi
        c2_die "$E_VALIDATION" "Git setting is not set${where}: $key" \
            "" "Set it with: c2 git-config set $key VALUE"
    fi

    c2_die "$E_GIT" "Git could not read the setting: $key" \
        "" "$(c2_redact_url "$err")" "Git exit code: $rc"
}
