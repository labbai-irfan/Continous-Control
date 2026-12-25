#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 branch list  (read-only)
# Router: c2 branch list [--all | --remote]  ->  c2_branches_list
#
# Lists branches, most-recently-updated first, marking the current one and
# showing each branch's upstream and what there is to send or get. Read-only.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_branches_list_help() {
    cat <<'HELP'
Usage:
  c2 branch list [--all | --remote]

List branches, most recently updated first. The current branch is marked with
"*". Each branch shows its remote branch, and how many commits there are to send or
get (as of the last sync or fetch).

Options:
  --all        Local and remote-tracking branches
  --remote     Remote-tracking branches only
  -h, --help   Show this help

Examples:
  c2 branch list
  c2 branch list --all

Warnings:
  None (read-only).
HELP
}

c2_branches_list() {
    local scope="local"
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all) scope="all"; shift ;;
            --remote) scope="remote"; shift ;;
            -h | --help) c2_branches_list_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 branch list --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch list --help" ;;
        esac
    done

    c2_require_repo

    local -a refs=()
    case "$scope" in
        local) refs=(refs/heads) ;;
        remote) refs=(refs/remotes) ;;
        all) refs=(refs/heads refs/remotes) ;;
    esac

    c2_section "Branches"
    local remote=false
    if [[ -n "$(git remote)" ]]; then remote=true; fi
    # 0x01 separates the fields; a branch name cannot contain it.
    c2_git_read for-each-ref --sort=-committerdate \
        --format='%(HEAD)%01%(refname)%01%(refname:short)%01%(upstream:short)%01%(upstream:track,nobracket)' \
        "${refs[@]}" | _c2_branches_list_lines "$remote" | c2_sanitize_stream
}

# "* main -> origin/main  (1 commit to send, 2 commits to get)"
_c2_branches_list_lines() {
    local remote="$1" head="" ref="" name="" up="" track="" note=""
    while IFS= read -r head; do
        ref="${head#*$'\001'}"; head="${head%%$'\001'*}"
        name="${ref#*$'\001'}"; ref="${ref%%$'\001'*}"
        up="${name#*$'\001'}"; name="${name%%$'\001'*}"
        track="${up#*$'\001'}"; up="${up%%$'\001'*}"
        note=""
        if [[ "$track" == gone ]]; then
            note="no longer on the remote"
        elif [[ -n "$track" ]]; then
            if [[ "$track" =~ ahead\ ([0-9]+) ]]; then
                note="${BASH_REMATCH[1]} $(_c2_branches_commits "${BASH_REMATCH[1]}") to send"
            fi
            if [[ "$track" =~ behind\ ([0-9]+) ]]; then
                note+="${note:+, }${BASH_REMATCH[1]} $(_c2_branches_commits "${BASH_REMATCH[1]}") to get"
            fi
        elif [[ -z "$up" && "$remote" == true && "$ref" == refs/heads/* ]]; then
            note="not published yet"
        fi
        printf '%s %s%s%s\n' "$head" "$name" "${up:+ -> $up}" "${note:+  ($note)}"
    done
}

_c2_branches_commits() { if (($1 == 1)); then printf 'commit'; else printf 'commits'; fi; }
