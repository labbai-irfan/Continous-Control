#!/usr/bin/env bash
# ==============================================================================
# C2 — history group
# File: lib/history/bisect.sh
#
# USER COMMAND
#   c2 history bisect  (see --help for flags)
#
# PLAIN ENGLISH
#   Search and browse commit history. Command: bisect.
#
# GROUP CONTEXT
#   Search and browse commit history.
#
# ROUTER CONTRACT
#   Function: c2_history_bisect "$@"
#   Help:     c2_history_bisect_help
#   Loaded by: c2_load_module history bisect
#
# DEPENDENCIES
#   Git; lib/core/*; support libraries per lib/LIBRARY.md when needed.
#
# DANGER
#   See BLUEPRINT.md section 5 (danger level).
#
# FULL FLOW (implement in c2_history_bisect)
#   1. Parse flags and positional args (-- ends option parsing; paths after).
#   2. c2_require_repo (+ c2_require_branch / c2_require_no_operation as needed).
#   3. If nothing to do -> c2_info and return 0.
#   4. CLI args present -> run without menus; else interactive guide if TTY.
#   5. Use c2_git / c2_git_try for mutations; c2_git_read for output.
#   6. Destructive steps -> c2_confirm / c2_confirm_destructive / c2_confirm_force.
#   7. Print plain-language summary and suggested next command.
#   Details: BLUEPRINT.md section 5 — history / bisect.
#
# INTERACTIVE UX (recommended for non-coders)
#   - Default: c2 sync / c2 workflow sync for "stay up to date".
#   - Advanced: fetch, pull, push separately (this module).
#   - Use c2_menu; multi-pick: lib/core/picker.sh; domain lists: see lib/LIBRARY.md (e.g. changes/files.sh).
#
# EDGE CASES
#   - Non-TTY without args: E_USAGE with hints (--yes, paths, --all).
#   - --dry-run: c2_git prints [dry-run], no changes.
#   - Merge/rebase in progress: c2_require_no_operation.
#   - No upstream: suggest c2 push --set-upstream or c2 workflow save.
#
# IMPLEMENTATION STATUS
#   PLANNED, NOT IMPLEMENTED. Only the help text exists; this action is not on
#   the router allow-list, so c2 refuses to run it until it is built.
#
# RELATED COMMANDS
#   c2 --help history   |   c2 workflow sync   |   c2 status
#
# MANUAL TESTS
#   Playground repo; c2 --dry-run history
#   See tests/history/ when available.
# ==============================================================================
#
# Implementation notes:
#   - Library guard below — never execute this file directly.
#   - Use only lib/core helpers (MODULE-GUIDE.md).
#
# ------------------------------------------------------------------------------
# c2_history_bisect
#   See FULL FLOW in the header above.
# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
# c2_history_bisect_help
#   Router calls this for -h / --help.
# ------------------------------------------------------------------------------
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# ==============================================================================
# HELP  (shown by: c2 ... --help)
# ==============================================================================

c2_history_bisect_help() {
    cat <<'HELP'
Usage:
  c2 bisect start <bad> <good>
  c2 bisect good [rev] | bad [rev] | skip
  c2 bisect run <command> [args...]
  c2 bisect log | reset

Find the commit that introduced a bug by testing commits in between
(binary search). Mark each tested commit good or bad.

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
