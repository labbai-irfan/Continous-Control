#!/usr/bin/env bash
# ==============================================================================
# C2 — maintenance group | c2 maintenance fsck [--full]  (read-only)
# Router: c2 maintenance fsck  ->  c2_maintenance_fsck
# Checks the object database for missing/corrupted objects. Exit 5 on problems.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_maintenance_fsck_help() {
    cat <<'HELP'
Usage:
  c2 maintenance fsck [--full]

Check the repository database for missing or corrupted objects.

Options:
  --full      Check every object, including packed ones
  -h, --help  Show this help

Examples:
  c2 maintenance fsck

Warnings:
  None (read-only). Exit code 5 when problems are found.
HELP
}

c2_maintenance_fsck() {
    local full=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --full) full=true; shift ;;
            -h | --help) c2_maintenance_fsck_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 maintenance fsck --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 maintenance fsck --help" ;;
        esac
    done

    c2_require_repo
    c2_section "Repository check"

    local -a gargs=(fsck)
    [[ "$full" == true ]] && gargs+=(--full)

    local rc=0
    c2_git_read "${gargs[@]}" || rc=$?
    if ((rc != 0)); then
        c2_die "$E_GIT" "git fsck reported problems (exit $rc)." \
            "" "See the messages above. 'dangling' notices are normal; 'missing' or 'broken' are not."
    fi
    c2_success "No problems found. (Any 'dangling' notices above are normal — see c2 recover.)"
}
