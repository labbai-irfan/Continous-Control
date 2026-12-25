#!/usr/bin/env bash
# ==============================================================================
# C2 — workflows | doctor
# Load: c2_load_module workflows doctor
#
# USER COMMAND
#   c2 doctor [--full] [--verbose] [--json]      (also: c2 workflow doctor)
#
# WHAT IT DOES
#   Answers "is C2 and this project healthy, and if not, what needs attention?"
#   It runs the checks from lib/doctor/checks.sh, collects their results,
#   prints one report and sets the exit status. It repairs nothing.
#
# ORDER OF WORK
#   1. Parse options.            4. Print the report (text or JSON).
#   2. Reset the result store.   5. Return 0, or E_GENERAL if a check failed.
#   3. Run every check, even after an earlier one failed.
#
# BOOTSTRAP
#   Not done here. c2.sh runs lib/init/bootstrap.sh before dispatch, which
#   creates a missing .c2/config once. This command then validates whatever is
#   on disk, so the report always matches the file's real state.
#
# EXIT STATUS
#   0           no check failed (warnings and skips do not fail the command)
#   E_GENERAL   at least one check failed
#   E_USAGE     unknown option
#   (bootstrap problems end the command earlier with their own status)
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_WORKFLOWS_DOCTOR_LOADED:-}" ]]; then return 0; fi
_C2_WORKFLOWS_DOCTOR_LOADED=1

c2_load_module doctor checks

C2_DOCTOR_OPT_VERBOSE=false
C2_DOCTOR_OPT_JSON=false
C2_DOCTOR_OPT_FULL=false
C2_DOCTOR_OPT_HELP=false
C2_DOCTOR_OPT_BAD_ARG=""

c2_workflows_doctor_help() {
    cat <<'HELP'
Usage:
  c2 doctor [options]

Check that C2 and the current project are healthy. Prints what is fine, what
deserves attention, and what to do about it. It never changes anything.

Checks:
  Environment    Bash, Git (installed and version), required tools, GitHub CLI,
                 Git identity
  Configuration  .c2/config: exists, valid, supported version, project profile
  Project health Runtime, remote, branch, dependencies, environment file
  Repository     Upstream, operation in progress, remotes, Git LFS, hooks, size
  With --full    Remote reachability, git fsck, large files in history

Options:
  --full         Also run the slow checks and contact the remotes
  -v, --verbose  Explain every check and show all suggestions
  --json         Print the report as JSON (for scripts and CI)
  -h, --help     Show this help

Results:
  ok     requirement met
  warn   something optional needs attention
  fail   a required check failed (exit status 1)
  skip   not run; the reason is shown

Exit status: 0 when nothing failed (warnings are fine), 1 when a check failed.

If the project has no .c2/config yet, C2 sets it up first (the same steps as
c2 init), then continues. An invalid .c2/config is reported and never replaced.

Examples:
  c2 doctor
  c2 doctor --full
  c2 doctor --verbose
  c2 doctor --json
HELP
}

# Sets C2_DOCTOR_OPT_*. Returns 0, or 2 for an unknown argument (in
# C2_DOCTOR_OPT_BAD_ARG). Prints nothing and never exits, so the bootstrap can
# call it too.
c2_workflows_doctor_parse_args() {
    local arg=""
    C2_DOCTOR_OPT_VERBOSE=false
    C2_DOCTOR_OPT_JSON=false
    C2_DOCTOR_OPT_FULL=false
    C2_DOCTOR_OPT_HELP=false
    C2_DOCTOR_OPT_BAD_ARG=""
    for arg in "$@"; do
        case "$arg" in
            -v | --verbose) C2_DOCTOR_OPT_VERBOSE=true ;;
            --json) C2_DOCTOR_OPT_JSON=true ;;
            --full) C2_DOCTOR_OPT_FULL=true ;;
            -h | --help) C2_DOCTOR_OPT_HELP=true ;;
            *)
                C2_DOCTOR_OPT_BAD_ARG="$arg"
                return 2
                ;;
        esac
    done
    # `c2 -v doctor` (global flag) also asks for detail.
    if [[ "${LOG_LEVEL:-}" == "debug" ]]; then
        C2_DOCTOR_OPT_VERBOSE=true
    fi
    return 0
}

# ------------------------------------------------------------------------------
# Running the checks
# ------------------------------------------------------------------------------

# Runs one check. If the check itself breaks, that becomes a failed result
# instead of ending the report.
_c2_workflows_doctor_guard() {
    local fn="${1:-}"
    shift || true
    if ! "$fn" "$@"; then
        c2_doctor_record "INTERNAL" "internal_${fn#_c2_doctor_check_}" fail "Internal error" \
            "${fn} stopped unexpectedly" "" "Run c2 --verbose doctor and report the output."
    fi
}

_c2_workflows_doctor_run_checks() {
    _c2_workflows_doctor_guard _c2_doctor_check_bash
    _c2_workflows_doctor_guard _c2_doctor_check_git
    _c2_workflows_doctor_guard _c2_doctor_check_utilities
    _c2_workflows_doctor_guard _c2_doctor_check_github_cli
    _c2_workflows_doctor_guard _c2_doctor_check_identity
    _c2_workflows_doctor_guard _c2_doctor_check_repository
    _c2_workflows_doctor_guard _c2_doctor_check_config "$C2_DOCTOR_ROOT"
    _c2_workflows_doctor_guard _c2_doctor_check_project_health "$C2_DOCTOR_ROOT"
    _c2_workflows_doctor_guard _c2_doctor_check_repository_state "$C2_DOCTOR_ROOT" "$C2_DOCTOR_OPT_FULL"
}

# ------------------------------------------------------------------------------
# Text report
# ------------------------------------------------------------------------------

_c2_workflows_doctor_result_text() {
    case "$(c2_doctor_result)" in
        unhealthy) printf 'UNHEALTHY' ;;
        warnings) printf 'HEALTHY WITH WARNINGS' ;;
        *) printf 'HEALTHY' ;;
    esac
}

_c2_workflows_doctor_print_report() {
    local verbose="${1:-false}"
    local -a sections=()
    local sec="" known="" i=0 status="" color=""

    for sec in ${_C2_DOCTOR_SECTION[@]+"${_C2_DOCTOR_SECTION[@]}"}; do
        known=false
        for i in ${sections[@]+"${sections[@]}"}; do
            if [[ "$i" == "$sec" ]]; then
                known=true
                break
            fi
        done
        if [[ "$known" == false ]]; then
            sections+=("$sec")
        fi
    done

    # The setup step already printed a "C2 DOCTOR" banner; do not repeat it.
    if [[ "${C2_INIT_BOOTSTRAP_RAN:-false}" == true ]]; then
        c2_section "C2 DOCTOR REPORT"
    else
        c2_section "C2 DOCTOR"
    fi
    for sec in ${sections[@]+"${sections[@]}"}; do
        printf '\n%s%s%s\n' "$C_BOLD" "$sec" "$C_RESET"
        for i in "${!_C2_DOCTOR_ID[@]}"; do
            [[ "${_C2_DOCTOR_SECTION[$i]}" == "$sec" ]] || continue
            status="${_C2_DOCTOR_STATUS[$i]}"
            c2_status "$status" "${_C2_DOCTOR_NAME[$i]}" "${_C2_DOCTOR_DETAIL[$i]}"
            if [[ "$verbose" == true && -n "${_C2_DOCTOR_EXPLAIN[$i]}" ]]; then
                printf '    %s%s%s\n' "$C_MUTED" "${_C2_DOCTOR_EXPLAIN[$i]}" "$C_RESET"
            fi
            if [[ -n "${_C2_DOCTOR_REMEDY[$i]}" ]] \
                && { [[ "$verbose" == true ]] || [[ "$status" == warn || "$status" == fail ]]; }; then
                printf '    %s%s %s%s\n' "$C_MUTED" "$C2_SYM_ARROW" "${_C2_DOCTOR_REMEDY[$i]}" "$C_RESET"
            fi
        done
    done

    printf '\n%sSUMMARY%s\n' "$C_BOLD" "$C_RESET"
    c2_kv "Passed" "$(c2_doctor_count ok)"
    c2_kv "Warnings" "$(c2_doctor_count warn)"
    c2_kv "Failed" "$(c2_doctor_count fail)"
    c2_kv "Skipped" "$(c2_doctor_count skip)"

    case "$(c2_doctor_result)" in
        unhealthy) color="$C_ERROR" ;;
        warnings) color="$C_WARNING" ;;
        *) color="$C_SUCCESS" ;;
    esac
    printf '\nResult: %s%s%s\n' "$color" "$(_c2_workflows_doctor_result_text)" "$C_RESET"
    if [[ "$verbose" != true ]]; then
        printf '\nRun c2 doctor --verbose for details.\n'
    fi
    c2_divider
}

# ------------------------------------------------------------------------------
# JSON report (plain Bash, no extra tools)
# ------------------------------------------------------------------------------

_c2_workflows_doctor_json_escape() {
    c2_json_escape "${1-}"
}

_c2_workflows_doctor_print_json() {
    local i=0 last=$(($(c2_doctor_total) - 1)) result="" sep=","
    case "$(c2_doctor_result)" in
        unhealthy) result="unhealthy" ;;
        warnings) result="healthy_with_warnings" ;;
        *) result="healthy" ;;
    esac
    printf '{\n'
    printf '  "tool": "c2",\n'
    printf '  "c2_version": "%s",\n' "$(_c2_workflows_doctor_json_escape "${C2_VERSION:-}")"
    printf '  "result": "%s",\n' "$result"
    printf '  "exit_code": %s,\n' "$(c2_doctor_exit_code)"
    printf '  "summary": {"passed": %s, "warnings": %s, "failed": %s, "skipped": %s},\n' \
        "$(c2_doctor_count ok)" "$(c2_doctor_count warn)" "$(c2_doctor_count fail)" "$(c2_doctor_count skip)"
    printf '  "checks": [\n'
    for i in "${!_C2_DOCTOR_ID[@]}"; do
        sep=","
        ((i == last)) && sep=""
        printf '    {"id": "%s", "section": "%s", "name": "%s", "status": "%s", "detail": "%s", "remedy": "%s"}%s\n' \
            "$(_c2_workflows_doctor_json_escape "${_C2_DOCTOR_ID[$i]}")" \
            "$(_c2_workflows_doctor_json_escape "${_C2_DOCTOR_SECTION[$i]}")" \
            "$(_c2_workflows_doctor_json_escape "${_C2_DOCTOR_NAME[$i]}")" \
            "$(_c2_workflows_doctor_json_escape "${_C2_DOCTOR_STATUS[$i]}")" \
            "$(_c2_workflows_doctor_json_escape "${_C2_DOCTOR_DETAIL[$i]}")" \
            "$(_c2_workflows_doctor_json_escape "${_C2_DOCTOR_REMEDY[$i]}")" \
            "$sep"
    done
    printf '  ]\n'
    printf '}\n'
}

# ------------------------------------------------------------------------------
# Command
# ------------------------------------------------------------------------------

c2_workflows_doctor() {
    local rc=0
    c2_workflows_doctor_parse_args "$@" || rc=$?
    if ((rc != 0)); then
        c2_die_unknown_option "$C2_DOCTOR_OPT_BAD_ARG" "c2 doctor --help"
    fi
    if [[ "$C2_DOCTOR_OPT_HELP" == true ]]; then
        c2_workflows_doctor_help
        return 0
    fi

    c2_doctor_reset
    _c2_workflows_doctor_run_checks

    if [[ "$C2_DOCTOR_OPT_JSON" == true ]]; then
        _c2_workflows_doctor_print_json
    else
        _c2_workflows_doctor_print_report "$C2_DOCTOR_OPT_VERBOSE"
    fi
    return "$(c2_doctor_exit_code)"
}
