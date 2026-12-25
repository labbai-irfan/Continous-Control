#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/repository/test_repository.sh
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

test_repository_init_with_gitignore() {
    local dir="$C2_TEST_SANDBOX/init-node"
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        c2_load_module repository init
        c2_repository_init '$dir' --gitignore nodejs
        [[ -d '$dir/.git' && -f '$dir/.gitignore' ]] || exit 1
        grep -q node_modules '$dir/.gitignore' || exit 1
        [[ ! -x '$dir/.gitignore' ]] || exit 1
    "
    assert_ok "c2 repository init with nodejs gitignore" $?
}

test_git_init_new_and_existing() {
    local dir="$C2_TEST_SANDBOX/git-init-new"
    local again="$C2_TEST_SANDBOX/git-init-file"
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        c2_load_module repository init
        c2_repository_init '$dir'
        [[ -d '$dir/.git' ]]
        [[ ! -e '$dir/.c2/config' ]]
        if c2_repository_init '$dir'; then
            exit 1
        fi
    " && rc=0 || rc=$?
    # existing repository returns validation (4) via c2_die, which exits the shell
    if [[ -d "$dir/.git" && ! -e "$dir/.c2/config" ]]; then
        assert_ok "git-init creates a repository and does not write .c2/config" 0
    else
        assert_ok "git-init creates a repository and does not write .c2/config" 1
    fi
    "$ROOT/c2.sh" git-init "$dir" >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 4)); then
        assert_ok "git-init refuses an existing repository" 0
    else
        echo "rc=$rc" >&2
        assert_ok "git-init refuses an existing repository" 1
    fi
    printf 'x\n' >"$again"
    "$ROOT/c2.sh" git-init "$again" >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc != 0)); then
        assert_ok "git-init fails when the destination is not a directory" 0
    else
        assert_ok "git-init fails when the destination is not a directory" 1
    fi
}

test_git_init_dry_run() {
    local dir="$C2_TEST_SANDBOX/git-init-dry"
    "$ROOT/c2.sh" --dry-run git-init "$dir" >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 0)) && [[ ! -e "$dir/.git" ]]; then
        assert_ok "git-init --dry-run exits 0 and creates nothing" 0
    else
        echo "rc=$rc; .git exists: $([[ -e "$dir/.git" ]] && echo yes || echo no)" >&2
        assert_ok "git-init --dry-run exits 0 and creates nothing" 1
    fi
}

# Routing regression: the phantom "repository doctor" action was removed, but
# the `c2 doctor` shortcut must still resolve to the workflows doctor command.
test_doctor_routing() {
    "$ROOT/c2.sh" doctor --help >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc == 0)); then
        assert_ok "c2 doctor --help still resolves (workflows doctor)" 0
    else
        echo "rc=$rc" >&2
        assert_ok "c2 doctor --help still resolves (workflows doctor)" 1
    fi

    "$ROOT/c2.sh" repository doctor >/dev/null 2>&1 && rc=0 || rc=$?
    if ((rc != 0)); then
        assert_ok "c2 repository doctor is rejected (no phantom action)" 0
    else
        assert_ok "c2 repository doctor is rejected (no phantom action)" 1
    fi

    local help
    help="$("$ROOT/c2.sh" help repository 2>/dev/null || true)"
    if [[ "$help" != *doctor* ]]; then
        assert_ok "repository group help no longer advertises doctor" 0
    else
        assert_ok "repository group help no longer advertises doctor" 1
    fi
}

test_repository_init_with_gitignore
test_git_init_new_and_existing
test_git_init_dry_run
test_doctor_routing
test_init_missing_option_value() {
    local opt="" rc=0
    local -a limit=()
    command -v timeout >/dev/null 2>&1 && limit=(timeout 20)
    for opt in --branch --gitignore; do
        rc=0
        ${limit[@]+"${limit[@]}"} "$ROOT/c2.sh" repository init "$opt" >/dev/null 2>&1 </dev/null || rc=$?
        assert_ok "repository init $opt without a value exits 2 (got $rc)" "$((rc != 2))"
    done
}

test_init_gitignore_copy_failure() {
    local dir="$C2_TEST_SANDBOX/init-cp-fails" out="" rc=0
    out="$(
        cp() { return 1; }
        export -f cp
        "$ROOT/c2.sh" git-init "$dir" --gitignore nodejs 2>&1 </dev/null
    )" || rc=$?
    assert_ok "failed .gitignore copy exits 1 (got $rc)" "$((rc != 1))"
    [[ "$out" != *"Added .gitignore"* && "$out" != *"initialized at"* ]] && rc=0 || rc=1
    assert_ok "failed .gitignore copy claims no success" "$rc"
}

test_init_dry_run_claims_nothing() {
    local out="" rc=0
    out="$("$ROOT/c2.sh" --dry-run git-init "$C2_TEST_SANDBOX/dry-claim" 2>&1 </dev/null)"
    [[ "$out" != *"Repository initialized"* ]] || rc=1
    assert_ok "git-init --dry-run does not report a new repository" "$rc"
}

test_init_missing_option_value
test_init_gitignore_copy_failure
test_init_dry_run_claims_nothing

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
