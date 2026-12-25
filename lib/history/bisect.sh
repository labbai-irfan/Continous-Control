#!/usr/bin/env bash
# ==============================================================================
# C2 — history group | c2 bisect [start | good | bad | skip | run | log | reset]
# Router: c2_history_bisect
#
# A layer over git bisect: checks the starting points, says what to do next, and
# asks before reset. The command given to "run" stays an array; it is never eval'd.
#
# Exit codes: 0; 2 usage; 4 unknown commit, or good and bad the wrong way round;
# 5 git failed; 7 declined; 8 no bisect running (or one already is), local changes,
# or only skipped commits left.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_history_bisect_help() {
    cat <<'HELP'
Usage:
  c2 bisect start <bad> <good>
  c2 bisect good [rev] | bad [rev] | skip [rev]
  c2 bisect run <command> [args...]
  c2 bisect log | reset

Find the commit that introduced a bug by testing commits in between
(binary search). Mark each tested commit good or bad, or skip it when it
cannot be tested. "c2 bisect" alone shows where you are.

"run" repeats a command, in the top folder of the project, until the commit is
found. Its exit code decides: 0 = good, 125 = skip, 1 to 127 = bad.

Options:
  -h, --help  Show this help

Examples:
  c2 bisect start HEAD v1.0.0
  c2 bisect good
  c2 bisect bad
  c2 bisect run ./test.sh      # test automatically
  c2 bisect reset              # finish and go back

Warnings:
  Commit or stash your changes first. "reset" asks first.
HELP
}

_c2_bisect_log_file() { git rev-parse --git-path BISECT_LOG; }

_c2_bisect_require_running() {
    [[ -f "$(_c2_bisect_log_file)" ]] ||
        c2_die "$E_REPO_STATE" "No bisect is running." "" "Start one with:  c2 bisect start <bad> <good>"
}

_c2_bisect_require_commit() {
    git rev-parse -q --verify "$1^{commit}" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such commit: $1" "" "See recent commits with:  c2 log"
}

# Say where the search is. Git ends its log with the result once it has one.
_c2_bisect_next() {
    local last="" re="^# first .*commit: \[([0-9a-f]+)\]"
    last="$(tail -n 1 "$(_c2_bisect_log_file)")"
    if [[ "$last" =~ $re ]]; then
        c2_success "Found it: $(git log -1 --format='%h %s (%an, %ad)' --date=short "${BASH_REMATCH[1]}" | c2_sanitize_stream)"
        c2_info "See the change:  git show $(git rev-parse --short "${BASH_REMATCH[1]}")"
        c2_info "Finish and go back:  c2 bisect reset"
        return 0
    fi
    c2_info "Now test this commit: $(git log -1 --format='%h %s' | c2_sanitize_stream)"
    c2_info "Then:  c2 bisect good   |   c2 bisect bad   |   c2 bisect skip"
}

# _c2_bisect_git ARGS...: run git bisect, and explain when it cannot go on.
_c2_bisect_git() {
    local rc=0 log=""
    # shellcheck disable=SC2034 # read by c2_run; tests print their own output
    local SHOW_SPINNER=false
    c2_run_sanitized c2_git_try bisect "$@" || rc=$?
    if ((rc == 0)); then return 0; fi
    log="$(_c2_bisect_log_file)"
    if [[ -f "$log" ]] && tail -n 1 "$log" | grep -q '^# possible first'; then
        c2_die "$E_REPO_STATE" "Only skipped commits are left, so the exact one cannot be named; the candidates are listed above." \
            "" "Test one of them:  c2 bisect good <rev>   or   c2 bisect bad <rev>" \
            "Finish and go back:  c2 bisect reset"
    fi
    c2_die "$E_GIT" "Git could not go on with the bisect (see above)."
}

c2_history_bisect() {
    local action="${1:-}"
    if (($# > 0)); then shift; fi
    case "$action" in
        -h | --help) c2_history_bisect_help; return 0 ;;
        "" | start | good | bad | skip | run | log | reset) ;;
        -*) c2_die_unknown_option "$action" "c2 bisect --help" ;;
        *) c2_die "$E_USAGE" "Unknown action: $action" "Use: start, good, bad, skip, run, log or reset" ;;
    esac
    # Everything after "run" belongs to the command, options included.
    if [[ "$action" != run || "${1:-}" == -* ]]; then
        local arg max=0
        case "$action" in start) max=2 ;; good | bad | skip) max=1 ;; esac
        for arg in "$@"; do
            case "$arg" in
                -h | --help) c2_history_bisect_help; return 0 ;;
                -*) c2_die_unknown_option "$arg" "c2 bisect --help" ;;
            esac
        done
        (($# <= max)) || c2_die "$E_USAGE" "Too many arguments for: c2 bisect $action" "Run: c2 bisect --help"
    fi

    c2_require_repo
    case "$action" in
        start) _c2_bisect_start "$@"; return $? ;;
        run) (($# > 0)) || c2_die "$E_USAGE" "Which command should test each commit?" "Example: c2 bisect run ./test.sh" ;;
    esac

    _c2_bisect_require_running
    case "$action" in
        "") _c2_bisect_next ;;
        good | bad | skip)
            if (($# > 0)); then _c2_bisect_require_commit "$1"; fi
            _c2_bisect_git "$action" "$@"
            if ! c2_is_dry_run; then _c2_bisect_next; fi
            ;;
        run)
            _c2_bisect_git run "$@"
            if ! c2_is_dry_run; then _c2_bisect_next; fi
            ;;
        log) c2_git_read_safe plain bisect log ;;
        reset)
            local back=""
            back="$(cat "$(git rev-parse --git-path BISECT_START)" 2>/dev/null || true)"
            c2_confirm_or_cancel "Finish the bisect and go back to ${back:-where you started}?" "Y"
            _c2_bisect_git reset
            if ! c2_is_dry_run; then c2_success "Bisect finished; back on ${back:-the starting point}."; fi
            ;;
    esac
}

_c2_bisect_start() {
    (($# == 2)) || c2_die "$E_USAGE" "Give a commit that has the bug and an older one that does not." \
        "Example: c2 bisect start HEAD v1.0.0"
    local bad="$1" good="$2"
    c2_require_no_operation
    _c2_bisect_require_commit "$bad"
    _c2_bisect_require_commit "$good"
    if [[ "$(git rev-parse "$bad^{commit}")" == "$(git rev-parse "$good^{commit}")" ]]; then
        c2_die "$E_VALIDATION" "Good and bad are the same commit."
    fi
    if git merge-base --is-ancestor "$bad" "$good"; then
        c2_die "$E_VALIDATION" "The bad commit is older than the good one. The bad one comes first:" \
            "  c2 bisect start $good $bad"
    fi
    c2_require_clean_worktree --allow-untracked

    c2_section "Bisect"
    c2_kv "Bad" "$(git log -1 --format='%h %s' "$bad" | c2_sanitize_stream)"
    c2_kv "Good" "$(git log -1 --format='%h %s' "$good" | c2_sanitize_stream)"
    local rc=0
    c2_run_sanitized c2_git_try bisect start "$bad" "$good" || rc=$?
    if c2_is_dry_run; then return 0; fi
    if ((rc != 0)); then
        # Do not leave a half-started bisect behind.
        if [[ -f "$(_c2_bisect_log_file)" ]]; then c2_run_sanitized c2_git_try bisect reset || true; fi
        c2_die "$E_GIT" "Git could not start the bisect (see above)."
    fi
    _c2_bisect_next
}
