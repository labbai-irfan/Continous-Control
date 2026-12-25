#!/usr/bin/env bash
# ==============================================================================
# C2 — remotes group
# File: lib/remotes/health.sh
#
# USER COMMAND
#   c2 remotes health  (see --help for flags)
#
# PLAIN ENGLISH
#   Manage connections to GitHub/other remotes. Command: health.
#
# GROUP CONTEXT
#   Manage connections to GitHub/other remotes.
#
# ROUTER CONTRACT
#   Function: c2_remotes_health "$@"
#   Help:     c2_remotes_health_help
#   Loaded by: c2_load_module remotes health
#
# DEPENDENCIES
#   Git; lib/core/*; support libraries per lib/LIBRARY.md when needed.
#
# DANGER
#   See BLUEPRINT.md section 5 (danger level).
#
# FULL FLOW (implement in c2_remotes_health)
#   1. Parse flags and positional args (-- ends option parsing; paths after).
#   2. c2_require_repo (+ c2_require_branch / c2_require_no_operation as needed).
#   3. If nothing to do -> c2_info and return 0.
#   4. CLI args present -> run without menus; else interactive guide if TTY.
#   5. Use c2_git / c2_git_try for mutations; c2_git_read for output.
#   6. Destructive steps -> c2_confirm / c2_confirm_destructive / c2_confirm_force.
#   7. Print plain-language summary and suggested next command.
#   Details: BLUEPRINT.md section 5 — remotes / health.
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
#   IMPLEMENTED. Read-only reachability probe (git ls-remote), allow-listed.
#   Tests: tests/remotes/test_remotes.sh.
#
# RELATED COMMANDS
#   c2 --help remotes   |   c2 workflow sync   |   c2 status
#
# MANUAL TESTS
#   Playground repo; c2 --dry-run remotes
#   See tests/remotes/ when available.
# ==============================================================================
#
# Implementation notes:
#   - Library guard below — never execute this file directly.
#   - Use only lib/core helpers (MODULE-GUIDE.md).
#
# ------------------------------------------------------------------------------
# c2_remotes_health
#   See FULL FLOW in the header above.
# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
# c2_remotes_health_help
#   Router calls this for -h / --help.
# ------------------------------------------------------------------------------
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# ==============================================================================
# HELP  (shown by: c2 ... --help)
# ==============================================================================

c2_remotes_health_help() {
    cat <<'HELP'
Usage:
  c2 remote health [name]

Check that remotes are reachable and safely configured (no passwords
in URLs). Contacts each remote read-only (git ls-remote); never asks for
a password and makes no changes.

Options:
  -h, --help  Show this help

Examples:
  c2 remote health
  c2 remote health origin

Warnings:
  None (read-only). Exit code 5 when a remote is unreachable.
HELP
}

# ------------------------------------------------------------------------------
# c2_remotes_health [name]
#   Probe one or all remotes for reachability (read-only) and flag URLs that
#   carry an embedded password. Never prompts (GIT_TERMINAL_PROMPT=0), never
#   mutates. Exits 5 if any checked remote is unreachable.
# ------------------------------------------------------------------------------
c2_remotes_health() {
    local -a positional=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_remotes_health_help; return 0 ;;
            --) shift; positional+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 remote health --help" ;;
            *) positional+=("$1"); shift ;;
        esac
    done
    if ((${#positional[@]} > 1)); then
        c2_die "$E_USAGE" "Only one remote name is allowed." "Run: c2 remote health --help"
    fi

    c2_require_repo

    local -a names=()
    local target="${positional[0]:-}"
    if [[ -n "$target" ]]; then
        if ! git remote | grep -x -- "$target" >/dev/null; then
            c2_die "$E_VALIDATION" "No remote named '$target'." "List remotes with: c2 remote list"
        fi
        names=("$target")
    else
        mapfile -t names < <(git remote)
    fi

    c2_section "Remote health"
    if ((${#names[@]} == 0)); then
        c2_info "No remotes configured."
        c2_info "Add one with:  c2 remote add origin <url>"
        return 0
    fi

    local r="" url="" redacted="" rc=0 unreachable=0 insecure=0
    for r in "${names[@]}"; do
        url="$(git remote get-url "$r" 2>/dev/null || true)"
        redacted="$(c2_redact_url "$url")"

        # Credentials in the URL: warn but never print them.
        if [[ "$url" =~ ^[a-zA-Z][a-zA-Z0-9+.-]*://[^/@]*:[^/@]*@ ]]; then
            insecure=$((insecure + 1))
            c2_warn "$r: URL contains an embedded password — prefer an SSH URL or a credential helper."
        fi

        if c2_is_dry_run; then
            c2_kv "$r" "$redacted (would check)"
            continue
        fi

        rc=0
        c2_git_non_interactive ls-remote --quiet --heads "$url" >/dev/null 2>&1 || rc=$?
        if ((rc == 0)); then
            c2_kv "$r" "reachable — $redacted"
        else
            unreachable=$((unreachable + 1))
            c2_kv "$r" "UNREACHABLE — $redacted"
        fi
    done

    if ((insecure > 0)); then
        c2_info "Rotate any exposed password; set the URL with: c2 remote update <name> <url>"
    fi

    if ((unreachable > 0)); then
        c2_warn "$unreachable remote(s) unreachable. Check the URL, your network, and your access."
        return "$E_GIT"
    fi
    c2_is_dry_run || c2_success "All checked remotes are reachable."
    return 0
}
