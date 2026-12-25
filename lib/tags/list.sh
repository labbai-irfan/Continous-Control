#!/usr/bin/env bash
# ==============================================================================
# C2 — tags group | c2 tag list [pattern]  (read-only)
# Router: c2 tag list  ->  c2_tags_list
# Lists tags newest first with their date and (for annotated tags) subject.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_tags_list_help() {
    cat <<'HELP'
Usage:
  c2 tag list [pattern]

List tags, newest first, with date and message. A pattern (shell glob) filters
by name, e.g. "v1.*".

Options:
  -l, --list      Accepted because Git has it
  --contains REF  Only tags that contain commit REF
  -h, --help      Show this help

Git's own options also work and go to the C2 command for it:
  c2 tag -a NAME -m TEXT, -s NAME      c2 tag create
  c2 tag -d NAME                       c2 tag delete

Examples:
  c2 tag list
  c2 tag list "v1.*"

Warnings:
  None (read-only).
HELP
}

c2_tags_list() {
    local -a positional=()
    local contains=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_tags_list_help; return 0 ;;
            -l | --list) shift ;;
            --contains)
                (($# >= 2)) || c2_die "$E_USAGE" "--contains needs a commit." "Run: c2 tag list --help"
                contains="$2"
                shift 2
                ;;
            --contains=*) contains="${1#--contains=}"; shift ;;
            -a | --annotate | -s | --sign | -m* | --message=*)
                c2_load_module tags create
                c2_tags_create "${positional[@]+"${positional[@]}"}" "$@"
                return 0
                ;;
            -d | --delete) shift; c2_load_module tags delete; c2_tags_delete "$@"; return 0 ;;
            --) shift; positional+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 tag list --help" ;;
            *) positional+=("$1"); shift ;;
        esac
    done
    if ((${#positional[@]} > 1)); then
        c2_die "$E_USAGE" "Give at most one pattern." "Run: c2 tag list --help"
    fi
    local pattern="${positional[0]:-}"

    c2_require_repo

    local -a refargs=(for-each-ref --sort=-creatordate
        --format='%(refname:short)	%(creatordate:short)	%(contents:subject)')
    if [[ -n "$contains" ]]; then
        git rev-parse -q --verify "$contains^{commit}" >/dev/null 2>&1 ||
            c2_die "$E_VALIDATION" "No such commit or ref: $contains"
        refargs+=("--contains=$contains")
    fi
    if [[ -n "$pattern" ]]; then
        refargs+=("refs/tags/$pattern")
    else
        refargs+=(refs/tags)
    fi

    local out=""
    out="$(git "${refargs[@]}" 2>/dev/null | c2_sanitize_stream || true)"

    c2_section "Tags"
    if [[ -z "$out" ]]; then
        if [[ -n "$pattern" ]]; then
            c2_info "No tags match '$pattern'."
        elif [[ -n "$contains" ]]; then
            c2_info "No tag contains $contains."
        else
            c2_info "No tags yet."
            c2_info "Create one with:  c2 tag create v1.0.0 -m \"First release\""
        fi
        return 0
    fi

    local name="" date="" subject=""
    while IFS=$'\t' read -r name date subject; do
        [[ -n "$name" ]] || continue
        c2_kv "$name" "$date${subject:+  —  $subject}"
    done <<< "$out"
}
