#!/usr/bin/env bash
# ==============================================================================
# C2 — maintenance group | c2 maintenance repository-size [-n N]  (read-only)
# Router: c2 maintenance repository-size  ->  c2_maintenance_repository_size
# Shows on-disk size (git count-objects -vH) and the largest blobs in history.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_maintenance_repository_size_help() {
    cat <<'HELP'
Usage:
  c2 maintenance repository-size [-n N]

Show how much space the repository uses and its largest files in history.

Options:
  -n, --number N  Number of largest files to show (default 10)
  -h, --help      Show this help

Examples:
  c2 maintenance repository-size
  c2 maintenance repository-size -n 25

Warnings:
  None (read-only).
HELP
}

c2_maintenance_repository_size() {
    local n=10
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -n | --number) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "-n needs a number." "Run: c2 maintenance repository-size --help"
                n="$1"; shift ;;
            -n*) n="${1#-n}"; shift ;;
            --number=*) n="${1#--number=}"; shift ;;
            -h | --help) c2_maintenance_repository_size_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 maintenance repository-size --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 maintenance repository-size --help" ;;
        esac
    done

    [[ "$n" =~ ^[1-9][0-9]*$ ]] || c2_die "$E_USAGE" "Not a positive number: $n" "Run: c2 maintenance repository-size --help"

    c2_require_repo

    c2_section "On-disk size"
    c2_git_read count-objects -vH

    c2_section "Largest files in history (top $n)"
    # Walk every object, keep blobs with a path, show the largest. No `| head`
    # (SIGPIPE-safe): the final awk limits to N instead.
    local out=""
    out="$(git rev-list --objects --all 2>/dev/null |
        git cat-file --batch-check='%(objecttype) %(objectname) %(objectsize) %(rest)' 2>/dev/null |
        awk '$1=="blob" && $4!="" {print $3" "$4}' |
        sort -rn |
        awk -v n="$n" 'NR<=n {
            s=$1; p=substr($0, index($0,$2));
            u="B"; if(s>=1073741824){s/=1073741824;u="GB"} else if(s>=1048576){s/=1048576;u="MB"} else if(s>=1024){s/=1024;u="KB"}
            printf "  %7.1f %-2s  %s\n", s, u, p
        }' || true)"

    if [[ -z "$out" ]]; then
        c2_info "No files in history yet."
    else
        printf '%s\n' "$out"
    fi
}
