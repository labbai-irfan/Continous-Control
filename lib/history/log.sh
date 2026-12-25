#!/usr/bin/env bash
# ==============================================================================
# C2 — history group | c2 log  (read-only)
# Router: c2 history log / c2 log  ->  c2_history_log
# A readable commit history with date and author, with a few filters. Paths go
# after `--`. No pager (prints straight to stdout). Never changes anything.
# On a terminal: "2 hours ago" and a mark for commits on no remote. Redirected: the
# date as 2026-01-31 and no marks, so scripts can rely on it.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_history_log_help() {
    cat <<'HELP'
Usage:
  c2 log [-n N] [--graph] [--author A] [--since DATE] [-- path]

Recent commits with date and author, with optional filters. On a terminal, commits
that you have not sent yet are marked. Redirected output has plain dates.

Options:
  -n, --number N  Number of commits (default: HISTORY_LIMIT)
  --graph         Draw branch and merge lines
  --author A      Only commits by A
  --since DATE    Only commits after DATE, e.g. "2 weeks ago" or 2026-01-31
  -h, --help      Show this help

Examples:
  c2 log
  c2 log --author "Sam" --since "1 month ago"
  c2 log -- src/app.js                         # history of one file

Warnings:
  None (read-only).
HELP
}

c2_history_log() {
    local n="" graph=false author="" since=""
    local -a paths=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -n | --number) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "-n needs a number." "Run: c2 log --help"
                n="$1"; shift ;;
            -n*) n="${1#-n}"; shift ;;
            --number=*) n="${1#--number=}"; shift ;;
            --graph) graph=true; shift ;;
            --author) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--author needs a value." "Run: c2 log --help"
                author="$1"; shift ;;
            --author=*) author="${1#--author=}"; shift ;;
            --since) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--since needs a value." "Run: c2 log --help"
                since="$1"; shift ;;
            --since=*) since="${1#--since=}"; shift ;;
            -h | --help) c2_history_log_help; return 0 ;;
            --) shift; paths+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 log --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "" "Put paths after --:  c2 log -- <path>" ;;
        esac
    done

    [[ -n "$n" ]] || n="${HISTORY_LIMIT:-20}"
    [[ "$n" =~ ^[1-9][0-9]*$ ]] || c2_die "$E_USAGE" "Not a positive number: $n" "Run: c2 log --help"

    c2_require_repo
    if ! c2_has_commits; then
        c2_info "No commits yet."
        return 0
    fi

    # 0x01 separates what _c2_history_log_friendly puts together again.
    local format='%h  %ad  %an  %s'
    if [[ -t 1 ]]; then format='%x01%H%x01%h%x01%ar%x01%an  %s'; fi
    local -a gargs=(--no-pager log "--max-count=$n" --date=short "--format=$format")
    [[ "$graph" == true ]] && gargs+=(--graph)
    [[ -n "$author" ]] && gargs+=("--author=$author")
    [[ -n "$since" ]] && gargs+=("--since=$since")
    ((${#paths[@]})) && gargs+=(-- "${paths[@]}")

    # Only the graph is coloured: the format itself has no colours.
    local mode=plain
    [[ "$graph" == true ]] && mode=colour
    if [[ -t 1 ]]; then
        _c2_history_log_friendly "$mode" "${gargs[@]}"
    else
        c2_git_read_safe "$mode" "${gargs[@]}"
    fi
}

# The commits of this branch that are on no remote, one per line. Nothing when
# there is no remote: then no commit can be sent.
_c2_history_log_unsent() {
    if [[ -z "$(git remote)" ]]; then return 0; fi
    if [[ -n "$(c2_upstream)" ]]; then
        git rev-list '@{upstream}..HEAD' 2>/dev/null
    else
        git rev-list HEAD --not --remotes 2>/dev/null
    fi
}

_c2_history_log_friendly() {
    local mode="$1" unsent="" mark="*" count=0 colour="" rc=0
    shift
    if [[ "$C2_SYM_BULLET" != - ]]; then mark=$'\342\206\221'; fi
    if [[ "$mode" == colour && -n "$C_RESET" ]]; then colour=colour; fi
    unsent="$(_c2_history_log_unsent)" || unsent=""
    if [[ -n "$unsent" ]]; then count="$(grep -c . <<<"$unsent")"; fi

    # The list goes in through the environment: it can be long, and -v would
    # interpret backslashes. "1 year, 2 months ago" is shortened to "1 year ago".
    c2_git_read -c "color.ui=$([[ -n "$colour" ]] && echo always || echo never)" "$@" |
        C2_UNSENT="$unsent" LC_ALL=C awk -v mark="$mark" -v any="$count" '
        BEGIN {
            FS = "\001"
            k = split(ENVIRON["C2_UNSENT"], ids, "\n")
            for (i = 1; i <= k; i++) sent[ids[i]] = 1
        }
        NF < 5 { print; next }
        {
            date = $4
            sub(/, [0-9]+ months? ago$/, " ago", date)
            rest = $5
            for (i = 6; i <= NF; i++) rest = rest "?" $i
            lead = ""
            if (any > 0) lead = (($2 in sent) ? mark : " ") " "
            printf "%s%s%s  %-14s  %s\n", $1, lead, $3, date, rest
        }' | c2_sanitize_stream "$colour" || rc=$?
    if ((rc != 0 && rc != 141)); then return "$rc"; fi

    if ((count > 0)); then
        printf '\n%s %s not sent yet. Send with:  %s\n' "$mark" \
            "$( ((count == 1)) && echo '1 commit is' || echo "$count commits are")" \
            "$([[ -n "$(c2_upstream)" ]] && echo 'c2 sync' || echo 'c2 push')"
    fi
}
