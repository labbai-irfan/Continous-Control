#!/usr/bin/env bash
# ==============================================================================
# C2 — merge group | c2 merge conflicts [--tool]  (read-only unless --tool)
# Router: c2_merge_conflicts
# Lists files with merge conflicts and how many conflict blocks each has.
# --tool opens the configured merge tool (git mergetool).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_merge_conflicts_help() {
    cat <<'HELP'
Usage:
  c2 merge conflicts [--tool]

List files with merge conflicts and how many conflict blocks each has.

Options:
  --tool      Open your configured merge tool (git mergetool)
  -h, --help  Show this help

Examples:
  c2 merge conflicts
  c2 merge conflicts --tool

Warnings:
  None.
HELP
}

c2_merge_conflicts() {
    local tool=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --tool) tool=true; shift ;;
            -h | --help) c2_merge_conflicts_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 merge conflicts --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 merge conflicts --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 merge conflicts --help" ;;
        esac
    done

    c2_require_repo

    local -a files=()
    mapfile -t files < <(git diff --name-only --diff-filter=U 2>/dev/null)

    c2_section "Merge conflicts"
    if ((${#files[@]} == 0)); then
        c2_info "No conflicted files."
        return 0
    fi

    local f="" n=""
    for f in "${files[@]}"; do
        n="$(grep -c '^<<<<<<<' "$f" 2>/dev/null || true)"
        c2_kv "$f" "${n:-0} conflict block(s)"
    done

    if [[ "$tool" == true ]]; then
        if c2_is_dry_run; then
            c2_info "[dry-run] Would run: git mergetool"
            return 0
        fi
        c2_git_try mergetool || c2_warn "The merge tool exited non-zero; resolve the files by hand if needed."
        return 0
    fi

    c2_info "Edit each file, stage it with c2 stage, then:  c2 merge continue"
    c2_info "Or cancel the merge:  c2 merge abort"
}
