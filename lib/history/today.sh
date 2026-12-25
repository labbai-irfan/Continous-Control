#!/usr/bin/env bash
# ==============================================================================
# C2 — history group | c2 today  (read-only)
# Router: c2 history today / c2 today  ->  c2_history_today
# What you saved since midnight, what is not saved or sent yet, and what to do
# next. Only your own commits, on every local branch. No network.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module history log
c2_load_module status collect
c2_load_module status render

c2_history_today_help() {
    cat <<'HELP'
Usage:
  c2 today

Show your day: what you saved since midnight, what is not saved or sent yet, and
what you can do next.

Options:
  -h, --help  Show this help

Examples:
  c2 today

Notes:
  Lists your own commits (by your Git email) on all branches of this computer.
  Commits marked with an arrow are not sent yet.

Warnings:
  None (read-only, no network).
HELP
}

# _c2_history_today_list UNSENT ARGS... - one line per commit that ARGS select:
# time, mark, short id, subject, and the branch when it is not the current one.
_c2_history_today_list() {
    local unsent=$'\n'"$1"$'\n' mark="*" id="" short="" time="" ref="" subject="" sign=""
    shift
    if [[ "$C2_SYM_BULLET" != - ]]; then mark=$'\342\206\221'; fi
    while IFS=$'\001' read -r id short time ref subject; do
        sign=" "
        if [[ "$unsent" == *$'\n'"$id"$'\n'* ]]; then sign="$mark"; fi
        c2_display_escape "$subject"
        subject="$C2_DISPLAY_OUT"
        if [[ "$ref" != HEAD ]]; then
            c2_display_escape "${ref#refs/heads/}"
            subject+="  ($C2_DISPLAY_OUT)"
        fi
        printf '  %s %s %s  %s\n' "$time" "$sign" "$short" "$subject"
    done < <(git --no-pager log --no-color --source --since=midnight --date=format-local:%H:%M \
        --format='%H%x01%h%x01%cd%x01%S%x01%s' "${@}")
}

c2_history_today() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_history_today_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 today --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 today --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 today --help" ;;
        esac
    done

    c2_status_collect

    local ident="" here="" other="" unsent="" hints=""
    local -a mine=()
    # "Name <email> time zone". Without an identity, everyone's commits are listed.
    ident="$(git var GIT_AUTHOR_IDENT 2>/dev/null)" || ident=""
    if [[ "$ident" == *"<"?*">"* ]]; then
        ident="${ident%>*}"
        mine=(--fixed-strings "--author=<${ident##*<}>")
    fi

    if [[ "$_C2_STATUS_HAS_COMMIT" == true ]]; then
        unsent="$(_c2_history_log_unsent)" || unsent=""
        here="$(_c2_history_today_list "$unsent" "${mine[@]+"${mine[@]}"}" HEAD --)"
    fi
    unsent=""
    if [[ "$_C2_STATUS_HAS_REMOTE" == true ]]; then
        unsent="$(git rev-list --branches --not --remotes 2>/dev/null)" || unsent=""
    fi
    if [[ "$_C2_STATUS_HAS_COMMIT" == true ]]; then
        other="$(_c2_history_today_list "$unsent" "${mine[@]+"${mine[@]}"}" --branches --not HEAD --)"
    else
        other="$(_c2_history_today_list "$unsent" "${mine[@]+"${mine[@]}"}" --branches --)"
    fi

    printf '%s%s%s\n' "$C_BOLD" "$(c2_status_line)" "$C_RESET"
    if [[ -n "$here" ]]; then printf '\nSaved today:\n%s\n' "$here"; fi
    if [[ -n "$other" ]]; then printf '\nSaved today on other branches:\n%s\n' "$other"; fi
    if [[ -z "$here$other" ]]; then printf '\nNothing saved yet today.\n'; fi

    hints="$(_c2_status_print_hints)"
    if [[ -n "$hints" ]]; then printf '\nNext:\n%s\n' "$hints"; fi
}
