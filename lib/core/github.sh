#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/github.sh
#
# PURPOSE
#   GitHub CLI (gh) execution wrappers: c2_gh, c2_gh_read, c2_gh_capture,
#   c2_gh_try, c2_gh_require, c2_gh_non_interactive.
#
# SPLIT FROM
#   lib/core/command.sh (generic runner). Loaded right after it by
#   lib/core/common.sh. This is the core wrapper layer; the GitHub command
#   group lives in lib/github/.
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    printf '%s\n' "ERROR: lib/core/github.sh is a library and must be sourced." >&2
    exit 2
fi

if [[ "${_C2_CORE_GITHUB_LOADED:-false}" == "true" ]]; then
    return 0
fi
_C2_CORE_GITHUB_LOADED="true"


# ==============================================================================
# c2_gh
# ==============================================================================
#
# What:
#   Executes a MUTATING GitHub CLI command.
#
# Why:
#   Provides centralized GitHub CLI execution and failure handling.
#
# Args:
#   $@ - gh arguments.
#
# Returns:
#   0 - Success.
#   On failure, normally exits through c2_die.
#
# Runs:
#   gh <arguments>
#
# Danger:
#   May create/modify/delete GitHub resources.
#
# Examples:
#
#   c2_gh repo create
#   c2_gh pr create
#   c2_gh issue create
#   c2_gh release create
#
# ==============================================================================

c2_gh() {
    c2_gh_require

    # `|| status=$?` keeps errexit from stopping the shell on this line, so the
    # friendly E_GITHUB message below is reachable.
    local status=0
    c2_run gh "$@" || status=$?

    if [[ "$status" -eq 0 ]]; then
        return 0
    fi

    if c2_command_require_function c2_die; then
        c2_die E_GITHUB \
            "GitHub CLI command failed.
Command: $(c2_command_display gh "$@")
Exit code: $status
Directory: $(pwd)"
    fi

    return "$status"
}


# ==============================================================================
# c2_gh_try
# ==============================================================================
#
# What:
#   Executes a mutating GitHub CLI command while returning failures.
#
# Why:
#   Some GitHub operations require caller-controlled error handling.
#
# Args:
#   $@ - gh arguments.
#
# Returns:
#   Actual command exit status.
#
# Runs:
#   gh <arguments>.
#
# Danger:
#   Can modify GitHub resources.
# ==============================================================================

c2_gh_try() {
    c2_gh_require
    c2_run gh "$@"
}


# ==============================================================================
# c2_gh_read
# ==============================================================================
#
# What:
#   Executes a read-only GitHub CLI command.
#
# Why:
#   Read-only GitHub operations should work in dry-run mode.
#
# Args:
#   $@ - gh arguments.
#
# Returns:
#   Actual command exit status.
#
# Runs:
#   gh <arguments>.
#
# Danger:
#   Intended only for read-only operations.
#
# Examples:
#
#   c2_gh_read repo view
#   c2_gh_read pr list
#   c2_gh_read issue list
#   c2_gh_read run list
#
# ==============================================================================

c2_gh_read() {
    c2_gh_require
    c2_run_read gh "$@"
}


# ==============================================================================
# c2_gh_capture
# ==============================================================================
#
# What:
#   Executes a read-only GitHub CLI command and stores output in the standard
#   capture variables.
#
# Why:
#   GitHub workflows frequently need structured command output.
#
# Args:
#   $@ - gh arguments.
#
# Returns:
#   Actual gh exit status.
#
# Runs:
#   gh <arguments>.
#
# Danger:
#   Intended for read-only operations.
#
# ==============================================================================

c2_gh_capture() {
    c2_gh_require
    c2_capture gh "$@"
}


# ==============================================================================
# c2_gh_require
# ==============================================================================
#
# What:
#   Verifies that GitHub integration is enabled, GitHub CLI is installed, and
#   the user is authenticated.
#
# Why:
#   GitHub operations should fail early with an actionable message.
#
# Args:
#   Optional:
#
#       --no-auth
#
#   When supplied:
#       Check that gh exists but do not require authentication.
#
# Returns:
#   0 - GitHub integration is ready.
#   Non-zero - Requirement not satisfied.
#
# Runs:
#   command -v gh
#   gh auth status
#
# Danger:
#   `gh auth status` is read-only.
#
# Security:
#   Never asks the user to paste a token.
#
# ==============================================================================

c2_gh_require() {
    local require_auth=true

    if [[ "${1:-}" == "--no-auth" ]]; then
        require_auth=false
    fi

    # --------------------------------------------------------------------------
    # GitHub integration configuration
    # --------------------------------------------------------------------------

    if [[ "${GITHUB_ENABLED:-true}" == "false" ]]; then
        if c2_command_require_function c2_die; then
            c2_die E_GITHUB "GitHub integration is disabled."
        fi

        printf 'ERROR: GitHub integration is disabled.\n' >&2
        return 7
    fi

    # --------------------------------------------------------------------------
    # GitHub CLI installation
    # --------------------------------------------------------------------------

    if ! c2_command_exists gh; then
        local message
        message="GitHub CLI (gh) is not installed.

Install GitHub CLI:

  macOS:
    brew install gh

  Debian/Ubuntu/WSL:
    sudo apt install gh

  Windows:
    winget install --id GitHub.cli

  Official documentation:
    https://cli.github.com"

        if c2_command_require_function c2_die; then
            c2_die E_DEPENDENCY "$message"
        fi

        printf 'ERROR: %s\n' "$message" >&2
        return 3
    fi

    # --------------------------------------------------------------------------
    # Authentication
    # --------------------------------------------------------------------------

    if [[ "$require_auth" == "false" ]]; then
        return 0
    fi

    if gh auth status >/dev/null 2>&1; then
        return 0
    fi

    local auth_message
    auth_message="GitHub CLI is installed but is not authenticated.

Run:

  c2 github auth login

Never paste a GitHub access token into this application."

    if c2_command_require_function c2_die; then
        c2_die E_GITHUB "$auth_message"
    fi

    printf 'ERROR: %s\n' "$auth_message" >&2
    return 7
}


# ==============================================================================
# c2_gh_non_interactive
# ==============================================================================
#
# What:
#   Executes GitHub CLI in a non-interactive environment.
#
# Why:
#   Useful for CI/CD workflows.
#
# Args:
#   $@ - gh arguments.
#
# Returns:
#   gh exit status.
#
# Runs:
#   gh <arguments>.
#
# Danger:
#   Can modify GitHub resources.
# ==============================================================================

c2_gh_non_interactive() {
    c2_gh_require

    c2_command_run_with_env \
        GH_PROMPT_DISABLED=1 \
        -- \
        gh "$@"
}


