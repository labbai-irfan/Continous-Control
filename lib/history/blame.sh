#!/usr/bin/env bash
# ==============================================================================
# C2 — history group | c2 blame  (read-only)
# Router: c2 history blame / c2 blame  ->  c2_history_blame
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_history_blame_help() {
    cat <<'HELP'
Usage:
  c2 blame <file> [-L FROM,TO] [REF]

Show who last changed each line of a file, when, and in which commit.

Options:
  -L FROM,TO  Only these lines, e.g. -L 10,20
  -w          Ignore changes in spaces
  -C          Also find lines that were moved from other files
  -h, --help  Show this help

Examples:
  c2 blame src/app.js
  c2 blame src/app.js -L 40,60
  c2 blame src/app.js v1.0.0      # as it was in v1.0.0

Warnings:
  None (read-only).
HELP
}

c2_history_blame() {
    local file="" ref=""
    local -a opts=() words=()
    while (($# > 0)); do
        case "$1" in
            -L)
                (($# >= 2)) || c2_die "$E_USAGE" "-L needs lines, e.g. -L 10,20" "Run: c2 blame --help"
                opts+=(-L "$2")
                shift 2
                ;;
            -L?*) opts+=("$1"); shift ;;
            -w | -C) opts+=("$1"); shift ;;
            -h | --help) c2_history_blame_help; return 0 ;;
            --) shift; words+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 blame --help" ;;
            *) words+=("$1"); shift ;;
        esac
    done
    ((${#words[@]} > 0)) || c2_die "$E_USAGE" "Name a file." "Use: c2 blame <file>"
    ((${#words[@]} <= 2)) || c2_die "$E_USAGE" "Unexpected argument: ${words[2]}" "Run: c2 blame --help"
    file="${words[0]}"
    ref="${words[1]:-}"

    c2_require_repo
    c2_require_commits
    # Git's own order is REF FILE; take that too.
    if [[ -n "$ref" ]] && ! git rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1; then
        file="$ref"
        ref="${words[0]}"
    fi
    if [[ -n "$ref" ]]; then
        c2_require_ref_arg commit "$ref"
        git rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1 ||
            c2_die "$E_VALIDATION" "No such commit or ref: $ref" "" "Find one with:  c2 log"
        opts+=("$ref")
    fi
    c2_git_read_safe page blame --date=short "${opts[@]+"${opts[@]}"}" -- "$file" ||
        c2_die "$E_VALIDATION" "Git could not show this (see above)." \
            "" "The file must be committed; check the name and the line numbers."
}
