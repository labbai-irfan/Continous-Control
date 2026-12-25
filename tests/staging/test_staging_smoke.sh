#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/staging/test_staging_smoke.sh
# stage / unstage behaviour through c2.sh (non-interactive paths only).
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0

assert_ok() {
    local msg="${1:-}" code="${2:-0}"
    if ((code == 0)); then
        ((_pass++)) || true
        return 0
    fi
    echo "FAIL: $msg (exit $code)" >&2
    ((_fail++)) || true
    return 1
}

c2_test_setup
trap c2_test_teardown EXIT

repo="$C2_TEST_SANDBOX/repo"
c2_test_make_repo "$repo"

bash --norc --noprofile -c "
    source '$ROOT/lib/core/common.sh'
    c2_bootstrap
    cd '$repo'
    c2_load_module staging stage
    c2_load_module staging unstage
    c2_load_module staging common
    declare -F c2_staging_stage >/dev/null || exit 1
    declare -F c2_staging_unstage >/dev/null || exit 1
    declare -F c2_staging_dispatch >/dev/null || exit 1
"
assert_ok "staging modules load" $?

# Run c2 inside the repo with no terminal; output is stdout + stderr.
run_c2() { (cd "$repo" && "$ROOT/c2.sh" "$@" </dev/null 2>&1); }
is_staged() { grep -qx "$1" < <(git -C "$repo" diff --cached --name-only); }

printf 'a\n' >"$repo/a.txt"
printf 'b\n' >"$repo/b.txt"

out="$(run_c2 stage a.txt)" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"Prepared 1 file"* ]] && is_staged a.txt; then ok=0; else ok=1; fi
assert_ok "stage <path> stages one file" $ok

out="$(run_c2 stage --all)" && rc=0 || rc=$?
if ((rc == 0)) && is_staged b.txt && [[ "$out" == *"Ready for the next save"* ]]; then ok=0; else ok=1; fi
assert_ok "stage --all stages everything and prints the summary" $ok

out="$(run_c2 unstage b.txt)" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"Removed 1 file"* ]] && ! is_staged b.txt && is_staged a.txt; then ok=0; else ok=1; fi
assert_ok "unstage <path> keeps the other staged file" $ok

out="$(run_c2 unstage --all)" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"Nothing is prepared now"* ]] && git -C "$repo" diff --cached --quiet; then ok=0; else ok=1; fi
assert_ok "unstage --all empties the index and says so" $ok

out="$(run_c2 unstage --all)" && rc=0 || rc=$?
if ((rc == 0)) && [[ "$out" == *"Nothing is prepared for the next save"* ]]; then ok=0; else ok=1; fi
assert_ok "unstage with an empty index is a no-op" $ok

out="$(run_c2 stage --bogus)" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"Unknown option: --bogus"* && "$out" == *"c2 stage --help"* ]]; then ok=0; else ok=1; fi
assert_ok "stage rejects unknown options (exit 2)" $ok

out="$(run_c2 unstage --bogus)" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"c2 unstage --help"* ]]; then ok=0; else ok=1; fi
assert_ok "unstage rejects unknown options (exit 2)" $ok

out="$(run_c2 stage)" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"Interactive guide needs a terminal"* && "$out" == *"c2 stage --all"* ]]; then ok=0; else ok=1; fi
assert_ok "stage with no args and no terminal explains what to pass" $ok

out="$(run_c2 stage --select)" && rc=0 || rc=$?
if ((rc == 2)) && [[ "$out" == *"--select requires a terminal"* ]]; then ok=0; else ok=1; fi
assert_ok "stage --select needs a terminal" $ok

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
