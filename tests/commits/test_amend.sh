#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/commits/test_amend.sh
#
# c2 amend in temporary repositories, with a local bare remote for the
# "already pushed" cases (no network).
# ==============================================================================
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../git-config/prelude.sh"

g() { git -C "$REPO" "$@"; }
head_id() { g rev-parse HEAD; }
fresh() { # two commits; the last has a body; new.txt is staged when $2=staged
    REPO="$(new_repo "$1")"
    printf 'a\n' >"$REPO/a.txt"; g add a.txt; g commit -q -m "first"
    printf 'b\n' >"$REPO/b.txt"; g add b.txt; g commit -q -m "second" -m "body text"
    if [[ "${2:-}" == staged ]]; then printf 'n\n' >"$REPO/new.txt"; g add new.txt; fi
    OLD="$(head_id)"
    COUNT="$(g rev-list --count HEAD)"
}
# amend with the terminal checks stubbed; $1 = what the user types
interactive() {
    RC=0; ERR=""
    OUT="$(printf '%b' "$1" | ROOT="$ROOT" REPO="$REPO" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"
        c2_bootstrap
        c2_load_module commits amend
        c2_is_interactive() { return 0; }
        cd "$REPO"
        c2_commits_amend' 2>&1)" || RC=$?
}

# --- message only ---
fresh message
c2_run "$REPO" --yes amend -m "better"
ok "-m: exit 0" is "$RC" 0
ok "-m: message replaced, body included" is "$(g log -1 --format=%B)" "better"
ok "-m: no extra commit" is "$(g rev-list --count HEAD)" "$COUNT"
ok "-m: content unchanged" is "$(g rev-parse 'HEAD^{tree}')" "$(g rev-parse "$OLD^{tree}")"
ok "-m: warns that a longer message is replaced" has "$OUT$ERR" "more than one paragraph"
undo="$(grep -o 'git reset --soft [0-9a-f]*' <<<"$OUT$ERR")"
(cd "$REPO" && $undo)
ok "the printed undo command restores the old commit" is "$(head_id)" "$OLD"

# --- staged changes ---
fresh staged staged
printf 'not staged\n' >>"$REPO/a.txt"
c2_run "$REPO" --yes commits amend --no-edit
ok "--no-edit: exit 0" is "$RC" 0
ok "--no-edit: whole message kept" is "$(g log -1 --format=%B)" "$(g log -1 --format=%B "$OLD")"
ok "--no-edit: staged file added to the commit" is "$(g show --format= --name-only HEAD | tr '\n' ' ')" "b.txt new.txt "
ok "--no-edit: unstaged edit left alone" is "$(g diff --name-only)" "a.txt"
ok "--no-edit: no extra commit" is "$(g rev-list --count HEAD)" "$COUNT"

# --- nothing happens without permission or a clear request ---
fresh refuse staged
c2_run "$REPO" amend -m "x"
ok "no --yes and no terminal: cancelled (exit 7)" is "$RC" 7
c2_run "$REPO" --yes amend
ok "no option and no terminal: exit 2" is "$RC" 2
c2_run "$REPO" --yes amend -m "x" --no-edit
ok "-m with --no-edit: exit 2" is "$RC" 2
c2_run "$REPO" --yes amend -m "  "
ok "blank message: exit 2" is "$RC" 2
c2_run "$REPO" --yes amend -m
ok "-m without a value: exit 2" is "$RC" 2
c2_run "$REPO" --yes amend --bogus
ok "unknown option: exit 2" is "$RC" 2
c2_run "$REPO" --yes amend words
ok "stray argument: exit 2" is "$RC" 2
C2_CONVENTIONAL_COMMITS=true c2_run "$REPO" --yes amend -m "not conventional"
ok "CONVENTIONAL_COMMITS applies: exit 2" is "$RC" 2
c2_run "$REPO" --dry-run amend --no-edit
ok "dry-run: exit 0" is "$RC" 0
ok "dry-run: shows the command" has "$OUT$ERR" "git commit --amend --no-edit"
ok "none of these changed the commit" is "$(head_id)" "$OLD"
ok "none of these changed what is staged" is "$(g diff --cached --name-only)" "new.txt"

printf '#!/bin/sh\nexit 1\n' >"$REPO/.git/hooks/pre-commit"
chmod +x "$REPO/.git/hooks/pre-commit"
c2_run "$REPO" --yes amend --no-edit
ok "failing hook: exit 5" is "$RC" 5
ok "failing hook: commit unchanged" is "$(head_id)" "$OLD"
ok "failing hook: no success message" lacks "$OUT$ERR" "Amended"

# --- repository states ---
fresh states
c2_run "$REPO" --yes amend --no-edit
ok "nothing staged with --no-edit: exit 8" is "$RC" 8
g rev-parse HEAD >"$REPO/.git/MERGE_HEAD"
c2_run "$REPO" --yes amend -m "x"
ok "during a merge: exit 8" is "$RC" 8
rm "$REPO/.git/MERGE_HEAD"
g checkout -q --detach
c2_run "$REPO" --yes amend -m "x"
ok "detached HEAD: exit 8" is "$RC" 8
ok "refused states changed nothing" is "$(head_id)" "$OLD"
git init -q "$C2_TEST_SANDBOX/unborn"
c2_run "$C2_TEST_SANDBOX/unborn" --yes amend -m "x"
ok "no commits yet: exit 8" is "$RC" 8

# --- prompts ---
fresh prompt staged
interactive '\ny\n'
ok "Enter at the message prompt: exit 0" is "$RC" 0
ok "Enter keeps the whole message" is "$(g log -1 --format=%B)" "$(g log -1 --format=%B "$OLD")"
ok "Enter: staged file added" has "$(g show --format= --name-only HEAD)" "new.txt"
OLD="$(head_id)"
interactive 'typed message\nn\n'
ok "answering no: exit 7" is "$RC" 7
ok "answering no: unchanged" is "$(head_id)" "$OLD"
interactive ''
ok "end of input at the prompt: exit 7" is "$RC" 7
interactive 'typed message\ny\n'
ok "typed message is used" is "$(g log -1 --format=%s)" "typed message"

# --- already pushed ---
fresh pushed
git init -q --bare "$C2_TEST_SANDBOX/r.git"
g remote add origin "$C2_TEST_SANDBOX/r.git"
g push -q -u origin HEAD
interactive 'changed\ny\n'
ok "pushed: 'y' is not enough (exit 7)" is "$RC" 7
ok "pushed: unchanged" is "$(head_id)" "$OLD"
interactive 'changed\nyes\n'
ok "pushed: typing yes amends" is "$(g log -1 --format=%s)" "changed"
ok "pushed: says how to update the remote" has "$OUT" "c2 push --force"
c2_run "$REPO" --yes push --force
ok "pushed: the suggested push works" is "$RC/$(git -C "$C2_TEST_SANDBOX/r.git" rev-parse "$(g symbolic-ref HEAD)")" "0/$(head_id)"

finish
