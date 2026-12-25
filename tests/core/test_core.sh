#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_core.sh
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=tests/helpers.sh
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

test_branch_validation() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_is_valid_branch_name 'feature/x' || exit 1
        ! c2_is_valid_branch_name 'bad name' || exit 1
    "
    assert_ok "branch name validation" $?
}

test_url_validation() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_is_valid_url 'https://github.com/o/r.git' || exit 1
        ! c2_is_valid_url '' || exit 1
    "
    assert_ok "URL validation" $?
}

test_dry_run_c2_run() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export DRY_RUN=true
        out=\$(c2_run echo should-not-run 2>&1)
        [[ \"\$out\" == *dry-run* ]] || exit 1
    "
    assert_ok "c2_run dry-run" $?
}

test_router_implemented_filter() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        source '$ROOT/lib/core/router.sh'
        c2_router_action_implemented repository clone || exit 1
        c2_router_action_implemented repository init || exit 1
        ! c2_router_action_implemented sync sync || exit 1
    "
    assert_ok "router implemented filter" $?
}

test_settings_loaded() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        [[ \"\$LOG_LEVEL\" == info && \"\$DEFAULT_REMOTE\" == origin ]] || exit 1
        declare -F c2_load_settings >/dev/null || exit 1
        c2_is_settings_key LOG_LEVEL || exit 1
        ! c2_is_settings_key NOT_A_SETTING || exit 1
    "
    assert_ok "settings.sh provides defaults" $?
}

test_abs_dir() {
    local d="$C2_TEST_SANDBOX/absdir"
    mkdir -p "$d"
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        [[ -n \"\$(c2_abs_dir '$d')\" ]] || exit 1
        [[ \"\$(c2_abs_dir '$d/../absdir')\" == \"\$(c2_abs_dir '$d')\" ]] || exit 1
        ! c2_abs_dir '$d/missing' >/dev/null || exit 1
        ! c2_abs_dir '' >/dev/null || exit 1
    "
    assert_ok "c2_abs_dir resolves and rejects" $?
}

test_is_automation() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        ASSUME_YES=true
        c2_is_automation || exit 1
        ASSUME_YES=false
        # stdin is not a terminal here, so automation is still true
        c2_is_automation </dev/null || exit 1
    "
    assert_ok "c2_is_automation (--yes and no terminal)" $?
}

test_usage_helpers() {
    local rc=0
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_die_unknown_option --nope 'c2 demo --help'
    " >"$C2_TEST_SANDBOX/usage.out" 2>&1 || rc=$?
    local ok=1
    if ((rc == 2)) && grep -q 'Unknown option: --nope' "$C2_TEST_SANDBOX/usage.out" \
        && grep -q 'c2 demo --help' "$C2_TEST_SANDBOX/usage.out"; then ok=0; fi
    assert_ok "c2_die_unknown_option exits 2 with hint" $ok

    rc=0
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_require_option_value --path '' 'c2 demo --help'
    " >"$C2_TEST_SANDBOX/usage.out" 2>&1 || rc=$?
    ok=1
    if ((rc == 2)) && grep -q 'Missing value for --path' "$C2_TEST_SANDBOX/usage.out"; then ok=0; fi
    assert_ok "c2_require_option_value rejects empty value" $ok
}

test_branch_validation
test_url_validation
test_dry_run_c2_run
test_router_implemented_filter
test_settings_loaded
test_abs_dir
test_is_automation
test_usage_helpers

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
