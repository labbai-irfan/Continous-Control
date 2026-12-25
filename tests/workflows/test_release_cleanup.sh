#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/workflows/test_release_cleanup.sh
#
# c2 workflow release / cleanup. Real c2.sh, isolated config, throwaway repo.
# Push/prune use a local bare remote (no network).
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
OUT=""
ERR=""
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
        echo "      stdout: ${OUT:0:300}" >&2
        echo "      stderr: ${ERR:0:300}" >&2
        _fail=$((_fail + 1))
    fi
}
run() {
    RC=0; OUT=""; ERR=""
    local errfile="$SB/stderr.$$"
    OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}
is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1" == *"$2"* ]]; }
tag_exists() { git -C "$REPO" rev-parse -q --verify "refs/tags/$1" >/dev/null 2>&1; }

# =====================  release  =============================================

# no version on a non-interactive run -> usage error
run workflow release
ok "release without version (no TTY) exits 2" is "$RC" 2
ok "release suggests a version" has "$OUT$ERR" "v0.1.0"

# dirty tree is refused
printf 'edit\n' >> "$REPO/README.md"
run workflow release v1.0.0
ok "release on a dirty tree exits 8" is "$RC" 8
ok "release on a dirty tree made no tag" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify refs/tags/v1.0.0 >/dev/null 2>&1'
git -C "$REPO" checkout -- README.md

# dry-run makes no tag
run --dry-run workflow release v1.0.0
ok "release dry-run exits 0" is "$RC" 0
ok "release dry-run made no tag" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify refs/tags/v1.0.0 >/dev/null 2>&1'

# clean tree, no remote: tags locally
run workflow release v1.0.0
ok "release (clean, no remote) exits 0" is "$RC" 0
ok "release created the tag" tag_exists "v1.0.0"
ok "release says it is local" has "$OUT$ERR" "local"

# duplicate version
run workflow release v1.0.0
ok "release duplicate version exits 4" is "$RC" 4

# invalid version name
run workflow release "bad version"
ok "release invalid version exits 4" is "$RC" 4

# release check command: failing check blocks (and needs --yes to run in CI)
run --yes workflow release v1.0.1
ok "release second version with --yes exits 0" is "$RC" 0
ok "release created v1.0.1" tag_exists "v1.0.1"

RC=0; OUT=""
OUT="$(cd "$REPO" && C2_RELEASE_CHECK_COMMAND=false "$ROOT/c2.sh" --yes workflow release v1.0.2 2>/dev/null </dev/null)" || RC=$?
ok "failing release check blocks the release (exit 4)" is "$RC" 4
ok "failed check created no tag" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify refs/tags/v1.0.2 >/dev/null 2>&1'

RC=0; OUT=""
OUT="$(cd "$REPO" && C2_RELEASE_CHECK_COMMAND=true "$ROOT/c2.sh" --yes workflow release v1.0.2 2>/dev/null </dev/null)" || RC=$?
ok "passing release check allows the release (exit 0)" is "$RC" 0
ok "passing check created the tag" tag_exists "v1.0.2"

# with a remote and --yes: publishes the tag
git init --bare -q "$SB/remote.git"
git -C "$REPO" remote add origin "$SB/remote.git"
run --yes workflow release v2.0.0
ok "release with remote + --yes exits 0" is "$RC" 0
ok "release published the tag" bash -c 'git -C "'"$SB"'/remote.git" tag | grep -qx v2.0.0'

# release shortcut routes to the workflow
run release --help
ok "'c2 release --help' routes to the workflow (exit 0)" is "$RC" 0
ok "release help mentions version" has "$OUT" "release"

# only plain vX.Y.Z tags count for the suggestion
git -C "$REPO" tag v3.4.0
git -C "$REPO" tag v3.5.0-rc1
git -C "$REPO" tag vendor-import
run workflow release
ok "release suggestion ignores pre-releases" has "$OUT$ERR" "v3.4.1"

# =====================  cleanup  =============================================

# a merged branch gets cleaned up; the base/current are kept
git -C "$REPO" branch merged-feature
run --yes workflow cleanup
ok "cleanup exits 0" is "$RC" 0
ok "cleanup deleted the merged branch" bash -c '! git -C "'"$REPO"'" show-ref --verify --quiet refs/heads/merged-feature'
ok "cleanup kept the base branch" bash -c 'git -C "'"$REPO"'" show-ref --verify --quiet refs/heads/main'

# dry-run changes nothing
git -C "$REPO" branch another-merged
run --dry-run --yes workflow cleanup
ok "cleanup dry-run exits 0" is "$RC" 0
ok "cleanup dry-run kept the branch" bash -c 'git -C "'"$REPO"'" show-ref --verify --quiet refs/heads/another-merged'
ok "cleanup dry-run shows the plan" has "$OUT$ERR" "worktree prune"

# unknown base
run --yes workflow cleanup --base nope
ok "cleanup unknown base exits 4" is "$RC" 4

# worktree records are only removed after asking
git -C "$REPO" worktree add -q --detach "$REPO-wt"
mv "$REPO-wt" "$REPO-moved"
run workflow cleanup
ok "cleanup without --yes keeps worktree records" has "$(git -C "$REPO" worktree list)" "-wt"
run --yes workflow cleanup
ok "cleanup --yes removes them" bash -c '[[ "$1" != *-wt* ]]' _ "$(git -C "$REPO" worktree list)"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
