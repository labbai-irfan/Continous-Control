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

# The "Run: ... --help" line of each group help must name a command that works
for group in init config preferences; do
    out="$("$ROOT/c2.sh" help "$group")"
    ok "help $group: says c2 $group --help" has "$out" "Run: c2 $group --help"
    ok "that command works: c2 $group --help" "$ROOT/c2.sh" "$group" --help >/dev/null
done

# An existing group with a wrong action is not an "unknown command: <group>"
rc=0
out="$("$ROOT/c2.sh" lfs nosuch 2>&1)" || rc=$?
ok "lfs nosuch: exit 2" test "$rc" -eq 2
ok "lfs nosuch: names the action" has "$out" "Unknown lfs command: nosuch"
ok "lfs nosuch: points to the group help" has "$out" "c2 help lfs"
out="$("$ROOT/c2.sh" lfs --help 2>&1)" || true
ok "lfs --help shows the group help" has "$out" "Run: c2 lfs <action> --help"
rc=0
out="$("$ROOT/c2.sh" nosuch 2>&1)" || rc=$?
ok "unknown word: still an unknown command" has "$rc $out" "Unknown command: nosuch"

# Child steps (menus, workflows) use the Bash that runs C2, not the one in PATH
mkdir -p "$C2_TEST_SANDBOX/otherbash"
printf '#!/bin/sh\necho WRONG-BASH\n' >"$C2_TEST_SANDBOX/otherbash/bash"
chmod +x "$C2_TEST_SANDBOX/otherbash/bash"
out="$("$BASH" --norc --noprofile -c '
    source "$1/lib/core/common.sh"; c2_bootstrap
    source "$1/lib/core/router.sh"; c2_router_init
    C2_ROOT="$1"; PATH="$2:$PATH"
    c2_router_run_child staging diff --help' _ "$ROOT" "$C2_TEST_SANDBOX/otherbash" 2>&1)" || true
ok "child steps do not take bash from PATH" lacks "$out" "WRONG-BASH"
ok "child step ran" has "$out" "c2 diff"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
