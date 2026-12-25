#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/command.sh
#
# PURPOSE
#   Shared library used by every command module. Not dispatched from c2.sh directly.
#   Generic command runner: c2_run, c2_run_read, c2_capture, c2_run_quiet,
#   c2_run_or_die, dry-run handling, environment helpers.
#
# SPLIT
#   Git wrappers (c2_git*)  -> lib/core/git.sh
#   GitHub CLI (c2_gh*)     -> lib/core/github.sh
#   Both are loaded right after this file by lib/core/common.sh.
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
    printf '%s\n' \
        "ERROR: lib/core/command.sh is a library and must be sourced." >&2
    exit 2
fi


# ==============================================================================
# LOAD-ONCE GUARD
# ==============================================================================
#
# Prevent this library from being sourced multiple times.
#

if [[ "${_C2_COMMAND_LOADED:-false}" == "true" ]]; then
    return 0
fi

_C2_COMMAND_LOADED="true"


# ==============================================================================
# DEPENDENCY CHECK
# ==============================================================================
#
# command.sh normally expects common.sh/core utilities to already be loaded.
#
# We deliberately do not source common.sh here because common.sh is the
# higher-level loader and doing so would create circular dependencies.
#

# ==============================================================================
# INTERNAL CONSTANTS
# ==============================================================================

# ------------------------------------------------------------------------------
# _c2_run_exec_with_spinner
#   Runs "$@" with spinner or bar loader (PROGRESS_STYLE) when enabled.
# ------------------------------------------------------------------------------
_c2_run_exec_with_spinner() {
    local msg="" style="${PROGRESS_STYLE:-spinner}"
    if ! c2_command_require_function c2_spinner_enabled ||
        ! c2_spinner_enabled; then
        "$@"
        return $?
    fi
    msg="$(c2_spinner_message_for "$@")…"
    case "${style,,}" in
        bar | progress | progress-bar)
            if c2_command_require_function c2_progress_bar_run; then
                c2_progress_bar_run "$msg" "$@"
                return $?
            fi
            ;;
        none | off | false)
            "$@"
            return $?
            ;;
        spinner | *)
            if c2_command_require_function c2_spinner_run; then
                c2_spinner_run "$msg" "$@"
                return $?
            fi
            ;;
    esac
    "$@"
    return $?
}

readonly C2_COMMAND_CAPTURE_PREFIX="c2-command"


# ==============================================================================
# INTERNAL: c2_command_require_function
# ==============================================================================
#
# What:
#   Checks whether a required C2 helper function exists.
#
# Why:
#   command.sh depends on functions supplied by other core modules.
#   Failing early produces a much clearer error than:
#
#       command not found
#
# Args:
#   $1 - Function name.
#
# Returns:
#   0 - Function exists.
#   1 - Function does not exist.
#
# Runs:
#   No external commands.
#
# Danger:
#   None.
# ==============================================================================

c2_command_require_function() {
    local function_name="${1:-}"

    if [[ -z "$function_name" ]]; then
        return 1
    fi

    declare -F "$function_name" >/dev/null 2>&1
}


# ==============================================================================
# c2_is_dry_run
# ==============================================================================
#
# What:
#   Determines whether C2 is currently running in dry-run mode.
#
# Why:
#   Mutating operations must not execute when DRY_RUN is enabled.
#
# Args:
#   None.
#
# Returns:
#   0 - Dry-run is enabled.
#   1 - Dry-run is disabled.
#
# Runs:
#   Uses c2_is_true when available.
#
# Danger:
#   None.
# ==============================================================================

c2_is_dry_run() {
    local dry_run="${DRY_RUN:-false}"

    if c2_command_require_function c2_is_true; then
        c2_is_true "$dry_run"
        return $?
    fi

    case "${dry_run,,}" in
        true|1|yes|y|on)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}


# ==============================================================================
# c2_command_exists
# ==============================================================================
#
# What:
#   Checks whether an executable command exists in PATH.
#
# Why:
#   Allows modules to verify dependencies before execution.
#
# Args:
#   $1 - Command name.
#
# Returns:
#   0 - Command exists.
#   1 - Command does not exist.
#
# Runs:
#   command -v.
#
# Danger:
#   None.
# ==============================================================================

c2_command_exists() {
    local command_name="${1:-}"

    [[ -n "$command_name" ]] || return 1

    command -v "$command_name" >/dev/null 2>&1
}


# ==============================================================================
# c2_require_command
# ==============================================================================
#
# What:
#   Verifies that a command is installed.
#
# Why:
#   Provides a reusable dependency check.
#
# Args:
#   $1 - Command name.
#   Remaining arguments are optional installation hints.
#
# Returns:
#   0 - Dependency exists.
#   E_DEPENDENCY / non-zero - Missing dependency.
#
# Runs:
#   command -v.
#
# Danger:
#   None.
# ==============================================================================

c2_require_command() {
    local command_name="${1:-}"

    if [[ -z "$command_name" ]]; then
        if c2_command_require_function c2_die; then
            c2_die E_DEPENDENCY "No command name was supplied."
        fi

        printf 'ERROR: No command name was supplied.\n' >&2
        return 3
    fi

    if c2_command_exists "$command_name"; then
        return 0
    fi

    local message="Required command '$command_name' was not found."

    shift || true

    if [[ "$#" -gt 0 ]]; then
        message+=$'\n\nInstallation hints:\n'

        local hint
        for hint in "$@"; do
            message+="  $hint"$'\n'
        done
    fi

    if c2_command_require_function c2_die; then
        c2_die E_DEPENDENCY "$message"
    fi

    printf 'ERROR: %s\n' "$message" >&2
    return 3
}


# ==============================================================================
# c2_run
# ==============================================================================
#
# What:
#   Executes a MUTATING external command.
#
# Why:
#   Centralizes dry-run behavior, logging, and exit-code handling.
#
# Args:
#   $@ - Complete command and arguments.
#
# Returns:
#   0 - Command succeeded.
#   Command's actual exit code - Command failed.
#   2 - Invalid invocation.
#
# Runs:
#   The supplied command.
#
# Danger:
#   This function can execute destructive commands.
#   Callers are responsible for confirmation before dangerous operations.
#
# Example:
#
#   c2_run git push origin main
#
# ==============================================================================

c2_run() {
    if [[ "$#" -eq 0 ]]; then
        printf 'ERROR: c2_run requires a command.\n' >&2
        return 2
    fi

    if c2_command_require_function c2_log_cmd; then
        c2_log_cmd "$@"
    fi

    if c2_is_dry_run; then
        _c2_dry_run_line "$@"
        return 0
    fi

    _c2_run_exec_with_spinner "$@"
    local status=$?

    return "$status"
}


# ==============================================================================
# c2_run_read
# ==============================================================================
#
# What:
#   Executes a READ-ONLY external command.
#
# Why:
#   Read-only operations must continue executing even when dry-run is enabled.
#
# Args:
#   $@ - Complete command and arguments.
#
# Returns:
#   Actual command exit status.
#
# Runs:
#   The supplied command.
#
# Danger:
#   Intended only for commands that do not modify repository state.
#
# Example:
#
#   c2_run_read git status
#
# ==============================================================================

c2_run_read() {
    if [[ "$#" -eq 0 ]]; then
        printf 'ERROR: c2_run_read requires a command.\n' >&2
        return 2
    fi

    if c2_command_require_function c2_log_cmd; then
        c2_log_cmd "$@"
    fi

    _c2_run_exec_with_spinner "$@"
    local status=$?

    return "$status"
}


# ==============================================================================
# c2_capture
# ==============================================================================
#
# What:
#   Executes a command and captures stdout/stderr/status into global variables.
#
# Why:
#   Automation frequently needs command output for decisions.
#
# IMPORTANT:
#   Do NOT call c2_capture inside command substitution:
#
#       WRONG:
#           result="$(c2_capture git status)"
#
#   This function deliberately exposes:
#
#       C2_CMD_STDOUT
#       C2_CMD_STDERR
#       C2_CMD_STATUS
#
# Args:
#   $@ - Complete command and arguments.
#
# Returns:
#   Command's actual exit status.
#
# Runs:
#   The supplied command.
#   mktemp through c2_mktemp when available.
#
# Danger:
#   The command itself may be destructive.
#   This function does NOT automatically enable dry-run.
#
# ==============================================================================

c2_capture() {
    if [[ "$#" -eq 0 ]]; then
        printf 'ERROR: c2_capture requires a command.\n' >&2
        return 2
    fi

    local stdout_file
    local stderr_file

    if c2_command_require_function c2_mktemp; then
        stdout_file="$(c2_mktemp "$C2_COMMAND_CAPTURE_PREFIX-stdout")"
        stderr_file="$(c2_mktemp "$C2_COMMAND_CAPTURE_PREFIX-stderr")"
    else
        stdout_file="$(mktemp "${TMPDIR:-/tmp}/c2-command-stdout.XXXXXX")"
        stderr_file="$(mktemp "${TMPDIR:-/tmp}/c2-command-stderr.XXXXXX")"
    fi

    # Ensure temporary files are removed when this function exits.
    local cleanup_status=0

    _c2_run_exec_with_spinner "$@" >"$stdout_file" 2>"$stderr_file"
    C2_CMD_STATUS=$?

    C2_CMD_STDOUT="$(cat "$stdout_file")"
    C2_CMD_STDERR="$(cat "$stderr_file")"

    rm -f -- "$stdout_file" "$stderr_file" || cleanup_status=$?

    # Keep the command's status authoritative.
    if [[ "$C2_CMD_STATUS" -ne 0 ]]; then
        return "$C2_CMD_STATUS"
    fi

    return "$cleanup_status"
}


# ==============================================================================
# c2_run_quiet
# ==============================================================================
#
# What:
#   Executes a command while suppressing stdout/stderr.
#
# Why:
#   Useful for checks where only the exit status matters.
#
# Args:
#   $@ - Complete command and arguments.
#
# Returns:
#   Command's exit status.
#
# Runs:
#   The supplied command.
#
# Danger:
#   Mutating commands are allowed, so callers must understand the operation.
# ==============================================================================

c2_run_quiet() {
    if [[ "$#" -eq 0 ]]; then
        return 2
    fi

    if c2_command_require_function c2_log_cmd; then
        c2_log_cmd "$@"
    fi

    if c2_is_dry_run; then
        _c2_dry_run_line "$@"
        return 0
    fi

    "$@" >/dev/null 2>&1
}


# ==============================================================================
# c2_run_or_die
# ==============================================================================
#
# What:
#   Executes a mutating command and terminates through c2_die on failure.
#
# Why:
#   Useful for operations where continuing after failure would be unsafe.
#
# Args:
#   $@ - Complete command and arguments.
#
# Returns:
#   Does not normally return on failure.
#
# Runs:
#   The supplied command.
#
# Danger:
#   May terminate the current application through c2_die.
# ==============================================================================

c2_run_or_die() {
    if [[ "$#" -eq 0 ]]; then
        if c2_command_require_function c2_die; then
            c2_die E_GENERAL "No command supplied."
        fi

        return 2
    fi

    # `|| status=$?` keeps errexit from stopping the shell on this line, so the
    # friendly message below is reachable.
    local status=0
    c2_run "$@" || status=$?

    if [[ "$status" -eq 0 ]]; then
        return 0
    fi

    if c2_command_require_function c2_die; then
        c2_die E_GENERAL \
            "Command failed.
Command: $(c2_command_display "$@")
Exit code: $status
Directory: $(pwd)"
    fi

    return "$status"
}


# ==============================================================================
# c2_command_display
# ==============================================================================
#
# What:
#   Converts a command argument list into a safe shell-style display string.
#
# Why:
#   Used for logs and error messages.
#
# Args:
#   $@ - Command arguments.
#
# Returns:
#   Prints a shell-escaped representation, with credentials masked.
#
# Runs:
#   Bash printf %q.
#
# Danger:
#   This is for display only. The returned text must NEVER be executed with eval.
# ==============================================================================

c2_command_display() {
    local arg

    for arg in "$@"; do
        _c2_redact_arg "$arg"
        # A masked argument is quoted by hand: %q would turn *** into \*\*\*.
        if [[ "$C2_REDACTED_ARG" != "$arg" && "$C2_REDACTED_ARG" != *[[:cntrl:]\']* ]]; then
            printf "'%s' " "$C2_REDACTED_ARG"
        else
            printf '%q ' "$C2_REDACTED_ARG"
        fi
    done

    printf '\n'
}

_c2_dry_run_line() {
    local shown=""
    shown="$(c2_command_display "$@")"
    printf '[dry-run] would run: %s\n' "${shown% }"
}


# ==============================================================================
# c2_command_run_with_env
# ==============================================================================
#
# What:
#   Executes a command with temporary environment variables.
#
# Why:
#   Useful for CI-safe Git/GitHub operations without permanently modifying
#   the user's environment.
#
# Args:
#   Environment assignments followed by `--`, then command:
#
#       c2_command_run_with_env \
#           GIT_TERMINAL_PROMPT=0 \
#           -- \
#           git fetch origin
#
# Returns:
#   Command exit status.
#
# Runs:
#   env <assignments> <command>.
#
# Danger:
#   The supplied command can still be destructive.
# ==============================================================================

c2_command_run_with_env() {
    local env_args=()

    while [[ "$#" -gt 0 ]]; do
        if [[ "$1" == "--" ]]; then
            shift
            break
        fi

        env_args+=("$1")
        shift
    done

    if [[ "$#" -eq 0 ]]; then
        printf 'ERROR: No command supplied to c2_command_run_with_env.\n' >&2
        return 2
    fi

    if c2_is_dry_run; then
        _c2_dry_run_line env "${env_args[@]}" "$@"
        return 0
    fi

    if c2_command_require_function c2_log_cmd; then
        c2_log_cmd env "${env_args[@]}" "$@"
    fi

    env "${env_args[@]}" "$@"
}


# ==============================================================================
# c2_command_reset_capture
# ==============================================================================
#
# What:
#   Clears the previous command capture state.
#
# Why:
#   Prevents stale output from being accidentally reused after a failed call.
#
# Args:
#   None.
#
# Returns:
#   0.
#
# Runs:
#   No external commands.
#
# Danger:
#   None.
# ==============================================================================

c2_command_reset_capture() {
    C2_CMD_STDOUT=""
    C2_CMD_STDERR=""
    C2_CMD_STATUS=0

    return 0
}


# ==============================================================================
# Initialize capture state
# ==============================================================================

c2_command_reset_capture


# ==============================================================================
# END OF FILE
# ==============================================================================
