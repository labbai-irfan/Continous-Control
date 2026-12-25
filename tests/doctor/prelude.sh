#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/doctor/prelude.sh
#
# Sourced inside the `bash -c` subshells of test_doctor.sh. It loads C2 and the
# doctor modules, and adds controlled replacements for the environment, so no
# test touches PATH or installs or removes anything:
#
#   C2_TEST_MISSING="git awk"   c2_has_command reports these as not installed
#   C2_TEST_FAKE_GH=1           c2_has_command gh succeeds; gh is a stub that
#                               answers --version and records any other call in
#                               $C2_TEST_GH_CALLED (so a test can prove that
#                               doctor never logs in or contacts GitHub)
# ==============================================================================
source "$ROOT/lib/core/common.sh"
c2_bootstrap
c2_load_module workflows doctor

C2_TEST_MISSING=""
C2_TEST_FAKE_GH=""
C2_TEST_GH_CALLED="${C2_TEST_GH_CALLED:-/dev/null}"

c2_has_command() {
    [[ -n "${1:-}" ]] || return 1
    case " ${C2_TEST_MISSING} " in
        *" $1 "*) return 1 ;;
    esac
    if [[ "$1" == gh && -n "${C2_TEST_FAKE_GH}" ]]; then
        return 0
    fi
    command -v "$1" >/dev/null 2>&1
}

gh() {
    if [[ "${1:-}" == "--version" ]]; then
        printf 'gh version 2.40.0 (2024-01-01)\n'
        return 0
    fi
    printf '%s\n' "$*" >>"$C2_TEST_GH_CALLED"
    return 1
}

# Status / detail of a recorded check, by id ("" if it was not recorded).
doctor_status_of() {
    local i=0 want="${1:-}"
    for i in "${!_C2_DOCTOR_ID[@]}"; do
        if [[ "${_C2_DOCTOR_ID[$i]}" == "$want" ]]; then
            printf '%s' "${_C2_DOCTOR_STATUS[$i]}"
            return 0
        fi
    done
}

doctor_detail_of() {
    local i=0 want="${1:-}"
    for i in "${!_C2_DOCTOR_ID[@]}"; do
        if [[ "${_C2_DOCTOR_ID[$i]}" == "$want" ]]; then
            printf '%s' "${_C2_DOCTOR_DETAIL[$i]}"
            return 0
        fi
    done
}

# Run all checks for the current directory, as `c2 doctor` does.
doctor_run_all() {
    c2_doctor_reset
    _c2_workflows_doctor_run_checks
}
