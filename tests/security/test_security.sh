#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/security/test_security.sh
#
# c2 security secrets / sensitive-files / security-check. Real c2.sh, isolated
# config, throwaway repo. Everything local; no network.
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
G() { git -C "$REPO" "$@"; }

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

# =====================  clean repo: everything passes  =======================
run security secrets
ok "secrets (clean) exits 0" is "$RC" 0
ok "secrets (clean) says so" has "$OUT$ERR" "No likely secrets"

run security sensitive-files
ok "sensitive-files (clean) exits 0" is "$RC" 0
ok "sensitive-files (clean) says so" has "$OUT$ERR" "No sensitive filenames"

run security security-check
ok "security-check (clean) exits 0" is "$RC" 0
ok "security-check (clean) says so" has "$OUT$ERR" "All security checks passed"

run security
ok "bare 'c2 security' defaults to security-check (exit 0)" is "$RC" 0

# =====================  sensitive filenames  ==================================
printf 'SECRET=x\n' > "$REPO/.env"
G add .env
G commit -q -m "oops add env"

run security sensitive-files
ok "sensitive-files finds .env (exit 4)" is "$RC" 4
ok "sensitive-files names the file" has "$OUT$ERR" ".env"

# excluded names should NOT be flagged
printf 'SECRET=x\n' > "$REPO/.env.example"
G add .env.example
G commit -q -m "add env example"
run security sensitive-files
ok "sensitive-files still exits 4 (.env still tracked)" is "$RC" 4
ok "sensitive-files does not flag .env.example" bash -c '[[ "$1" != *".env.example"* ]]' _ "$OUT"

# =====================  secrets content scan  =================================
G rm --cached --quiet .env >/dev/null
printf 'SECRET=x\n' > "$REPO/.env.example"  # keep repo otherwise clean for this section
G commit -q -am "untrack .env"
printf 'AWS_KEY=AKIAABCDEFGHIJKLMNOP\n' > "$REPO/config.txt"
G add config.txt
G commit -q -m "add config"

run security secrets
ok "secrets finds the AWS key (exit 4)" is "$RC" 4
ok "secrets reports file:line" has "$OUT$ERR" "config.txt:1"
ok "secrets never prints the key itself" bash -c '[[ "$1" != *AKIAABCDEFGHIJKLMNOP* ]]' _ "$OUT$ERR"

run security secrets --history
ok "secrets --history finds the commit (exit 4)" is "$RC" 4
ok "secrets --history never prints the key" bash -c '[[ "$1" != *AKIAABCDEFGHIJKLMNOP* ]]' _ "$OUT$ERR"

# =====================  security-check aggregates  ============================
run security security-check
ok "security-check (dirty repo) exits 4" is "$RC" 4
ok "security-check still runs all sections" has "$OUT$ERR" "Sensitive files"
ok "security-check still runs all sections (2)" has "$OUT$ERR" "Large files"
ok "security-check still runs all sections (3)" has "$OUT$ERR" "history"

# =====================  large files  ==========================================
rm "$REPO/config.txt" "$REPO/.env.example"
G add -A
G commit -q -m "clean up"
dd if=/dev/zero of="$REPO/big.bin" bs=1M count=2 2>/dev/null
G add big.bin
G commit -q -m "add a 2MB file"
RC=0; OUT=""
OUT="$(cd "$REPO" && C2_LARGE_FILE_THRESHOLD_MB=1 "$ROOT/c2.sh" security security-check 2>&1 </dev/null)" || RC=$?
ok "security-check with a 1MB threshold flags the 2MB file (exit 4)" is "$RC" 4
ok "security-check reports big.bin" has "$OUT" "big.bin"

# =====================  run from a subfolder  =================================
mkdir -p "$REPO/sub"
printf 'x\n' > "$REPO/sub/x"
printf 'k = "AKIAABCDEFGHIJKLMNOP"\n' > "$REPO/top.txt"
printf 'x\n' > "$REPO/server.pem"
G add -A
G commit -q -m "findings at the top"
run_sub() { RC=0; ERR=""; OUT="$(cd "$REPO/sub" && "$ROOT/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?; }
run_sub security secrets
ok "secrets from a subfolder scans the whole repo (exit 4)" is "$RC" 4
ok "secrets from a subfolder names the file" has "$OUT" "top.txt:1"
run_sub security sensitive-files
ok "sensitive-files from a subfolder scans the whole repo (exit 4)" is "$RC" 4
ok "sensitive-files from a subfolder names the file" has "$OUT" "server.pem"
OUT="$(cd "$REPO/sub" && C2_LARGE_FILE_THRESHOLD_MB=1 "$ROOT/c2.sh" security 2>&1 </dev/null)" || RC=$?
ok "large files from a subfolder are found" has "$OUT" "big.bin"

# =====================  unquoted .env values  =================================
rm "$REPO/top.txt" "$REPO/server.pem"
G add -A
G commit -q -m "remove findings"
printf 'DB_PASSWORD=${FROM_ENV_VAR}\nTOKEN_EXPIRY=36000000\nAPI_KEY=\n' > "$REPO/.env"
printf 'DB_PASSWORD=change-me-please\n' > "$REPO/.env.example"
printf 'password=load_password()\n' > "$REPO/app.py"
G add -A
G commit -q -m "harmless lines"
run security secrets
ok "references, empty values, examples and code are not flagged" is "$RC" 0
printf 'DB_PASSWORD=abc123\n' > "$REPO/sub/.env"
G add -A
G commit -q -m "real value"
run security secrets
ok "unquoted .env password is found (exit 4)" is "$RC" 4
ok "unquoted .env password: file:line shown" has "$OUT$ERR" "sub/.env:1"
ok "unquoted .env password is never printed" bash -c '[[ "$1" != *abc123* ]]' _ "$OUT$ERR"
run security secrets --history
ok "--history names the commit with the .env password" has "$OUT$ERR" "real value"
ok "--history ignores the harmless commit" bash -c '[[ "$1" != *"harmless lines"* ]]' _ "$OUT$ERR"

# =====================  things that used to hide a secret  ====================
# Built from pieces, so that this file does not look like a leak itself.
KEY="AKIA""ABCDEFGHIJKLMNOP"
fresh() { REPO="$SB/$1"; c2_test_make_repo "$REPO"; }

fresh staged-only
echo "k = $KEY" >"$REPO/k.txt"
G add k.txt
run security secrets --history
ok "--history also looks at staged files" is "$RC" 4
ok "--history names the staged file" has "$OUT$ERR" "k.txt:1"
echo clean >"$REPO/k.txt"
run security secrets
ok "staged content counts even if the file was changed since" is "$RC" 4

fresh attributes
echo "hidden.txt -diff binary" >"$REPO/.gitattributes"
echo "k = $KEY" >"$REPO/hidden.txt"
G add .
G commit -q -m hidden
run security secrets
ok ".gitattributes cannot hide a file" is "$RC" 4
G rm -q hidden.txt
G commit -q -m removed
run security secrets --history
ok ".gitattributes cannot hide history" is "$RC" 4

for key in "sk-""proj-abcDEF_123-abcDEF_123-xyz" "sk-""ant-api03-abcDEF_123-abcDEF_123"; do
    fresh "key-${key:3:4}"
    echo "$key" >"$REPO/n.txt"
    G add n.txt
    run security secrets
    ok "finds the format ${key:0:8}" is "$RC" 4
done
fresh words
echo "class=task-management-dashboard-view-item" >"$REPO/n.txt"
G add n.txt
run security secrets
ok "an ordinary word is not a key" is "$RC" 0

fresh names
mkdir "$REPO/dir-é"
echo x >"$REPO/clé.pem"
echo x >"$REPO/dir-é/.env"
G add .
run security sensitive-files
ok "non-ASCII names are checked" has "$OUT$ERR" "2 sensitive filename(s)"
G commit -q -m names
G rm -q -r .
G commit -q -m removed
run security security-check
ok "non-ASCII names are checked in history" has "$OUT$ERR" "2 sensitive filename(s) appear"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
