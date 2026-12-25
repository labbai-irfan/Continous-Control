#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/errors.sh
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
if [[ -n "${_C2_ERRORS_LOADED:-}" ]]; then return 0; fi
_C2_ERRORS_LOADED=1

# ------------------------------------------------------------------------------
# Standard exit codes. Use these names everywhere instead of bare numbers.
# ------------------------------------------------------------------------------
readonly E_SUCCESS=0        # success
readonly E_GENERAL=1        # general / unexpected error
readonly E_USAGE=2          # invalid usage (bad flags, missing arguments)
readonly E_DEPENDENCY=3     # a required external command is missing
readonly E_VALIDATION=4     # input failed validation (bad branch name, etc.)
readonly E_GIT=5            # a Git command failed
readonly E_GITHUB=6         # a GitHub CLI command failed
readonly E_CANCELLED=7      # the user declined a confirmation
readonly E_REPO_STATE=8     # repository is in the wrong state for the operation

# Registered cleanup hooks (function names) and temporary paths.
_C2_CLEANUP_HOOKS=()
_C2_TEMP_PATHS=()

# ------------------------------------------------------------------------------
# c2_error_name
#   What:    Maps an exit code to a short symbolic name.
#   Why:     Makes error reports and documentation self-explanatory.
#   Args:    $1 - numeric exit code
#   Returns: Prints the name (e.g. "E_GIT"); always returns 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_error_name() {
    case "${1:-}" in
        0) echo "E_SUCCESS" ;;       1) echo "E_GENERAL" ;;
        2) echo "E_USAGE" ;;         3) echo "E_DEPENDENCY" ;;
        4) echo "E_VALIDATION" ;;    5) echo "E_GIT" ;;
        6) echo "E_GITHUB" ;;        7) echo "E_CANCELLED" ;;
        8) echo "E_REPO_STATE" ;;    *) echo "UNKNOWN" ;;
    esac
}

# ------------------------------------------------------------------------------
# c2_die
#   What:    Prints a formatted fatal error and exits.
#   Why:     One consistent, readable error format across the whole tool.
#   Args:    $1 - exit code: a number ("$E_GIT") or a constant NAME ("E_GIT");
#                 unknown names fall back to E_GENERAL
#            $2 - main error message (printed after "ERROR: ")
#            $3.. - optional detail lines, printed verbatim (use "" for blank)
#   Returns: Never returns; exits the current shell with $1.
#   Runs:    Nothing external.
#   Danger:  Terminates the process (or the subshell it is called in).
# ------------------------------------------------------------------------------
c2_die() {
    local code="${1:-$E_GENERAL}"
    local message="${2:-An unknown error occurred.}"
    # Accept constant names too: `exit E_GIT` would fail with
    # "numeric argument required". ${!code} reads the variable named $code.
    if [[ ! "$code" =~ ^[0-9]+$ ]]; then
        if [[ "$code" =~ ^E_[A-Z_]+$ && "${!code:-}" =~ ^[0-9]+$ ]]; then
            code="${!code}"
        else
            code="$E_GENERAL"
        fi
    fi
    shift 2 || shift $#
    {
        printf '%sERROR:%s %s\n' "${C_ERROR:-}${C_BOLD:-}" "${C_RESET:-}" "$message"
        local line
        for line in "$@"; do
            printf '%s\n' "$line"
        done
    } >&2
    if declare -F c2_log_file_write >/dev/null; then
        c2_log_file_write "ERROR" "$message (exit $code)"
    fi
    exit "$code"
}

# ------------------------------------------------------------------------------
# c2_die_unknown_option
#   What:    Fatal "Unknown option" usage error with a pointer to the help.
#   Why:     Every command parses flags; this keeps the message identical.
#   Args:    $1 - the offending option as typed
#            $2 - help command to suggest (e.g. "c2 stage --help")
#   Returns: Never returns; exits E_USAGE.
#   Runs:    Nothing external.
#   Danger:  Terminates the process.
# ------------------------------------------------------------------------------
c2_die_unknown_option() {
    c2_die "$E_USAGE" "Unknown option: ${1:-}" "Run: ${2:-c2 --help}"
}

# ------------------------------------------------------------------------------
# c2_require_option_value
#   What:    Dies with a usage error if an option that needs a value has none.
#   Why:     "--path" with nothing after it must not silently use "".
#   Args:    $1 - option name (e.g. --path)
#            $2 - the value ("" when missing)
#            $3 - help command to suggest
#   Returns: 0 when the value is non-empty; otherwise exits E_USAGE.
#   Runs:    Nothing external.
#   Danger:  Terminates the process when the value is missing.
# ------------------------------------------------------------------------------
c2_require_option_value() {
    if [[ -z "${2:-}" ]]; then
        c2_die "$E_USAGE" "Missing value for ${1:-option}" "Run: ${3:-c2 --help}"
    fi
}

# ------------------------------------------------------------------------------
# c2_cancelled
#   What:    Exits with E_CANCELLED after a declined confirmation.
#   Why:     Cancelling is not a failure; it deserves its own message and code.
#   Args:    $1 - optional message (default "Operation cancelled.")
#   Returns: Never returns; exits with E_CANCELLED (7).
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_cancelled() {
    printf '%s%s%s\n' "${C_WARNING:-}" "${1:-Operation cancelled. Nothing was changed.}" "${C_RESET:-}" >&2
    exit "$E_CANCELLED"
}

# ------------------------------------------------------------------------------
# c2_register_cleanup
#   What:    Registers a function to run when the program exits.
#   Why:     Lets modules restore state (e.g. temp branches) even on failure.
#   Args:    $1 - name of an already-defined function (never a command string;
#                 this avoids eval entirely)
#   Returns: 0, or exits E_GENERAL if the function does not exist.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_register_cleanup() {
    if ! declare -F "${1:-}" >/dev/null; then
        c2_die "$E_GENERAL" "Internal error: cleanup hook '${1:-}' is not a function."
    fi
    _C2_CLEANUP_HOOKS+=("$1")
}

# ------------------------------------------------------------------------------
# c2_mktemp
#   What:    Creates a temporary file and stores its path in a variable.
#   Why:     Temp files are removed automatically by the EXIT trap.
#            The path is returned through a variable name (not stdout) because
#            calling this inside $(...) would register the path in a subshell
#            whose memory is discarded, leaking the file.
#   Args:    $1 - name of the variable that receives the path
#            $2 - optional "-d" to create a directory instead
#   Returns: 0 on success; exits E_GENERAL if mktemp fails.
#   Runs:    mktemp
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_mktemp() {
    local __var="$1" __path
    if [[ "${2:-}" == "-d" ]]; then
        __path="$(mktemp -d "${TMPDIR:-/tmp}/c2.XXXXXX")" ||
            c2_die "$E_GENERAL" "Could not create a temporary directory."
    else
        __path="$(mktemp "${TMPDIR:-/tmp}/c2.XXXXXX")" ||
            c2_die "$E_GENERAL" "Could not create a temporary file."
    fi
    _C2_TEMP_PATHS+=("$__path")
    printf -v "$__var" '%s' "$__path"
}

# ------------------------------------------------------------------------------
# _c2_on_exit (EXIT trap)
#   What:    Runs cleanup hooks and deletes managed temp paths.
#   Why:     Guarantees cleanup on success, failure and Ctrl+C alike.
#   Args:    None.
#   Returns: Preserves the original exit status.
#   Runs:    rm -rf on paths created by c2_mktemp only.
#   Danger:  Deletes only paths this process created itself.
# ------------------------------------------------------------------------------
_c2_on_exit() {
    local status=$?
    local hook
    # The program is already exiting: disable the ERR trap so that returning
    # a non-zero status from this handler is not reported as a new failure.
    trap - ERR
    for hook in "${_C2_CLEANUP_HOOKS[@]+"${_C2_CLEANUP_HOOKS[@]}"}"; do
        # A failing cleanup hook must never mask the real exit status.
        "$hook" || true
    done
    if ((${#_C2_TEMP_PATHS[@]} > 0)); then
        rm -rf -- "${_C2_TEMP_PATHS[@]}" 2>/dev/null || true
    fi
    return "$status"
}

# ------------------------------------------------------------------------------
# _c2_on_error (ERR trap)
#   What:    Reports an unexpected command failure with location context.
#   Why:     With `set -Eeuo pipefail` an unhandled failure stops the program;
#            this makes that stop readable instead of silent.
#   Args:    None (reads $?, BASH_COMMAND, BASH_SOURCE, BASH_LINENO).
#   Returns: Never returns; exits with the failing command's status.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
_c2_on_error() {
    local status=$?
    # Drop ERR before exiting so this handler cannot re-enter itself.
    trap - ERR
    # Inside $(...) or ( ... ) just propagate: the parent shell reports once.
    if ((BASH_SUBSHELL > 0)); then
        exit "$status"
    fi
    # Expected control-flow exits (return from handlers), not bugs.
    case "$status" in
        7 | 8) exit "$status" ;;
    esac
    local cmd="$BASH_COMMAND"
    # Intentional c2_* returns already printed their own diagnostic.
    if [[ "$cmd" == return* || "$cmd" == c2_* || "$cmd" == \"\$fn\"* ]]; then
        exit "$status"
    fi
    if declare -F c2_redact >/dev/null; then
        cmd="$(c2_redact "$cmd")"
    fi
    local src="${BASH_SOURCE[1]:-${BASH_SOURCE[0]}}"
    src="${src#"${C2_ROOT:-}/"}"
    {
        printf '%sERROR:%s An unexpected command failed (exit %s, %s).\n' \
            "${C_ERROR:-}${C_BOLD:-}" "${C_RESET:-}" "$status" "$(c2_error_name "$status")"
        printf '  Command:  %s\n' "$cmd"
        printf '  Location: %s:%s\n' "$src" "${BASH_LINENO[0]:-?}"
        printf '\nRe-run with --verbose for more detail.\n'
    } >&2
    exit "$status"
}

# ------------------------------------------------------------------------------
# _c2_on_interrupt (INT/TERM trap)
#   What:    Exits cleanly on Ctrl+C or termination.
#   Why:     Converts an interrupt into E_CANCELLED so cleanup still runs.
#   Args:    None.
#   Returns: Never returns.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
_c2_on_interrupt() {
    printf '\n%sInterrupted.%s\n' "${C_WARNING:-}" "${C_RESET:-}" >&2
    exit "$E_CANCELLED"
}

# ------------------------------------------------------------------------------
# c2_errors_init
#   What:    Installs the ERR, EXIT, INT and TERM traps.
#   Why:     Called once during bootstrap so every module benefits.
#   Args:    None.
#   Returns: 0.
#   Runs:    trap (builtin).
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_errors_init() {
    trap '_c2_on_error' ERR
    trap '_c2_on_exit' EXIT
    trap '_c2_on_interrupt' INT TERM
}
