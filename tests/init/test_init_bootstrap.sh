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

test_save_needs_no_config() {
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
        test ! -e '$dir/.c2'
        git -C '$dir' diff --quiet HEAD
    "
    assert_ok "c2 save works without setup and adds no files" $?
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

test_save_ignores_invalid_config() {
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
        '$ROOT/c2.sh' save -m 'still saves'
        grep -qx broken '$dir/.c2/config'
    "
    assert_ok "c2 save works with an invalid .c2/config and leaves it alone" $?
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

# A committed, dirty repository with no .c2/config.
_make_unconfigured() {
    c2_test_make_repo "$1"
    echo change >>"$1/README.md"
}

test_dry_run_writes_nothing() {
    local dir="" cmd="" out="" rc=0 n=0
    for cmd in "save -m x" "doctor" "init" "init --yes --setup"; do
        n=$((n + 1))
        dir="$C2_TEST_SANDBOX/dry-$n"
        _make_unconfigured "$dir"
        # shellcheck disable=SC2086
        out="$(cd "$dir" && "$ROOT/c2.sh" --dry-run $cmd 2>&1 </dev/null)" || true
        [[ ! -e "$dir/.c2" ]] && rc=0 || rc=1
        assert_ok "--dry-run $cmd writes nothing" "$rc"
        [[ "$out" == *"[dry-run]"* && "$out" != *"Configuration saved"* ]] && rc=0 || rc=1
        assert_ok "--dry-run $cmd says what would happen" "$rc"
    done

    dir="$C2_TEST_SANDBOX/dry-1"
    rc=0
    out="$(cd "$dir" && "$ROOT/c2.sh" --dry-run save -m x 2>&1 </dev/null)" || rc=$?
    [[ $rc -eq 0 && "$out" == *"would run: git commit"* ]] && rc=0 || rc=1
    assert_ok "--dry-run save still previews the commit" "$rc"

    out="$(cd "$dir" && "$ROOT/c2.sh" --dry-run doctor --json 2>/dev/null </dev/null)" || true
    [[ "$out" == "{"* && "$out" == *"}" && "$out" != *"[dry-run]"* && ! -e "$dir/.c2" ]] && rc=0 || rc=1
    assert_ok "--dry-run doctor --json keeps stdout as JSON" "$rc"
}

test_init_action_help() {
    local rc=0
    "$ROOT/c2.sh" init init --help >/dev/null 2>&1 </dev/null || rc=$?
    assert_ok "c2 init init --help works" "$rc"
}

test_diff_escapes_stored_values() {
    local dir="$C2_TEST_SANDBOX/diff-escape" out="" rc=0
    _make_unconfigured "$dir"
    mkdir -p "$dir/.c2"
    printf 'version=2\ninitialized=true\ntype_id=generic\nframeworks=evil\x1b]0;x\x07\n' >"$dir/.c2/config"
    out="$(bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module init diff
        c2_project_profile_reset
        c2_init_diff_print '$dir'
    " 2>&1)" || true
    [[ "$out" == *'evil\x1b'* && "$out" != *$'\x1b'* ]] && rc=0 || rc=1
    assert_ok "c2 init shows stored values without raw escapes" "$rc"
}

test_save_needs_no_config
test_save_uses_existing_config
test_save_ignores_invalid_config
test_config_no_recursion
test_status_does_not_bootstrap
test_ensure_twice_skips_second_detect
test_cancel_stops
test_dry_run_writes_nothing
test_init_action_help
test_diff_escapes_stored_values

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
