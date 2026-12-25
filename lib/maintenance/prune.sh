#!/usr/bin/env bash
# ==============================================================================
# C2 — maintenance group | c2 maintenance prune [--reflog]  (DESTRUCTIVE)
# Router: c2 maintenance prune  ->  c2_maintenance_prune
#
# Deletes unreachable loose objects. By default objects still reachable from the
# reflog are kept (c2 recover still works). --reflog expires the reflog first,
# which makes those unrecoverable, so it requires typing "yes".
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_maintenance_prune_help() {
    cat <<'HELP'
Usage:
  c2 maintenance prune [--reflog]

Delete unreachable loose objects to free space.

Options:
  --reflog    Also expire the reflog first
  -h, --help  Show this help

Examples:
  c2 maintenance prune

Warnings:
  DESTRUCTIVE: asks first. --reflog removes the history that c2 recover
  relies on: you must type "yes". Stashes are kept.
HELP
}

c2_maintenance_prune() {
    local reflog=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --reflog) reflog=true; shift ;;
            -h | --help) c2_maintenance_prune_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 maintenance prune --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 maintenance prune --help" ;;
        esac
    done

    c2_require_repo
    c2_section "Prune objects"

    if [[ "$reflog" == true ]]; then
        # The stash list is the reflog of refs/stash. "--expire=now --all" would
        # empty it, so the time comes from the configuration, with an exception.
        local -a gargs=(-c gc.reflogExpire=now -c gc.reflogExpireUnreachable=now
            -c gc.refs/stash.reflogExpire=never -c gc.refs/stash.reflogExpireUnreachable=never
            reflog expire --all)
        c2_confirm_force "Expiring the reflog removes the safety net c2 recover relies on; unreachable commits become unrecoverable. Stashes are kept." \
            "$(c2_format_cmd git "${gargs[@]}" '&&' git prune)" "yes"
        if c2_is_dry_run; then c2_info "[dry-run] Would run: $(c2_format_cmd git "${gargs[@]}") && git prune"; return 0; fi
        c2_git "${gargs[@]}"
        c2_git prune
        c2_success "Expired the reflog and pruned unreachable objects. Stashes were kept."
        return 0
    fi

    c2_confirm_destructive "Delete unreachable loose objects (commits still in the reflog are kept)." \
        "$(c2_format_cmd git prune)"
    if c2_is_dry_run; then c2_info "[dry-run] Would run: git prune"; return 0; fi

    c2_git prune
    c2_success "Pruned unreachable objects (reflog-reachable commits were kept)."
}
