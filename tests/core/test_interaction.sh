#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_interaction.sh
#
# The shared interaction-mode resolver (lib/core/ui.sh): c2_interaction_mode,
# c2_interaction_may_prompt, c2_interaction_prefer_menu, c2_interaction_is_direct.
#
# A real terminal cannot exist in the test runner, so c2_is_interactive is
# stubbed per case to simulate "terminal present" / "no terminal". The resolver
# must: let a per-invocation override beat the stored setting beat the default;
# never allow a prompt in direct mode or without a terminal (no hangs); and only
# proactively open a menu in interactive mode with a terminal.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/lib/core/common.sh"
c2_bootstrap

_pass=0
_fail=0

# Simulate the terminal: tty_on / tty_off redefine c2_is_interactive.
tty_on() { c2_is_interactive() { return 0; }; }
tty_off() { c2_is_interactive() { return 1; }; }

# eq NAME EXPECTED ACTUAL
eq() {
    if [[ "$2" == "$3" ]]; then
        _pass=$((_pass + 1))
    else
        echo "FAIL: $1 (expected '$2', got '$3')" >&2
        _fail=$((_fail + 1))
    fi
}

# truth NAME EXPECTED(0|1) CMD...  — records whether CMD returned 0
truth() {
    local name="$1" want="$2"
    shift 2
    local got=0
    "$@" || got=$?
    # normalise any non-zero to 1
    ((got != 0)) && got=1
    eq "$name" "$want" "$got"
}

# --- effective mode: override > setting > default ----------------------------
C2_INTERACTION_OVERRIDE=""
INTERACTION_MODE="auto";        eq "mode: default auto"            auto        "$(c2_interaction_mode)"
INTERACTION_MODE="interactive"; eq "mode: setting interactive"     interactive "$(c2_interaction_mode)"
INTERACTION_MODE="direct";      eq "mode: setting direct"          direct      "$(c2_interaction_mode)"
INTERACTION_MODE="nonsense";    eq "mode: garbage falls to auto"   auto        "$(c2_interaction_mode)"
INTERACTION_MODE="auto";   C2_INTERACTION_OVERRIDE="direct";      eq "mode: override direct wins"      direct      "$(c2_interaction_mode)"
INTERACTION_MODE="direct"; C2_INTERACTION_OVERRIDE="interactive"; eq "mode: override interactive wins" interactive "$(c2_interaction_mode)"
C2_INTERACTION_OVERRIDE=""

# --- may_prompt: never in direct, never without a terminal -------------------
tty_on
INTERACTION_MODE="auto";        truth "may_prompt: auto+tty"        0 c2_interaction_may_prompt
INTERACTION_MODE="interactive"; truth "may_prompt: interactive+tty" 0 c2_interaction_may_prompt
INTERACTION_MODE="direct";      truth "may_prompt: direct+tty = no" 1 c2_interaction_may_prompt
tty_off
INTERACTION_MODE="auto";        truth "may_prompt: auto, no tty = no"        1 c2_interaction_may_prompt
INTERACTION_MODE="interactive"; truth "may_prompt: interactive, no tty = no" 1 c2_interaction_may_prompt
INTERACTION_MODE="direct";      truth "may_prompt: direct, no tty = no"       1 c2_interaction_may_prompt

# --- prefer_menu: only interactive + terminal --------------------------------
tty_on
INTERACTION_MODE="interactive"; truth "prefer_menu: interactive+tty"      0 c2_interaction_prefer_menu
INTERACTION_MODE="auto";        truth "prefer_menu: auto+tty = no"        1 c2_interaction_prefer_menu
INTERACTION_MODE="direct";      truth "prefer_menu: direct+tty = no"      1 c2_interaction_prefer_menu
tty_off
INTERACTION_MODE="interactive"; truth "prefer_menu: interactive, no tty = no" 1 c2_interaction_prefer_menu

# --- is_direct: direct mode, or no terminal ----------------------------------
tty_on
INTERACTION_MODE="direct";      truth "is_direct: direct+tty"          0 c2_interaction_is_direct
INTERACTION_MODE="auto";        truth "is_direct: auto+tty = no"       1 c2_interaction_is_direct
INTERACTION_MODE="interactive"; truth "is_direct: interactive+tty = no" 1 c2_interaction_is_direct
tty_off
INTERACTION_MODE="auto";        truth "is_direct: auto, no tty"        0 c2_interaction_is_direct
INTERACTION_MODE="interactive"; truth "is_direct: interactive, no tty" 0 c2_interaction_is_direct

# --- override via the flag path (C2_INTERACTION_OVERRIDE) --------------------
tty_on
INTERACTION_MODE="interactive"; C2_INTERACTION_OVERRIDE="direct"
truth "override direct blocks prompt even if setting is interactive" 1 c2_interaction_may_prompt
INTERACTION_MODE="direct"; C2_INTERACTION_OVERRIDE="interactive"
truth "override interactive restores prompt even if setting is direct" 0 c2_interaction_may_prompt
C2_INTERACTION_OVERRIDE=""

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
