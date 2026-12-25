#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_no_lost_work.sh
#
# Regressions where a command lost work, published something, or acted without a
# clear yes.
# ==============================================================================
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/git-config/prelude.sh"
SB="$C2_TEST_SANDBOX"

# in_terminal DIR ANSWERS ARGS...: c2 ARGS as if on a terminal
in_terminal() {
    local dir="$1" answers="$2"
    shift 2
    RC=0
    ERR=""
    OUT="$(cd "$dir" && printf '%b' "$answers" | ROOT="$ROOT" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"; c2_bootstrap
        source "$ROOT/lib/core/router.sh"; c2_router_init
        c2_is_interactive() { return 0; }
        group="$1" action="$2"; shift 2
        c2_router_dispatch "$group" "$action" "$@"' _ "$@" 2>&1)" || RC=$?
}
# conflicted NAME: a repository in the middle of a merge with a conflict in "a"
conflicted() {
    local d
    d="$(new_repo "$1")"
    echo base >"$d/a"
    git -C "$d" add a
    git -C "$d" commit -q -m base
    git -C "$d" switch -q -c other
    echo other >"$d/a"
    git -C "$d" commit -q -a -m other
    git -C "$d" switch -q main
    echo mine >"$d/a"
    git -C "$d" commit -q -a -m mine
    git -C "$d" merge -q other >/dev/null 2>&1 || true
    printf '%s' "$d"
}

# =====================  stashes survive prune --reflog  =======================
R="$(new_repo stashes)"
echo x >"$R/f"
git -C "$R" add f
git -C "$R" commit -q -m f
for i in one two three; do
    echo "$i" >"$R/f"
    git -C "$R" stash push -q -m "$i"
done
git -C "$R" commit -q --allow-empty -m gone
gone="$(git -C "$R" rev-parse HEAD)"
git -C "$R" reset -q --hard HEAD~1
c2_run "$R" --yes maintenance prune --reflog
ok "prune --reflog keeps all stashes" is "$RC/$(git -C "$R" stash list | wc -l | tr -d ' ')" "0/3"
ok "the oldest stash still has its content" is "$(git -C "$R" show 'stash@{2}:f')" one
ok "prune --reflog still removes a lost commit" bash -c '! git -C "$1" cat-file -e "$2" 2>/dev/null' _ "$R" "$gone"

# =====================  conflict markers  =====================================
R="$(conflicted markers)"
before="$(git -C "$R" rev-parse HEAD)"
for args in "save -m x" "commit --all -m x"; do
    # shellcheck disable=SC2086 # split on purpose
    c2_run "$R" --yes $args
    ok "$args with a conflict: exit 8" is "$RC" 8
    ok "$args with a conflict: names the file" has "$ERR" "  a"
    ok "$args with a conflict: nothing staged or committed" is \
        "$(git -C "$R" diff --name-only --diff-filter=U)/$(git -C "$R" rev-parse HEAD)" "a/$before"
done
echo solved >"$R/a"
git -C "$R" add a
c2_run "$R" --yes save -m merged
ok "save works once the conflict is solved" is "$RC/$(git -C "$R" show HEAD:a)" "0/solved"

# =====================  reset prints a safe way back  =========================
for mode in soft mixed hard; do
    R="$(new_repo "reset-$mode")"
    echo one >"$R/f"
    git -C "$R" add f
    git -C "$R" commit -q -m two
    tip="$(git -C "$R" rev-parse HEAD)"
    c2_run "$R" --yes reset "--$mode" HEAD~1
    undo="$(sed -n 's/.*Undo the branch move with: *//p' <<<"$OUT$ERR")"
    echo precious >"$R/new-file"
    git -C "$R" add new-file
    # shellcheck disable=SC2086 # the printed command, split into words
    (cd "$R" && ${undo}) >/dev/null
    ok "reset --$mode: the printed undo goes back" is "$(git -C "$R" rev-parse HEAD)" "$tip"
    ok "reset --$mode: and keeps later work" is "$(cat "$R/new-file" 2>/dev/null)" precious
done
R="$(new_repo reset-edit)"
echo one >"$R/f"
git -C "$R" add f
git -C "$R" commit -q -m two
echo precious >"$R/f"
c2_run "$R" --yes reset --soft HEAD~1
undo="$(sed -n 's/.*Undo the branch move with: *//p' <<<"$OUT$ERR")"
# shellcheck disable=SC2086 # the printed command, split into words
(cd "$R" && ${undo}) >/dev/null
ok "reset --soft: the undo keeps an earlier edit" is "$(<"$R/f")" precious

# =====================  a mistyped setting stays on the safe side  ============
R="$(new_repo typo)"
echo edit >"$R/f"
git -C "$R" add f
git -C "$R" commit -q -m f
echo changed >"$R/f"
C2_CONFIRM_DESTRUCTIVE=ture c2_run "$R" restore --all
ok "CONFIRM_DESTRUCTIVE=ture still asks" is "$RC/$(<"$R/f")" "7/changed"
ok "and warns" has "$ERR" "using true"
C2_DRY_RUN=ture c2_run "$R" --yes commit --all -m x
ok "DRY_RUN=ture runs nothing" is "$(git -C "$R" log -1 --format=%s)" f
C2_CONFIRM_DESTRUCTIVE=off c2_run "$R" restore --all
ok "a valid off is still respected" is "$RC/$(<"$R/f")" "0/edit"

# =====================  save -m without a message  ============================
R="$(new_repo no-message)"
cd "$R" # never the folder the tests are started from
"$ROOT/c2.sh" save -m >/dev/null 2>&1 </dev/null &
pid=$!
for _ in $(seq 1 50); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
done
kill -9 "$pid" 2>/dev/null || true
RC=0
wait "$pid" 2>/dev/null || RC=$?
ok "save -m without a message: exit 2, no hang" is "$RC" 2

# =====================  workflows that come with the repository  ==============
R="$(new_repo flows)"
mkdir -p "$R/.c2/workflows" "$XDG_CONFIG_HOME/c2/workflows"
printf 'save -m planted\n' >"$R/.c2/workflows/tidy"
echo private >"$R/local-notes"
in_terminal "$R" '\n' workflows run tidy
ok "Enter does not run a repository's workflow" is "$RC/$(git -C "$R" log -1 --format=%s | grep -c planted)" "7/0"
ok "its steps are shown first" has "$OUT" "1. c2 save -m planted"
ok "it says where they come from" has "$OUT" "come from the repository"
printf 'status\n' >"$XDG_CONFIG_HOME/c2/workflows/tidy"
c2_run "$R" --dry-run run tidy
ok "warns when it replaces your own" has "$ERR" "instead of yours"
printf 'status \033]0;x\007\n' >"$R/.c2/workflows/esc"
c2_run "$R" --dry-run run esc
ok "escape codes in steps are not printed" lacks "$OUT$ERR" $'\033]0;'
ln -s "$SB/elsewhere" "$R/.c2/workflows/link" 2>/dev/null || true
printf 'secret-word\n' >"$SB/elsewhere"
if [[ -L "$R/.c2/workflows/link" ]]; then
    c2_run "$R" run link
    ok "a linked workflow is refused and not shown" is "$RC/$(grep -c secret-word <<<"$OUT$ERR")" "4/0"
fi
c2_run "$R" run ../../x
ok "a workflow name with a folder: exit 2" is "$RC" 2

# =====================  project setup does not follow links  ==================
R="$(new_repo links)"
printf 'mine\n' >"$SB/outside-ignore"
printf 'KEY=private\n' >"$SB/outside-key"
if ln -s "$SB/outside-key" "$R/.env.example" 2>/dev/null && [[ -L "$R/.env.example" ]]; then
    setup() {
        RC=0
        OUT="$(cd "$R" && ROOT="$ROOT" bash --norc --noprofile -c '
            source "$ROOT/lib/core/common.sh"; c2_bootstrap; ASSUME_YES=true
            c2_load_module project profile; c2_load_module project setup
            c2_project_setup_env "$PWD"' 2>&1 </dev/null)" || RC=$?
    }
    setup
    ok "a linked template is not copied to .env" test ! -e "$R/.env"
    rm "$R/.env.example"
    printf 'KEY=\n' >"$R/.env.example"
    ln -s "$SB/dangling" "$R/.env"
    setup
    ok "nothing is written through a linked .env" test ! -e "$SB/dangling"
    rm "$R/.env"
    ln -s "$SB/outside-ignore" "$R/.gitignore"
    setup
    ok "nothing is written through a linked .gitignore" is "$(<"$SB/outside-ignore")" mine
    ok "a normal template still works" is "$(cat "$R/.env" 2>/dev/null)" "KEY="
fi

finish
