#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/config/test_config.sh  (c2 config: show / get / set / validate)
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

_init_repo() {
    local dir="${1:-}"
    mkdir -p "$dir"
    git -C "$dir" init -q
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null 2>&1
}

test_config_init_subcommand_rejected() {
    local rc=0
    "$ROOT/c2.sh" config init >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 2)); then
        assert_ok "c2 config init subcommand rejected" 0
    else
        assert_ok "c2 config init subcommand rejected" 1
    fi
}

test_config_does_not_initialize() {
    local dir="$C2_TEST_SANDBOX/config-no-init" rc=0
    mkdir -p "$dir"
    git -C "$dir" init -q
    "$ROOT/c2.sh" config --path "$dir" >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 4)) && [[ ! -e "$dir/.c2/config" ]]; then
        assert_ok "c2 config does not create .c2/config" 0
    else
        echo "rc=$rc" >&2
        assert_ok "c2 config does not create .c2/config" 1
    fi
}

test_config_show() {
    local dir="$C2_TEST_SANDBOX/config-show" out=""
    _init_repo "$dir"
    out="$("$ROOT/c2.sh" config --path "$dir" 2>&1)"
    if [[ "$out" == *"PROJECT PROFILE"* && "$out" == *"version=2"* ]]; then
        assert_ok "c2 config shows the stored profile and file" 0
    else
        assert_ok "c2 config shows the stored profile and file" 1
    fi
}

test_config_get_set() {
    local dir="$C2_TEST_SANDBOX/config-get-set" got=""
    _init_repo "$dir"
    got="$("$ROOT/c2.sh" config --path "$dir" get type_id)"
    if [[ "$got" != "generic" ]]; then
        echo "get type_id=[$got]" >&2
        assert_ok "c2 config get reads stored type_id" 1
        return 0
    fi
    "$ROOT/c2.sh" config --path "$dir" set package_managers pnpm >/dev/null 2>&1
    "$ROOT/c2.sh" config --path "$dir" set framework React >/dev/null 2>&1
    if grep -q '^package_managers=pnpm$' "$dir/.c2/config" \
        && grep -q '^frameworks=React$' "$dir/.c2/config" \
        && grep -q '^type_id=generic$' "$dir/.c2/config"; then
        assert_ok "c2 config get and set use the stored file" 0
    else
        assert_ok "c2 config get and set use the stored file" 1
    fi
}

test_config_set_rejects_managed_keys() {
    local dir="$C2_TEST_SANDBOX/config-set-managed" rc=0
    _init_repo "$dir"
    "$ROOT/c2.sh" config --path "$dir" set version 9 >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 2)) && grep -q '^version=2$' "$dir/.c2/config"; then
        assert_ok "c2 config set refuses version" 0
    else
        assert_ok "c2 config set refuses version" 1
    fi
}

test_config_invalid_not_touched() {
    local dir="$C2_TEST_SANDBOX/config-invalid" rc=0
    mkdir -p "$dir/.c2"
    git -C "$dir" init -q
    printf 'broken\n' >"$dir/.c2/config"
    "$ROOT/c2.sh" config --path "$dir" validate >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 4)) && grep -qx 'broken' "$dir/.c2/config"; then
        assert_ok "c2 config validate fails on invalid file and leaves it" 0
    else
        assert_ok "c2 config validate fails on invalid file and leaves it" 1
    fi
}

test_config_init_subcommand_rejected
test_config_does_not_initialize
test_config_show
test_config_get_set
test_config_set_rejects_managed_keys
test_config_invalid_not_touched

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
