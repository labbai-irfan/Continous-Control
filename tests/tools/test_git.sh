#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/tools/test_git.sh
#
# c2 git: which commands ask first, what a dry run runs, and that Git gets the
# arguments unchanged.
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

# =====================  which commands ask  ===================================
git update-ref refs/remotes/origin/feature HEAD
git config alias.wipe 'reset --hard'
git config alias.twice 'wipe HEAD'
git config alias.outside '!echo from-the-shell'
git config alias.st 'status --short'

# "<read|-> <risk|-> <arguments>": one shell judges them all, that is fast.
judge() {
    bash --norc --noprofile -c '
        source "$1/lib/core/common.sh"; c2_bootstrap
        c2_load_module tools git
        while IFS= read -r line; do
            eval "set -- ${line#* * }"
            _C2_RAW_RISK=""; _C2_RAW_WHY=""; _C2_RAW_READ=false
            _c2_raw_classify "$@"
            if [[ "$_C2_RAW_READ" == true ]]; then read=read; else read=-; fi
            echo "$read ${_C2_RAW_RISK:--} ${line#* * }"
        done' _ "$ROOT"
}
expected="$(cat <<'LIST'
read - status
read - log --oneline -10
read - diff HEAD
read - st
read - -C . -c a.b=c log
- - log --output=file
- - diff --out file
- - grep -O x
read - branch
read - branch -a -vv
- - branch new
- - branch -d old
- ask branch -D old
- ask branch -rD origin/old
- ask branch --delete --force old
- ask branch -M a b
- ask branch -f main HEAD~1
read - branch -h
- - commit -m "say -h to them"
- ask commit --amend -m "say -h to them"
- ask commit --am
- - commit -m "--amend is not used"
- - push origin main
- - push -u origin main
- - push --follow-tags
- force push -f
- force push -uf origin main
- force push --force-with-lease
- force push origin +main
- force push -- origin +main
- force push origin :old
- force push origin --delete old
- force push --mirror
- - push -nf origin
- - reset HEAD~1
- - reset --soft HEAD~1
- force reset --hard
- force reset --har HEAD~1
- force -C . reset --hard
- force wipe
- force twice
- ask outside
- ask clean -fd
- - clean -nd
- - checkout main
- - checkout feature
- - checkout -b new
- - checkout -
- ask checkout -- README.md
- ask checkout README.md
- ask checkout .
- ask checkout main README.md
- ask checkout -f main
- ask checkout -B main HEAD~1
- - switch -c new
- ask switch -C main
- ask switch --discard-changes main
- ask restore README.md
- - restore --staged README.md
- ask restore -SW README.md
read - stash list
- - stash
- ask stash drop
- ask stash clear
read - tag
read - tag -l "v*"
- - tag v1
- ask tag -d v1
- ask tag -f v1
- - tag -m "find it" v1
- - rm a
- ask rm -rf a
- - rm --cached -f a
- ask mv -f a b
- ask rebase main
- - rebase --continue
- ask rebase --abort
- - merge main
- ask merge --abort
- ask cherry-pick --skip
- - fetch origin
- ask fetch -f
- ask fetch origin +main:main
- - fetch origin +refs/heads/*:refs/remotes/origin/*
read - reflog
- ask reflog expire --all
- - gc
- ask gc --prune=now
- ask prune
- force filter-branch
- ask update-ref -d refs/heads/x
- - worktree add ../x
- ask worktree remove --force ../x
read - remote -v
- - remote add a b
- ask remote rm origin
read - config --global --list
read - config --get user.name
read - config user.name
- - config user.name Someone
- change config --global user.name Someone
- - config --unset user.name
- ask notes remove
- ask lfs prune
- change send-email x.patch
LIST
)"
got="$(judge <<<"$expected")"
while IFS= read -r want <&3 && IFS= read -r line <&4; do
    ok "judges: $want (got: $line)" is "$line" "$want"
done 3<<<"$expected" 4<<<"$got"
ok "judged every line" is "$(wc -l <<<"$got")" "$(wc -l <<<"$expected")"

# =====================  running  ==============================================
run git
ok "no arguments: help" has "$OUT" "c2 git <git command>"
run git rev-parse --is-inside-work-tree
ok "runs Git" is "$RC $OUT" "0 true"
printf 'x\n' >>README.md
run git diff --quiet
ok "Git's own exit code" is "$RC" 1
run git commit -am "two  spaces and a \$sign"
ok "arguments are unchanged" is "$(git log -1 --format=%s)" "two  spaces and a \$sign"

head="$(git rev-parse HEAD)"
run git reset --hard HEAD~1
ok "risky without a terminal: cancelled" is "$RC $(git rev-parse HEAD)" "7 $head"
run --dry-run git reset --hard HEAD~1
ok "dry run: only shown" is "$RC $(git rev-parse HEAD)" "0 $head"
ok "dry run: shows the command" has "$OUT" "git reset --hard HEAD~1"
run --dry-run git tag nope
ok "dry run: a change is not made" is "$(git tag)" ""
run --dry-run git log -1 --format=%s
ok "dry run: reading works" has "$OUT" "two  spaces"
run --yes git reset --hard HEAD~1
ok "--yes runs it" is "$RC $(git log -1 --format=%s)" "0 init"

run describe
ok "a Git command without a C2 command: points to c2 git" has "$OUT" "c2 git describe"
run switch --no-such-option
ok "an unknown option: points to c2 git" has "$OUT" "c2 git <command>"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
