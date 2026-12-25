#!/usr/bin/env bash
# ==============================================================================
# C2 — doctor engine | the result store
# Load: c2_load_module doctor results
#
# NOT A USER COMMAND. The command is lib/workflows/doctor.sh (c2 doctor); the
# checks that fill this store are lib/doctor/checks.sh.
#
#   c2_doctor_reset
#   c2_doctor_record <section> <id> <ok|warn|fail|skip> <name> [detail] [explain] [remedy]
#   c2_doctor_count <status>        c2_doctor_total
#   c2_doctor_result                healthy | warnings | unhealthy
#   c2_doctor_exit_code             0 unless a check failed (then E_GENERAL)
#
# A skip always carries a reason, and a skip never erases a failure: results are
# only ever appended.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_DOCTOR_RESULTS_LOADED:-}" ]]; then return 0; fi
_C2_DOCTOR_RESULTS_LOADED=1
# Section titles (also the report order).
C2_DOCTOR_SEC_ENV="ENVIRONMENT"
C2_DOCTOR_SEC_CONFIG="PROJECT CONFIGURATION"
C2_DOCTOR_SEC_HEALTH="PROJECT HEALTH"
C2_DOCTOR_SEC_REPO="REPOSITORY"

# Filled by the repository and configuration checks, read by later ones.
C2_DOCTOR_ROOT=""
C2_DOCTOR_ROOT_REASON=""
C2_DOCTOR_CONFIG_USABLE=false

# Parallel arrays, one entry per recorded check.
declare -ga _C2_DOCTOR_SECTION=()
declare -ga _C2_DOCTOR_ID=()
declare -ga _C2_DOCTOR_STATUS=()
declare -ga _C2_DOCTOR_NAME=()
declare -ga _C2_DOCTOR_DETAIL=()
declare -ga _C2_DOCTOR_EXPLAIN=()
declare -ga _C2_DOCTOR_REMEDY=()

# ==============================================================================
# RESULT STORE
# ==============================================================================

c2_doctor_reset() {
    _C2_DOCTOR_SECTION=()
    _C2_DOCTOR_ID=()
    _C2_DOCTOR_STATUS=()
    _C2_DOCTOR_NAME=()
    _C2_DOCTOR_DETAIL=()
    _C2_DOCTOR_EXPLAIN=()
    _C2_DOCTOR_REMEDY=()
    C2_DOCTOR_ROOT=""
    C2_DOCTOR_ROOT_REASON=""
    C2_DOCTOR_CONFIG_USABLE=false
}

# c2_doctor_record <section> <id> <status> <name> [detail] [explain] [remedy]
#   A skipped check always carries a reason (its detail).
c2_doctor_record() {
    local section="${1:-}" id="${2:-}" status="${3:-}" name="${4:-}"
    local detail="${5:-}" explain="${6:-}" remedy="${7:-}"
    case "$status" in
        ok | warn | fail | skip) ;;
        *) c2_die "$E_GENERAL" "Internal error: unknown doctor status '$status' for check '$id'." ;;
    esac
    if [[ "$status" == skip && -z "$detail" ]]; then
        detail="a prerequisite is not available"
    fi
    _C2_DOCTOR_SECTION+=("$section")
    _C2_DOCTOR_ID+=("$id")
    _C2_DOCTOR_STATUS+=("$status")
    _C2_DOCTOR_NAME+=("$name")
    _C2_DOCTOR_DETAIL+=("$detail")
    _C2_DOCTOR_EXPLAIN+=("$explain")
    _C2_DOCTOR_REMEDY+=("$remedy")
}

c2_doctor_total() {
    printf '%s' "${#_C2_DOCTOR_ID[@]}"
}

c2_doctor_count() {
    local want="${1:-}" s="" n=0
    # ${arr[@]+...}: an empty array is "unset" to `set -u` before Bash 4.4.
    for s in ${_C2_DOCTOR_STATUS[@]+"${_C2_DOCTOR_STATUS[@]}"}; do
        if [[ "$s" == "$want" ]]; then
            n=$((n + 1))
        fi
    done
    printf '%s' "$n"
}

c2_doctor_result() {
    if (($(c2_doctor_count fail) > 0)); then
        printf 'unhealthy'
    elif (($(c2_doctor_count warn) > 0)); then
        printf 'warnings'
    else
        printf 'healthy'
    fi
}

# Warnings and skips never fail the command; a failed check always does.
c2_doctor_exit_code() {
    if (($(c2_doctor_count fail) > 0)); then
        printf '%s' "$E_GENERAL"
    else
        printf '0'
    fi
}
