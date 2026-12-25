#!/usr/bin/env bash
# ==============================================================================
# C2 — github group | c2 github actions [list | view | watch | rerun | workflows]
# Router: c2 github actions [list | view | watch | rerun | workflows]  ->  c2_github_actions
#
# A layer over `gh run` and `gh workflow list`; only rerun changes anything.
#
# Exit codes: 0; 2 usage, or a change without a terminal and --yes; 3 gh missing;
# 6 not logged in, or gh failed; 7 declined; 8 not a repository, or wrong state.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module github common

c2_github_actions_help() {
    cat <<'HELP'
Usage:
  c2 github actions [list [--limit N]]
  c2 github actions view <RUN-ID> [--log]
  c2 github actions watch <RUN-ID>
  c2 github actions rerun <RUN-ID>
  c2 github actions workflows

Inspect GitHub Actions runs and workflows.

Options:
  --limit N   Number of runs to list (default 10)
  --log       Show the full log of a run
  -h, --help  Show this help

Examples:
  c2 github actions
  c2 github actions view 123456 --log
  c2 github actions watch 123456

Warnings:
  Requires gh. rerun asks first.
HELP
}

c2_github_actions() {
    local action="" id="" limit="" log=false
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_github_actions_help; return 0 ;;
            --limit)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 github actions --help"
                [[ "$2" =~ ^[1-9][0-9]*$ ]] || c2_die "$E_USAGE" "--limit needs a number above 0: $2"
                limit="$2"
                shift 2
                ;;
            --log) log=true; shift ;;
            -*) c2_die_unknown_option "$1" "c2 github actions --help" ;;
            *)
                if [[ -z "$action" ]]; then action="$1"
                elif [[ -z "$id" && "$action" =~ ^(view|watch|rerun)$ ]]; then id="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 github actions --help"; fi
                shift
                ;;
        esac
    done
    case "${action:=list}" in
        list | workflows) ;;
        view | watch | rerun)
            [[ "$id" =~ ^[1-9][0-9]*$ ]] ||
                c2_die "$E_USAGE" "Which run? Give its ID (see: c2 github actions)." "Example: c2 github actions $action 123456"
            ;;
        *) c2_die "$E_USAGE" "Unknown action: $action" "Use: list, view, watch, rerun or workflows" ;;
    esac
    if [[ -n "$limit" && "$action" != list ]]; then c2_die "$E_USAGE" "--limit only works with: c2 github actions list"; fi
    if [[ "$log" == true && "$action" != view ]]; then c2_die "$E_USAGE" "--log only works with: c2 github actions view"; fi

    c2_require_repo
    case "$action" in
        list) _c2_github_show run list --limit "${limit:-10}" ;;
        workflows) _c2_github_show workflow list ;;
        view)
            if [[ "$log" == true ]]; then _c2_github_show run view "$id" --log; else _c2_github_show run view "$id"; fi
            ;;
        watch)
            # gh redraws the screen itself; a spinner would draw over it.
            # shellcheck disable=SC2034 # read by c2_run_read
            local SHOW_SPINNER=false
            _c2_github_show run watch "$id"
            ;;
        rerun)
            _c2_github_ready "c2 --yes github actions rerun $id"
            _c2_github_change "Run $id again on GitHub?" "Y" run rerun "$id"
            if ! c2_is_dry_run; then c2_success "Started again. Follow it with:  c2 github actions watch $id"; fi
            ;;
    esac
}
