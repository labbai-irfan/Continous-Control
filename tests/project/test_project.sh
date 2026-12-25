#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/project/test_project.sh  (shared project profile / detect / health)
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0

assert_ok() {
    local msg="${1:-}" code="${2:-0}"
    if ((code == 0)); then
        ((_pass++)) || true
        return 0
    fi
    echo "FAIL: $msg (exit $code)" >&2
    ((_fail++)) || true
    return 1
}

c2_test_setup
trap c2_test_teardown EXIT

test_health_warn_not_fail() {
    local d="$C2_TEST_SANDBOX/health-warn"
    mkdir -p "$d"
    git -C "$d" init -q
    printf '{"name":"t"}\n' >"$d/package.json"
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module project health
        c2_project_profile_reset
        c2_project_profile_set runtime 'Node.js'
        c2_project_profile_set package_manager npm
        C2_SETUP_DEPS_ATTEMPTED=false
        c2_project_health_check '$d' >/dev/null 2>&1
    "
    assert_ok "missing dependencies are a warning when setup was skipped" $?
}

test_health_blocking() {
    local d="$C2_TEST_SANDBOX/health-block" rc=0
    mkdir -p "$d"
    git -C "$d" init -q
    printf '{"name":"t"}\n' >"$d/package.json"
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module project health
        c2_project_profile_reset
        export C2_SETUP_DEPS_ATTEMPTED=true
        c2_project_health_check '$d' >/dev/null 2>&1
    " && rc=0 || rc=$?
    if ((rc != 0)); then
        assert_ok "failed dependency install is a blocking health check" 0
    else
        assert_ok "failed dependency install is a blocking health check" 1
    fi
}

test_profile_add_is_unique() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module project profile
        c2_project_profile_reset
        c2_project_profile_add framework React
        c2_project_profile_add framework Express
        c2_project_profile_add framework React
        [[ \$(c2_project_profile_get framework) == 'React, Express' ]]
    "
    assert_ok "profile list fields keep unique values" $?
}

test_detect_checklist() {
    local d="$C2_TEST_SANDBOX/detect-node" out=""
    mkdir -p "$d"
    git -C "$d" init -q
    printf '{"name":"demo","dependencies":{"react":"18"}}\n' >"$d/package.json"
    out="$(bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module project detect
        c2_project_profile_reset
        c2_project_detect_checklist '$d' 2>&1
    ")"
    if [[ "$out" == *"Analyzing project"* && "$out" == *"React"* ]]; then
        assert_ok "detect checklist reports detected values" 0
    else
        assert_ok "detect checklist reports detected values" 1
    fi
}

test_health_warn_not_fail
test_health_blocking
test_profile_add_is_unique
test_detect_checklist

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
