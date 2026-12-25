#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash pop [ref]  (restore, remove the entry)
# Router: c2 stash pop  ->  c2_stash_pop
#
# Re-applies a stash entry and removes it from the stash on success. On a
# conflict Git KEEPS the entry, so nothing is lost. Default entry is the newest
# (stash@{0}); a bare number n means stash@{n}.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_stash_pop_help() {
    cat <<'HELP'
Usage:
  c2 stash pop [stash@{n} | n]

Bring back a stashed change and remove it from the stash (default: newest).

Options:
  -h, --help  Show this help

Examples:
  c2 stash pop
  c2 stash pop 1

Warnings:
  On conflicts, the stash entry is kept so nothing is lost.
HELP
}

c2_stash_pop() {
    local ref=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_stash_pop_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { ref="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 stash pop --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 stash pop --help" ;;
            *)
                if [[ -z "$ref" ]]; then ref="$1"
                else c2_die "$E_USAGE" "Pop one entry at a time: unexpected '$1'." "Run: c2 stash pop --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo
    c2_require_no_operation

    [[ -z "$ref" ]] && ref="stash@{0}"
    [[ "$ref" =~ ^[0-9]+$ ]] && ref="stash@{$ref}"
    [[ "$ref" =~ ^stash@\{[0-9]+\}$ ]] ||
        c2_die "$E_VALIDATION" "Not a stash reference: $ref" "" "Use stash@{n} or n.  List entries with:  c2 stash list"
    git rev-parse -q --verify "$ref" >/dev/null 2>&1 || \
        c2_die "$E_VALIDATION" "No such stash: $ref" "" "List entries with:  c2 stash list"

    if [[ -n "$(git ls-files -u 2>/dev/null)" ]]; then
        c2_die "$E_REPO_STATE" "There are unresolved conflicts; nothing was popped." \
            "" "See them:  c2 merge conflicts" "Resolve them, stage them (c2 stage) and commit."
    fi

    c2_section "Pop stash"
    c2_kv "Entry" "$ref"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git stash pop $ref"
        return 0
    fi

    local rc=0
    c2_git_try stash pop "$ref" || rc=$?
    if ((rc == 0)); then
        c2_success "Popped $ref and removed it from the stash."
        return 0
    fi
    if [[ -z "$(git ls-files -u 2>/dev/null)" ]]; then
        c2_die "$E_GIT" "Could not pop $ref (git exit $rc)." \
            "" "Git's message above says why. The stash entry was KEPT."
    fi
    c2_die "$E_GIT" "Popping $ref produced conflicts (git exit $rc)." \
        "" "The stash entry was KEPT, so nothing is lost." \
        "Resolve the conflicts, then drop it:  c2 stash cleanup --drop $ref"
}
