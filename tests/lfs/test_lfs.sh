#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/lfs/test_lfs.sh
#
# Every c2 lfs command with a fake git-lfs. When the real git-lfs is installed, also
# a full round trip through a local remote; otherwise that part is skipped.
# ==============================================================================
set -euo pipefail
REAL_LFS="$(command -v git-lfs || true)"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/git-config/prelude.sh"

ORIGINAL_PATH="$PATH"
FAKE="$(new_dir fakebin)"
cp "$ROOT/tests/lfs/fake-lfs" "$FAKE/git-lfs"
chmod +x "$FAKE/git-lfs"
export PATH="$FAKE:$PATH" FAKE_LFS_LOG="$C2_TEST_SANDBOX/lfs.log" FAKE_LFS_MISSING="" FAKE_LFS_FAIL=""
REPO="$(new_repo repo)"
G() { git -C "$REPO" "$@"; }
calls() { cat "$FAKE_LFS_LOG"; }
lfs() { # [--yes|--dry-run] ARGS...: c2 [flag] lfs ARGS
    local -a flag=()
    case "${1:-}" in --yes | --dry-run) flag=("$1"); shift ;; esac
    : >"$FAKE_LFS_LOG"
    c2_run "${IN:-$REPO}" ${flag[@]+"${flag[@]}"} lfs "$@"
}
set_up() { G config filter.lfs.clean "git-lfs clean -- %f"; }

# Git looks in its own exec path before PATH. Git for Windows ships git-lfs there,
# so the fake would never run and these checks would test the real one.
if [[ "$(git lfs version 2>/dev/null || true)" != *"(fake)"* ]]; then
    echo "SKIP: the fake git-lfs checks: Git runs its own git-lfs instead of the fake"
else
    # =====================  arguments, missing tool  ==============================
    for args in "install x" "install --x" "track --x" "status x" "status --x" "sync x" "sync --x"; do
        # shellcheck disable=SC2086 # split on purpose
        lfs --yes $args
        ok "usage error (2), nothing run: lfs $args" is "$RC/$(calls)" "2/"
    done
    for cmd in install track status sync; do
        lfs "$cmd" --help
        ok "help: lfs $cmd" has "$RC$OUT" "0Usage:"
        FAKE_LFS_MISSING=yes lfs --yes "$cmd"
        ok "git-lfs missing: exit 3: lfs $cmd" is "$RC" 3
        ok "git-lfs missing: how to install it: lfs $cmd" has "$ERR" "brew install git-lfs"
    done
    PLAIN="$(new_dir plain)"
    for args in "install --local" track status sync; do
        # shellcheck disable=SC2086 # split on purpose
        IN="$PLAIN" lfs --yes $args
        ok "not a repository: exit 8: lfs $args" is "$RC/$(calls)" "8/"
    done

    # =====================  install  ==============================================
    lfs install
    ok "global install without --yes or a terminal: exit 7" is "$RC/$(calls)" "7/"
    lfs --dry-run install
    ok "dry-run install runs nothing" is "$RC/$(calls)" "0/"
    lfs --yes install
    ok "global install" is "$RC/$(calls)" "0/[install]"
    lfs install --local
    ok "local install does not ask" is "$RC/$(calls)" "0/[install][--local]"
    IN="$PLAIN" lfs --yes install
    ok "global install outside a repository" is "$RC/$(calls)" "0/[install][--skip-repo]"
    FAKE_LFS_FAIL=install lfs --yes install
    ok "failing install: exit 5" is "$RC" 5
    mkdir -p "$REPO/.git/hooks"
    printf '#!/bin/sh\nexit 0\n' >"$REPO/.git/hooks/pre-push"
    lfs install --local
    ok "someone's pre-push hook is left alone" is "$RC/$(calls)" "0/[install][--local][--skip-repo]"
    ok "someone's pre-push hook: says that pushes leave files out" has "$ERR" "c2 lfs sync --push"
    lfs status
    ok "status repeats that warning" has "$ERR" "c2 lfs sync --push"
    cp "$ROOT/templates/hooks/pre-push" "$REPO/.git/hooks/pre-push"
    lfs install --local
    ok "C2's own pre-push hook stays too" is "$RC/$(calls)" "0/[install][--local][--skip-repo]"
    ok "C2's own pre-push hook: no warning" lacks "$ERR" "does not upload"
    rm "$REPO/.git/hooks/pre-push"

    # =====================  track  ================================================
    lfs track
    ok "bare track lists" is "$RC/$(calls)" "0/[track]"
    lfs track "*.psd"
    ok "track before LFS is set up: exit 8" is "$RC/$(calls)" "8/"
    ok "track before LFS is set up: says what to do" has "$ERR" "c2 lfs install"
    lfs --yes sync
    ok "sync before LFS is set up: exit 8" is "$RC/$(calls)" "8/"
    set_up
    lfs --dry-run track "*.psd"
    ok "dry-run track changes nothing" is "$RC/$(calls)/$(G status --porcelain)" "0//"
    lfs track "*.psd" "a b.bin"
    ok "track passes the patterns unchanged" is "$RC/$(calls)" "0/[track][--][*.psd][a b.bin]"
    ok "track without a terminal does not stage" is "$(G status --porcelain)" "?? .gitattributes"
    ok "track without a terminal says how" has "$OUT$ERR" "c2 stage .gitattributes"
    lfs --yes track "*.mp4"
    ok "track --yes stages .gitattributes" is "$(G status --porcelain)" "A  .gitattributes"
    G commit -q -m attributes

    # =====================  status, sync  =========================================
    lfs status
    ok "status" is "$RC" 0
    ok "status hides a password in the endpoint" lacks "$OUT$ERR" "secret"
    lfs --yes sync
    ok "sync without a remote: exit 8" is "$RC/$(calls)" "8/"
    G remote add origin "$C2_TEST_SANDBOX/nowhere.git"
    lfs sync
    ok "sync without --yes or a terminal: exit 2" is "$RC/$(calls)" "2/"
    lfs --dry-run sync --push
    ok "dry-run sync runs nothing" is "$RC/$(calls)" "0/"
    lfs --yes sync
    ok "sync only downloads" is "$RC/$(calls)" "0/[pull][origin]"
    lfs --yes sync --push
    ok "sync --push" is "$RC/$(calls)" "0/[pull][origin]"$'\n'"[push][origin][main]"
    git config --file "$REPO/.lfsconfig" lfs.url "https://u:secret@elsewhere.example/lfs"
    lfs --dry-run sync
    ok "sync warns when the repository chooses the LFS server" has "$ERR$OUT" "chooses the LFS server: https://***@elsewhere.example/lfs"
    rm "$REPO/.lfsconfig"
    FAKE_LFS_FAIL=pull lfs --yes sync --push
    ok "failing download: exit 5, no upload" is "$RC/$(calls)" "5/[pull][origin]"
    FAKE_LFS_FAIL=push lfs --yes sync --push
    ok "failing upload: exit 5" is "$RC" 5
    G remote add other "$C2_TEST_SANDBOX/other.git"
    G config branch.main.remote other
    lfs --yes sync
    ok "sync uses the remote of the branch" is "$(calls)" "[pull][other]"
    G checkout -q --detach
    lfs --yes sync --push
    ok "sync --push without a branch: exit 8" is "$RC/$(calls)" "8/"
fi

# =====================  the real git-lfs  =====================================
if [[ -z "$REAL_LFS" ]]; then
    echo "SKIP: the round trip needs git-lfs, which is not installed"
    finish
    exit
fi
PATH="$ORIGINAL_PATH"
R="$(new_repo real)"
git init -q --bare "$C2_TEST_SANDBOX/real.git"
REAL_URL="file://$C2_TEST_SANDBOX/real.git"
# git-lfs is a Windows program: it does not know Git Bash's /tmp.
if [[ "$C2_TEST_WINDOWS" == true ]]; then REAL_URL="file:///$(cygpath -m "$C2_TEST_SANDBOX/real.git")"; fi
git -C "$R" remote add origin "$REAL_URL"
stored() { find "$C2_TEST_SANDBOX/real.git/lfs/objects" -type f 2>/dev/null | wc -l | tr -d ' '; }
IN="$(new_dir plain-real)" lfs --yes install
ok "real: global install" is "$RC/$(global_value filter.lfs.clean)" "0/git-lfs clean -- %f"
echo old >"$R/old.psd"
git -C "$R" add old.psd
git -C "$R" commit -q -m "before LFS"
c2_run "$R" hooks install pre-push
IN="$R" lfs install --local
ok "real: install next to C2's hook" is "$RC" 0
ok "real: C2's hook is still there" grep -q "managed-by: c2" "$R/.git/hooks/pre-push"
IN="$R" lfs --yes track "*.psd"
ok "real: track" is "$RC" 0
ok "real: track mentions files already in Git" has "$OUT$ERR" "1 matching file(s) are already in Git"
echo "large content" >"$R/big.psd"
git -C "$R" add big.psd old.psd
git -C "$R" commit -q -m "with LFS"
ok "real: Git has only a pointer" has "$(git -C "$R" show HEAD:big.psd)" "git-lfs"
ok "real: committing again moved the old file" has "$(git -C "$R" show HEAD:old.psd)" "git-lfs"
IN="$R" lfs status
ok "real: status lists the files" has "$RC$OUT" "big.psd"
IN="$R" lfs --yes sync --push
ok "real: sync --push uploads" is "$RC/$(stored)" "0/2"
echo "second" >"$R/two.psd"
git -C "$R" add two.psd
git -C "$R" commit -q -m two
c2_run "$R" --yes push -u origin main
ok "real: c2 push uploads through C2's hook" is "$RC/$(stored)" "0/3"
GIT_LFS_SKIP_SMUDGE=1 git clone -q "$REAL_URL" "$C2_TEST_SANDBOX/clone"
ok "real: the clone starts with pointers" has "$(cat "$C2_TEST_SANDBOX/clone/big.psd")" "git-lfs"
IN="$C2_TEST_SANDBOX/clone" lfs --yes sync
ok "real: sync downloads the content" is "$RC/$(cat "$C2_TEST_SANDBOX/clone/big.psd")" "0/large content"
IN="$(new_dir empty)"
git init -q "$IN"
mkdir -p "$IN/.git/hooks"
printf '#!/bin/sh\nexit 0\n' >"$IN/.git/hooks/post-commit"
lfs install --local
ok "real: an own post-commit hook does not stop the setup" is "$RC" 0
ok "real: the upload hook is there" grep -q "git lfs pre-push" "$IN/.git/hooks/pre-push"
ok "real: the own post-commit hook is unchanged" is "$(wc -l <"$IN/.git/hooks/post-commit" | tr -d ' ')" 2
lfs status
ok "real: status without commits" is "$RC" 0

finish
