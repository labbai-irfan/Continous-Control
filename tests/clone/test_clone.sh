#!/usr/bin/env bash
# ==============================================================================
# C2 — tests/clone/test_clone.sh
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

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

assert_eq() {
    local exp="${1:-}" got="${2:-}" msg="${3:-}"
    if [[ "$exp" == "$got" ]]; then
        ((_pass++)) || true
        return 0
    fi
    echo "FAIL: $msg (expected '$exp', got '$got')" >&2
    ((_fail++)) || true
    return 1
}

test_modules_load() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module clone workflow
        c2_load_module project profile
        c2_load_module detectors common
    "
    assert_ok "load lib/clone modules" $?
}

test_url_validation() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_is_valid_url 'https://github.com/o/r.git' || exit 1
        c2_is_valid_url 'git@github.com:o/r.git' || exit 1
        ! c2_is_valid_url '' || exit 1
    "
    assert_ok "URL validation" $?
}

test_local_clone() {
    local sandbox dest bare wt
    sandbox="$(mktemp -d)"
    dest="$sandbox/work"
    bare="$sandbox/remote.git"
    trap 'rm -rf "${sandbox:-}"' EXIT

    git init --bare "$bare" >/dev/null 2>&1
    git -C "$bare" symbolic-ref HEAD refs/heads/main >/dev/null 2>&1 || true

    wt="$sandbox/wt"
    git init "$wt" >/dev/null 2>&1
    git -C "$wt" config user.email t@t.com
    git -C "$wt" config user.name T
    echo hi >"$wt/README"
    git -C "$wt" add README
    git -C "$wt" commit -m init >/dev/null 2>&1
    git -C "$wt" branch -M main 2>/dev/null || true
    git -C "$wt" remote add origin "$bare"
    git -C "$wt" push -u origin main >/dev/null 2>&1

    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module clone git
        c2_clone_git 'file://$bare' '$dest' main ''
    "
    assert_ok "c2_clone_git local bare" $?
    [[ -d "$dest/.git" ]] || { echo "FAIL: .git missing" >&2; ((_fail++)); }
}

test_gitignore_env_audit() {
    local sandbox
    sandbox="$(mktemp -d)"
    git init "$sandbox" >/dev/null 2>&1
    git -C "$sandbox" config user.email t@t.com
    git -C "$sandbox" config user.name T
    printf 'KEY=x\n' >"$sandbox/.env.example"
    printf 'KEY=x\n' >"$sandbox/.env"
    printf 'node_modules/\n' >"$sandbox/.gitignore"

    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        c2_load_module project profile
        c2_load_module project setup
        c2_project_profile_set runtime 'Node.js'
        c2_project_setup_gitignore_audit '$sandbox'
        c2_project_gitignore_covers '$sandbox' .env && exit 0 || exit 1
    "
    assert_ok "gitignore audit adds .env rules" $?
    rm -rf "$sandbox"
}

test_detector_node() {
    local sandbox fw=""
    sandbox="$(mktemp -d)"
    printf '{"name":"t","dependencies":{"react":"18"}}' >"$sandbox/package.json"
    fw="$(bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module detectors common
        c2_load_module detectors node
        c2_detector_run_all '$sandbox'
        c2_project_profile_get framework
    ")"
    rm -rf "$sandbox"
    assert_eq "React" "$fw" "node/react detector"
}

test_clone_persists_config() {
    local sandbox dest bare wt out rc
    sandbox="$(mktemp -d)"
    dest="$sandbox/work"
    bare="$sandbox/remote.git"
    wt="$sandbox/wt"
    git init --bare "$bare" >/dev/null 2>&1
    git -C "$bare" symbolic-ref HEAD refs/heads/main >/dev/null 2>&1 || true
    git init "$wt" >/dev/null 2>&1
    git -C "$wt" config user.email t@t.com
    git -C "$wt" config user.name T
    echo hi >"$wt/README"
    git -C "$wt" add README
    git -C "$wt" commit -m init >/dev/null 2>&1
    git -C "$wt" branch -M main 2>/dev/null || true
    git -C "$wt" remote add origin "$bare"
    git -C "$wt" push -u origin main >/dev/null 2>&1
    out="$("$ROOT/c2.sh" -y clone "file://$bare" "$dest" --branch main --no-setup 2>&1)" && rc=0 || rc=$?
    if ((rc == 0)) && [[ -f "$dest/.c2/config" ]] && grep -q '^initialized=true' "$dest/.c2/config" \
        && [[ "$out" != *"What would you like to do?"* ]] && [[ "$out" == *"C2 READY"* ]]; then
        assert_ok "clone writes .c2/config without a second wizard" 0
    else
        echo "$out" >&2
        echo "rc=$rc" >&2
        assert_ok "clone writes .c2/config without a second wizard" 1
    fi
    rm -rf "$sandbox"
}

test_clone_failure_not_ready() {
    local sandbox dest out rc
    sandbox="$(mktemp -d)"
    dest="$sandbox/missing"
    out="$("$ROOT/c2.sh" -y clone "file://$sandbox/no-such-repo.git" "$dest" --no-setup 2>&1)" && rc=0 || rc=$?
    if ((rc != 0)) && [[ "$out" != *"C2 READY"* ]]; then
        assert_ok "failed clone does not report C2 READY" 0
    else
        echo "$out" >&2
        assert_ok "failed clone does not report C2 READY" 1
    fi
    rm -rf "$sandbox"
}

test_modules_load
test_url_validation
test_local_clone
test_gitignore_env_audit
test_detector_node
test_clone_persists_config
test_clone_failure_not_ready

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
