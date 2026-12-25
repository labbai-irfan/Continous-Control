#!/usr/bin/env bash
# ==============================================================================
# C2 — github group | c2 github issues [list | create | view | close]
# Router: c2 github issues [list | create | view | close]  ->  c2_github_issues
#
# A layer over `gh issue`; create and close ask first.
#
# Exit codes: 0; 2 usage, or a change without a terminal and --yes; 3 gh missing;
# 6 not logged in, or gh failed; 7 declined; 8 not a repository, or wrong state.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module github common

c2_github_issues_help() {
    cat <<'HELP'
Usage:
  c2 github issues [list]
  c2 github issues create [--title T] [--body TEXT]
  c2 github issues view <N>
  c2 github issues close <N>

List, create, view and close GitHub issues.

Options:
  --title T    Issue title
  --body TEXT  Issue description
  -h, --help   Show this help

Examples:
  c2 github issues
  c2 github issues create --title "Login fails on Safari"
  c2 github issues view 17
  c2 github issues close 17

Warnings:
  Requires gh. create and close ask first.
HELP
}

c2_github_issues() {
    local action="" number="" title="" body="" have_title=false have_body=false create_opt=""
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_github_issues_help; return 0 ;;
            --title | --body)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 github issues --help"
                create_opt="$1"
                if [[ "$1" == --title ]]; then title="$2"; have_title=true; else body="$2"; have_body=true; fi
                shift 2
                ;;
            -*) c2_die_unknown_option "$1" "c2 github issues --help" ;;
            *)
                if [[ -z "$action" ]]; then action="$1"
                elif [[ -z "$number" && ("$action" == view || "$action" == close) ]]; then number="${1#\#}"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 github issues --help"; fi
                shift
                ;;
        esac
    done
    case "${action:=list}" in
        list | create) ;;
        view | close)
            [[ "$number" =~ ^[1-9][0-9]*$ ]] ||
                c2_die "$E_USAGE" "Which issue? Give its number." "Example: c2 github issues $action 17"
            ;;
        *) c2_die "$E_USAGE" "Unknown action: $action" "Use: list, create, view or close" ;;
    esac
    if [[ -n "$create_opt" && "$action" != create ]]; then
        c2_die "$E_USAGE" "$create_opt only works with: c2 github issues create"
    fi

    c2_require_repo
    case "$action" in
        list) _c2_github_show issue list ;;
        view) _c2_github_show issue view "$number" ;;
        close)
            _c2_github_ready "c2 --yes github issues close $number"
            _c2_github_change "Close issue #$number on GitHub?" "Y" issue close "$number"
            if ! c2_is_dry_run; then c2_success "Closed issue #$number."; fi
            ;;
        create)
            _c2_github_ready "c2 --yes github issues create --title \"...\""
            _c2_github_ask_text issue "Give one:  c2 github issues create --title \"...\"" ""
            c2_section "New issue"
            c2_kv "Title" "$title"
            _c2_github_change "Open this issue on GitHub now?" "Y" issue create --title "$title" --body "$body"
            if ! c2_is_dry_run; then c2_success "Issue opened."; fi
            ;;
    esac
}
