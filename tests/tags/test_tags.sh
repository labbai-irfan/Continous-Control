#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/tags/test_tags.sh
#
# c2 tag list / create / delete / push. Real c2.sh, isolated config, throwaway
# repo. Push/remote-delete use a local bare remote (no network).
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
tag_exists() { git -C "$REPO" rev-parse -q --verify "refs/tags/$1" >/dev/null 2>&1; }
tag_type() { git -C "$REPO" cat-file -t "$1" 2>/dev/null || true; }

# --- empty list ---------------------------------------------------------------
run tag list
ok "list (none) exits 0" is "$RC" 0
ok "list (none) says so" has "$OUT$ERR" "No tags yet"

# --- create -------------------------------------------------------------------
run tag create v1.0.0 -m "First release"
ok "create annotated exits 0" is "$RC" 0
ok "create made the tag" tag_exists "v1.0.0"
ok "annotated tag is an annotated object" is "$(tag_type v1.0.0)" "tag"

run tag create v1.0.0 -m "dup"
ok "create duplicate exits 4" is "$RC" 4

run tag create "bad tag" -m x
ok "create invalid name exits non-zero" bash -c '[[ "$1" != 0 ]]' _ "$RC"

run tag create v1.1.0 --lightweight
ok "create lightweight exits 0" is "$RC" 0
ok "lightweight tag points straight at a commit" is "$(tag_type v1.1.0)" "commit"

# annotated without -m and no terminal -> must require a message
run tag create v2.0.0
ok "annotated without -m (no TTY) exits 2" is "$RC" 2
ok "annotated without -m created nothing" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify refs/tags/v2.0.0 >/dev/null 2>&1'

# tag an older commit
root_sha="$(git -C "$REPO" rev-parse --short HEAD)"
run tag create v0.9.0 "$root_sha" -m "old"
ok "create at a ref exits 0" is "$RC" 0
ok "create at a ref made the tag" tag_exists "v0.9.0"

run tag create v3.0.0 nope-ref -m x
ok "create at a bad ref exits 4" is "$RC" 4

# --- list with tags -----------------------------------------------------------
run tag list
ok "list shows a tag" has "$OUT" "v1.0.0"
run tag
ok "bare 'c2 tag' defaults to list (exit 0)" is "$RC" 0
run tag list "v1.*"
ok "list pattern matches" has "$OUT" "v1.0.0"
ok "list pattern excludes non-matches" bash -c '[[ "$1" != *v0.9.0* ]]' _ "$OUT"

# --- dry-run create does nothing ---------------------------------------------
run --dry-run tag create v9.9.9 -m x
ok "create dry-run exits 0" is "$RC" 0
ok "create dry-run made no tag" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify refs/tags/v9.9.9 >/dev/null 2>&1'

# --- delete -------------------------------------------------------------------
run tag delete v1.1.0
ok "delete without --yes: cancelled (exit 7)" is "$RC" 7
ok "delete without --yes: tag still there" tag_exists "v1.1.0"

run --dry-run --yes tag delete v1.1.0
ok "delete dry-run exits 0" is "$RC" 0
ok "delete dry-run kept the tag" tag_exists "v1.1.0"

run --yes tag delete v1.1.0
ok "delete with --yes exits 0" is "$RC" 0
ok "delete removed the tag" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify refs/tags/v1.1.0 >/dev/null 2>&1'

run --yes tag delete v1.1.0
ok "delete missing tag exits 4" is "$RC" 4

# --- push (local bare remote) -------------------------------------------------
run --yes tag push v1.0.0
ok "push with no remotes exits 8" is "$RC" 8

git init --bare -q "$SB/tags-remote.git"
git -C "$REPO" remote add origin "$SB/tags-remote.git"

# push contacts the network: no terminal + no --yes must refuse (exit 2)
run tag push v1.0.0
ok "push without --yes (no TTY) exits 2" is "$RC" 2

run --yes tag push v1.0.0
ok "push one tag exits 0" is "$RC" 0
ok "push one tag reached the remote" bash -c 'git -C "'"$SB"'/tags-remote.git" tag | grep -qx v1.0.0'

run --yes tag push nope
ok "push unknown tag exits 4" is "$RC" 4

run --yes tag push --all
ok "push --all exits 0" is "$RC" 0
ok "push --all sent v0.9.0 too" bash -c 'git -C "'"$SB"'/tags-remote.git" tag | grep -qx v0.9.0'

# --- delete on the remote too -------------------------------------------------
run --yes tag delete v1.0.0 --remote=origin
ok "delete --remote exits 0" is "$RC" 0
ok "delete --remote removed it locally" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify refs/tags/v1.0.0 >/dev/null 2>&1'
ok "delete --remote removed it on the remote" bash -c '! git -C "'"$SB"'/tags-remote.git" tag | grep -qx v1.0.0'

# --- no commits to tag --------------------------------------------------------
git init -q -b main "$SB/empty"
run_in() { RC=0; OUT=""; ERR=""; local ef="$SB/stderr.$$"; OUT="$(cd "$1" && shift && "$ROOT/c2.sh" "$@" 2>"$ef" </dev/null)" || RC=$?; ERR="$(<"$ef")"; rm -f "$ef"; }
run_in "$SB/empty" tag create v1 -m x
ok "create with no commits exits 8" is "$RC" 8

# --- a mistyped remote deletes nothing ----------------------------------------
git -C "$REPO" tag keepme
run --yes tag delete keepme --remote=orgin
ok "delete --remote=<typo> exits 4" is "$RC" 4
ok "delete --remote=<typo> kept the local tag" tag_exists "keepme"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
