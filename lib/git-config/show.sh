#!/usr/bin/env bash
# ==============================================================================
# C2 — git-config group | c2 git-config [show]
# Router: c2 git-config → c2_git_config_show
#
# Read-only summary of the Git settings people change most, with the scope each
# value comes from. For any other setting use: c2 git-config get / list.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

c2_load_module git-config common

# Settings shown by `show`. This is a convenience summary only: get, set,
# unset and list work with ANY setting name.
C2_GIT_CONFIG_SHOW_KEYS=(
    user.name
    user.email
    user.signingKey
    commit.gpgSign
    init.defaultBranch
    core.editor
    core.autocrlf
    core.eol
    pull.rebase
    push.default
    push.autoSetupRemote
    fetch.prune
    rebase.autoStash
    merge.ff
    credential.helper
    color.ui
)

c2_git_config_show_help() {
    cat <<'HELP'
Usage:
  c2 git-config [show] [--local | --global | --system] [--origin] [--path DIR]

Show the common Git settings and where each value comes from. Read-only.

Scope (which Git configuration file a value lives in):
  local     This repository only (.git/config)
  global    Your user account, all repositories (~/.gitconfig)
  system    Everyone on this computer
Without a scope flag, the value Git actually uses is shown (local beats
global beats system) and a note says what it overrides.

Options:
  --local, --global, --system   Show only that scope
  --origin                      Also show the file each value is read from
  --path DIR                    Repository directory (default: current directory)
  -h, --help                    Show this help

This is not `c2 config` (C2 project settings in .c2/config).
Other settings: c2 git-config get KEY | c2 git-config list

Examples:
  c2 git-config
  c2 git-config show --global
  c2 git-config show --origin
HELP
}

c2_git_config_show() {
    c2_git_config_parse_args "scope path origin" "$@"
    if [[ "$C2_GC_HELP" == true ]]; then
        c2_git_config_show_help
        return 0
    fi
    if ((${#C2_GC_ARGS[@]} > 0)); then
        c2_die "$E_USAGE" "c2 git-config show does not take a setting name: ${C2_GC_ARGS[0]}" \
            "" "Read one setting:   c2 git-config get ${C2_GC_ARGS[0]}" \
            "List everything:    c2 git-config list"
    fi

    c2_git_config_prepare read

    local scope_flag="" where="" label="" i=0 n=0
    local key="" want="" winner=-1 overridden="" value="" shown="" note=""
    scope_flag="$(c2_git_config_scope_flag)"
    c2_git_config_collect "$scope_flag"
    n=${#C2_GC_KEYS[@]}

    if c2_git_config_in_repo; then
        where="$(git -C "$C2_GC_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
        [[ -n "$where" ]] || where="$(git -C "$C2_GC_DIR" rev-parse --absolute-git-dir 2>/dev/null || true)"
        where="$(c2_display_path "$where")"
    else
        where="${C_MUTED:-}not inside a repository (local settings unavailable)${C_RESET:-}"
    fi
    if [[ -n "$C2_GC_SCOPE" ]]; then
        label="$C2_GC_SCOPE only"
    else
        label="effective value (local > global > system)"
    fi

    c2_section "Git configuration"
    c2_kv "Repository" "$where"
    c2_kv "Showing" "$label"
    printf '\n'

    for key in "${C2_GIT_CONFIG_SHOW_KEYS[@]}"; do
        want="${key,,}"
        winner=-1
        overridden=""
        for ((i = 0; i < n; i++)); do
            if [[ "${C2_GC_KEYS[$i],,}" == "$want" ]]; then
                if ((winner >= 0)) && [[ "${C2_GC_SCOPES[$winner]}" != "${C2_GC_SCOPES[$i]}" ]]; then
                    if [[ " $overridden " != *" ${C2_GC_SCOPES[$winner]} "* ]]; then
                        overridden+="${overridden:+ }${C2_GC_SCOPES[$winner]}"
                    fi
                fi
                winner=$i
            fi
        done

        if ((winner < 0)); then
            c2_kv "$key" "${C_MUTED:-}(not set)${C_RESET:-}"
            continue
        fi

        value="${C2_GC_VALUES[$winner]}"
        shown="$(c2_git_config_display_value "$key" "$value")"
        [[ -n "$shown" ]] || shown='""'
        note="${C2_GC_SCOPES[$winner]}"
        if [[ -n "$overridden" ]]; then
            note+=", overrides ${overridden}"
        fi
        if [[ "$C2_GC_ORIGIN" == true ]]; then
            note+=": $(c2_display_path "${C2_GC_ORIGINS[$winner]}")"
        fi
        c2_kv "$key" "${shown}  ${C_MUTED:-}[${note}]${C_RESET:-}"
    done

    printf '\nOther settings:  c2 git-config get KEY   |   c2 git-config list\n'
    printf 'Change a value:  c2 git-config set KEY VALUE   (this repository by default)\n'
    return 0
}
