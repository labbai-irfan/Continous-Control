#!/usr/bin/env bash
# ==============================================================================
# C2 — git-config group | c2 git-config unset KEY
# Router: c2 git-config unset → c2_git_config_unset
#
# Removes one Git setting with `git config --unset`. Same scope rules as set:
# local by default, global/system explained and confirmed.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module git-config common

c2_git_config_unset_help() {
    cat <<'HELP'
Usage:
  c2 git-config unset [--local | --global | --system] [--all] [--yes] [--path DIR] KEY

Remove one Git setting from one scope. Any setting name works.

Scope:
  --local    This repository only (.git/config).            [default]
  --global   Your user account, every repository (~/.gitconfig).
  --system   Everyone on this computer.

--global and --system are explained and need confirmation. With no terminal
(scripts, CI) they refuse to run unless you add --yes.

Options:
  --all          Remove every value of a multi-valued setting
  --yes, -y      Confirm a global/system change in advance
  --path DIR     Repository directory (default: current directory)
  -h, --help     Show this help

Exit codes:
  0  removed
  4  the setting is not set in that scope (or has several values and --all
     was not given); nothing was changed
  5  Git failed to change the file

Examples:
  c2 git-config unset user.signingKey
  c2 git-config unset --global core.editor --yes
  c2 git-config unset --all remote.origin.fetch
HELP
}

c2_git_config_unset() {
    c2_git_config_parse_args "scope path all yes" "$@"
    if [[ "$C2_GC_HELP" == true ]]; then
        c2_git_config_unset_help
        return 0
    fi
    if ((${#C2_GC_ARGS[@]} != 1)); then
        c2_die "$E_USAGE" "c2 git-config unset needs exactly one setting name." \
            "Use: c2 git-config unset [--global] KEY"
    fi
    local key="${C2_GC_ARGS[0]}"
    c2_git_config_require_key "$key"
    c2_git_config_prepare write

    local flag="" count=0 rc=0 other="" mode="--unset" _c2_gc_value=""
    flag="$(c2_git_config_scope_flag)"
    [[ "$C2_GC_ALL" == true ]] && mode="--unset-all"

    # Look before changing anything: a missing setting or an ambiguous one is
    # reported clearly instead of surfacing Git's raw exit code 5.
    c2_git_config_exec "$flag" -z --get-all -- "$key"
    rc="$C2_GC_RC"
    if ((rc == 0)); then
        while IFS= read -r -d '' _c2_gc_value; do
            count=$((count + 1))
        done <"$C2_GC_OUTFILE"
    fi
    local err="$C2_GC_ERR"
    c2_git_config_exec_done

    if ((rc == 1)); then
        other="$(c2_git_config_scope_of "$key")"
        if [[ -n "$other" && "$other" != "$C2_GC_SCOPE" ]]; then
            c2_die "$E_VALIDATION" "Git setting is not set in the $C2_GC_SCOPE configuration: $key" \
                "" "It is set in the $other configuration. To remove it there:" \
                "  c2 git-config unset --${other} $key"
        fi
        c2_die "$E_VALIDATION" "Git setting is not set in the $C2_GC_SCOPE configuration: $key" \
            "Nothing was changed."
    elif ((rc != 0)); then
        c2_die "$E_GIT" "Git could not read the setting: $key" \
            "" "$(c2_redact_url "$err")" "Git exit code: $rc"
    fi
    if ((count > 1)) && [[ "$C2_GC_ALL" != true ]]; then
        c2_die "$E_VALIDATION" "$key has $count values in the $C2_GC_SCOPE configuration." \
            "Nothing was changed." \
            "" "Remove all of them with: c2 git-config unset --all $key"
    fi

    c2_git_config_confirm_write "$C2_GC_SCOPE" "remove $key"

    c2_git_config_apply "$(c2_format_cmd git config "$flag" "$mode" -- "$key")" \
        "$flag" "$mode" -- "$key" || rc=$?
    if ((rc != 0)); then
        c2_git_config_fail_write "remove $key" "$rc"
    fi

    if c2_is_dry_run; then
        c2_info "Dry run: nothing was changed."
        return 0
    fi
    c2_success "Removed $key  [$C2_GC_SCOPE]"
    return 0
}
