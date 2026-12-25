#!/usr/bin/env bash
# ==============================================================================
# C2 — git-config group | c2 git-config set KEY VALUE
# Router: c2 git-config set → c2_git_config_set
#
# Writes one Git setting with `git config`. The default scope is LOCAL (this
# repository). --global and --system change files outside the repository, so
# they are explained and confirmed first.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module git-config common

c2_git_config_set_help() {
    cat <<'HELP'
Usage:
  c2 git-config set [--local | --global | --system] [--yes] [--path DIR] [--] KEY VALUE

Set one Git setting. Any setting name works.

Scope (where the value is stored):
  --local    This repository only (.git/config).            [default]
  --global   Your user account, every repository (~/.gitconfig).
  --system   Everyone on this computer (usually needs administrator rights).

--global and --system are explained and need confirmation. With no terminal
(scripts, CI) they refuse to run unless you add --yes. The default local scope
never asks.

Options:
  --yes, -y      Confirm a global/system change in advance
  --path DIR     Repository directory (default: current directory)
  --             Everything after it is KEY and VALUE, even if it starts with "-"
  -n, --dry-run  (global option, before the command) show what would run

Secret-looking settings (token, password, secret, ...) are written correctly
but never printed or logged; URL credentials are hidden in messages.

Examples:
  c2 git-config set user.email me@example.com
  c2 git-config set --global user.name "Ada Lovelace"
  c2 git-config set --global init.defaultBranch main --yes
  c2 git-config set core.editor -- -w
HELP
}

c2_git_config_set() {
    c2_git_config_parse_args "scope path yes" "$@"
    if [[ "$C2_GC_HELP" == true ]]; then
        c2_git_config_set_help
        return 0
    fi
    if ((${#C2_GC_ARGS[@]} != 2)); then
        c2_die "$E_USAGE" "c2 git-config set needs a setting name and a value." \
            "Use: c2 git-config set [--global] KEY VALUE" \
            "Quote values with spaces:  c2 git-config set user.name \"Ada Lovelace\""
    fi
    local key="${C2_GC_ARGS[0]}" value="${C2_GC_ARGS[1]}"
    c2_git_config_require_key "$key"
    c2_git_config_prepare write

    local flag="" shown="" rc=0
    flag="$(c2_git_config_scope_flag)"
    shown="$(c2_git_config_display_value "$key" "$value")"

    c2_git_config_confirm_write "$C2_GC_SCOPE" "set $key = $shown"

    c2_git_config_apply "$(c2_format_cmd git config "$flag" -- "$key" "$shown")" \
        "$flag" -- "$key" "$value" || rc=$?
    if ((rc != 0)); then
        c2_git_config_fail_write "set $key" "$rc"
    fi

    if c2_is_dry_run; then
        c2_info "Dry run: nothing was changed."
        return 0
    fi
    c2_success "Set $key = $shown  [$C2_GC_SCOPE]"
    return 0
}
