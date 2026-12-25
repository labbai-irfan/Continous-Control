#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash cleanup  (DESTRUCTIVE: drop one / clear all)
# Router: c2 stash cleanup  ->  c2_stash_cleanup
#
# Deletes stash entries. --drop <ref> removes one; --clear removes all. Always
# confirms first. Dropped entries are hard to recover, so the recovery commit id
# is printed after a --drop. A bare number n means stash@{n}.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_stash_cleanup_help() {
    cat <<'HELP'
Usage:
  c2 stash cleanup --drop <stash@{n} | n>
  c2 stash cleanup --clear

Delete one stash entry or all of them.

Options:
  --drop REF  Delete one entry
  --clear     Delete every entry
  -h, --help  Show this help

Examples:
  c2 stash cleanup --drop 1
  c2 stash cleanup --clear

Warnings:
  DESTRUCTIVE: dropped stashes are hard to recover (the ID needed to
  recover is printed). Asks first.
HELP
}

c2_stash_cleanup() {
    local mode="" ref=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --drop) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--drop needs a stash reference." "Run: c2 stash cleanup --help"
                mode="drop"; ref="$1"; shift ;;
            --drop=*) mode="drop"; ref="${1#--drop=}"; shift ;;
            --clear) mode="clear"; shift ;;
            -h | --help) c2_stash_cleanup_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 stash cleanup --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 stash cleanup --help" ;;
        esac
    done

    [[ -n "$mode" ]] || c2_die "$E_USAGE" "Choose what to delete." \
        "" "One entry:  c2 stash cleanup --drop <ref>" \
        "Everything:  c2 stash cleanup --clear"

    c2_require_repo

    if [[ -z "$(git stash list 2>/dev/null)" ]]; then
        c2_info "No stashes to delete."
        return 0
    fi

    if [[ "$mode" == "drop" ]]; then
        [[ "$ref" =~ ^[0-9]+$ ]] && ref="stash@{$ref}"
        [[ "$ref" =~ ^stash@\{[0-9]+\}$ ]] ||
            c2_die "$E_VALIDATION" "Not a stash reference: $ref" "" "Use stash@{n} or n.  List entries with:  c2 stash list"
        git rev-parse -q --verify "$ref" >/dev/null 2>&1 || \
            c2_die "$E_VALIDATION" "No such stash: $ref" "" "List entries with:  c2 stash list"

        local sha=""
        sha="$(git rev-parse --short "$ref" 2>/dev/null || true)"

        c2_section "Drop stash"
        c2_kv "Entry" "$ref"
        [[ -n "$sha" ]] && c2_kv "Commit" "$sha"
        c2_confirm_destructive "Delete stash $ref. Dropped stashes are hard to recover." \
            "$(c2_format_cmd git stash drop "$ref")"
        if c2_is_dry_run; then c2_info "[dry-run] Would run: git stash drop $ref"; return 0; fi

        c2_git stash drop "$ref"
        c2_success "Dropped $ref.${sha:+  Recover it (until Git prunes it) with:  git stash apply $sha}"
        return 0
    fi

    # --clear
    local count=0
    count="$(git stash list 2>/dev/null | grep -c . || true)"
    c2_section "Clear all stashes"
    c2_kv "Entries" "$count"
    c2_confirm_destructive "Delete ALL $count stash entries. This cannot be easily undone." \
        "$(c2_format_cmd git stash clear)"
    if c2_is_dry_run; then c2_info "[dry-run] Would run: git stash clear"; return 0; fi

    c2_git stash clear
    c2_success "Cleared all stashes."
}
