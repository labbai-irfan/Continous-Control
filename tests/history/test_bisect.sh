#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/history/test_bisect.sh
#
# c2 bisect on a history of 8 commits where commit 5 brings the bug.
# ==============================================================================
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/git-config/prelude.sh"

REPO="$(new_repo repo)"
G() { git -C "$REPO" "$@"; }
mkdir "$REPO/sub"
for i in 1 2 3 4 5 6 7 8; do
    echo "$i" >"$REPO/sub/n"
    G add sub/n
    G commit -q -m "step $i"
    G tag "s$i"
done
HEAD_BEFORE="$(G rev-parse HEAD)"
b() { c2_run "$REPO" "$@"; }
running() { [[ -f "$REPO/.git/BISECT_LOG" ]] && echo yes || echo no; }
back() { echo "$(G symbolic-ref --short -q HEAD || echo detached)/$(G rev-parse HEAD)/$(running)"; }
HOME_STATE="main/$HEAD_BEFORE/no"

for args in "bisect --help" "history bisect -h" "bisect start --help" "bisect run --help"; do
    # shellcheck disable=SC2086 # split on purpose
    b $args
    ok "help: $args" has "$RC$OUT" "0Usage:"
done

# =====================  nothing running  ======================================
for args in "" good bad skip log reset "run true"; do
    # shellcheck disable=SC2086 # split on purpose
    b --yes bisect $args
    ok "without a bisect, exit 8: bisect $args" is "$RC" 8
done
for args in bogus --bogus start "start HEAD" "start HEAD s1 s2" "good a b" "log x" run "run --bogus"; do
    # shellcheck disable=SC2086 # split on purpose
    b bisect $args
    ok "usage error, exit 2: bisect $args" is "$RC" 2
done
b bisect start HEAD nope
ok "unknown commit: exit 4" is "$RC" 4
b bisect start s1 HEAD
ok "wrong way round: exit 4" is "$RC" 4
ok "wrong way round: shows the right command" has "$ERR" "c2 bisect start HEAD s1"
b bisect start HEAD s8
ok "same commit: exit 4" is "$RC" 4
echo dirty >"$REPO/sub/n"
b bisect start HEAD s1
ok "local changes: exit 8" is "$RC" 8
G checkout -q -- sub/n
b --dry-run bisect start HEAD s1
ok "dry-run start: exit 0" is "$RC" 0
ok "none of these started a bisect or moved HEAD" is "$(back)" "$HOME_STATE"
c2_run "$(new_dir plain)" bisect
ok "not a repository: exit 8" is "$RC" 8

# =====================  by hand  ==============================================
b bisect start HEAD s1
ok "start: exit 0" is "$RC/$(running)" "0/yes"
ok "start: says what to do" has "$OUT$ERR" "Now test this commit"
b bisect
ok "bare bisect shows the current commit" has "$OUT$ERR" "$(G rev-parse --short HEAD)"
b bisect start HEAD s1
ok "start while one is running: exit 8" is "$RC" 8
ok "start while one is running: names the way out" has "$ERR" "c2 bisect reset"
b bisect good nope
ok "mark an unknown commit: exit 4" is "$RC" 4
at="$(G rev-parse HEAD)"
b --dry-run bisect good
ok "dry-run good does not move" is "$RC/$(G rev-parse HEAD)" "0/$at"
for _ in 1 2 3 4 5; do
    if (($(<"$REPO/sub/n") >= 5)); then b bisect bad; else b bisect good; fi
    ok "marking: exit 0" is "$RC" 0
    if has "$OUT$ERR" "Found it"; then break; fi
done
ok "finds the commit" has "$OUT$ERR" "Found it: $(G rev-parse --short s5) step 5"
b bisect log
ok "log" has "$OUT" "git bisect start"
b bisect reset
ok "reset without --yes or a terminal: exit 7, still running" is "$RC/$(running)" "7/yes"
b --dry-run bisect reset
ok "dry-run reset: still running" is "$RC/$(running)" "0/yes"
b --yes bisect reset
ok "reset goes back" is "$RC/$(back)" "0/$HOME_STATE"

# =====================  run  ==================================================
b bisect start HEAD s1
# shellcheck disable=SC2016 # expanded by the inner sh
b bisect run sh -c 'echo "arg: $1"; test "$(cat sub/n)" -lt 5' --help 'two words'
ok "run finds the commit" has "$OUT$ERR" "Found it: $(G rev-parse --short s5) step 5"
ok "run: exit 0" is "$RC" 0
b --yes bisect reset
b bisect start HEAD s1
# shellcheck disable=SC2016 # expanded by the inner sh
b bisect run sh -c 'echo "arg: $1"; test "$(cat sub/n)" -lt 5' x 'two  words; touch pwned'
ok "run passes arguments unchanged, never as shell code" has "$OUT$ERR" "arg: two  words; touch pwned"
ok "run did not execute an argument" test ! -e "$REPO/pwned"
b --yes bisect reset
b bisect start HEAD s1
b bisect run /no/such/command
ok "run with a missing command: not a result" lacks "$OUT$ERR" "Found it"
ok "run with a missing command: exit 5" is "$RC" 5
b --yes bisect reset

# =====================  only skipped commits left  ============================
b bisect start s3 s1
b bisect skip
ok "only skipped left: exit 8" is "$RC" 8
ok "only skipped left: says so" has "$ERR" "Only skipped commits are left"
b bisect good s2
ok "marking a named commit solves it" has "$OUT$ERR" "Found it: $(G rev-parse --short s3)"
c2_run "$REPO/sub" --yes bisect reset
ok "reset from a subfolder" is "$RC/$(back)" "0/$HOME_STATE"

finish
