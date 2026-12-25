#!/usr/bin/env bash
# ==============================================================================
# C2 — rebase group | c2 rebase <upstream> [--onto NEWBASE] [--autostash]
# Router: c2 rebase <upstream>  ->  c2_rebase_rebase  (group default)
#
# Replays the current branch's commits on top of another branch/commit. This
# REWRITES history: when the branch has an upstream (so the commits may be
# published) it requires typing "yes" and points to `c2 push --force`; otherwise
# it asks normally. Shows the commits first; on conflicts it stops with the next
# steps. Local only (no automatic push).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_rebase_rebase_help() {
    cat <<'HELP'
Usage:
  c2 rebase <upstream> [--onto NEWBASE] [--autostash]
  c2 rebase -i | --continue | --skip | --abort

Replay the current branch's commits on top of another branch or commit.

Options:
  --onto NEWBASE     Move the commits onto NEWBASE instead
  --autostash        Put local changes aside and restore them afterwards
  -i, --interactive  The same as c2 rebase interactive
  --continue         The same as c2 rebase continue
  --skip             The same as c2 rebase skip
  --abort            The same as c2 rebase abort
  -h, --help         Show this help

Examples:
  c2 rebase main
  c2 rebase main --autostash
  c2 rebase old-base --onto main

Warnings:
  Rewrites history. If the commits are already pushed you must type "yes"
  and use "c2 push --force" afterwards.
HELP
}

c2_load_module rebase common

c2_rebase_rebase() {
    local upstream="" onto="" autostash=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --onto) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--onto needs a branch or commit." "Run: c2 rebase --help"
                onto="$1"; shift ;;
            --onto=*) onto="${1#--onto=}"; shift ;;
            --autostash) autostash=true; shift ;;
            -i | --interactive)
                shift
                c2_load_module rebase interactive
                c2_rebase_interactive "$@" ${upstream:+"$upstream"}
                return 0
                ;;
            --continue) shift; c2_load_module rebase continue; c2_rebase_continue "$@"; return 0 ;;
            --skip) shift; c2_load_module rebase skip; c2_rebase_skip "$@"; return 0 ;;
            --abort) shift; c2_load_module rebase abort; c2_rebase_abort "$@"; return 0 ;;
            -h | --help) c2_rebase_rebase_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { upstream="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "One upstream at a time: unexpected '$1'." "Run: c2 rebase --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 rebase --help" ;;
            *)
                if [[ -z "$upstream" ]]; then upstream="$1"
                else c2_die "$E_USAGE" "One upstream at a time: unexpected '$1'." "Run: c2 rebase --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$upstream" ]] || c2_die "$E_USAGE" "Name the branch or commit to rebase onto." "Use: c2 rebase <upstream>"

    c2_require_repo
    c2_require_no_operation
    c2_require_branch
    local current=""
    current="$(c2_current_branch)"

    git rev-parse -q --verify "$upstream^{commit}" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such branch or commit: $upstream" "" "List branches with:  c2 branch list"
    if [[ -n "$onto" ]]; then
        git rev-parse -q --verify "$onto^{commit}" >/dev/null 2>&1 ||
            c2_die "$E_VALIDATION" "No such branch or commit for --onto: $onto"
    fi

    local incoming=""
    incoming="$(git --no-pager log --oneline "$upstream..$current" 2>/dev/null | c2_sanitize_stream || true)"

    c2_section "Rebase"
    c2_kv "Branch" "$current"
    c2_kv "Onto" "${onto:-$upstream}"
    if [[ -z "$onto" ]] && git merge-base --is-ancestor "$upstream" HEAD; then
        c2_info "'$current' is already based on '$upstream'. Nothing to rebase."
        return 0
    fi
    local n=0
    n="$(printf '%s\n' "$incoming" | grep -c . || true)"
    c2_kv "Replaying" "$n commit(s)"

    local -a gargs=(rebase)
    [[ "$autostash" == true ]] && gargs+=(--autostash)
    [[ -n "$onto" ]] && gargs+=(--onto "$onto")
    gargs+=("$upstream")

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]}"
        return 0
    fi

    # If the branch tracks an upstream, its commits may be published, so a rebase
    # (which rewrites them) needs the strong confirmation and a force-push after.
    local published=false
    [[ -n "$(c2_upstream)" ]] && published=true

    if [[ "$published" == true ]]; then
        c2_confirm_force \
            "Rebasing rewrites the commits on '$current'. It tracks an upstream, so after this you will need:  c2 push --force" \
            "$(c2_format_cmd git "${gargs[@]}")" "yes"
    else
        c2_confirm_or_cancel "Rebase $current onto ${onto:-$upstream} now?" "Y"
    fi

    local rc=0
    GIT_EDITOR=true c2_run_sanitized c2_git_try "${gargs[@]}" || rc=$?
    if ((rc == 0)); then
        if [[ "$published" == true ]]; then
            c2_success "Rebased $current onto ${onto:-$upstream}.  Update the remote with:  c2 push --force"
        else
            c2_success "Rebased $current onto ${onto:-$upstream}."
        fi
        return 0
    fi

    if _c2_rebase_in_progress; then
        _c2_rebase_stopped "$rc" "Rebase stopped on conflicts."
        return 0
    fi
    c2_die "$E_GIT" "Rebase failed (git exit $rc); the branch is unchanged."
}
