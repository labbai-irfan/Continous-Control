#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_git_options.sh
#
# The options that Git users know, on the C2 commands: commit, stage, diff, show,
# branch, switch, tag, stash, reset, rebase and merge.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
OUT=""
RC=0
c2_test_setup
trap c2_test_teardown EXIT
SB="$C2_TEST_SANDBOX"
c2_test_make_repo "$SB/repo"
cd "$SB/repo"

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        echo "      output: ${OUT:0:400}" >&2
        _fail=$((_fail + 1))
    fi
}
run() {
    RC=0
    OUT="$("$ROOT/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?
}
is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }

G() { git "$@"; }

# =====================  commit and amend  =====================================
printf 'a\n' >a.txt
run commit -am "first line" -m "second part"
ok "commit -am, two -m" is "$RC $(G log -1 --format=%B)" "0 first line

second part"
run commit --allow-empty -m empty -s --author "Ann <ann@example.com>" --date 2020-01-02T03:04:05Z
ok "commit --allow-empty --author --date -s" is "$RC $(G log -1 --format='%an %as')" "0 Ann 2020-01-02"
ok "commit -s adds the line" has "$(G log -1 --format=%b)" "Signed-off-by: C2 Test"
printf 'from a file\n' >"$SB/msg"
printf 'b\n' >b.txt
run commit -a -F "$SB/msg"
ok "commit -F" is "$RC $(G log -1 --format=%s)" "0 from a file"
run commit --allow-empty -F "$SB/msg" -m x
ok "commit -F with -m exits 2" is "$RC" 2
mkdir -p .git/hooks; printf '#!/bin/sh\nexit 1\n' >.git/hooks/pre-commit; chmod +x .git/hooks/pre-commit
run commit --allow-empty -m hook
ok "a hook can refuse" is "$RC" 5
run commit --allow-empty -n -m "no hook"
ok "commit -n skips the hook" is "$RC $(G log -1 --format=%s)" "0 no hook"
rm .git/hooks/pre-commit
printf 'c\n' >>b.txt
run --yes commit --amend -a -m "amended"
ok "commit --amend -a" is "$RC $(G log -1 --format=%s) $(G show HEAD:b.txt | tail -1)" "0 amended c"
run --yes amend --author "Bob <bob@example.com>" --no-edit
ok "amend --author without staged changes" is "$RC $(G log -1 --format='%an %s')" "0 Bob amended"
run --yes amend --no-edit
ok "amend with nothing to do exits 8" is "$RC" 8
printf 'password = "hunter2hunter2"\n' >conf.py; G add conf.py
run --yes amend --no-edit
ok "amend looks for passwords" is "$RC" 4
run --yes amend --no-edit --allow-secrets
ok "amend --allow-secrets" is "$RC" 0
printf 'd\n' >>a.txt
run commit -a --fixup HEAD~1
ok "commit --fixup" is "$RC $(G log -1 --format=%s)" "0 fixup! from a file"
RC=0; OUT="$(GIT_SEQUENCE_EDITOR=true "$ROOT/c2.sh" --yes rebase -i -n 3 --autosquash 2>&1 </dev/null)" || RC=$?
ok "rebase -i --autosquash joins it" is "$RC $(G log --format=%s | grep -c fixup)" "0 0"

# =====================  stage, diff, show, restore  ===========================
printf 'e\n' >>a.txt; printf 'n\n' >new.txt; printf 'log\n' >x.log; printf 'x.log\n' >.git/info/exclude
run stage -u
ok "stage -u leaves new files" is "$RC $(G diff --cached --name-only)" "0 a.txt"
run restore --staged a.txt
ok "restore --staged keeps the edit" is "$RC $(G diff --cached --name-only)$(G diff --name-only)" "0 a.txt"
run stage -N new.txt
run diff --name-status
ok "stage -N: diff shows the new file" is "$(grep -cE '^(M.a|A.new)' <<<"$OUT")" 2
run stage -f x.log
ok "stage -f takes an ignored file" has "$(G diff --cached --name-only)" "x.log"
run stage -A
ok "stage -A" is "$(G diff --cached --name-only | tr '\n' ' ')" "a.txt new.txt x.log "
run diff --cached --name-only
ok "diff --cached --name-only" has "$OUT" "new.txt"
run commit -m more
run diff HEAD~1 HEAD --name-only
ok "diff between two versions" is "$(grep -c 'txt\|log' <<<"$OUT")" 3
run diff HEAD~1..HEAD --stat -- a.txt
ok "diff of a range and a path" is "$RC $(grep -c '|' <<<"$OUT")" "0 1"
run diff nope..HEAD
ok "diff of an unknown range exits 4" is "$RC" 4
printf 'a   b\n' >w.txt; G add w.txt; G commit -qm w; printf 'a b\n' >w.txt
run diff -w w.txt
ok "diff: the first word must be a version" is "$RC" 4
run diff -w -- w.txt
ok "diff -w ignores spaces" lacks "$OUT" "+a b"
G checkout -q -- w.txt
run show --name-status
ok "show --name-status" has "$OUT" "w.txt"
run show HEAD:w.txt
ok "show REF:file" is "$OUT" "a   b"

# =====================  branch, switch, tag  ==================================
run switch -c topic HEAD~1
ok "switch -c with a start" is "$RC $(G branch --show-current) $(G log -1 --format=%s)" "0 topic more"
run switch -
ok "switch - goes back" is "$RC $(G branch --show-current)" "0 main"
ok "switch - names the branch" has "$OUT" "main"
run branch --show-current
ok "branch --show-current" is "$OUT" main
run branch --no-merged topic
ok "branch --no-merged" is "$(grep -c main <<<"$OUT") $(grep -c topic <<<"$OUT")" "1 0"
run branch --merged
ok "branch --merged" has "$OUT" "topic"
run branch --contains nope
ok "branch --contains of nothing exits 4" is "$RC" 4
run branch -v
ok "branch -v shows the last commit" has "$OUT" "$(G rev-parse --short topic) more"
run branch -m topic theme
ok "branch -m" is "$RC $(G branch --list theme | tr -d ' ')" "0 theme"
run branch -d theme
ok "branch -d asks" is "$RC" 7
run --yes branch -d theme
ok "branch -d" is "$RC $(G branch --list theme)" "0 "
run branch upstream nope/main
ok "branch upstream: unknown exits 4" is "$RC" 4
run switch --detach HEAD~1
ok "switch --detach" is "$RC $(G branch --show-current)" "0 "
run switch main
run tag -a v1 -m one HEAD~1
ok "tag -a" is "$RC $(G tag -l --format='%(contents:subject)')" "0 one"
run tag --contains HEAD
ok "tag --contains" has "$OUT" "No tag contains HEAD"
run --yes tag -d v1
ok "tag -d" is "$RC $(G tag)" "0 "

# =====================  stash  ================================================
printf 'f\n' >>a.txt; printf 'f\n' >>b.txt
run stash create -m "only a" -- a.txt
ok "stash of one path" is "$RC $(G diff --name-only)" "0 b.txt"
run stash -m rest
ok "stash -m" is "$RC $(G stash list | wc -l | tr -d ' ')" "0 2"
run stash show 1 --stat
ok "stash show" has "$OUT" "a.txt"
run stash drop
ok "stash drop asks" is "$RC" 7
run --yes stash drop
ok "stash drop: the newest" has "$(G stash list)" "only a"
run stash branch from-stash
ok "stash branch" is "$RC $(G branch --show-current) $(G stash list)$(G diff --name-only)" "0 from-stash a.txt"
G checkout -q -- a.txt; G switch -q main
printf 'f\n' >>a.txt; G stash -q
run --yes stash clear
ok "stash clear" is "$RC $(G stash list)" "0 "

# =====================  reset, merge, rebase, cherry-pick  ====================
printf 'mine\n' >>b.txt
old="$(G rev-parse HEAD~1)"
run --yes reset --keep HEAD~1
ok "reset --keep keeps edits" is "$RC $(G rev-parse HEAD) $(G diff --name-only)" "0 $old b.txt"
G checkout -q -- b.txt
G switch -qc side; printf 's\n' >side.txt; G add .; G commit -qm side; G switch -q main
run merge side --no-commit
ok "merge --no-commit stops first" is "$RC $(test -e .git/MERGE_HEAD && echo open)" "0 open"
run --yes merge --abort
ok "merge --abort" is "$RC $(test -e .git/MERGE_HEAD || echo closed)" "0 closed"
run merge side --no-ff -m "my message"
ok "merge -m" is "$RC $(G log -1 --format=%s)" "0 my message"
run --yes cherry-pick -n -m 1 HEAD
ok "cherry-pick -m of a merge that is already here" is "$RC" 0
run --yes revert -n -m 1 HEAD
ok "revert -n -m 1" is "$RC $(G status --porcelain)" "0 D  side.txt"
run rebase --continue
ok "rebase --continue without a rebase exits 8" has "$RC $OUT" "8 "

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
