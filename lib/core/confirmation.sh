#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/confirmation.sh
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
if [[ -n "${_C2_CONFIRMATION_LOADED:-}" ]]; then return 0; fi
_C2_CONFIRMATION_LOADED=1

# Invalid answers tolerated before a question gives up and answers "no".
# Protects against endless loops when a script pipes garbage into stdin.
readonly C2_CONFIRM_MAX_ATTEMPTS=5

# ==============================================================================
# INTERNAL HELPERS
# ==============================================================================

# Answers are read with c2_read_line (lib/core/ui.sh), the single shared
# input reader: it strips Windows \r and spaces and returns 1 on EOF.

# ------------------------------------------------------------------------------
# _c2_confirm_no_input
#   What:    Prints the standard "no input" warning.
#   Why:     Explains why an operation was declined in scripts/CI.
#   Args:    None.
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
_c2_confirm_no_input() {
    printf '\n' >&2
    c2_warn "No input available (non-interactive). Use --yes to confirm automatically."
}

# ------------------------------------------------------------------------------
# _c2_ask_yes_no
#   What:    Asks a yes/no question and waits for a valid answer.
#   Why:     Shared by c2_confirm and c2_confirm_destructive. It never checks
#            --yes or dry-run itself; the callers decide that first.
#   Args:    $1 - question text
#            $2 - default when the user just presses Enter: N (default) or Y
#   Returns: 0 for yes, 1 for no, EOF, or too many invalid answers.
#   Runs:    read (builtin).
#   Danger:  None.
# ------------------------------------------------------------------------------
_c2_ask_yes_no() {
    local question="$1" default="${2:-N}" hint answer attempts=0

    case "${default,,}" in
        y | yes) default="Y" hint="[Y/n]" ;;
        *) default="N" hint="[y/N]" ;;
    esac

    while ((attempts < C2_CONFIRM_MAX_ATTEMPTS)); do
        attempts=$((attempts + 1))
        printf '%s%s%s %s ' "$C_BOLD" "$question" "$C_RESET" "$hint" >&2

        if ! c2_read_line answer; then
            _c2_confirm_no_input
            return 1
        fi

        case "${answer,,}" in
            y | yes) return 0 ;;
            n | no) return 1 ;;
            "")
                if [[ "$default" == "Y" ]]; then return 0; fi
                return 1
                ;;
            *) printf '%sPlease answer y (yes) or n (no).%s\n' "$C_WARNING" "$C_RESET" >&2 ;;
        esac
    done

    c2_warn "Too many invalid answers; treating as \"no\"."
    return 1
}

# ------------------------------------------------------------------------------
# _c2_print_warning_block
#   What:    Prints the standard warning block shown before risky operations.
#   Why:     Users must see exactly what will happen before agreeing:
#
#              WARNING: <message>
#
#              Operation:
#                <operation line 1>
#                <operation line 2>
#
#   Args:    $1 - label (WARNING or DANGER)
#            $2 - color for the label
#            $3 - message
#            $4 - operation text (may contain several lines; optional)
#   Returns: 0.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
_c2_print_warning_block() {
    local label="$1" color="$2" message="$3" operation="${4:-}" line
    {
        printf '\n%s%s%s:%s %s\n' "$color" "$C_BOLD" "$label" "$C_RESET" "$message"
        if [[ -n "$operation" ]]; then
            printf '\nOperation:\n'
            while IFS= read -r line; do
                printf '  %s%s%s\n' "$C_BOLD" "$line" "$C_RESET"
            done <<<"$operation"
        fi
        printf '\n'
    } >&2
}

# ==============================================================================
# PUBLIC API
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_confirm
#   What:    Asks a normal yes/no question.
#   Why:     For operations that change the repository but are easy to undo
#            (commit, push a new branch, stage all, ...).
#   Args:    $1 - question, e.g. "Stage all changes?"
#            $2 - default answer on Enter: N (default) or Y
#   Returns: 0 = yes, 1 = no.
#            --yes     -> 0 without asking.
#            --dry-run -> 0 without asking (so the preview shows the full
#                         flow; nothing is executed in dry-run anyway).
#            EOF       -> 1 with a hint to use --yes.
#   Runs:    read (builtin).
#   Danger:  None by itself.
# ------------------------------------------------------------------------------
c2_confirm() {
    local question="${1:-Continue?}" default="${2:-N}"

    if c2_is_true "${ASSUME_YES:-false}"; then
        c2_debug "Auto-confirmed by --yes: $question"
        c2_log_file_write "CONFIRM" "$question -> yes (--yes)"
        return 0
    fi
    if c2_is_dry_run; then
        c2_info "[dry-run] Would ask: $question (assuming yes)"
        return 0
    fi

    if _c2_ask_yes_no "$question" "$default"; then
        c2_log_file_write "CONFIRM" "$question -> yes"
        return 0
    fi
    c2_log_file_write "CONFIRM" "$question -> no"
    return 1
}

# ------------------------------------------------------------------------------
# c2_confirm_or_cancel
#   What:    Asks a yes/no question and exits if the answer is no.
#   Why:     Most callers just want "continue or stop"; this removes the
#            repeated `if ! c2_confirm ...; then c2_cancelled; fi` pattern.
#   Args:    $1 - question, $2 - default (N|Y)
#   Returns: 0 on yes. On no: exits with E_CANCELLED (7).
#   Runs:    read (builtin).
#   Danger:  Terminates the command when the user declines.
# ------------------------------------------------------------------------------
c2_confirm_or_cancel() {
    if ! c2_confirm "$@"; then
        c2_cancelled
    fi
}

# ------------------------------------------------------------------------------
# c2_confirm_destructive
#   What:    Shows a WARNING block and asks "Continue? [y/N]".
#   Why:     For operations that can discard work: git clean, git restore,
#            branch -d, remote remove, tag delete, stash drop, merge/rebase
#            abort, worktree remove, prune, ...
#   Args:    $1 - warning message, e.g.
#                 "This operation may permanently discard working-tree changes."
#            $2 - operation text, e.g. "git restore -- src/app.js"
#   Returns: 0 to continue. On no / EOF: exits with E_CANCELLED (7).
#            --dry-run                 -> warning shown, continues (nothing
#                                         will actually run).
#            --yes                     -> warning shown, continues.
#            CONFIRM_DESTRUCTIVE=false -> warning shown, continues without
#                                         asking (documented, not recommended).
#   Runs:    read (builtin).
#   Danger:  Gatekeeper for destructive operations; never bypass it.
# ------------------------------------------------------------------------------
c2_confirm_destructive() {
    local message="${1:-This operation may permanently discard data.}"
    local operation="${2:-}"

    _c2_print_warning_block "WARNING" "$C_WARNING" "$message" "$operation"

    if c2_is_dry_run; then
        c2_info "[dry-run] Confirmation skipped; nothing will be changed."
        return 0
    fi
    if c2_is_true "${ASSUME_YES:-false}"; then
        c2_warn "Auto-confirmed by --yes."
        c2_log_file_write "CONFIRM" "DESTRUCTIVE $operation -> yes (--yes)"
        return 0
    fi
    if ! c2_is_true "${CONFIRM_DESTRUCTIVE:-true}"; then
        c2_warn "Confirmation skipped because CONFIRM_DESTRUCTIVE=false."
        c2_log_file_write "CONFIRM" "DESTRUCTIVE $operation -> yes (CONFIRM_DESTRUCTIVE=false)"
        return 0
    fi

    if _c2_ask_yes_no "Continue?" "N"; then
        c2_log_file_write "CONFIRM" "DESTRUCTIVE $operation -> yes"
        return 0
    fi
    c2_log_file_write "CONFIRM" "DESTRUCTIVE $operation -> no"
    c2_cancelled
}

# ------------------------------------------------------------------------------
# c2_confirm_force
#   What:    Shows a DANGER block and requires the user to TYPE a word.
#   Why:     For the most dangerous operations, where a reflexive "y" is not
#            enough: force push, reset --hard, branch -D (unmerged), amending
#            or rebasing commits that are already pushed, reflog expire.
#   Args:    $1 - warning message
#            $2 - operation text
#            $3 - word the user must type (default "yes"); pass something
#                 specific (e.g. the branch name) for extra safety
#   Returns: 0 to continue. On mismatch / EOF: exits with E_CANCELLED (7).
#            --dry-run -> block shown, continues (nothing will run).
#            --yes     -> block shown, continues.
#            CONFIRM_DESTRUCTIVE=false is IGNORED here on purpose.
#   Runs:    read (builtin).
#   Danger:  Gatekeeper for irreversible operations; never bypass it.
# ------------------------------------------------------------------------------
c2_confirm_force() {
    local message="${1:-This operation cannot be undone easily.}"
    local operation="${2:-}"
    local expected="${3:-yes}"
    local answer

    _c2_print_warning_block "DANGER" "$C_ERROR" "$message" "$operation"

    if c2_is_dry_run; then
        c2_info "[dry-run] Confirmation skipped; nothing will be changed."
        return 0
    fi
    if c2_is_true "${ASSUME_YES:-false}"; then
        c2_warn "Force operation auto-confirmed by --yes."
        c2_log_file_write "CONFIRM" "FORCE $operation -> yes (--yes)"
        return 0
    fi

    printf '%sType %s"%s"%s%s to continue (anything else cancels):%s ' \
        "$C_BOLD" "$C_ERROR" "$expected" "$C_RESET" "$C_BOLD" "$C_RESET" >&2
    if ! c2_read_line answer; then
        _c2_confirm_no_input
        c2_log_file_write "CONFIRM" "FORCE $operation -> no (no input)"
        c2_cancelled
    fi

    # Exact, case-sensitive match: "Yes" or "y" is not enough on purpose.
    if [[ "$answer" == "$expected" ]]; then
        c2_log_file_write "CONFIRM" "FORCE $operation -> yes"
        return 0
    fi
    c2_log_file_write "CONFIRM" "FORCE $operation -> no"
    c2_cancelled "Confirmation text did not match. Operation cancelled; nothing was changed."
}
