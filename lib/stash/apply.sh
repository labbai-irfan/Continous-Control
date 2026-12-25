#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash apply [ref]  (restore, keep the entry)
# Router: c2 stash apply  ->  c2_stash_apply
#
# Re-applies a stash entry onto the working tree and LEAVES it in the stash.
# Conflicts are possible; the entry is untouched, so nothing is lost. Default
# entry is the newest (stash@{0}); a bare number n means stash@{n}.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_stash_apply_help() {
    cat <<'HELP'
Usage:
  c2 stash apply [stash@{n} | n]

Bring back a stashed change and keep it in the stash (default: newest).

Options:
  -h, --help  Show this help

Examples:
  c2 stash apply
  c2 stash apply 2  # same as stash@{2}

Warnings:
  May produce conflicts.
HELP
}

c2_stash_apply() {
    local ref=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_stash_apply_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { ref="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 stash apply --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 stash apply --help" ;;
            *)
                if [[ -z "$ref" ]]; then ref="$1"
                else c2_die "$E_USAGE" "Apply one entry at a time: unexpected '$1'." "Run: c2 stash apply --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo
    c2_require_no_operation

    [[ -z "$ref" ]] && ref="stash@{0}"
    [[ "$ref" =~ ^[0-9]+$ ]] && ref="stash@{$ref}"
    git rev-parse -q --verify "$ref" >/dev/null 2>&1 || \
        c2_die "$E_VALIDATION" "No such stash: $ref" "" "List entries with:  c2 stash list"

    c2_section "Apply stash"
    c2_kv "Entry" "$ref"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git stash apply $ref"
        return 0
    fi

    local rc=0
    c2_git_try stash apply "$ref" || rc=$?
    if ((rc == 0)); then
        c2_success "Applied $ref (kept in the stash).  Remove it with:  c2 stash cleanup --drop $ref"
        return 0
    fi
    c2_die "$E_GIT" "Applying $ref produced conflicts or failed (git exit $rc)." \
        "" "The stash entry is unchanged, so nothing is lost." \
        "Resolve the conflicts, then commit — or discard with:  c2 restore --all"
}
