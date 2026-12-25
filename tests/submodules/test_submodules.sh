#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/submodules/test_submodules.sh
#
# c2 submodule init / update / sync / status. Real c2.sh, isolated config, a
# local bare "sub" remote (no network). Submodule commands are exercised
# against a FRESH CLONE of the superproject, matching real usage: a plain
# clone leaves submodule folders empty until init+update.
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

# git's local-protocol hardening blocks `file://` submodule operations unless
# explicitly allowed; set it in the isolated global config this test already
# uses (c2_test_setup isolates GIT_CONFIG_GLOBAL), not the developer's real one.
git config --global protocol.file.allow always

ORIG="$SB/repo"
c2_test_make_repo "$ORIG"

# A local bare "sub" repo to add as a submodule.
SUB="$SB/sub.git"
git init --bare -q "$SUB"
WORK="$SB/sub-work"
git -c init.defaultBranch=main init -q "$WORK"
(cd "$WORK" && printf 'hi\n' > f.txt && git add f.txt && git -c user.name=T -c user.email=t@x commit -q -m "sub commit" && git push -q "$SUB" HEAD:main)
# git init --bare defaults HEAD to refs/heads/master; point it at the branch we
# actually pushed, or a clone/submodule-add cannot check anything out.
git -C "$SUB" symbolic-ref HEAD refs/heads/main

(cd "$ORIG" && git submodule add -q "$SUB" vendor/sub && git -c user.name=T -c user.email=t@x commit -q -m "add submodule")

# A fresh clone: .gitmodules is present but the submodule folder starts empty,
# exactly like a real `git clone` of a repo that has submodules.
REPO="$SB/repo-clone"
git clone -q "$ORIG" "$REPO"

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

# =====================  fresh clone: not initialized  =========================
run submodule status
ok "status exits 0" is "$RC" 0
ok "status shows the submodule path" has "$OUT" "vendor/sub"
ok "status shows not initialized" has "$OUT" "not initialized"
ok "fresh clone has no submodule content yet" bash -c '[[ ! -e "'"$REPO"'/vendor/sub/f.txt" ]]'

run submodule
ok "bare 'c2 submodule' defaults to status (exit 0)" is "$RC" 0

# =====================  init  =================================================
run submodule init
ok "init exits 0" is "$RC" 0

run submodule init vendor/sub
ok "init a specific path exits 0" is "$RC" 0

run submodule init no/such/path
ok "init an unknown path exits 5 (git refuses)" is "$RC" 5

# =====================  update  ===============================================
run submodule update
ok "update without --yes (no TTY): refused (exit 2)" is "$RC" 2
ok "update refusal mentions --yes" has "$OUT$ERR" "--yes"

run --dry-run submodule update
ok "update dry-run exits 0" is "$RC" 0
ok "update dry-run downloaded nothing" bash -c '[[ ! -e "'"$REPO"'/vendor/sub/f.txt" ]]'

run --yes submodule update
ok "update with --yes exits 0" is "$RC" 0
ok "update checked out the submodule content" bash -c '[[ -e "'"$REPO"'/vendor/sub/f.txt" ]]'

run submodule status
ok "status after update shows in sync" has "$OUT" "in sync"

# =====================  sync  ==================================================
run submodule sync
ok "sync exits 0" is "$RC" 0

# =====================  update --remote (another commit upstream)  ============
(cd "$WORK" && printf 'more\n' > g.txt && git add g.txt && git -c user.name=T -c user.email=t@x commit -q -m "second sub commit" && git push -q "$SUB" HEAD:main)

run submodule update --remote
ok "update --remote without --yes (no TTY): refused (exit 2)" is "$RC" 2
ok "update --remote refusal downloaded nothing" bash -c '[[ ! -e "'"$REPO"'/vendor/sub/g.txt" ]]'

run --yes submodule update --remote
ok "update --remote with --yes exits 0" is "$RC" 0
ok "update --remote mentions committing the pointer" has "$OUT$ERR" "commit"
ok "update --remote pulled the new file" bash -c '[[ -e "'"$REPO"'/vendor/sub/g.txt" ]]'

# =====================  no .gitmodules at all  =================================
NONE="$SB/none"
c2_test_make_repo "$NONE"
RC=0; OUT=""; ERR=""
run_in() { local d="$1"; shift; local ef="$SB/stderr.$$"; OUT="$(cd "$d" && "$ROOT/c2.sh" "$@" 2>"$ef" </dev/null)" || RC=$?; ERR="$(<"$ef")"; rm -f "$ef"; }
RC=0; run_in "$NONE" submodule status
ok "status (no .gitmodules) exits 0" is "$RC" 0
ok "status (no .gitmodules) says so" has "$OUT$ERR" "No submodules configured"
run_in "$NONE" submodule init
ok "init (no .gitmodules) exits 8" is "$RC" 8
run_in "$NONE" submodule sync
ok "sync (no .gitmodules) exits 8" is "$RC" 8
run_in "$NONE" submodule update
ok "update (no .gitmodules) exits 8" is "$RC" 8

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
