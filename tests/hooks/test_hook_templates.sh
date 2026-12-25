#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/hooks/test_hook_templates.sh
#
# What the hooks in templates/hooks actually check: installed with c2, then
# triggered by real git commit / git push against a local bare remote.
# Set C2_TEST_HOOK_SHELL (e.g. dash) to run the hooks with another shell.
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
cd "$REPO"
git config core.autocrlf false
git config core.safecrlf false

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        echo "      output: ${OUT:0:500}" >&2
        _fail=$((_fail + 1))
    fi
}
is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
run() { RC=0; OUT="$("$@" 2>&1 </dev/null)" || RC=$?; }
# commit everything in the folder, then drop whatever a hook refused
try_commit() {
    git add -A -f
    run git commit -m "${1:-change}"
    git reset -q --hard
}

run "$ROOT/c2.sh" hooks install --all
ok "install --all exits 0" is "$RC" 0
if [[ -n "${C2_TEST_HOOK_SHELL:-}" ]]; then
    for h in pre-commit commit-msg pre-push; do
        sed -i.bak "1s|.*|#!$(command -v "$C2_TEST_HOOK_SHELL")|" ".git/hooks/$h"
    done
fi

# =====================  pre-commit: allowed  ==================================
mkdir -p "a dir"
printf 'hello\n' >"a dir/normal file.txt"
printf 'KEY=changeme\n' >.env.example
printf 'ssh-rsa AAAA\n' >id_rsa.pub
printf 'Title\n=======\n' >doc.md
try_commit
ok "ordinary files, examples and public keys are accepted" is "$RC" 0
ok "a clean commit prints no hook message" lacks "$OUT" "pre-commit:"
git rm -q doc.md
run git commit -m "delete"
ok "a deletion is accepted" is "$RC" 0

# =====================  pre-commit: file names  ===============================
for f in .env .env.local sub/id_rsa server.pem my-credentials.json "a dir/.npmrc" "ünï.key"; do
    mkdir -p "$(dirname "$f")"
    printf 'x\n' >"$f"
    try_commit
    ok "blocked by name: $f" is "$RC" 1
    ok "names the file: $f" has "$OUT" "$f"
done

# =====================  pre-commit: added lines  ==============================
AWS="AKIA""ABCDEFGHIJKLMNOP"
printf 'attr.txt -diff\n' >.gitattributes
printf '%s\n' "$AWS" >attr.txt
try_commit
ok ".gitattributes cannot hide a secret" is "$RC" 1
GH="ghp_""abcdefghijklmnopqrstuvwxyz0123456789"
printf 'one\ntwo\nkey = %s\n' "$AWS" >"a dir/conf.txt"
try_commit
ok "AWS key blocked" is "$RC" 1
ok "AWS key: file and line shown" has "$OUT" "a dir/conf.txt:3"
ok "AWS key: never printed" lacks "$OUT" "$AWS"
printf '%s\n' "$GH" >t.txt
try_commit
ok "GitHub token blocked" is "$RC" 1
ok "GitHub token: never printed" lacks "$OUT" "$GH"
printf -- '-----BEGIN RSA %s KEY-----\n' PRIVATE >t.txt
try_commit
ok "private key blocked" is "$RC" 1
printf '++ counter %s\n' "$AWS" >t.txt
try_commit
ok "a line starting with ++ is content, not a diff header" has "$OUT" "t.txt:1"

printf 'a\n<<<<<<< HEAD\nb\n=======\nc\n>>>>>>> other\n' >t.txt
try_commit
ok "conflict markers blocked" is "$RC" 1
ok "conflict markers: both lines shown" has "$OUT" "t.txt:2"$'\n'"  t.txt:6"

# content that is already committed does not block an unrelated edit
printf 'old %s\nx\n' "$AWS" >old.txt
git add old.txt
git commit -q --no-verify -m "bypass"
ok "--no-verify skips the hook" is "$(git log -1 --format=%s)" "bypass"
printf 'old %s\nchanged\n' "$AWS" >old.txt
try_commit
ok "an old secret does not block editing another line" is "$RC" 0
git rm -q old.txt
run git commit -m "remove it"
ok "removing a secret is accepted" is "$RC" 0

# the user's diff settings must not blind the scan
git config diff.noprefix true
git config color.diff always
printf '%s\n' "$AWS" >t.txt
try_commit
ok "blocked with diff.noprefix and forced color" has "$OUT" "t.txt:1"
git config --unset diff.noprefix
git config --unset color.diff

# =====================  pre-commit: size and command  =========================
dd if=/dev/zero of="big file.bin" bs=1M count=2 2>/dev/null
git config c2.maxFileSizeMB 1
try_commit
ok "file over c2.maxFileSizeMB blocked" is "$RC" 1
ok "large file: name and size shown" has "$OUT" "big file.bin (2.0 MB)"
git config --unset c2.maxFileSizeMB
dd if=/dev/zero of="big file.bin" bs=1M count=2 2>/dev/null
try_commit
ok "2 MB is fine with the default limit" is "$RC" 0

git config c2.preCommitCommand 'echo checking; exit 3'
printf 'x\n' >cmd.txt
try_commit
ok "failing c2.preCommitCommand blocks" is "$RC" 1
ok "failing c2.preCommitCommand ran" has "$OUT" "checking"
git config c2.preCommitCommand 'true'
printf 'x\n' >cmd.txt
try_commit
ok "passing c2.preCommitCommand allows" is "$RC" 0
git config --unset c2.preCommitCommand

# first commit of a new repository
git init -q "$SB/new"
cp .git/hooks/pre-commit "$SB/new/.git/hooks/"
printf 'x\n' >"$SB/new/.env"
git -C "$SB/new" add -f .env
run git -C "$SB/new" commit -m first
ok "works on the first commit of a repository" is "$RC" 1

# =====================  commit-msg  ===========================================
msg() { RC=0; printf '%b' "$1" >"$SB/msg"; OUT="$(.git/hooks/commit-msg "$SB/msg" 2>&1)" || RC=$?; }
msg '\n  \n# comment\n#\n'
ok "empty message rejected" is "$RC" 1
msg '# ------------------------ >8 ------------------------\n+diff\n'
ok "message with only a verbose diff rejected" is "$RC" 1
msg '#123 fix login\n'
ok "an issue number at the start is text" is "$RC" 0
msg 'anything goes\n'
ok "any text accepted by default" is "$RC" 0

git config c2.conventionalCommits true
for m in 'feat: add x' 'fix(auth): y' 'feat(api)!: z' 'Merge branch x' 'Revert "x"' 'fixup! feat: x'; do
    msg "\n# note\n$m\n"
    ok "conventional: accepted: $m" is "$RC" 0
done
for m in 'add x' 'feat add x' 'feature: x' 'feat:' 'feat(): x'; do
    msg "$m\n"
    ok "conventional: rejected: $m" is "$RC" 1
done
printf 'x\n' >conv.txt
try_commit "not conventional"
ok "conventional: a real commit is blocked" has "$OUT" "Conventional Commits"
git config --unset c2.conventionalCommits

# =====================  pre-push  =============================================
git init -q --bare "$SB/r.git"
git remote add origin "$SB/r.git"
run git push origin main
ok "push to main is allowed" is "$RC" 0
ok "push to main warns" has "$OUT" "pushing directly to main"
run git push origin main:topic
ok "push to another branch does not warn" lacks "$OUT" "pre-push:"

git config c2.prePushCommand 'echo testing; exit 1'
run git push origin main:blocked
ok "failing c2.prePushCommand blocks" is "$RC" 1
ok "blocked push did not reach the remote" bash -c '! git -C "$1" rev-parse -q --verify refs/heads/blocked >/dev/null' _ "$SB/r.git"
run git push origin --delete topic
ok "a deletion is allowed and skips the command" is "$RC" 0
ok "a deletion warns" has "$OUT" "deletes refs/heads/topic"
git config --unset c2.prePushCommand

git rev-parse HEAD >.git/MERGE_HEAD
run git push origin main:during-merge
ok "push during a merge is blocked" is "$RC" 1
ok "push during a merge says why" has "$OUT" "merge is still in progress"
rm .git/MERGE_HEAD
mkdir .git/rebase-merge
run git push origin main:during-rebase
ok "push during a rebase is blocked" has "$OUT" "rebase is still in progress"
rmdir .git/rebase-merge

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
