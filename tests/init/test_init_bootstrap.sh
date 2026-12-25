#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/init/test_init_bootstrap.sh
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

test_save_bootstraps_config() {
    local dir="$C2_TEST_SANDBOX/save-bootstrap"
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        mkdir -p '$dir'
        git -C '$dir' init -q
        echo change >> '$dir/README.md'
        git -C '$dir' add README.md
        git -C '$dir' commit -m init >/dev/null 2>&1
        echo tweak >> '$dir/README.md'
        cd '$dir'
        '$ROOT/c2.sh' save -m 'bootstrap test'
        grep -q '^initialized=true' '$dir/.c2/config'
    "
    assert_ok "c2 save auto-configures and continues" $?
}

test_save_uses_existing_config() {
    local dir="$C2_TEST_SANDBOX/save-existing"
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        mkdir -p '$dir'
        git -C '$dir' init -q
        git -C '$dir' commit --allow-empty -m init >/dev/null 2>&1 || {
            echo x > '$dir/f'; git -C '$dir' add f; git -C '$dir' commit -m init
        }
        c2_load_module init init
        c2_init_init --path '$dir' --no-setup
        echo y >> '$dir/f' 2>/dev/null || echo y > '$dir/f'
        cd '$dir'
        '$ROOT/c2.sh' save -m 'second' 
    "
    assert_ok "c2 save with existing config" $?
}

test_save_stops_on_invalid_config() {
    local dir="$C2_TEST_SANDBOX/save-invalid"
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        mkdir -p '$dir/.c2'
        git -C '$dir' init -q
        echo 'broken' > '$dir/.c2/config'
        echo x > '$dir/f'
        git -C '$dir' add f
        git -C '$dir' commit -m init >/dev/null 2>&1
        echo y >> '$dir/f'
        cd '$dir'
        if '$ROOT/c2.sh' save -m 'should not run' 2>/dev/null; then
            exit 1
        fi
    "
    assert_ok "c2 save aborts when .c2/config is invalid" $?
}

test_config_no_recursion() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        d=\$(mktemp -d)
        git -C \"\$d\" init -q
        c2_load_module init bootstrap
        export C2_SKIP_INIT_BOOTSTRAP=false
        C2_INIT_BOOTSTRAP_DEPTH=0
        '$ROOT/c2.sh' init --path \"\$d\" --yes --no-setup
    "
    assert_ok "c2 init does not recurse bootstrap" $?
}

test_status_does_not_bootstrap() {
    local dir="$C2_TEST_SANDBOX/status-no-config"
    mkdir -p "$dir"
    git -C "$dir" init -q
    (
        cd "$dir"
        "$ROOT/c2.sh" status >/dev/null
    )
    if [[ ! -e "$dir/.c2/config" ]]; then
        assert_ok "c2 status does not create project configuration" 0
    else
        assert_ok "c2 status does not create project configuration" 1
    fi
}

test_ensure_twice_skips_second_detect() {
    local dir="$C2_TEST_SANDBOX/ensure-twice"
    mkdir -p "$dir"
    git -C "$dir" init -q
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        cd '$dir'
        c2_load_module init bootstrap
        c2_init_ensure_project save >/tmp/c2-ensure-1.\$\$ 2>&1
        c2_init_ensure_project save >/tmp/c2-ensure-2.\$\$ 2>&1
        grep -q 'Analyzing project' /tmp/c2-ensure-1.\$\$
        if grep -q 'Analyzing project' /tmp/c2-ensure-2.\$\$; then
            exit 1
        fi
        rm -f /tmp/c2-ensure-1.\$\$ /tmp/c2-ensure-2.\$\$
    "
    assert_ok "second ensure_configured does not detect again" $?
}

test_cancel_stops() {
    local dir="$C2_TEST_SANDBOX/ensure-cancel"
    mkdir -p "$dir"
    git -C "$dir" init -q
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=false
        cd '$dir'
        c2_load_module init bootstrap
        c2_is_interactive() { return 0; }
        printf '3\n' | c2_init_ensure_project save >/dev/null 2>&1
    " && rc=0 || rc=$?
    if ((rc == 7)) && [[ ! -f "$dir/.c2/config" ]]; then
        assert_ok "cancelled configuration stops the command" 0
    else
        echo "rc=$rc" >&2
        assert_ok "cancelled configuration stops the command" 1
    fi
}

test_save_bootstraps_config
test_save_uses_existing_config
test_save_stops_on_invalid_config
test_config_no_recursion
test_status_does_not_bootstrap
test_ensure_twice_skips_second_detect
test_cancel_stops

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
