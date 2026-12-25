#!/usr/bin/env bash
# ==============================================================================
# C2 — github group | c2 github cli  (any gh command, with a question before changes)
# Router: c2 github cli ARGS...  ->  c2_github_cli
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_github_cli_help() {
    cat <<'HELP'
Usage:
  c2 github cli <gh command> [any gh options]

Run any command of the GitHub CLI (gh) with any of its options, exactly as you would
write it after "gh". Use it for what has no C2 command of its own.

C2 asks before a command that changes something. The exit code is gh's.

Options:
  -h, --help  Show this help (help of a gh command: c2 github cli <command> --help)

Examples:
  c2 github cli search repos "bash cli" --limit 5
  c2 github cli label list
  c2 github cli gist create notes.txt
  c2 --dry-run github cli repo delete me/old   # show it, do not run it

Warnings:
  Changes are made on GitHub. Without a terminal they need --yes before "github".
HELP
}

c2_github_cli() {
    if (($# == 0)); then
        c2_github_cli_help
        return 0
    fi
    local kind=""
    kind="$(_c2_github_cli_kind "$@")"

    if c2_is_dry_run && [[ "$kind" != read ]]; then
        c2_run gh "$@"
        return 0
    fi
    c2_gh_require --no-auth
    case "$kind" in
        delete) c2_confirm_destructive "This deletes or closes something on GitHub." "$(c2_format_cmd gh "$@")" ;;
        change) c2_confirm_or_cancel "This can change something. Run gh $1${2:+ $2}?" "Y" ;;
    esac

    # Straight to gh: it may need the terminal for a question or an editor.
    local rc=0
    c2_log_cmd gh "$@"
    gh "$@" || rc=$?
    return "$rc"
}

# Prints read, run (changes nothing on GitHub, but does something here), change or
# delete. What is not known, such as an extension, counts as a change.
_c2_github_cli_kind() {
    local arg="" one="" two="" before=""
    for arg in "$@"; do
        case "$arg" in
            -h | --help)
                # After another option it can be the value of that option.
                if [[ "$before" != -* ]]; then echo read; return 0; fi
                ;;
            -*) ;;
            *) if [[ -z "$one" ]]; then one="$arg"; elif [[ -z "$two" ]]; then two="$arg"; fi ;;
        esac
        before="$arg"
    done
    case "$one" in
        "" | help | version | completion | status | search | licenses) echo read; return 0 ;;
        browse) echo run; return 0 ;;
        api) shift; _c2_github_cli_api_kind "$@"; return 0 ;;
        auth | codespace | cs | discussion | gist | issue | org | pr | project | release | repo | skill | \
            cache | run | workflow | agent-task | alias | attestation | config | extension | gpg-key | \
            label | ruleset | secret | ssh-key | variable) ;;
        *) echo change; return 0 ;;
    esac
    # "gh -R me/app pr list": the value of -R is not the command.
    if [[ "$1" == -* ]]; then echo change; return 0; fi
    case "$two" in
        list | ls | view | status | diff | checks | watch | verify | verify-asset | \
            search | check | logs | token | get) echo read ;;
        clone | download) echo run ;;
        delete | remove | rm | clear | close | archive | cancel | transfer | delete-asset | disable | \
            logout | lock | unlink | *-delete) echo delete ;;
        *) echo change ;;
    esac
}

# gh api sends GET unless a method or a field is given.
_c2_github_cli_api_kind() {
    local method="" fields=false graphql=false mutation=false arg="" expect=false
    for arg in "$@"; do
        if [[ "$expect" == true ]]; then method="$arg"; expect=false; continue; fi
        case "$arg" in
            # Short options can be joined: -iX DELETE, -iXDELETE.
            --method | -X | -[!-]*X) expect=true ;;
            -X* | -[!-]*X*) method="${arg#*X}" ;;
            --method=*) method="${arg#--method=}" ;;
            -[fF]* | -[!-]*[fF]* | --field* | --raw-field* | --input*) fields=true ;;
            graphql) graphql=true ;;
        esac
        # A query from a file or standard input cannot be checked.
        if [[ "$arg" == *mutation* || "$arg" == *=@* || "$arg" == --input* ]]; then mutation=true; fi
    done
    method="${method#=}"
    case "${method^^}" in
        GET | HEAD) echo read ;;
        DELETE) echo delete ;;
        "")
            if [[ "$graphql" == true ]]; then
                if [[ "$mutation" == true ]]; then echo change; else echo read; fi
            elif [[ "$fields" == true ]]; then echo change
            else echo read; fi
            ;;
        *) echo change ;;
    esac
}
