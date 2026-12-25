#!/usr/bin/env bash
# ==============================================================================
# C2 — history group | c2 search <mode> <text>  (read-only)
# Router: c2 history search / c2 search  ->  c2_history_search
#
# Searches the repository five ways: commit messages, commits that added/removed
# text (pickaxe), the current files (git grep), the history of a path, or by
# author. Prints "No matches" instead of failing on an empty result. No pager,
# never changes anything.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_history_search_help() {
    cat <<'HELP'
Usage:
  c2 search message|code|content|file|author <text>

Search the repository:
  message  commit messages
  code     commits that added or removed the text
  content  the current files
  file     the history of a path (follows renames)
  author   commits by an author

Options:
  -h, --help  Show this help

Examples:
  c2 search message "login"
  c2 search code "API_KEY"
  c2 search content "TODO"
  c2 search file src/app.js
  c2 search author "Sam"

Warnings:
  None (read-only).
HELP
}

c2_history_search() {
    local mode="" text="" have_text=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_history_search_help; return 0 ;;
            --) shift
                while [[ $# -gt 0 ]]; do
                    if [[ -z "$mode" ]]; then mode="$1"
                    elif [[ "$have_text" == false ]]; then text="$1"; have_text=true
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 search --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 search --help" ;;
            *)
                if [[ -z "$mode" ]]; then mode="$1"
                elif [[ "$have_text" == false ]]; then text="$1"; have_text=true
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 search --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$mode" ]] || c2_die "$E_USAGE" "Choose what to search." \
        "" "One of: message | code | content | file | author" \
        "Example:  c2 search message \"login\""
    case "$mode" in
        message | code | content | file | author) ;;
        *) c2_die "$E_USAGE" "Unknown search type: $mode" \
            "" "One of: message | code | content | file | author" ;;
    esac
    [[ "$have_text" == true && -n "$text" ]] || c2_die "$E_USAGE" "Give something to search for." \
        "" "Example:  c2 search $mode \"...\""

    c2_require_repo

    local fmt='%h  %ad  %an  %s'
    local -a gargs=()
    case "$mode" in
        message) gargs=(--no-pager log --date=short "--format=$fmt" "--grep=$text") ;;
        code)    gargs=(--no-pager log --date=short "--format=$fmt" "-S$text") ;;
        author)  gargs=(--no-pager log --date=short "--format=$fmt" "--author=$text") ;;
        file)    gargs=(--no-pager log --date=short "--format=$fmt" --follow -- "$text") ;;
        content) gargs=(--no-pager grep -n --color=never -e "$text") ;;
    esac

    c2_section "Search: $mode"

    local out="" rc=0
    out="$(git "${gargs[@]}" 2>/dev/null | c2_sanitize_stream)" || rc=$?

    # git grep exits 1 when nothing matched; the log searches just print nothing.
    if [[ "$mode" == "content" ]]; then
        if ((rc > 1)); then
            c2_die "$E_GIT" "Search failed (git exit $rc)."
        fi
    elif ((rc != 0)); then
        c2_die "$E_GIT" "Search failed (git exit $rc)."
    fi

    if [[ -z "$out" ]]; then
        c2_info "No matches for \"$text\"."
        return 0
    fi
    printf '%s\n' "$out"
}
