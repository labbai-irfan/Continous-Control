#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_everyday.sh
#
# What a new user meets first: the home menu, mistyped commands, the result of
# c2 save, publishing a new branch, and tab completion. The menu and prompt tests
# need a terminal (util-linux script) and are skipped without one.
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
REPO="$SB/repo"
git init -q -b main "$REPO"
echo one >"$REPO/a"
git -C "$REPO" add a
git -C "$REPO" commit -q -m first

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        printf '      %s\n' "${OUT:0:600}" >&2
        _fail=$((_fail + 1))
    fi
}
is() { [[ "$1" == "$2" ]] || { echo "  got:  $1" >&2; echo "  want: $2" >&2; return 1; }; }
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
G() { git -C "$REPO" "$@"; }
run() { RC=0; OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?; }
complete_words() { (cd "$REPO" && "$ROOT/c2.sh" __complete "$@" 2>&1 </dev/null) | tr '\n' ' '; }

# =====================  mistyped commands  ====================================
while read -r typed meant; do
    run "$typed"
    ok "$typed: exit 2" is "$RC" 2
    ok "$typed: suggests $meant" has "$OUT"$'\n' "Did you mean:  c2 $meant"$'\n'
done <<'LIST'
statsu status
comit commit
psuh push
stat status
brnch branch
checkout switch
publish push
LIST
run xyzzy
ok "a word like nothing else: no suggestion" is "$RC $([[ "$OUT" == *"Did you mean"* ]] && echo guess)" "2 "
run $'st\033]0;x\007'
ok "control characters in a word are not printed" lacks "$OUT" $'\033]'

while read -r group typed meant; do
    run "$group" "$typed"
    ok "$group $typed: exit 2" is "$RC" 2
    ok "$group $typed: suggests $meant" has "$OUT"$'\n' "Did you mean:  c2 $group $meant"$'\n'
    ok "$group $typed: lists what it can be" has "$OUT" "It can be: "
done <<'LIST'
branch lst list
stash aply apply
remote ad add
worktree crate create
lfs statsu status
LIST
run branch help
ok "c2 branch help shows the group" is "$RC $([[ "$OUT" == *cleanup* ]] && echo yes)" "0 yes"
run tag "v1.*"
ok "a tag pattern is still an argument" is "$RC" 0

# =====================  help  =================================================
run --help
ok "help starts with the everyday commands" has "$OUT" "Everyday commands:"
ok "help describes groups" has "$OUT" "Set unfinished work aside for later"
nodesc="$(bash --norc --noprofile -c '
    source "$1/lib/core/common.sh"; c2_bootstrap
    source "$1/lib/core/router.sh"; c2_router_init
    for g in "${!C2_GROUP_TITLE[@]}"; do
        [[ -n "${C2_GROUP_DESC[$g]:-}" && " ${C2_GROUP_ORDER[*]} " == *" $g "* ]] || echo "$g"
    done' _ "$ROOT")"
ok "every group has a description and a place in the order" is "$nodesc" ""

# =====================  save  =================================================
echo two >"$REPO/a"; echo n >"$REPO/new file"
run save --message "my work"
ok "save: exit 0" is "$RC" 0
ok "save: names the commit" has "$OUT" "Saved $(G rev-parse --short HEAD): my work"
ok "save: lists the files" has "$OUT" "new       new file"
ok "save: says how to take it back" has "$OUT" "c2 undo"
ok "save: no leftover step messages" lacks "$OUT" "Next step"
ok "save: adds no C2 files" test ! -e "$REPO/.c2"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do echo x >"$REPO/many$i"; done
run save -m many
ok "save: a long list is shortened" has "$OUT" "... and 2 more"
run save -m again
ok "save: nothing to save" is "$RC $([[ "$OUT" == *"Nothing to save"* ]] && echo yes)" "0 yes"

# =====================  publishing  ===========================================
for cmd in push sync; do
    run --yes "$cmd"
    ok "$cmd without a remote: exit 8" is "$RC" 8
    ok "$cmd without a remote: says how to add one" has "$OUT" "c2 remote add origin <url>"
done
git init -q --bare "$SB/r.git"
G remote add origin "$SB/r.git"
for cmd in push sync; do
    run --yes "$cmd"
    ok "$cmd of a new branch in a script: exit 8, nothing sent" is "$RC $(git -C "$SB/r.git" for-each-ref)" "8 "
    ok "$cmd of a new branch in a script: says how" has "$OUT" "c2 push -u origin main"
done

# =====================  completion  ===========================================
G branch topic
G branch 'x$(touch${IFS}pwned)'
G tag v1
words=" $(complete_words s)"
ok "commands" has "$words" " status "
ok "group names and short forms" has "$words" " branch branches "
ok "actions of a group" has " $(complete_words branch "")" " cleanup "
ok "options come from the help" is "$(complete_words save -)" "--allow-secrets --help --message -h -m "
ok "global options before the command" has "$(complete_words --d)" "--dry-run"
ok "a command after global options" is "$(complete_words --yes switch "")" "main topic "
ok "names that the shell would run are left out" lacks "$(complete_words switch "")" "touch"
ok "tags" is "$(complete_words tag delete "")" "v1 "
ok "remotes, then branches" is "$(complete_words push "")/$(complete_words push origin "")" "origin /main topic "
ok "help takes groups" has "$(complete_words help "")" "staging"
ok "an unknown command completes nothing" is "$(complete_words nosuch "")" ""
missing="$(cd "$REPO" && for c in $("$ROOT/c2.sh" __complete ""); do
    [[ "$c" == help || "$c" == menu || "$c" == version || "$c" == completion ]] && continue
    "$ROOT/c2.sh" "$c" --help >/dev/null 2>&1 </dev/null || echo "$c"
done)"
ok "every completed command exists" is "$missing" ""

mkdir -p "$SB/bin"
if [[ "$C2_TEST_WINDOWS" == true ]]; then
    printf '#!/usr/bin/env bash\nexec "%s" "$@"\n' "$ROOT/bin/c2" >"$SB/bin/c2"
    chmod +x "$SB/bin/c2"
else
    ln -s "$ROOT/bin/c2" "$SB/bin/c2"
fi
reply="$(cd "$REPO" && PATH="$SB/bin:$PATH" bash --norc --noprofile -c '
    source <(c2 completion bash)
    COMP_WORDS=(c2 switch to); COMP_CWORD=2; _c2_complete; echo "${COMPREPLY[*]}"
    COMP_WORDS=(c2 stat); COMP_CWORD=1; _c2_complete; echo "${COMPREPLY[*]}"')"
ok "the Bash script completes" is "$reply" $'topic\nstatus'
run completion zsh
ok "the Zsh script loads the Bash layer" has "$OUT" "bashcompinit"
run completion fish
ok "another shell: exit 2" is "$RC" 2

# =====================  on a terminal  ========================================
if [[ "$(script --version 2>/dev/null)" == *util-linux* ]]; then
    # tty DIR KEYS ARGS...: run c2 on a terminal and type KEYS
    tty() {
        local dir="$1" keys="$2"
        shift 2
        RC=0
        OUT="$(cd "$dir" && printf "$keys" | TERM=xterm timeout 30 script -qec "$ROOT/c2.sh --no-color $*" /dev/null 2>&1 | tr -d '\r')" || RC=$?
    }
    echo changed >"$REPO/a"
    tty "$REPO" '0\n'
    ok "home menu: status line" has "$OUT" "On main  ·  1 change to save"
    ok "home menu: save comes first" has "$OUT" "1. Save my work"
    mkdir "$SB/plain"
    tty "$SB/plain" '0\n'
    ok "home menu outside a repository" has "$OUT" "1. Clone a repository"
    tty "$REPO" '8\n4\n0\n0\n0\n'
    ok "all commands: groups with a description" has "$OUT" "Stash        Set unfinished work aside for later"
    ok "all commands: actions with a description" has "$OUT" "switch           Switch to another branch"

    tty "$REPO" '1\nfrom the menu\n' save
    ok "guided save" is "$(G log -1 --format=%s)" "from the menu"
    ok "guided save: one result" has "$OUT" "Saved $(G rev-parse --short HEAD): from the menu"
    ok "guided save: no leftover step messages" lacks "$OUT" "Next step"

    tty "$REPO" 'n\n' push
    ok "publish declined: nothing sent" is "$(git -C "$SB/r.git" for-each-ref)" ""
    tty "$REPO" 'y\n' push
    ok "publish accepted: sent and connected" is "$(G rev-parse '@{upstream}')" "$(G rev-parse HEAD)"
    G switch -q topic
    tty "$REPO" 'y\n' sync
    ok "sync offers to publish too" is "$(G rev-parse --symbolic-full-name '@{upstream}')" "refs/remotes/origin/topic"
    G switch -q -c third
    tty "$REPO" 'y\n' sync --no-push
    ok "sync --no-push publishes nothing" is "$(git -C "$SB/r.git" for-each-ref refs/heads/third)" ""

    tty "$REPO" 'made-here\n' branch create
    ok "branch create asks for a name" is "$(G branch --show-current)" "made-here"
    tty "$REPO" 'n\n' undo
    ok "undo asks: no changes nothing" is "$(G branch --show-current)" "made-here"
    tty "$REPO" '\n' undo
    ok "undo asks: Enter means yes" is "$(G branch --show-current)" "third"
else
    echo "SKIP: terminal tests (no util-linux script)"
fi

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
