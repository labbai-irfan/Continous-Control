#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/init/test_init.sh  (c2 init)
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

test_init_fresh() {
    local dir="$C2_TEST_SANDBOX/init-fresh"
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        mkdir -p '$dir'
        git -C '$dir' init -q
        c2_load_module init init
        c2_init_init --path '$dir' --no-setup
        grep -q '^initialized=true' '$dir/.c2/config'
        grep -q '^version=2' '$dir/.c2/config'
    "
    assert_ok "c2 init writes v2 .c2/config" $?
}

test_init_idempotent() {
    local dir="$C2_TEST_SANDBOX/init-idem"
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        mkdir -p '$dir'
        git -C '$dir' init -q
        c2_load_module init init
        c2_init_init --path '$dir' --no-setup
        cp '$dir/.c2/config' '$dir/.c2/config.first'
        c2_init_init --path '$dir' --no-setup
        cmp -s '$dir/.c2/config' '$dir/.c2/config.first'
    "
    assert_ok "c2 init twice non-interactive preserves config" $?
}

test_init_nested() {
    local dir="$C2_TEST_SANDBOX/init-nested"
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        mkdir -p '$dir/sub/deep'
        git -C '$dir' init -q
        c2_load_module init init
        c2_init_init --path '$dir/sub/deep' --no-setup
        [[ -f '$dir/.c2/config' ]]
    "
    assert_ok "c2 init from subdirectory" $?
}

test_init_not_git() {
    local dir="$C2_TEST_SANDBOX/init-nogit" rc=0
    mkdir -p "$dir"
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 8)); then
        assert_ok "c2 init fails outside git repo with E_REPO_STATE" 0
    else
        assert_ok "c2 init fails outside git repo with E_REPO_STATE" 1
    fi
}

test_init_bare_rejected() {
    local dir="$C2_TEST_SANDBOX/init-bare" rc=0
    git init --bare "$dir" >/dev/null 2>&1
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 8)); then
        assert_ok "c2 init rejects bare repo" 0
    else
        assert_ok "c2 init rejects bare repo" 1
    fi
}

test_init_yes_flag() {
    local dir="$C2_TEST_SANDBOX/init-yes"
    mkdir -p "$dir"
    git -C "$dir" init -q
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null
    if grep -q '^initialized=true' "$dir/.c2/config" && grep -q '^version=2' "$dir/.c2/config"; then
        assert_ok "c2 init --yes --no-setup" 0
    else
        assert_ok "c2 init --yes --no-setup" 1
    fi
}

test_init_refuses_invalid() {
    local dir="$C2_TEST_SANDBOX/init-invalid" rc=0
    mkdir -p "$dir/.c2"
    git -C "$dir" init -q
    printf 'broken\n' >"$dir/.c2/config"
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 4)) && grep -qx 'broken' "$dir/.c2/config"; then
        assert_ok "c2 init --yes does not replace invalid config" 0
    else
        echo "rc=$rc" >&2
        assert_ok "c2 init --yes does not replace invalid config" 1
    fi
}

test_init_multi_tech() {
    local dir="$C2_TEST_SANDBOX/init-node"
    mkdir -p "$dir"
    git -C "$dir" init -q
    printf '{"name":"demo","dependencies":{"react":"18","express":"4"}}\n' >"$dir/package.json"
    printf '{}\n' >"$dir/tsconfig.json"
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null
    if grep -q 'React' "$dir/.c2/config" && grep -q 'Express' "$dir/.c2/config" && grep -q 'TypeScript' "$dir/.c2/config"; then
        assert_ok "multiple detected technologies are stored" 0
    else
        assert_ok "multiple detected technologies are stored" 1
    fi
}

test_init_empty_repo() {
    local dir="$C2_TEST_SANDBOX/init-empty"
    mkdir -p "$dir"
    git -C "$dir" init -q
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null
    if grep -q '^type_id=generic' "$dir/.c2/config"; then
        assert_ok "repository with no commits still initializes as generic" 0
    else
        assert_ok "repository with no commits still initializes as generic" 1
    fi
}

test_init_setup_creates_env() {
    local dir="$C2_TEST_SANDBOX/init-setup" out=""
    mkdir -p "$dir"
    git -C "$dir" init -q
    printf 'TOKEN=changeme\n' >"$dir/.env.example"
    out="$("$ROOT/c2.sh" init --path "$dir" --yes --setup 2>&1)" || true
    if [[ -f "$dir/.env" ]] && grep -q '^\.env$' "$dir/.gitignore" 2>/dev/null \
        && [[ "$out" == *"C2 INIT COMPLETE"* ]]; then
        assert_ok "c2 init --yes --setup creates .env and ignores it" 0
    else
        echo "$out" >&2
        assert_ok "c2 init --yes --setup creates .env and ignores it" 1
    fi
}

test_init_redetect() {
    local dir="$C2_TEST_SANDBOX/init-redetect" ok=1
    mkdir -p "$dir"
    git -C "$dir" init -q
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null 2>&1
    printf '{"name":"demo","dependencies":{"react":"18"}}\n' >"$dir/package.json"
    "$ROOT/c2.sh" init --path "$dir" --yes --no-setup >/dev/null 2>&1
    if grep -q '^type_id=generic$' "$dir/.c2/config" && ! grep -q 'React' "$dir/.c2/config"; then
        "$ROOT/c2.sh" init --path "$dir" --yes --no-setup --redetect >/dev/null 2>&1
        if grep -q 'React' "$dir/.c2/config"; then ok=0; fi
    fi
    assert_ok "c2 init keeps a valid config until --redetect" $ok
}

test_init_usage_errors() {
    local dir="$C2_TEST_SANDBOX/init-usage" rc=0 out=""
    mkdir -p "$dir"
    git -C "$dir" init -q
    out="$("$ROOT/c2.sh" init --bogus 2>&1)" && rc=0 || rc=$?
    if ((rc == 2)) && [[ "$out" == *"Unknown option: --bogus"* && "$out" == *"c2 init --help"* ]]; then
        assert_ok "c2 init rejects unknown options" 0
    else
        assert_ok "c2 init rejects unknown options" 1
    fi
    "$ROOT/c2.sh" init --path >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 2)); then
        assert_ok "c2 init --path needs a value" 0
    else
        assert_ok "c2 init --path needs a value" 1
    fi
}

test_init_fresh
test_init_idempotent
test_init_nested
test_init_not_git
test_init_bare_rejected
test_init_yes_flag
test_init_refuses_invalid
test_init_multi_tech
test_init_empty_repo
test_init_setup_creates_env
test_init_redetect
test_init_usage_errors

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
