#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/spinner.sh
#
# PURPOSE
#   Terminal activity indicator while external commands run (stderr only).
#
# API
#   c2_spinner_enabled              — should UI spinners run?
#   c2_spinner_message_for "$@"     — short label from argv (e.g. git fetch)
#   c2_spinner_start <message>
#   c2_spinner_stop [exit-code]
#   c2_spinner_run <message> -- <cmd> [args...]
#   c2_loader_run                   — alias of c2_spinner_run (same args)
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_SPINNER_LOADED:-}" ]]; then return 0; fi
_C2_SPINNER_LOADED=1

_C2_SPINNER_PID=""
_C2_SPINNER_MSG=""

# ------------------------------------------------------------------------------
# c2_spinner_enabled
# ------------------------------------------------------------------------------
c2_spinner_enabled() {
    if ! c2_is_true "${SHOW_SPINNER:-true}"; then
        return 1
    fi
    if c2_is_true "${DRY_RUN:-false}"; then
        return 1
    fi
    if [[ "${LOG_LEVEL:-info}" == "error" ]]; then
        return 1
    fi
    if [[ ! -t 2 ]]; then
        return 1
    fi
    if ! c2_is_interactive; then
        return 1
    fi
    return 0
}

# ------------------------------------------------------------------------------
# c2_spinner_message_for
#   Builds a short human message from a command argv list.
# ------------------------------------------------------------------------------
c2_spinner_message_for() {
    if (("$#" == 0)); then
        printf '%s' "Working"
        return 0
    fi
    local word=""
    if [[ "$1" == git ]]; then
        # The first word that is not a global option of Git (-c takes a value).
        shift
        while (($# > 0)); do
            case "$1" in
                -c | -C) shift ;;
                -*) ;;
                *) word="$1"; break ;;
            esac
            shift || true
        done
        case "$word" in
            add | rm | update-index) word="Preparing your changes" ;;
            commit) word="Saving" ;;
            clone) word="Cloning" ;;
            fetch | ls-remote) word="Looking for new commits" ;;
            pull) word="Getting new commits" ;;
            push) word="Sending your commits" ;;
            merge) word="Merging" ;;
            rebase) word="Rebasing" ;;
            branch | for-each-ref) word="Loading branches" ;;
            switch | checkout) word="Switching" ;;
            tag) word="Loading tags" ;;
            stash) word="Working on the stash" ;;
            log | reflog | rev-list | shortlog | show) word="Loading the history" ;;
            status | diff | ls-files) word="Looking at your changes" ;;
            gc | maintenance | repack | prune | fsck) word="Tidying up" ;;
            *) word="Working" ;;
        esac
    elif [[ "$1" == gh ]]; then
        word="Asking GitHub"
    else
        word="Running $1"
    fi
    printf '%s' "$word"
}

# ------------------------------------------------------------------------------
# _c2_spinner_loop
#   Background animation (ASCII frames for portability).
# ------------------------------------------------------------------------------
_c2_spinner_loop() {
    local msg="$1" frames='|/-\' i=0 c
    # Most commands are done before this, and a line that only flashes is noise.
    sleep 0.3
    while true; do
        c="${frames:i:1}"
        printf '\r%s %s %s' "$C_INFO" "$msg" "$c" >&2
        printf '%s' "$C_RESET" >&2
        i=$(( (i + 1) % 4 ))
        sleep 0.12
    done
}

# ------------------------------------------------------------------------------
# c2_spinner_start
# ------------------------------------------------------------------------------
c2_spinner_start() {
    local msg="${1:-Working…}"
    _C2_SPINNER_MSG="$msg"
    if [[ -n "${_C2_SPINNER_PID:-}" ]]; then
        c2_spinner_stop 0
    fi
    _c2_spinner_loop "$msg" &
    _C2_SPINNER_PID=$!
}

# ------------------------------------------------------------------------------
# c2_spinner_stop
#   Clears the spinner line. Args: optional exit code (unused; for callers).
# ------------------------------------------------------------------------------
c2_spinner_stop() {
    if [[ -n "${_C2_SPINNER_PID:-}" ]]; then
        kill "$_C2_SPINNER_PID" 2>/dev/null || true
        wait "$_C2_SPINNER_PID" 2>/dev/null || true
        _C2_SPINNER_PID=""
    fi
    if [[ -t 2 ]]; then
        printf '\r\033[K' >&2
    fi
}

# ------------------------------------------------------------------------------
# c2_spinner_run
#   Args: message -- command [args...]
#   Without "--", runs: message as first word, rest is command.
# ------------------------------------------------------------------------------
c2_spinner_run() {
    local msg="" dash=0
    if (("$#" == 0)); then
        return 2
    fi
    if [[ "$1" == "--" ]]; then
        shift
        if (("$#" == 0)); then
            return 2
        fi
        msg="$(c2_spinner_message_for "$@")…"
    else
        msg="$1"
        shift
        if [[ "$1" == "--" ]]; then
            shift
        fi
    fi
    if (("$#" == 0)); then
        return 2
    fi
    if ! c2_spinner_enabled; then
        "$@"
        return $?
    fi
    c2_spinner_start "$msg"
    "$@"
    local status=$?
    c2_spinner_stop "$status"
    return "$status"
}

# Friendly alias (loader = spinner for long-running work).
c2_loader_run() {
    c2_spinner_run "$@"
}
