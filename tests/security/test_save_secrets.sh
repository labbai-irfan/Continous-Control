#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/security/test_save_secrets.sh
#
# c2 save looks for passwords and keys in what it is about to commit.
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
c2_test_make_repo "$REPO"

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        printf '      %s\n' "${OUT:0:900}" >&2
        _fail=$((_fail + 1))
    fi
}
is() { [[ "$1" == "$2" ]] || { printf '  got:  %q\n  want: %q\n' "$1" "$2" >&2; return 1; }; }
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
G() { git -C "$REPO" "$@"; }
run() { RC=0; OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?; }
# tty KEYS ARGS... - runs C2 on a terminal and types KEYS (printf format).
tty() {
    local keys="$1"; shift
    RC=0
    # shellcheck disable=SC2059 # the keys are a format on purpose
    OUT="$(cd "$REPO" && printf "$keys" | TERM=xterm timeout 30 script -qec "$ROOT/c2.sh --no-color $*" /dev/null 2>&1)" || RC=$?
}
HAVE_TTY=false
if script -qec true /dev/null >/dev/null 2>&1 </dev/null; then HAVE_TTY=true; else
    echo "SKIP: terminal tests (no util-linux script)"
fi

# Built from parts, so that scanners do not report this file.
AWS="AKIA""ABCDEFGHIJKLMNOP"
PASS="pass""word = \"hunter2hunter2\""
head_is() { [[ "$(G rev-parse HEAD)" == "$BASE" ]] && echo same || echo new; }
fresh() { G reset -q --hard "$BASE"; G clean -qfdx; }
BASE="$(G rev-parse HEAD)"

printf 'one\n%s\n' "$AWS" >"$REPO/config.txt"
run save -m x
ok "key: exit 4" is "$RC" 4
ok "key: nothing committed" is "$(head_is)" same
ok "key: file and line" has "$OUT" "config.txt:2"
ok "key: text never shown" lacks "$OUT" "$AWS"
ok "key: names the way on" has "$OUT" "c2 save --allow-secrets"
ok "key: the change is still there" is "$(sed -n 2p "$REPO/config.txt")" "$AWS"
run --yes save -m x
ok "--yes does not answer this" is "$RC $(head_is)" "4 same"
run save --allow-secrets -m x
ok "--allow-secrets saves" is "$RC $(head_is)" "0 new"
echo more >>"$REPO/config.txt"
run save -m y
ok "an old secret in the same file does not stop a save" is "$RC" 0

fresh
echo "$PASS" >"$REPO/a.py"
run save -m x
ok "quoted password" has "$RC $OUT" "a.py:1"
fresh
echo 'DB_PASSWORD=hunter2hunter2' >"$REPO/app.ini"
echo 'DB_PASSWORD=hunter2hunter2' >"$REPO/code.txt"
run save -m x
ok "unquoted value in a settings file" has "$OUT" "app.ini:1"
ok "but not in other files" lacks "$OUT" "code.txt"
fresh
echo x >"$REPO/.env"
run save -m x
ok "new .env file" has "$RC $OUT" "  .env"
fresh
ODD="k:é.dat"
if [[ "$C2_TEST_WINDOWS" == true ]]; then ODD="k;é.dat"; fi # no : in a name
echo '*.dat binary' >"$REPO/.gitattributes"
mkdir -p "$REPO/sub dir"
echo "$AWS" >"$REPO/sub dir/$ODD"
RC=0; OUT="$(cd "$REPO/sub dir" && "$ROOT/c2.sh" save -m x 2>&1 </dev/null)" || RC=$?
ok "odd name, marked as binary, from a subfolder" has "$RC $OUT" "sub dir/$ODD:1"
fresh
printf '\033]0;x\007 %s\n' "$AWS" >"$REPO/"$'e\033v.txt'
run save -m x
ok "control characters are not printed" lacks "$RC$OUT" $'\033'
fresh
echo "$AWS" >"$REPO/k"; G add k; G commit -q -m k
G rm -q k
run save -m x
ok "deleting a secret is no problem" is "$RC" 0
fresh
printf 'the password is a word; token = value\nskip the task-list\n' >"$REPO/notes.md"
run save -m x
ok "ordinary text is saved" is "$RC" 0
echo "$AWS" >"$REPO/k"
run --dry-run save -m x
ok "dry run does not stop" is "$RC" 0

# =====================  c2 commit has the same check  =========================
fresh
echo "$AWS" >"$REPO/k"; G add k
run --yes commit -m x
ok "commit: exit 4, nothing committed" is "$RC $(head_is)" "4 same"
ok "commit: names its own way on" has "$OUT" "c2 commit --allow-secrets"
ok "commit: text never shown" lacks "$OUT" "$AWS"
run commit --allow-secrets -m x
ok "commit --allow-secrets" is "$RC $(head_is)" "0 new"
fresh
echo "$AWS" >"$REPO/k"
run commit --all -m x
ok "commit --all" is "$RC $(head_is)" "4 same"
run save --allow-secrets -m x
ok "save --allow-secrets is not asked again by commit" is "$RC $(head_is)" "0 new"

# In a merge, what the other branch brings is not new; what is typed now is.
fresh
G switch -q -c other
echo "$AWS" >"$REPO/theirs"; echo b >"$REPO/f"; G add -A; G commit -q -m other
G switch -q main
echo a >"$REPO/f"; G add -A; G commit -q -m ours
G merge -q other >/dev/null 2>&1 || true
echo solved >"$REPO/f"; G add -A
run commit -m merged
ok "merge: a secret of the other branch does not stop it" is "$RC $(G log -1 --format=%P | wc -w | tr -d ' ')" "0 2"
G reset -q --hard HEAD^1
G merge -q other >/dev/null 2>&1 || true
echo "$AWS" >"$REPO/f"; G add -A
run commit -m merged
ok "merge: a secret typed now does" has "$RC $OUT" "f:1"
ok "merge: and only that one is listed" lacks "$OUT" "theirs:1"
G merge --abort; G branch -q -D other

if [[ "$HAVE_TTY" == true ]]; then
    fresh
    echo "$AWS" >"$REPO/k"; G add k
    tty '1\nn\n' save -m x
    ok "terminal: asks" has "$OUT" "Save anyway?"
    ok "terminal: no means no" is "$RC $(head_is)" "7 same"
    tty '1\n\n' save -m x
    ok "terminal: Enter means no" is "$RC $(head_is)" "7 same"
    tty '1\ny\n' save -m x
    ok "terminal: yes saves" is "$RC $(head_is)" "0 new"
fi

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
