#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/sync/test_branch_names.sh
#
# Branch names chosen by someone else must reach git push and git pull as names,
# never as options; and the upstream is read from the configuration, not guessed.
# ==============================================================================
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/git-config/prelude.sh"
SB="$C2_TEST_SANDBOX"

# hostile NAME DIR: a repository whose default branch is NAME, cloned to DIR
hostile() {
    local src="$SB/src-$2" bare="$SB/$2.git"
    c2_test_make_repo "$src"
    git -C "$src" branch keepme
    git -C "$src" update-ref "refs/heads/$1" HEAD
    git -C "$src" symbolic-ref HEAD "refs/heads/$1"
    git clone -q --bare "$src" "$bare"
    git clone -q "$bare" "$SB/$2"
    git -C "$SB/$2" commit -q --allow-empty -m local
}
refs() { git -C "$1" for-each-ref; }

# =====================  names that are options  ===============================
# shellcheck disable=SC2016 # the ${IFS} is part of the hostile name
hostile '--upload-pack=touch${IFS}PWNED;git-upload-pack' pull
# shellcheck disable=SC2016
hostile '--receive-pack=touch${IFS}PWNED;git-receive-pack' push
hostile --mirror mirror
hostile +main plus
for d in pull push mirror plus; do
    before="$(refs "$SB/$d.git")"
    for cmd in pull push sync "push --force" "push -u"; do
        # shellcheck disable=SC2086 # split on purpose
        c2_run "$SB/$d" --yes $cmd
        ok "$d: c2 $cmd refuses (4)" is "$RC" 4
    done
    ok "$d: no command ran" test ! -e "$SB/$d/PWNED"
    ok "$d: the remote is unchanged" is "$(refs "$SB/$d.git")" "$before"
done
W="$SB/mirror"
git -C "$W" switch -q -c normal
for args in "pull origin -- --mirror" "push -- origin --mirror" "push -- origin +main" "push -- origin a:b" "sync -- origin --mirror"; do
    # shellcheck disable=SC2086 # split on purpose
    c2_run "$W" --yes $args
    ok "explicit name refused (not 0): $args" test "$RC" -ne 0
done
ok "explicit names changed nothing" has "$(refs "$SB/mirror.git")" "refs/heads/keepme"

# =====================  ordinary names  =======================================
R="$(new_repo work)"
G() { git -C "$R" "$@"; }
git init -q --bare "$SB/ok.git"
G remote add team/a "$SB/ok.git"
G switch -q -c feat/x
G push -q -u team/a feat/x:deep/feat/x
G commit -q --allow-empty -m more
c2_run "$R" --yes push
ok "remote and branch names with slashes: push" is "$RC/$(git -C "$SB/ok.git" rev-parse deep/feat/x)" "0/$(G rev-parse HEAD)"
c2_run "$R" --yes pull
ok "remote and branch names with slashes: pull" is "$RC" 0
c2_run "$R" --yes sync
ok "remote and branch names with slashes: sync" is "$RC" 0

# A tag with the same name must not be sent or fetched instead.
G tag feat/x main
G commit -q --allow-empty -m "after the tag"
c2_run "$R" --yes push
ok "a tag called like the branch does not get in the way" is "$RC/$(git -C "$SB/ok.git" rev-parse refs/heads/deep/feat/x)" "0/$(G rev-parse HEAD)"

# =====================  local upstream  =======================================
G switch -q -c onlocal main
G branch -q -u main
for cmd in pull sync push; do
    c2_run "$R" --yes "$cmd"
    ok "upstream is a local branch: $cmd stops with 8" is "$RC" 8
done
c2_run "$R" --yes pull
ok "upstream is a local branch: says so" has "$ERR" "local branch 'main'"

finish
