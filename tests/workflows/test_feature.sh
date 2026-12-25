#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/workflows/test_feature.sh
#
# c2 feature: normalize the name and create the branch from the base, reusing
# c2 branch create. Real c2.sh, isolated config, throwaway repo.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
OUT=""
ERR=""
RC=0

c2_test_setup
trap c2_test_teardown EXIT
SB="$C2_TEST_SANDBOX"
REPO="$SB/repo"
c2_test_make_repo "$REPO"
git -C "$REPO" branch dev           # an alternate base

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        echo "      stdout: ${OUT:0:300}" >&2
        echo "      stderr: ${ERR:0:300}" >&2
        _fail=$((_fail + 1))
    fi
}
run() {
    RC=0; OUT=""; ERR=""
    local errfile="$SB/stderr.$$"
    OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}
is() { [[ "$1" == "$2" ]]; }
cur() { git -C "$REPO" rev-parse --abbrev-ref HEAD; }
exists() { git -C "$REPO" show-ref --verify --quiet "refs/heads/$1"; }
absent() { ! git -C "$REPO" show-ref --verify --quiet "refs/heads/$1"; }

# --- name normalization + create & switch ------------------------------------
run feature "Login Page"
ok "feature exits 0" is "$RC" 0
ok "feature normalized the name" exists "feature/login-page"
ok "feature switched to the new branch" is "$(cur)" "feature/login-page"

git -C "$REPO" switch -q main

# --- already-namespaced name is kept as-is -----------------------------------
run feature fix/crash
ok "namespaced feature exits 0" is "$RC" 0
ok "namespaced name kept as-is" exists "fix/crash"
git -C "$REPO" switch -q main

# --- --base starts from the given branch -------------------------------------
run feature from-dev --base dev
ok "feature --base exits 0" is "$RC" 0
ok "feature --base created the branch" exists "feature/from-dev"
ok "feature --base branched from dev" is \
    "$(git -C "$REPO" rev-parse feature/from-dev)" "$(git -C "$REPO" rev-parse dev)"
git -C "$REPO" switch -q main

# --- --no-switch creates but stays put ---------------------------------------
run feature experiment --no-switch
ok "feature --no-switch exits 0" is "$RC" 0
ok "feature --no-switch created the branch" exists "feature/experiment"
ok "feature --no-switch stayed on main" is "$(cur)" "main"

# --- existing branch is refused ----------------------------------------------
run feature "Login Page"
ok "feature on an existing branch exits 4" is "$RC" 4

# --- no name without a terminal ----------------------------------------------
run feature
ok "feature with no name and no terminal exits 2" is "$RC" 2

# --- unknown base ------------------------------------------------------------
run feature whatever --base no-such-base
ok "feature unknown base exits 4" is "$RC" 4
ok "feature unknown base created nothing" absent "feature/whatever"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
