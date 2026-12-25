#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/remotes/test_remotes.sh
#
# c2 remote list / add / remove / update. Real c2.sh, isolated config, throwaway
# repo. URLs are local paths (no network).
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
url_of() { git -C "$REPO" remote get-url "$1" 2>/dev/null || true; }
has_remote() { grep -qx "$1" < <(git -C "$REPO" remote); }

# --- empty list ---------------------------------------------------------------
run remote list
ok "list (none) exits 0" is "$RC" 0
ok "list (none) says so" has "$OUT$ERR" "No remotes"

# --- add ----------------------------------------------------------------------
run remote add origin "$SB/o.git"
ok "add exits 0" is "$RC" 0
ok "add created the remote" has_remote "origin"
ok "add set the URL" has "$(url_of origin)" "o.git"

run remote add origin "$SB/other.git"
ok "add duplicate exits 4" is "$RC" 4

run remote add "bad name" "$SB/x.git"
ok "add invalid name exits 2-or-4 (non-zero)" bash -c '[[ "$1" != 0 ]]' _ "$RC"

run remote add missingurl
ok "add without URL exits 2" is "$RC" 2

# --- list with a remote -------------------------------------------------------
run remote list
ok "list shows origin" has "$OUT" "origin"
run remote
ok "bare 'c2 remote' defaults to list (exit 0)" is "$RC" 0

# --- update -------------------------------------------------------------------
run --yes remote update origin "$SB/new.git"
ok "update exits 0" is "$RC" 0
ok "update changed the URL" has "$(url_of origin)" "new.git"

run --yes remote update nope "$SB/n.git"
ok "update unknown remote exits 4" is "$RC" 4

run remote update origin
ok "update without a URL exits 2" is "$RC" 2

run --dry-run --yes remote update origin "$SB/dry.git"
ok "update dry-run exits 0" is "$RC" 0
ok "update dry-run did not change the URL" has "$(url_of origin)" "new.git"

# --- remove -------------------------------------------------------------------
run remote remove origin
ok "remove without --yes: cancelled (exit 7)" is "$RC" 7
ok "remove without --yes: remote still there" has_remote "origin"

run --yes remote remove origin
ok "remove with --yes: exit 0" is "$RC" 0
ok "remove deleted the remote" bash -c '! git -C "'"$REPO"'" remote | grep -qx origin'

run --yes remote remove origin
ok "remove missing remote exits 4" is "$RC" 4

# --- health -------------------------------------------------------------------
# No remotes left at this point.
run remote health
ok "health (none) exits 0" is "$RC" 0
ok "health (none) says so" has "$OUT$ERR" "No remotes"

# A reachable remote = a real local bare repo (no network).
git init --bare -q "$SB/health.git"
git -C "$REPO" remote add good "$SB/health.git"
run remote health
ok "health reachable exits 0" is "$RC" 0
ok "health reports reachable" has "$OUT" "reachable"
run remote health good
ok "health <name> reachable exits 0" is "$RC" 0

run remote health nope
ok "health unknown remote exits 4" is "$RC" 4

# An unreachable remote = a local path that does not exist.
git -C "$REPO" remote add dead "$SB/missing.git"
run remote health dead
ok "health unreachable exits 5" is "$RC" 5
ok "health reports UNREACHABLE" has "$OUT" "UNREACHABLE"

# Embedded-password URL: warn, and dry-run never touches the network.
git -C "$REPO" remote add creds "https://user:secret@example.invalid/x.git"
run --dry-run remote health creds
ok "health dry-run exits 0" is "$RC" 0
ok "health warns about embedded password" has "$OUT$ERR" "embedded password"
ok "health never prints the password" bash -c '[[ "$1" != *secret* ]]' _ "$OUT$ERR"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
