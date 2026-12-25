#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/hooks/test_hooks.sh
#
# c2 hooks status / install / manage. Real c2.sh, isolated config, throwaway
# repo. Operates on .git/hooks inside the sandbox. Local only.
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
HD="$REPO/.git/hooks"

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
has() { [[ "$1" == *"$2"* ]]; }

# =====================  status (none installed)  =============================
# git init may drop *.sample hooks; our names are not installed.
run hooks status
ok "status exits 0" is "$RC" 0
ok "status shows not installed" has "$OUT$ERR" "not installed"

# =====================  install  =============================================
run --dry-run hooks install pre-commit
ok "install dry-run exits 0" is "$RC" 0
ok "install dry-run wrote no hook" bash -c '[[ ! -f "'"$HD"'/pre-commit" ]]'

run hooks install pre-commit
ok "install pre-commit exits 0" is "$RC" 0
ok "install created the hook" bash -c '[[ -f "'"$HD"'/pre-commit" ]]'
ok "installed hook is executable" bash -c '[[ -x "'"$HD"'/pre-commit" ]]'
ok "installed hook carries the c2 marker" bash -c 'grep -q "managed-by: c2" "'"$HD"'/pre-commit"'

run hooks install pre-commit
ok "re-install is a no-op (up to date)" has "$OUT$ERR" "up to date"

run hooks install --all
ok "install --all exits 0" is "$RC" 0
ok "install --all added commit-msg" bash -c '[[ -f "'"$HD"'/commit-msg" ]]'
ok "install --all added pre-push" bash -c '[[ -f "'"$HD"'/pre-push" ]]'

run hooks install no-such-hook
ok "install unknown hook exits 4" is "$RC" 4

run hooks status
ok "status now shows installed + managed" has "$OUT" "c2-managed: yes"

# =====================  manage show / disable / enable  ======================
run hooks manage show pre-commit
ok "manage show exits 0" is "$RC" 0
ok "manage show prints the hook" has "$OUT" "managed-by: c2"

run hooks manage disable pre-push
ok "manage disable exits 0" is "$RC" 0
ok "disable renamed the hook" bash -c '[[ ! -f "'"$HD"'/pre-push" && -f "'"$HD"'/pre-push.disabled" ]]'
run hooks status
ok "status shows disabled" has "$OUT$ERR" "disabled"

run hooks manage enable pre-push
ok "manage enable exits 0" is "$RC" 0
ok "enable restored the hook" bash -c '[[ -f "'"$HD"'/pre-push" && ! -f "'"$HD"'/pre-push.disabled" ]]'

run hooks manage enable pre-push
ok "enable when already enabled exits 0" is "$RC" 0
run hooks manage disable no-such-hook
ok "disable a missing hook exits 4" is "$RC" 4

# =====================  manage remove  =======================================
run hooks manage remove pre-commit
ok "remove without --yes: cancelled (7)" is "$RC" 7
ok "remove without --yes: hook still there" bash -c '[[ -f "'"$HD"'/pre-commit" ]]'

run --yes hooks manage remove pre-commit
ok "remove with --yes exits 0" is "$RC" 0
ok "remove deleted the hook" bash -c '[[ ! -f "'"$HD"'/pre-commit" ]]'
ok "remove kept a backup" bash -c 'ls "'"$HD"'" | grep -q "pre-commit.removed"'

run hooks manage show pre-commit
ok "show a removed hook exits 4" is "$RC" 4

# =====================  bad usage  ===========================================
run hooks manage
ok "manage with no action exits 2" is "$RC" 2
run hooks manage frobnicate pre-commit
ok "manage unknown action exits 2" is "$RC" 2

# =====================  back up a user's own hook  ===========================
printf '#!/bin/sh\necho mine\n' > "$HD/commit-msg"  # overwrite managed one with a non-marked hook
run --yes hooks install commit-msg
ok "install over a user hook exits 0" is "$RC" 0
ok "install backed up the user hook" bash -c 'ls "'"$HD"'" | grep -q "commit-msg.bak"'
ok "installed hook now has the c2 marker" bash -c 'grep -q "managed-by: c2" "'"$HD"'/commit-msg"'

# =====================  HOOKS_ENABLED=false  =================================
RC=0; OUT=""
OUT="$(cd "$REPO" && C2_HOOKS_ENABLED=false "$ROOT/c2.sh" hooks install pre-commit 2>&1 </dev/null)" || RC=$?
ok "install refused when HOOKS_ENABLED=false (exit 2)" is "$RC" 2
ok "refusal mentions the setting" has "$OUT" "HOOKS_ENABLED"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
