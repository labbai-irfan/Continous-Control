#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/preferences/test_preferences.sh
#
# c2 preferences show / get / set for the global interaction.mode preference.
# Runs the real c2.sh with an isolated HOME/XDG (tests/helpers.sh), so the
# settings file is written inside the sandbox, never the developer's own.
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

CFG="$XDG_CONFIG_HOME/c2/config"

ok() {
    local name="$1"
    shift
    if "$@"; then
        _pass=$((_pass + 1))
    else
        echo "FAIL: $name (rc=$RC)" >&2
        echo "      stdout: ${OUT:0:300}" >&2
        echo "      stderr: ${ERR:0:300}" >&2
        _fail=$((_fail + 1))
    fi
}

run() {
    RC=0; OUT=""; ERR=""
    local errfile="$C2_TEST_SANDBOX/stderr.$$"
    OUT="$("$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}

is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1" == *"$2"* ]]; }
file_has() { [[ -f "$CFG" ]] && grep -q "$1" "$CFG"; }

# --- show defaults to auto ----------------------------------------------------
run preferences
ok "preferences (no args) exits 0" is "$RC" 0
ok "show mentions interaction.mode" has "$OUT" "interaction.mode"
ok "show reports the default auto" has "$OUT" "auto"

run preferences show
ok "preferences show exits 0" is "$RC" 0

# --- get ----------------------------------------------------------------------
run preferences get interaction.mode
ok "get interaction.mode exits 0" is "$RC" 0
ok "get prints auto by default" is "$OUT" "auto"

run preferences get bogus.key
ok "get unknown key exits 2" is "$RC" 2

# --- set persists and round-trips --------------------------------------------
run preferences set interaction.mode direct
ok "set exits 0" is "$RC" 0
ok "set wrote the file" file_has "INTERACTION_MODE=direct"
run preferences get interaction.mode
ok "get reflects the stored value across runs" is "$OUT" "direct"

# --- invalid value rejected, nothing changed ---------------------------------
run preferences set interaction.mode sideways
ok "set invalid value exits 4" is "$RC" 4
run preferences get interaction.mode
ok "invalid set did not change the value" is "$OUT" "direct"

# --- unknown key on set -------------------------------------------------------
run preferences set bogus.key auto
ok "set unknown key exits 2" is "$RC" 2

# --- dry-run writes nothing ---------------------------------------------------
run --dry-run preferences set interaction.mode interactive
ok "dry-run set exits 0" is "$RC" 0
run preferences get interaction.mode
ok "dry-run did not change the value" is "$OUT" "direct"

# --- set preserves other settings lines --------------------------------------
printf 'LOG_LEVEL=debug\n' >"$CFG"
run preferences set interaction.mode auto
ok "set with an existing file exits 0" is "$RC" 0
ok "set preserved the unrelated LOG_LEVEL line" file_has "LOG_LEVEL=debug"
ok "set updated interaction.mode" file_has "INTERACTION_MODE=auto"
# exactly one INTERACTION_MODE line (upsert, not append-duplicate)
ok "no duplicate INTERACTION_MODE line" is "$(grep -c '^INTERACTION_MODE=' "$CFG")" "1"

# --- per-invocation override is separate from the stored value ---------------
run --direct preferences show
ok "--direct makes the effective mode direct for this run" has "$OUT" "direct"
run preferences get interaction.mode
ok "stored value is unchanged by the override flag" is "$OUT" "auto"

# --- a failed write never replaces the settings file -------------------------
printf 'LOG_LEVEL=debug\nINTERACTION_MODE=auto\n' >"$CFG"
# A zero file-size limit makes every write fail, root included.
if (ulimit -f 0) 2>/dev/null; then
    RC=0
    OUT="$(trap '' XFSZ; ulimit -f 0; "$ROOT/c2.sh" preferences set interaction.mode direct 2>&1 </dev/null)" || RC=$?
    ok "failed write exits 1" is "$RC" 1
    ok "failed write keeps the other settings" file_has "LOG_LEVEL=debug"
    ok "failed write keeps the old value" file_has "INTERACTION_MODE=auto"
else
    echo "SKIP: a failed write (this system has no file size limit)"
fi

chmod 000 "$CFG"
if [[ ! -r "$CFG" ]]; then # not as root, and only where chmod has effect
    run preferences set interaction.mode direct
    chmod 600 "$CFG"
    ok "unreadable settings file exits 1" is "$RC" 1
    ok "unreadable settings file is not replaced" file_has "LOG_LEVEL=debug"
fi
chmod 600 "$CFG"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
