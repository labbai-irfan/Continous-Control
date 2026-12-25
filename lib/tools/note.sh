#!/usr/bin/env bash
# ==============================================================================
# C2 — tools group | c2 note  (extra text on a commit)
# Router: c2 tools note / c2 note  ->  c2_tools_note
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_tools_note_help() {
    cat <<'HELP'
Usage:
  c2 note [show] [REF]
  c2 note add -m TEXT [REF]
  c2 note remove [REF]
  c2 note list

Attach extra text to a commit without changing the commit. REF is the last commit
when you leave it out. (Git: git notes)

Options:
  -m, --message TEXT  The text of the note
  -f, --force         Replace the note that is there (asks first)
  -h, --help          Show this help

Examples:
  c2 note add -m "Tested on Linux"
  c2 note show HEAD~1
  c2 note list

Warnings:
  Notes are not sent by c2 push. To send them:
  c2 git push origin refs/notes/commits
HELP
}

c2_tools_note() {
    local action="" ref="" text="" force=false
    case "${1:-}" in
        show | add | remove | list) action="$1"; shift ;;
    esac
    while (($# > 0)); do
        case "$1" in
            -m | --message)
                (($# >= 2)) || c2_die "$E_USAGE" "Missing value for $1" "Run: c2 note --help"
                text="$2"
                shift 2
                ;;
            --message=*) text="${1#--message=}"; shift ;;
            -f | --force) force=true; shift ;;
            -h | --help) c2_tools_note_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 note --help" ;;
            *)
                [[ -z "$ref" ]] || c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 note --help"
                ref="$1"
                shift
                ;;
        esac
    done
    : "${action:=show}" "${ref:=HEAD}"
    if [[ "$action" != add && ( -n "$text" || "$force" == true ) ]]; then
        c2_die "$E_USAGE" "-m and --force belong to add." "Use: c2 note add -m \"text\" [REF]"
    fi

    c2_require_repo
    c2_require_commits
    if [[ "$action" == list ]]; then
        _c2_tools_note_list
        return 0
    fi
    c2_require_ref_arg commit "$ref"
    git rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such commit or ref: $ref" "" "Find one with:  c2 log"
    local id="" has=false
    id="$(git rev-parse --short "$ref^{commit}")"
    if git notes list "$ref^{commit}" >/dev/null 2>&1; then has=true; fi

    if [[ "$action" != add && "$has" == false ]]; then
        c2_info "$id has no note. Add one with:  c2 note add -m \"text\" $ref"
        return 0
    fi
    case "$action" in
        show) c2_git_read_safe plain notes show "$ref^{commit}" ;;
        add)
            if [[ -z "$text" ]] && c2_interaction_may_prompt; then
                c2_prompt text "Text of the note" "" || c2_cancelled "No text; no note was added."
            fi
            [[ -n "${text//[[:space:]]/}" ]] || c2_die "$E_USAGE" "The note needs a text." "Use: c2 note add -m \"text\""
            local -a gargs=(notes add -m "$text")
            if [[ "$has" == true ]]; then
                [[ "$force" == true ]] || c2_die "$E_VALIDATION" "$id already has a note." \
                    "" "Read it:     c2 note show $ref" "Replace it:  c2 note add --force -m \"text\" $ref"
                c2_confirm_destructive "The note of $id is replaced." "$(c2_format_cmd git notes add -f)"
                gargs+=(-f)
            fi
            c2_git "${gargs[@]}" "$ref^{commit}"
            c2_is_dry_run || c2_success "Added a note to $id."
            ;;
        remove)
            c2_confirm_destructive "The note of $id is deleted." "$(c2_format_cmd git notes remove "$ref")"
            c2_git notes remove "$ref^{commit}"
            c2_is_dry_run || c2_success "Deleted the note of $id."
            ;;
    esac
}

_c2_tools_note_list() {
    local ids="" id="" text=""
    ids="$(git notes list 2>/dev/null | cut -d' ' -f2)"
    c2_section "Notes"
    if [[ -z "$ids" ]]; then
        c2_info "No notes yet. Add one with:  c2 note add -m \"text\""
        return 0
    fi
    while IFS= read -r id; do
        text="$(git notes show "$id" 2>/dev/null | head -n 1 | c2_sanitize_stream)"
        c2_kv "$(git rev-parse --short "$id")" "$text"
    done <<<"$ids"
}
