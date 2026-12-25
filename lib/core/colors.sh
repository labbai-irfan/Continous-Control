#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/colors.sh
#
# PURPOSE
#   Shared library used by every command module. Not dispatched from c2.sh directly.
#
# GROUP CONTEXT
#   Shared foundation (not a routed command group).
#
# WHEN EDITING CORE
#   - No business logic for a single command — only reusable primitives.
#   - Mutations: c2_run / c2_git. Reads: c2_run_read / c2_git_read.
#   - See BLUEPRINT.md section 3 (Core API contract).
#
# IMPLEMENTATION STATUS
#   Maintained core file — see inline HOW TO USE comments below.
# ==============================================================================
#
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_COLORS_LOADED:-}" ]]; then return 0; fi
_C2_COLORS_LOADED=1

# ------------------------------------------------------------------------------
# c2_colors_enabled
#   What:    Decides whether ANSI colors should be emitted.
#   Why:     Colors in pipes, logs and CI output are noise; respect NO_COLOR
#            (https://no-color.org) and the COLOR_ENABLED setting.
#   Args:    None (reads COLOR_ENABLED, NO_COLOR, TERM).
#   Returns: 0 if colors should be used, 1 otherwise.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_colors_enabled() {
    case "${COLOR_ENABLED:-auto}" in
        false | no | 0 | off) return 1 ;;
    esac
    if [[ -n "${NO_COLOR:-}" || "${TERM:-dumb}" == "dumb" ]]; then
        return 1
    fi
    case "${COLOR_ENABLED:-auto}" in
        true | yes | 1 | on | always) return 0 ;;
    esac
    # "auto": only when stdout is an interactive terminal.
    [[ -t 1 ]]
}

# ------------------------------------------------------------------------------
# c2_colors_init
#   What:    Sets the C_* color variables and C2_SYM_* symbols.
#   Why:     All output code references these variables, so switching colors
#            off is a single, central decision.
#   Args:    None.
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_colors_init() {
    if c2_colors_enabled; then
        C_RESET=$'\033[0m'
        C_BOLD=$'\033[1m'
        C_DIM=$'\033[2m'
        C_RED=$'\033[31m'
        C_GREEN=$'\033[32m'
        C_YELLOW=$'\033[33m'
        C_BLUE=$'\033[34m'
        C_MAGENTA=$'\033[35m'
        C_CYAN=$'\033[36m'
    else
        C_RESET="" C_BOLD="" C_DIM="" C_RED="" C_GREEN=""
        C_YELLOW="" C_BLUE="" C_MAGENTA="" C_CYAN=""
    fi

    # Semantic roles: modules use these, never raw colors.
    C_SUCCESS="$C_GREEN"
    C_ERROR="$C_RED"
    C_WARNING="$C_YELLOW"
    C_INFO="$C_BLUE"
    C_MUTED="$C_DIM"
    C_HEADING="$C_BOLD$C_CYAN"

    # Unicode symbols only when the locale says UTF-8; ASCII otherwise.
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
        *UTF-8* | *utf-8* | *utf8* | *UTF8*)
            C2_SYM_OK=$'\342\234\224' C2_SYM_FAIL=$'\342\234\226' C2_SYM_WARN=$'\342\232\240' C2_SYM_INFO=$'\342\204\271'
            C2_SYM_ARROW=$'\342\206\222' C2_SYM_BULLET=$'\342\200\242' C2_SYM_RULE=$'\342\224\200' C2_SYM_SKIP=$'\342\227\213'
            ;;
        *)
            C2_SYM_OK="OK" C2_SYM_FAIL="X" C2_SYM_WARN="!" C2_SYM_INFO="i"
            C2_SYM_ARROW=">" C2_SYM_BULLET="-" C2_SYM_RULE="-" C2_SYM_SKIP="o"
            ;;
    esac
}

# ------------------------------------------------------------------------------
# c2_paint
#   What:    Prints text wrapped in the color for a semantic role.
#   Why:     Convenience for building colored strings, e.g. in tables.
#   Args:    $1 - role: success|error|warning|info|muted|heading|bold
#            $2.. - text
#   Returns: Prints without a trailing newline; returns 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_paint() {
    local role="$1" color=""
    shift
    case "$role" in
        success) color="$C_SUCCESS" ;;
        error) color="$C_ERROR" ;;
        warning) color="$C_WARNING" ;;
        info) color="$C_INFO" ;;
        muted) color="$C_MUTED" ;;
        heading) color="$C_HEADING" ;;
        bold) color="$C_BOLD" ;;
    esac
    printf '%s%s%s' "$color" "$*" "$C_RESET"
}

# Initialize once at load time so early errors are still formatted.
c2_colors_init
