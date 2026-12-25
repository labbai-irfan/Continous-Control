#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/stash/test_stash.sh
#
# c2 stash create / list / apply / pop / cleanup. Real c2.sh, isolated config,
# throwaway repo. No network.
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
dirty() { printf 'change %s\n' "$1" >> "$REPO/README.md"; }
clean() { git -C "$REPO" checkout -- README.md >/dev/null 2>&1 || true; git -C "$REPO" clean -fd >/dev/null 2>&1 || true; }
count() { git -C "$REPO" stash list 2>/dev/null | grep -c . || true; }
is_clean() { [[ -z "$(git -C "$REPO" status --porcelain)" ]]; }

# --- empty list ---------------------------------------------------------------
run stash list
ok "list (none) exits 0" is "$RC" 0
ok "list (none) says so" has "$OUT$ERR" "No stashes"

# --- create on a clean tree ---------------------------------------------------
clean
run stash create -m "nothing"
ok "create on clean tree exits 0" is "$RC" 0
ok "create on clean tree stashes nothing" has "$OUT$ERR" "Nothing to stash"
ok "create on clean tree made no entry" is "$(count)" "0"

# --- create with a change -----------------------------------------------------
dirty A
run stash create -m "wip A"
ok "create exits 0" is "$RC" 0
ok "create left a clean tree" is_clean
ok "create made one entry" is "$(count)" "1"

dirty B
run stash create -m "wip B"
ok "create again exits 0" is "$RC" 0
ok "two entries now" is "$(count)" "2"

# --- list ---------------------------------------------------------------------
run stash list
ok "list shows newest" has "$OUT" "wip B"
ok "list shows ref" has "$OUT" "stash@{0}"
run stash
ok "bare 'c2 stash' defaults to list (exit 0)" is "$RC" 0

# --- apply (keeps the entry) --------------------------------------------------
run stash apply
ok "apply exits 0" is "$RC" 0
ok "apply brought the change back" bash -c '[[ -n "$(git -C "'"$REPO"'" status --porcelain)" ]]'
ok "apply kept both entries" is "$(count)" "2"
clean

# --- pop (removes the entry) --------------------------------------------------
run stash pop
ok "pop exits 0" is "$RC" 0
ok "pop brought the change back" bash -c '[[ -n "$(git -C "'"$REPO"'" status --porcelain)" ]]'
ok "pop removed one entry" is "$(count)" "1"
clean

# --- bad refs -----------------------------------------------------------------
run stash apply 99
ok "apply unknown entry exits 4" is "$RC" 4
run stash pop 99
ok "pop unknown entry exits 4" is "$RC" 4

# --- include untracked --------------------------------------------------------
clean
printf 'x\n' > "$REPO/untracked.txt"
run stash create -u -m "with untracked"
ok "create -u exits 0" is "$RC" 0
ok "create -u took the untracked file" bash -c '[[ ! -e "'"$REPO"'/untracked.txt" ]]'
run stash pop
ok "pop restored the untracked file" bash -c '[[ -e "'"$REPO"'/untracked.txt" ]]'
rm -f "$REPO/untracked.txt"; clean

# --- dry-run create makes no entry -------------------------------------------
dirty C
before="$(count)"
run --dry-run stash create -m "dry"
ok "dry-run create exits 0" is "$RC" 0
ok "dry-run create made no entry" is "$(count)" "$before"
clean

# --- cleanup --drop -----------------------------------------------------------
dirty D; run stash create -m "to drop"
base="$(count)"
run stash cleanup --drop 0
ok "drop without --yes: cancelled (exit 7)" is "$RC" 7
ok "drop without --yes: entry still there" is "$(count)" "$base"

run --dry-run --yes stash cleanup --drop 0
ok "drop dry-run exits 0" is "$RC" 0
ok "drop dry-run kept the entry" is "$(count)" "$base"

run --yes stash cleanup --drop 0
ok "drop with --yes exits 0" is "$RC" 0
ok "drop removed one entry" is "$(count)" "$((base - 1))"

# --- cleanup bad / no-mode ----------------------------------------------------
dirty E; run stash create -m "for bad drop"
run --yes stash cleanup --drop 99
ok "drop unknown ref exits 4" is "$RC" 4

run stash cleanup
ok "cleanup with no mode exits 2" is "$RC" 2

# --- cleanup --clear ----------------------------------------------------------
run --yes stash cleanup --clear
ok "clear with --yes exits 0" is "$RC" 0
ok "clear removed every entry" is "$(count)" "0"
run stash list
ok "list empty after clear" has "$OUT$ERR" "No stashes"

run --yes stash cleanup --drop 0
ok "drop on empty stash exits 0 (nothing to do)" is "$RC" 0
ok "drop on empty stash says so" has "$OUT$ERR" "No stashes to delete"

# --- no commits ---------------------------------------------------------------
git init -q -b main "$SB/empty"
RC=0; OUT=""
OUT="$(cd "$SB/empty" && "$ROOT/c2.sh" stash create -m x 2>/dev/null </dev/null)" || RC=$?
ok "create with no commits exits 8" is "$RC" 8

# --- conflicts, other failures, bad references --------------------------------
S="$SB/conflict"
c2_test_make_repo "$S"
printf 'base\n' >"$S/other"
git -C "$S" add other && git -C "$S" commit -qm other
printf 'stashed\n' >"$S/README.md"
printf 'n\n' >"$S/newfile"
git -C "$S" add newfile
git -C "$S" stash push -q
printf 'upstream\n' >"$S/README.md"
git -C "$S" commit -qam upstream
printf 'local edit\n' >"$S/other"
MAIN_REPO="$REPO"; REPO="$S"

for action in apply pop; do
    run stash "$action" main
    ok "$action main: exits 4" is "$RC" 4
    ok "$action main: no talk of conflicts" bash -c '[[ "$1" != *conflict* ]]' _ "$ERR"
done
run --yes stash cleanup --drop main
ok "drop main: exits 4" is "$RC" 4

printf 'in the way\n' >"$S/README.md"
for action in apply pop; do
    run stash "$action"
    ok "$action blocked by a local edit: exits 5" is "$RC" 5
    ok "$action blocked by a local edit: no talk of conflicts" bash -c '[[ "$1" != *conflicts* ]]' _ "$ERR"
done
git -C "$S" checkout -q -- README.md

run stash apply
ok "conflicting apply: exits 5" is "$RC" 5
ok "conflicting apply: recommends reset --merge and warns" bash -c '[[ "$1" == *"git reset --merge"* && "$1" == *"discards everything staged"* ]]' _ "$ERR"
ok "conflicting apply: does not recommend restore --all" bash -c '[[ "$1" != *"restore --all"* ]]' _ "$ERR"
run stash pop
ok "pop on existing conflicts: exits 8" is "$RC" 8
git -C "$S" reset -q --merge
ok "the advice clears the conflict" is "$(<"$S/README.md")" "upstream"
ok "the advice keeps unstaged edits" is "$(<"$S/other")" "local edit"
ok "the stash entry survived" is "$(count)" "1"
run stash pop
ok "conflicting pop: reports conflicts" has "$ERR" "produced conflicts"
ok "conflicting pop: entry kept" is "$(count)" "1"
REPO="$MAIN_REPO"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
