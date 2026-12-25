#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/rebase/test_interactive.sh
#
# c2 rebase interactive, and continue at its edit steps. GIT_SEQUENCE_EDITOR plays
# the person editing the list; GIT_EDITOR the person writing messages.
# ==============================================================================
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/git-config/prelude.sh"

REPO="$(new_repo repo)"
G() { git -C "$REPO" "$@"; }
r() { c2_run "$REPO" "$@"; }
subjects() { G log --reverse --format=%s "${1:-main..HEAD}" | paste -sd, -; }
state() { [[ -d "$REPO/.git/rebase-merge" ]] && echo rebasing || echo idle; }
# branch NAME: a new branch from main with commits a, b and c
branch() {
    G switch -q -c "$1" main
    for f in a b c; do
        echo "$f" >"$REPO/$f"
        G add "$f"
        G commit -q -m "$f"
    done
}
printf '#!/bin/sh\necho "new message" >"$1"\n' >"$C2_TEST_SANDBOX/write-message"
chmod +x "$C2_TEST_SANDBOX/write-message"
export GIT_EDITOR="$C2_TEST_SANDBOX/write-message"
unset GIT_SEQUENCE_EDITOR

r rebase interactive --help
ok "help" has "$RC$OUT" "0Usage:"

# =====================  refusals  =============================================
branch refuse
before="$(G rev-parse HEAD)"
for args in "" "-n" "-n 0" "-n x" "main -n 2" "main other" "--bogus" "-n 2"; do
    # shellcheck disable=SC2086 # split on purpose
    r --yes rebase interactive $args
    ok "exit 2: rebase interactive $args" is "$RC" 2
done
export GIT_SEQUENCE_EDITOR="sed -i.bak 1d"
r rebase interactive nope
ok "unknown base: exit 4" is "$RC" 4
r rebase interactive -n 99
ok "too many commits: exit 4" is "$RC" 4
r rebase interactive HEAD
ok "nothing to edit: exit 0" is "$RC" 0
r rebase interactive main
ok "without --yes or a terminal: exit 7" is "$RC" 7
r --dry-run rebase interactive main
ok "dry-run: exit 0" is "$RC" 0
echo dirty >"$REPO/a"
r --yes rebase interactive main
ok "local changes: exit 8" is "$RC" 8
G checkout -q -- a
GIT_SEQUENCE_EDITOR=false r --yes rebase interactive main
ok "failing editor: exit 5" is "$RC" 5
GIT_SEQUENCE_EDITOR="sed -i.bak d" r --yes rebase interactive main
ok "emptied list: exit 5" is "$RC" 5
GIT_SEQUENCE_EDITOR=true r --yes rebase interactive main
ok "unchanged list: says so" has "$OUT$ERR" "Nothing changed"
ok "none of these changed the branch" is "$(G rev-parse HEAD)/$(state)" "$before/idle"

# =====================  rewriting  ============================================
r --yes rebase interactive -n 2
ok "-n 2, first line dropped: b is gone" is "$RC/$(subjects)" "0/a,c"
ok "prints the undo" has "$OUT$ERR" "git reset --keep ${before:0:12}"
G reset -q --keep "$before"
ok "the undo works" is "$(subjects)" "a,b,c"
GIT_SEQUENCE_EDITOR="sed -i.bak 2s/pick/squash/" r --yes rebase interactive main
ok "squash" is "$RC/$(subjects)" "0/new message,c"
total="$(G rev-list --count HEAD)"
GIT_SEQUENCE_EDITOR="sed -i.bak 1d" r --yes rebase interactive -n "$total"
ok "-n with every commit reaches the first one" is "$RC/$(G rev-list --count HEAD)" "0/$((total - 1))"

# =====================  edit steps  ===========================================
branch edits
GIT_SEQUENCE_EDITOR="sed -i.bak 1,2s/pick/edit/" r --yes rebase interactive main
ok "edit step: exit 0, paused" is "$RC/$(state)" "0/rebasing"
ok "edit step: says what to do" has "$OUT$ERR" "c2 rebase continue"
echo changed >"$REPO/a"
r rebase continue
ok "continue with unstaged changes: exit 8" is "$RC" 8
ok "continue with unstaged changes: says so" has "$ERR" "not staged"
G add a
r rebase continue
ok "continue to the next edit step is not an error" is "$RC/$(state)" "0/rebasing"
r rebase continue
ok "continue to the end" is "$RC/$(state)/$(subjects)" "0/idle/a,b,c"
ok "the staged change went into its commit" is "$(G show HEAD~2:a)" "changed"

# =====================  conflicts, and the editor on continue  ================
# typed ANSWERS FUNCTION ARGS...: as if on a terminal
typed() {
    local answers="$1" module="$2"
    shift 2
    RC=0
    ERR=""
    OUT="$(printf '%b' "$answers" | ROOT="$ROOT" REPO="$REPO" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"; c2_bootstrap
        c2_load_module rebase "$1"; module="$1"; shift
        c2_is_interactive() { return 0; }
        cd "$REPO"; "c2_rebase_$module" "$@"' _ "$module" "$@" 2>&1)" || RC=$?
}
conflict() { # NAME: two commits on the same line; swapping them conflicts
    G switch -q -c "$1" main
    for v in one two; do
        echo "$v" >"$REPO/same"
        G add same
        G commit -q -m "$v"
    done
    GIT_SEQUENCE_EDITOR="sed -i.bak -e 1d -e 2s/pick/reword/" r --yes rebase interactive main
}
conflict conf1
ok "conflict: exit 8, in progress" is "$RC/$(state)" "8/rebasing"
ok "conflict: says what to do" has "$ERR" "c2 merge conflicts"
echo two >"$REPO/same"
G add same
typed '' continue
ok "continue on a terminal opens the editor for reword" is "$RC/$(subjects)" "0/new message"
conflict conf2
echo two >"$REPO/same"
G add same
typed '' continue --no-edit
ok "continue --no-edit keeps the message" is "$RC/$(subjects)" "0/two"

# =====================  confirmation  =========================================
branch asks
typed 'n\n' interactive main
ok "answer n: exit 7, unchanged" is "$RC/$(subjects)" "7/a,b,c"
typed '\n' interactive main
ok "Enter continues when nothing is pushed" is "$RC/$(subjects)" "0/b,c"
G switch -q -C pushed main
echo p >"$REPO/p"
G add p
G commit -q -m p
git init -q --bare "$C2_TEST_SANDBOX/remote.git"
G remote add origin "$C2_TEST_SANDBOX/remote.git"
G push -q -u origin pushed
for f in x y; do
    echo "$f" >"$REPO/$f"
    G add "$f"
    G commit -q -m "$f"
done
typed 'y\n' interactive main
ok "pushed commits: y is not enough" is "$RC/$(subjects)" "7/p,x,y"
typed 'y\n' interactive
ok "no base: only the commits that are not pushed" is "$RC/$(subjects)" "0/p,y"
typed 'yes\n' interactive main
ok "pushed commits: typed yes" is "$RC/$(subjects)" "0/y"
ok "pushed commits: mentions the force push" has "$OUT" "c2 push --force"

# =====================  merges  ===============================================
branch withmerge
G switch -q -c side main
echo s >"$REPO/s"
G add s
G commit -q -m s
G switch -q withmerge
G merge -q --no-ff -m merged side
GIT_SEQUENCE_EDITOR=true r --yes rebase interactive main
ok "warns that merge commits disappear" has "$OUT$ERR" "merge commits"

# =====================  a dirty submodule  ====================================
c2_test_make_repo "$C2_TEST_SANDBOX/sub-src"
G switch -q -C withsub main
G -c protocol.file.allow=always submodule add -q "$C2_TEST_SANDBOX/sub-src" sub
G commit -q -m sub
G switch -q -c subtopic
echo topic >"$REPO/conf"; G add conf; G commit -q -m topic
G switch -q withsub
echo other >"$REPO/conf"; G add conf; G commit -q -m other
G switch -q subtopic
G rebase withsub >/dev/null 2>&1 || true
echo resolved >"$REPO/conf"; G add conf
echo dirty >>"$REPO/sub/README.md"
r --yes rebase continue --no-edit
ok "a dirty submodule does not block continue" is "$RC/$(state)" "0/idle"

finish
