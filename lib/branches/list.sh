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
  c2 branch list [--all | --remote] [-v] [filters]

List branches, most recently updated first. The current branch is marked with
"*". Each branch shows its remote branch, and how many commits there are to send or
get (as of the last sync or fetch).

Options:
  -a, --all          Local and remote-tracking branches
  -r, --remote       Remote-tracking branches only
  -v, -vv            Also show the last commit of each branch
  --show-current     Print only the name of the current branch
  --merged [REF]     Only branches whose commits are all in REF (default: here)
  --no-merged [REF]  Only branches with commits that REF does not have
  --contains [REF]   Only branches that contain commit REF
  -h, --help         Show this help

Git's own options also work and go to the C2 command for it:
  c2 branch -d NAME, -D NAME       c2 branch delete (-D: --force)
  c2 branch -m [OLD] NEW           c2 branch rename
  c2 branch -u REMOTE/BRANCH       c2 branch upstream

Examples:
  c2 branch list
  c2 branch list --all
  c2 branch --merged main

Warnings:
  None (read-only).
HELP
}

c2_branches_list() {
    local scope="local" verbose=false option=""
    local -a filters=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -a | --all) scope="all"; shift ;;
            -r | --remote | --remotes) scope="remote"; shift ;;
            -v | -vv | --verbose) verbose=true; shift ;;
            -l | --list) shift ;;
            --show-current)
                c2_require_repo
                c2_current_branch
                echo
                return 0
                ;;
            --merged | --no-merged | --contains)
                option="$1"
                shift
                if [[ $# -gt 0 && "$1" != -* ]]; then
                    filters+=("$option=$1")
                    shift
                else
                    filters+=("$option=HEAD")
                fi
                ;;
            --merged=* | --no-merged=* | --contains=*) filters+=("$1"); shift ;;
            -d | --delete) shift; c2_load_module branches delete; c2_branches_delete "$@"; return 0 ;;
            -D) shift; c2_load_module branches delete; c2_branches_delete --force "$@"; return 0 ;;
            -m | --move) shift; c2_load_module branches rename; c2_branches_rename "$@"; return 0 ;;
            -u | --set-upstream-to)
                shift
                (($# > 0)) || c2_die "$E_USAGE" "-u needs a remote branch." "Use: c2 branch -u origin/main"
                _c2_branches_list_upstream "$@"
                return 0
                ;;
            --set-upstream-to=*) option="${1#*=}"; shift; _c2_branches_list_upstream "$option" "$@"; return 0 ;;
            --unset-upstream) shift; _c2_branches_list_upstream --unset "$@"; return 0 ;;
            -h | --help) c2_branches_list_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 branch list --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch list --help" ;;
        esac
    done

    c2_require_repo
    for option in "${filters[@]+"${filters[@]}"}"; do
        git rev-parse -q --verify "${option#*=}^{commit}" >/dev/null 2>&1 ||
            c2_die "$E_VALIDATION" "No such branch or commit: ${option#*=}"
    done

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
    local last=""
    if [[ "$verbose" == true ]]; then last='  %(objectname:short) %(contents:subject)'; fi
    c2_git_read for-each-ref --sort=-committerdate "${filters[@]+"${filters[@]}"}" \
        --format='%(HEAD)%01%(refname)%01%(refname:short)%01%(upstream:short)%01%(upstream:track,nobracket)%01'"$last" \
        "${refs[@]}" | _c2_branches_list_lines "$remote" | c2_sanitize_stream
}

# "* main -> origin/main  (1 commit to send, 2 commits to get)"
_c2_branches_list_lines() {
    local remote="$1" head="" ref="" name="" up="" track="" note="" last=""
    while IFS= read -r head; do
        ref="${head#*$'\001'}"; head="${head%%$'\001'*}"
        name="${ref#*$'\001'}"; ref="${ref%%$'\001'*}"
        up="${name#*$'\001'}"; name="${name%%$'\001'*}"
        track="${up#*$'\001'}"; up="${up%%$'\001'*}"
        last="${track#*$'\001'}"; track="${track%%$'\001'*}"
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
        printf '%s %s%s%s%s\n' "$head" "$name" "${up:+ -> $up}" "${note:+  ($note)}" "$last"
    done
}

# "git branch -u REMOTE/BRANCH [BRANCH]"
_c2_branches_list_upstream() {
    c2_load_module branches upstream
    if (($# > 1)); then c2_branches_upstream "$1" --branch "$2"; else c2_branches_upstream "$1"; fi
}

_c2_branches_commits() { if (($1 == 1)); then printf 'commit'; else printf 'commits'; fi; }
