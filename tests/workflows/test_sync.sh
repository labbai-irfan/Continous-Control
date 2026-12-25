#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/workflows/test_sync.sh
#
# c2 sync (pull then push) against LOCAL bare remotes (no network). It must reuse
# the operations, authorize once, publish local commits, pull remote ones, stop
# before pushing when the branch diverged, honor --no-push, and refuse without a
# terminal/--yes.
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
    local dir="$1"; shift
    RC=0; OUT=""; ERR=""
    local errfile="$SB/stderr.$$"
    OUT="$(cd "$dir" && "$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}
is() { [[ "$1" == "$2" ]]; }
omain() { git -C "$1" rev-parse main; }
whead() { git -C "$1" rev-parse HEAD; }

# origin + work with an upstream, work has a local commit to publish
ORIGIN="$SB/o.git"; WORK="$SB/w"
git init -q --bare "$ORIGIN"
git init -q "$WORK"; git -C "$WORK" remote add origin "$ORIGIN"
printf 'a\n' >"$WORK/a.txt"; git -C "$WORK" add a.txt; git -C "$WORK" commit -qm c1
git -C "$WORK" push -q -u origin main
C1="$(omain "$ORIGIN")"
printf 'local\n' >"$WORK/local.txt"; git -C "$WORK" add local.txt; git -C "$WORK" commit -qm c2local
C2LOCAL="$(whead "$WORK")"

# --- gating: no terminal + no --yes ------------------------------------------
run "$WORK" sync
ok "no --yes: exits 2" is "$RC" 2
ok "no --yes: origin unchanged" is "$(omain "$ORIGIN")" "$C1"

run "$WORK" --dry-run --yes sync
ok "dry-run: exits 0" is "$RC" 0
ok "dry-run: origin unchanged" is "$(omain "$ORIGIN")" "$C1"

# --- ahead -> sync publishes the local commit --------------------------------
run "$WORK" --yes sync
ok "sync (ahead): exits 0" is "$RC" 0
ok "sync (ahead): origin now has the local commit" is "$(omain "$ORIGIN")" "$C2LOCAL"

# --- behind -> sync fast-forwards in the remote commit -----------------------
OTHER="$SB/other"; git clone -q "$ORIGIN" "$OTHER"
printf 'r\n' >"$OTHER/remote.txt"; git -C "$OTHER" add remote.txt; git -C "$OTHER" commit -qm c3
git -C "$OTHER" push -q origin main
C3="$(omain "$ORIGIN")"
run "$WORK" --yes sync
ok "sync (behind): exits 0" is "$RC" 0
ok "sync (behind): local HEAD fast-forwarded to remote" is "$(whead "$WORK")" "$C3"

# --- diverged -> stop at pull, nothing pushed --------------------------------
printf 's\n' >"$OTHER/more.txt"; git -C "$OTHER" add more.txt; git -C "$OTHER" commit -qm c4
git -C "$OTHER" push -q origin main
C4="$(omain "$ORIGIN")"
printf 'dloc\n' >"$WORK/dloc.txt"; git -C "$WORK" add dloc.txt; git -C "$WORK" commit -qm c3local
C3LOCAL="$(whead "$WORK")"
run "$WORK" --yes sync
ok "sync (diverged): stops with exit 8" is "$RC" 8
ok "sync (diverged): origin not pushed over (still c4)" is "$(omain "$ORIGIN")" "$C4"
ok "sync (diverged): local commit preserved" is "$(whead "$WORK")" "$C3LOCAL"

# --- SYNC_STRATEGY decides when no flag is given; a flag wins -----------------
# still diverged from above: c4 on the remote, c3local here
export C2_SYNC_STRATEGY=rebase
run "$WORK" --yes sync --ff-only
ok "SYNC_STRATEGY=rebase with --ff-only: the flag wins (exit 8)" is "$RC" 8
ok "SYNC_STRATEGY=rebase with --ff-only: nothing changed" is "$(whead "$WORK")" "$C3LOCAL"
run "$WORK" --yes pull
ok "c2 pull ignores SYNC_STRATEGY (exit 8)" is "$RC" 8
run "$WORK" --yes sync
ok "SYNC_STRATEGY=rebase: diverged sync exits 0" is "$RC" 0
ok "SYNC_STRATEGY=rebase: local commit replayed on c4" is "$(git -C "$WORK" rev-parse HEAD~1)" "$C4"
ok "SYNC_STRATEGY=rebase: published" is "$(omain "$ORIGIN")" "$(whead "$WORK")"

git -C "$OTHER" pull -q --ff-only origin main
printf 'm\n' >"$OTHER/m.txt"; git -C "$OTHER" add m.txt; git -C "$OTHER" commit -qm c5
git -C "$OTHER" push -q origin main
printf 'n\n' >"$WORK/n.txt"; git -C "$WORK" add n.txt; git -C "$WORK" commit -qm c5local
export C2_SYNC_STRATEGY=merge
run "$WORK" --yes sync
ok "SYNC_STRATEGY=merge: diverged sync exits 0" is "$RC" 0
ok "SYNC_STRATEGY=merge: made a merge commit" git -C "$WORK" rev-parse -q --verify HEAD^2 >/dev/null

export C2_SYNC_STRATEGY=nonsense
run "$WORK" --dry-run --yes sync
ok "invalid SYNC_STRATEGY: falls back to ff-only" is "$RC/$([[ "$OUT$ERR" == *"using ff-only"*"pull (ff-only)"* || "$OUT$ERR" == *"pull (ff-only)"*"using ff-only"* ]] && echo y)" "0/y"
unset C2_SYNC_STRATEGY

# --- --no-push: pull only, do not publish ------------------------------------
O2="$SB/o2.git"; W2="$SB/w2"
git init -q --bare "$O2"
git init -q "$W2"; git -C "$W2" remote add origin "$O2"
printf 'a\n' >"$W2/a.txt"; git -C "$W2" add a.txt; git -C "$W2" commit -qm s1
git -C "$W2" push -q -u origin main
O2BEFORE="$(omain "$O2")"
printf 'loc\n' >"$W2/loc.txt"; git -C "$W2" add loc.txt; git -C "$W2" commit -qm s2
run "$W2" --yes sync --no-push
ok "--no-push: exits 0" is "$RC" 0
ok "--no-push: origin NOT updated" is "$(omain "$O2")" "$O2BEFORE"

# --- no upstream -------------------------------------------------------------
NOUP="$SB/noup"; c2_test_make_repo "$NOUP"
run "$NOUP" --yes sync
ok "no upstream: exits 8" is "$RC" 8

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
