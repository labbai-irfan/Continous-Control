#!/usr/bin/env bash
# ==============================================================================
# C2 — recovery group | c2 recover [SHA [new-branch]]
# Router: c2 recover  ->  c2_recovery_recover
#
# With no argument: show recent HEAD positions (reflog) and dangling commits that
# may be "lost". With a SHA: restore that commit as a new branch. Only ever
# creates a branch — nothing is destroyed — so it never needs confirmation.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_recovery_recover_help() {
    cat <<'HELP'
Usage:
  c2 recover
  c2 recover <SHA> [new-branch]

Without arguments: list recent HEAD positions and lost (dangling) commits.
With a SHA: restore that commit as a new branch.

Options:
  -h, --help  Show this help

Examples:
  c2 recover
  c2 recover 3f2a9c1 restored-work

Warnings:
  None. Only creates a branch.
HELP
}

c2_recovery_recover() {
    local sha="" branch=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_recovery_recover_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$sha" ]]; then sha="$1"
                    elif [[ -z "$branch" ]]; then branch="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 recover --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 recover --help" ;;
            *)
                if [[ -z "$sha" ]]; then sha="$1"
                elif [[ -z "$branch" ]]; then branch="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 recover --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo
    if ! c2_has_commits; then
        c2_info "No history yet (no commits)."
        return 0
    fi

    # Listing mode: show where HEAD has been and any dangling commits.
    if [[ -z "$sha" ]]; then
        c2_section "Recent HEAD positions"
        c2_git_read_safe colour --no-pager reflog "--max-count=${HISTORY_LIMIT:-20}"

        c2_section "Dangling commits (possibly lost)"
        local -a dangling=()
        mapfile -t dangling < <(git fsck --no-reflogs 2>/dev/null | awk '/^dangling commit/{print $3}')
        if ((${#dangling[@]} == 0)); then
            c2_info "None found."
        else
            local d=""
            for d in "${dangling[@]}"; do
                c2_kv "$(git rev-parse --short "$d")" "$(git --no-pager log -1 --date=short --format='%ad  %s' "$d" 2>/dev/null | c2_sanitize_stream || true)"
            done
        fi
        c2_info "Restore one with:  c2 recover <sha> [new-branch]"
        return 0
    fi

    # Restore mode: create a branch at the given commit.
    git rev-parse -q --verify "$sha^{commit}" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such commit: $sha" "" "See candidates with:  c2 recover"
    local short=""
    short="$(git rev-parse --short "$sha")"
    [[ -n "$branch" ]] || branch="recovered-$short"

    c2_validate_branch_name "$branch"
    if c2_branch_exists "$branch"; then
        c2_die "$E_VALIDATION" "A branch named '$branch' already exists." \
            "" "Pick another name:  c2 recover $sha <new-branch>"
    fi

    c2_section "Recover"
    c2_kv "Commit" "$short"
    c2_kv "As branch" "$branch"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git branch $branch $sha"
        return 0
    fi

    c2_git branch "$branch" "$sha"
    c2_success "Created '$branch' at $short.  Switch to it with:  c2 switch $branch"
}
