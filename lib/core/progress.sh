#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/progress.sh
#
# PURPOSE
#   Progress bars (determinate + indeterminate) for workflows and long commands.
#   Indeterminate bar is used when PROGRESS_STYLE=bar during c2_run.
#
# API
#   c2_activity_ui_enabled          — same rules as spinner (TTY, SHOW_SPINNER, …)
#   c2_progress_bar <cur> <total> [label] [width]
#   c2_progress_bar_line <cur> <total> [label]  — bar + newline
#   c2_progress_step <n> <total> <label>      — c2_step + bar line
#   c2_progress_bar_start <message>             — indeterminate sliding bar
#   c2_progress_bar_stop
#   c2_progress_bar_run <message> -- <cmd> …
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_PROGRESS_LOADED:-}" ]]; then return 0; fi
_C2_PROGRESS_LOADED=1

readonly C2_PROGRESS_BAR_WIDTH="${C2_PROGRESS_BAR_WIDTH:-28}"

_C2_PROGRESS_BAR_PID=""

# ------------------------------------------------------------------------------
# c2_activity_ui_enabled
# ------------------------------------------------------------------------------
c2_activity_ui_enabled() {
    c2_spinner_enabled
}

# ------------------------------------------------------------------------------
# c2_progress_bar
#   Determinate bar on one line (no newline). Uses stderr.
# ------------------------------------------------------------------------------
c2_progress_bar() {
    local cur="${1:-0}" total="${2:-1}" label="${3:-}" width="${4:-$C2_PROGRESS_BAR_WIDTH}"
    local filled=0 pct=0 i bar=""
    if ((total < 1)); then
        total=1
    fi
    if ((cur < 0)); then
        cur=0
    fi
    if ((cur > total)); then
        cur=total
    fi
    filled=$((cur * width / total))
    pct=$((cur * 100 / total))
    bar=""
    for ((i = 0; i < width; i++)); do
        if ((i < filled)); then
            bar+='='
        else
            bar+=' '
        fi
    done
    if [[ -n "$label" ]]; then
        printf '\r%s[%s] %3d%% %s%s' "$C_INFO" "$bar" "$pct" "$label" "$C_RESET" >&2
    else
        printf '\r%s[%s] %3d%% %s' "$C_INFO" "$bar" "$pct" "$C_RESET" >&2
    fi
}

# ------------------------------------------------------------------------------
# c2_progress_bar_line
# ------------------------------------------------------------------------------
c2_progress_bar_line() {
    c2_progress_bar "$@"
    printf '\n' >&2
}

# ------------------------------------------------------------------------------
# c2_progress_step
#   Workflow helper: step header + filled bar for step n of total.
# ------------------------------------------------------------------------------
c2_progress_step() {
    local n="${1:-?}" total="${2:-?}" text="${3:-}"
    c2_step "$n" "$total" "$text"
    if c2_activity_ui_enabled; then
        c2_progress_bar_line "$n" "$total" "$text"
    fi
}

# ------------------------------------------------------------------------------
# _c2_progress_indeterminate_loop
# ------------------------------------------------------------------------------
_c2_progress_indeterminate_loop() {
    local msg="$1" width="$C2_PROGRESS_BAR_WIDTH" pos=0 dir=1 i bar=""
    while true; do
        bar="["
        for ((i = 0; i < width; i++)); do
            if ((i >= pos && i < pos + 5)); then
                bar+='='
            else
                bar+=' '
            fi
        done
        bar+="]"
        printf '\r%s %s %s' "$C_INFO" "$msg" "$bar" >&2
        printf '%s' "$C_RESET" >&2
        pos=$((pos + dir))
        if ((pos <= 0)); then
            dir=1
        fi
        if ((pos >= width - 5)); then
            dir=-1
        fi
        sleep 0.09
    done
}

# ------------------------------------------------------------------------------
# c2_progress_bar_start / c2_progress_bar_stop
# ------------------------------------------------------------------------------
c2_progress_bar_start() {
    local msg="${1:-Working…}"
    if [[ -n "${_C2_PROGRESS_BAR_PID:-}" ]]; then
        c2_progress_bar_stop 0
    fi
    _c2_progress_indeterminate_loop "$msg" &
    _C2_PROGRESS_BAR_PID=$!
}

c2_progress_bar_stop() {
    if [[ -n "${_C2_PROGRESS_BAR_PID:-}" ]]; then
        kill "$_C2_PROGRESS_BAR_PID" 2>/dev/null || true
        wait "$_C2_PROGRESS_BAR_PID" 2>/dev/null || true
        _C2_PROGRESS_BAR_PID=""
    fi
    if [[ -t 2 ]]; then
        printf '\r\033[K' >&2
    fi
}

# ------------------------------------------------------------------------------
# c2_progress_bar_run
# ------------------------------------------------------------------------------
c2_progress_bar_run() {
    local msg="" 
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
        if [[ "${1:-}" == "--" ]]; then
            shift
        fi
    fi
    if (("$#" == 0)); then
        return 2
    fi
    if ! c2_activity_ui_enabled; then
        "$@"
        return $?
    fi
    c2_progress_bar_start "$msg"
    "$@"
    local status=$?
    c2_progress_bar_stop "$status"
    return "$status"
}
