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

test_setup_gitignore_failure() {
    local d="$C2_TEST_SANDBOX/gi" out="" rc=0
    # root can write to read-only files
    [[ "$(id -u)" != 0 ]] || return 0
    mkdir -p "$d"
    git -C "$d" init -q
    echo "X=1" >"$d/.env"
    echo "*.log" >"$d/.gitignore"
    chmod 444 "$d/.gitignore"
    out="$(ASSUME_YES=true bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        ASSUME_YES=true
        c2_load_module project setup
        c2_project_setup_gitignore_audit '$d'
    " 2>&1 </dev/null)" || rc=$?
    [[ "$rc" == 1 && "$out" == *"Could not update .gitignore"* && "$out" != *"Updated .gitignore"* ]] && rc=0 || rc=1
    assert_ok "a failed .gitignore update is reported" "$rc"
}

test_setup_pip3() {
    local d="$C2_TEST_SANDBOX/pip" bin="$C2_TEST_SANDBOX/pipbin" t="" rc=0
    mkdir -p "$d" "$bin"
    echo "x" >"$d/requirements.txt"
    # A PATH that has pip3 but no pip.
    for t in bash git sed awk grep mktemp rm cat date uname tput dirname basename readlink stty sleep mkdir tr head sort cut id ps env; do
        if command -v "$t" >/dev/null 2>&1; then ln -sf "$(command -v "$t")" "$bin/$t"; fi
    done
    printf '#!%s\necho "$*" >"%s/args"\n' "$(command -v bash)" "$d" >"$bin/pip3"
    chmod +x "$bin/pip3"
    PATH="$bin" bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module project setup
        c2_project_setup_deps '$d'
    " >/dev/null 2>&1 </dev/null || rc=$?
    [[ "$rc" == 0 && "$(cat "$d/args" 2>/dev/null)" == "install -r $d/requirements.txt" ]] && rc=0 || rc=1
    assert_ok "pip3 is used when there is no pip" "$rc"
}

test_capture() {
    local out=""
    out="$(bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        rc=0
        c2_capture bash -c 'echo out; echo err >&2; exit 3' || rc=\$?
        echo \"\$rc/\$C2_CMD_STDOUT/\$C2_CMD_STDERR\"
    " 2>&1 </dev/null)" || true
    [[ "$out" == "3/out/err" ]] && assert_ok "c2_capture returns output, errors and status" 0 ||
        { echo "$out" >&2; assert_ok "c2_capture returns output, errors and status" 1; }
}

test_setup_gitignore_failure
test_setup_pip3
test_capture
test_health_warn_not_fail
test_health_blocking
test_profile_add_is_unique
test_detect_checklist

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
