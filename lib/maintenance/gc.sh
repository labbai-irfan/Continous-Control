#!/usr/bin/env bash
# ==============================================================================
# C2 — maintenance group | c2 maintenance gc [--aggressive] [--prune-now]
# Router: c2 maintenance gc  ->  c2_maintenance_gc
#
# Compacts the object database. Plain gc is safe (it keeps recent unreachable
# objects). --aggressive / --prune-now remove unreachable objects for good, so
# they confirm first. Never touches the working tree.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_maintenance_gc_help() {
    cat <<'HELP'
Usage:
  c2 maintenance gc [--aggressive] [--prune-now]

Compress and clean up the repository database.

Options:
  --aggressive  Slower, stronger compression
  --prune-now   Remove unreachable objects immediately
  -h, --help    Show this help

Examples:
  c2 maintenance gc
  c2 maintenance gc --aggressive

Warnings:
  --aggressive and --prune-now permanently remove unreachable objects, so
  lost commits can no longer be recovered. Asks first.
HELP
}

c2_maintenance_gc() {
    local aggressive=false prune_now=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --aggressive) aggressive=true; shift ;;
            --prune-now) prune_now=true; shift ;;
            -h | --help) c2_maintenance_gc_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 maintenance gc --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 maintenance gc --help" ;;
        esac
    done

    c2_require_repo

    local -a gargs=(gc)
    [[ "$aggressive" == true ]] && gargs+=(--aggressive)
    [[ "$prune_now" == true ]] && gargs+=(--prune=now)

    local destructive=false
    [[ "$aggressive" == true || "$prune_now" == true ]] && destructive=true

    c2_section "Garbage collect"
    c2_kv "Mode" "$([[ "$destructive" == true ]] && echo 'deep (removes unreachable objects)' || echo 'safe (keeps recent unreachable objects)')"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]}"
        return 0
    fi

    if [[ "$destructive" == true ]]; then
        c2_confirm_destructive "This permanently removes unreachable objects; commits only reachable that way can no longer be recovered." \
            "$(c2_format_cmd git "${gargs[@]}")"
    fi

    c2_git "${gargs[@]}"
    c2_success "Repository compacted."
}
