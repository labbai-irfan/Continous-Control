#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_help.sh
#
# Help must match the router tables: every shortcut that works is listed, and
# nothing unbuilt is presented as available. Expected values come from the tables.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
c2_test_setup
trap c2_test_teardown EXIT
cd "$C2_TEST_SANDBOX"

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name" >&2
        _fail=$((_fail + 1))
    fi
}
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }

# "<yes|no> <shortcut>" and "<yes|no|nodesc> <group>/<action>" from the tables
tables="$(bash --norc --noprofile -c '
    source "$1/lib/core/common.sh"; c2_bootstrap
    source "$1/lib/core/router.sh"; c2_router_init
    for w in "${!C2_SHORTCUT[@]}"; do
        read -r g a <<<"${C2_SHORTCUT[$w]}"
        if c2_router_action_implemented "$g" "$a"; then echo "yes $w"; else echo "no $w"; fi
    done
    for g in "${!C2_GROUP_ACTIONS[@]}"; do for a in ${C2_GROUP_ACTIONS[$g]}; do
        if ! c2_router_action_implemented "$g" "$a"; then echo "no $g/$a"
        elif [[ -z "${C2_ACTION_DESC[$g/$a]:-}" ]]; then echo "nodesc $g/$a"
        fi
    done; done' _ "$ROOT")"

help="$("$ROOT/c2.sh" --help)"
shortcuts="${help#*Shortcuts (c2 <name>):}"
shortcuts=" $(tr '\n' ' ' <<<"${shortcuts%%Groups (*}") "
ok "help has a shortcuts section" has "$help" "Shortcuts (c2 <name>):"

while read -r state name; do
    case "$state $name" in
        nodesc*) ok "has a description: $name" false ;;
        "no "*/*)
            group_help="$("$ROOT/c2.sh" help "${name%%/*}")"
            line="$(grep -E "^  ${name#*/} " <<<"$group_help" || true)"
            ok "group help marks as not built: $name" has "$line" "(not built yet)"
            ;;
        yes*) ok "help lists the working shortcut: $name" has "$shortcuts" " $name " ;;
        no*) ok "help does not list the unbuilt shortcut: $name" lacks "$shortcuts" " $name " ;;
    esac
done <<<"$tables"

out="$("$ROOT/c2.sh" help staging)"
ok "built actions are not marked" lacks "$out" "not built yet"

for cmd in "lfs install" "lfs track"; do
    rc=0
    # shellcheck disable=SC2086 # split on purpose
    out="$("$ROOT/c2.sh" $cmd 2>&1 </dev/null)" || rc=$?
    ok "unbuilt command exits 1: $cmd" test "$rc" -eq 1
    ok "its error lists what works: $cmd" has "$out" "cherry-pick"
done

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
