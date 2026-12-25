#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/doctor/test_doctor.sh   (c2 doctor)
#
# Two kinds of test:
#   in-process  checks and report, with controlled replacements for the
#               environment (tests/doctor/prelude.sh). PATH is never changed.
#   end-to-end  `c2.sh doctor` in temporary repositories, stdin closed, with a
#               timeout, so a prompt that waits for input would show up as a
#               failure instead of a hang.
# Everything happens in a temporary sandbox (tests/helpers.sh).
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

# --- small assertion helpers --------------------------------------------------
contains() { [[ "$1" == *"$2"* ]]; }
eq() { [[ "$1" == "$2" ]]; }

# expect <message> <function> <args...>: runs the function, records pass/fail.
expect() {
    local msg="$1"
    shift
    if "$@"; then
        assert_ok "$msg" 0
    else
        echo "      output was:" >&2
        printf '%s\n' "${OUT:-}${ERR:+$'\n'$ERR}${out:+$'\n'$out}" | sed 's/^/        /' >&2
        assert_ok "$msg" 1 || true
    fi
    return 0
}

# Run c2.sh in a directory with stdin closed. Sets OUT (stdout), ERR (stderr), RC.
run_timeout() {
    if command -v timeout >/dev/null 2>&1; then
        timeout 180 "$@"
    else
        "$@"
    fi
}

run_c2_in() {
    local dir="$1"
    shift
    local so="$C2_TEST_SANDBOX/stdout.txt" se="$C2_TEST_SANDBOX/stderr.txt"
    RC=0
    (cd "$dir" && run_timeout bash "$ROOT/c2.sh" "$@" </dev/null >"$so" 2>"$se") || RC=$?
    OUT="$(<"$so")"
    ERR="$(<"$se")"
}

mkproj() {
    local dir="$C2_TEST_SANDBOX/$1"
    c2_test_make_repo "$dir"
    printf '%s' "$dir"
}

write_config() {
    local dir="$1" text="$2"
    mkdir -p "$dir/.c2"
    printf '%b' "$text" >"$dir/.c2/config"
}

VALID_CONFIG='version=2\ninitialized=true\n'
FULL_CONFIG='version=2\ninitialized=true\nlanguages=JavaScript\nruntimes=Node.js\npackage_managers=npm\n'

# JSON validation uses whatever parser exists; without one only the shape is
# checked (and the run says so).
JSON_TOOL=""
for _t in python3 python; do
    # Parse a real document: a Windows "python3" shortcut can exit 0 for -c.
    if command -v "$_t" >/dev/null 2>&1 \
        && [[ "$(printf '{"a": [1]}' | "$_t" -c 'import json,sys; print(json.load(sys.stdin)["a"][0])' 2>/dev/null)" == 1 ]]; then
        JSON_TOOL="$_t"
        break
    fi
done
json_valid() {
    if [[ -n "$JSON_TOOL" ]]; then
        printf '%s' "$1" | "$JSON_TOOL" -c 'import json,sys; json.load(sys.stdin)' >/dev/null 2>&1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$1" | jq -e . >/dev/null 2>&1
    else
        [[ "$1" == "{"* && "$1" == *"}" ]]
    fi
}
if [[ -z "$JSON_TOOL" ]] && ! command -v jq >/dev/null 2>&1; then
    echo "NOTE: no python or jq found; JSON output is only checked for its outline." >&2
fi

# Run an in-process script (single-quoted by the caller) with the doctor prelude.
inproc() {
    local dir="$1" script="$2"
    ROOT="$ROOT" D="$dir" C2_TEST_GH_CALLED="$C2_TEST_SANDBOX/gh.called" \
        bash --norc --noprofile -c '
            set -Eeuo pipefail
            source "$ROOT/tests/doctor/prelude.sh"
            cd "$D"
            '"$script" 2>&1
}

# ==============================================================================
# ENVIRONMENT
# ==============================================================================

test_bash_version() {
    local out=""
    out="$(inproc "$C2_TEST_SANDBOX" '
        c2_doctor_reset; _c2_doctor_check_bash 5 1; echo "newer=$(doctor_status_of bash)"
        c2_doctor_reset; _c2_doctor_check_bash 4 4; echo "exact=$(doctor_status_of bash)"
        c2_doctor_reset; _c2_doctor_check_bash;     echo "real=$(doctor_status_of bash)"
        c2_doctor_reset; _c2_doctor_check_bash 4 3; echo "old43=$(doctor_status_of bash)|$(doctor_detail_of bash)"
        c2_doctor_reset; _c2_doctor_check_bash 3 2; echo "old32=$(doctor_status_of bash)|$(doctor_detail_of bash)"
    ')" || true
    expect "supported Bash versions pass" contains "$out" "newer=ok"
    expect "the minimum Bash version passes" contains "$out" "exact=ok"
    expect "the running Bash passes" contains "$out" "real=ok"
    expect "unsupported Bash fails with found and required versions" \
        contains "$out" "old32=fail|found 3.2, requires 4.4 or newer"
    expect "Bash 4.3 is unsupported" contains "$out" "old43=fail"
}

# The startup check in common.sh, run with a pretended version (BASH_VERSINFO
# is read-only, so the block is copied with another variable name).
test_bash_startup_check() {
    local block="" v="" rc=0 got=""
    block="$(sed -n '/^# Bash version check/,/^fi$/p' "$ROOT/lib/core/common.sh")"
    block="${block//BASH_VERSINFO/V}"
    for v in "3 2" "4 3" "4 4" "5 0"; do
        rc=0
        bash --norc --noprofile -c "V=($v); check() { $block
}; check" 2>/dev/null || rc=$?
        got+="$v=$rc;"
    done
    expect "startup refuses Bash below 4.4" contains "$got" "3 2=3;4 3=3;4 4=0;5 0=0;"
}

test_git_checks() {
    local out=""
    out="$(inproc "$C2_TEST_SANDBOX" '
        c2_doctor_reset; _c2_doctor_check_git
        echo "real=$(doctor_status_of git)/$(doctor_status_of git_version)"
        c2_doctor_reset; C2_TEST_MISSING="git"; _c2_doctor_check_git
        echo "missing=$(doctor_status_of git)/$(doctor_status_of git_version)|$(doctor_detail_of git_version)"
        C2_TEST_MISSING=""
        c2_git_version() { echo 2.20.1; }
        c2_doctor_reset; _c2_doctor_check_git
        echo "old=$(doctor_status_of git)/$(doctor_status_of git_version)|$(doctor_detail_of git_version)"
        c2_git_version() { echo 2.23.0; }
        c2_doctor_reset; _c2_doctor_check_git
        echo "edge=$(doctor_status_of git_version)"
        c2_git_version() { echo weird; }
        c2_doctor_reset; _c2_doctor_check_git
        echo "weird=$(doctor_status_of git_version)|$(doctor_detail_of git_version)"
        c2_git_version() { return 1; }
        c2_doctor_reset; _c2_doctor_check_git
        echo "broken=$(doctor_status_of git)/$(doctor_status_of git_version)"
    ')" || true
    expect "Git installed and executable" contains "$out" "real=ok/ok"
    expect "Git unavailable fails and skips the version check" contains "$out" "missing=fail/skip|Git is not installed"
    expect "Git older than 2.23 fails with versions" contains "$out" "old=ok/fail|found 2.20.1, requires 2.23 or newer"
    expect "Git 2.23 is accepted" contains "$out" "edge=ok"
    expect "unreadable Git version fails" contains "$out" "weird=fail|could not determine"
    expect "Git that cannot run fails and skips the version" contains "$out" "broken=fail/skip"
}

test_utilities() {
    local out=""
    out="$(inproc "$C2_TEST_SANDBOX" '
        c2_doctor_reset; _c2_doctor_check_utilities; echo "real=$(doctor_status_of utilities)"
        c2_doctor_reset; C2_TEST_MISSING="awk sort"; _c2_doctor_check_utilities
        echo "missing=$(doctor_status_of utilities)|$(doctor_detail_of utilities)"
        c2_doctor_reset; C2_TEST_MISSING="git"; _c2_doctor_check_utilities
        echo "gitonly=$(doctor_status_of utilities)"
    ')" || true
    expect "required utilities available" contains "$out" "real=ok"
    expect "missing utilities fail and are named" contains "$out" "missing=fail|missing: awk sort"
    expect "Git is reported by its own check, not as a utility" contains "$out" "gitonly=ok"
}

test_github_cli() {
    local out=""
    rm -f "$C2_TEST_SANDBOX/gh.called"
    out="$(inproc "$C2_TEST_SANDBOX" '
        C2_TEST_MISSING="gh"
        GITHUB_CLI_REQUIRED=false
        c2_doctor_reset; _c2_doctor_check_github_cli
        echo "optional=$(doctor_status_of gh)|$(doctor_detail_of gh)|exit=$(c2_doctor_exit_code)"
        GITHUB_CLI_REQUIRED=true
        c2_doctor_reset; _c2_doctor_check_github_cli
        echo "required=$(doctor_status_of gh)|$(doctor_detail_of gh)|exit=$(c2_doctor_exit_code)"
        C2_TEST_MISSING=""; C2_TEST_FAKE_GH=1
        GITHUB_CLI_REQUIRED=true
        c2_doctor_reset; _c2_doctor_check_github_cli
        echo "present=$(doctor_status_of gh)|$(doctor_detail_of gh)"
    ')" || true
    expect "missing optional GitHub CLI is a warning" contains "$out" "optional=warn|not installed (optional)|exit=0"
    expect "missing required GitHub CLI is a failure" contains "$out" "required=fail|not installed (required)|exit=1"
    expect "installed GitHub CLI passes without a login check" contains "$out" "present=ok|2.40.0"
    if [[ ! -e "$C2_TEST_SANDBOX/gh.called" ]]; then
        assert_ok "doctor never calls gh beyond --version (no auth, no network)" 0
    else
        assert_ok "doctor never calls gh beyond --version (no auth, no network)" 1
    fi
}

# ==============================================================================
# CONFIGURATION (in-process)
# ==============================================================================

# config_case <name> <file text|-for none-> ; prints key=value lines
config_case() {
    local name="$1" text="$2" dir=""
    dir="$(mkproj "cfg-$name")"
    if [[ "$text" != "-" ]]; then
        write_config "$dir" "$text"
    fi
    inproc "$dir" '
        c2_doctor_reset
        _c2_doctor_check_repository
        _c2_doctor_check_config "$C2_DOCTOR_ROOT"
        echo "exists=$(doctor_status_of config_exists)"
        echo "valid=$(doctor_status_of config_valid)|$(doctor_detail_of config_valid)"
        echo "profile=$(doctor_status_of profile)"
        echo "usable=$C2_DOCTOR_CONFIG_USABLE"
    '
}

test_config_states() {
    local out=""
    out="$(config_case valid "$FULL_CONFIG")" || true
    expect "valid configuration passes every configuration check" \
        contains "$out" $'exists=ok\nvalid=ok|format version 2\nprofile=ok\nusable=true'
    out="$(config_case minimal "$VALID_CONFIG")" || true
    expect "optional fields may be absent" contains "$out" "valid=ok"
    out="$(config_case none -)" || true
    expect "missing configuration fails and skips validation" contains "$out" $'exists=fail\nvalid=skip'
    out="$(config_case unsupported 'version=99\ninitialized=true\n')" || true
    expect "unsupported schema version fails" contains "$out" "valid=fail|Unsupported configuration version: 99"
    expect "unsupported configuration is not usable" contains "$out" $'profile=skip\nusable=false'
    out="$(config_case noversion 'initialized=true\n')" || true
    expect "missing required field (version) is named" contains "$out" "valid=fail|Missing configuration version"
    out="$(config_case noinit 'version=2\n')" || true
    expect "missing required field (initialized) is named" contains "$out" "not initialized"
    out="$(config_case garbage 'this is not a config\n')" || true
    expect "unparsable configuration fails with the reason" contains "$out" "expected KEY=VALUE"
    out="$(config_case unknownkey 'version=2\ninitialized=true\nEVIL=1\n')" || true
    expect "unknown keys are rejected by name" contains "$out" "Unknown configuration key: EVIL"
}

test_config_never_sourced() {
    local dir="" out=""
    dir="$(mkproj cfg-evil)"
    write_config "$dir" "version=2\ninitialized=true\nlanguages=\$(touch $dir/PWNED)\n"
    out="$(inproc "$dir" '
        c2_doctor_reset; _c2_doctor_check_repository
        _c2_doctor_check_config "$C2_DOCTOR_ROOT"
        _c2_doctor_check_project_health "$C2_DOCTOR_ROOT"
    ')" || true
    if [[ ! -e "$dir/PWNED" ]]; then
        assert_ok "configuration content is never executed" 0
    else
        assert_ok "configuration content is never executed" 1
    fi
}

test_project_checks_skip_without_repo() {
    local plain="$C2_TEST_SANDBOX/not-a-repo" out=""
    mkdir -p "$plain"
    out="$(inproc "$plain" '
        doctor_run_all
        echo "repo=$(doctor_status_of repository)|$(doctor_detail_of repository)"
        echo "cfg=$(doctor_status_of config_exists)|$(doctor_detail_of config_exists)"
        echo "health=$(doctor_status_of health)|$(doctor_detail_of health)"
        echo "exit=$(c2_doctor_exit_code)"
    ')" || true
    expect "outside a repository: repository check fails" contains "$out" "repo=fail|not inside a Git repository"
    expect "outside a repository: dependent checks are skipped with a reason" \
        contains "$out" $'cfg=skip|not inside a Git repository\nhealth=skip|not inside a Git repository'
    expect "outside a repository: the failure is not erased by the skips" contains "$out" "exit=1"

    local proj=""
    proj="$(mkproj skip-nogit)"
    out="$(inproc "$proj" '
        C2_TEST_MISSING="git"
        doctor_run_all
        echo "git=$(doctor_status_of git)/$(doctor_status_of git_version)"
        echo "repo=$(doctor_status_of repository)|$(doctor_detail_of repository)"
        echo "cfg=$(doctor_status_of config_exists)|$(doctor_detail_of config_exists)"
        echo "health=$(doctor_status_of health)"
        echo "exit=$(c2_doctor_exit_code)"
    ')" || true
    expect "Git missing: Git fails and Git-dependent checks are skipped" \
        contains "$out" $'git=fail/skip\nrepo=skip|Git is not installed\ncfg=skip|Git is not installed\nhealth=skip'
    expect "Git missing: overall result still fails" contains "$out" "exit=1"
}

# ==============================================================================
# PROJECT HEALTH AND REPORTING (in-process)
# ==============================================================================

make_healthy_project() {
    local dir=""
    dir="$(mkproj "$1")"
    write_config "$dir" "$FULL_CONFIG"
    printf '{"name":"t"}\n' >"$dir/package.json"
    mkdir -p "$dir/node_modules"
    git -C "$dir" remote add origin https://example.com/team/app.git
    git -C "$dir" update-ref refs/remotes/origin/main HEAD
    git -C "$dir" branch -q --set-upstream-to=origin/main
    printf '%s' "$dir"
}

test_all_pass_report() {
    local dir="" out=""
    dir="$(make_healthy_project healthy)"
    out="$(inproc "$dir" '
        C2_TEST_FAKE_GH=1
        doctor_run_all
        _c2_workflows_doctor_print_report false
        echo "exit=$(c2_doctor_exit_code)"
    ')" || true
    expect "all checks pass: result is HEALTHY" contains "$out" "Result: HEALTHY"
    expect "all checks pass: no warnings wording" eq "${out/WITH WARNINGS/}" "$out"
    expect "all checks pass: zero warnings and failures" contains "$out" "Warnings"
    expect "all checks pass: counts are computed" \
        bash -c 'grep -Eq "Failed +0" <<<"$1" && grep -Eq "Warnings +0" <<<"$1"' _ "$out"
    expect "all checks pass: exit status 0" contains "$out" "exit=0"
    expect "report is organized in the three sections" \
        bash -c 'grep -q "^ENVIRONMENT" <<<"$1" && grep -q "^PROJECT CONFIGURATION" <<<"$1" && grep -q "^PROJECT HEALTH" <<<"$1"' _ "$out"
    expect "default report points to --verbose" contains "$out" "Run c2 doctor --verbose for details."
}

test_warning_only_report() {
    local dir="" out=""
    dir="$(make_healthy_project warn-only)"
    git -C "$dir" remote remove origin
    out="$(inproc "$dir" '
        C2_TEST_FAKE_GH=1
        doctor_run_all
        _c2_workflows_doctor_print_report false
        echo "exit=$(c2_doctor_exit_code)|remote=$(doctor_status_of health_remote)"
    ')" || true
    expect "optional project check warns" contains "$out" "remote=warn"
    expect "warning-only report is HEALTHY WITH WARNINGS" contains "$out" "Result: HEALTHY WITH WARNINGS"
    expect "warnings do not fail the command" contains "$out" "exit=0"
    expect "warnings show their suggestion" contains "$out" "git remote add origin"
}

test_health_failure_report() {
    local dir="" out=""
    dir="$(make_healthy_project health-fail)"
    rmdir "$dir/node_modules"
    out="$(inproc "$dir" '
        C2_TEST_FAKE_GH=1
        export C2_SETUP_DEPS_ATTEMPTED=true
        doctor_run_all
        _c2_workflows_doctor_print_report false
        echo "exit=$(c2_doctor_exit_code)|deps=$(doctor_status_of health_dependencies)"
    ')" || true
    expect "a failed project check is recorded as a failure" contains "$out" "deps=fail"
    expect "a failed project check fails the command" contains "$out" "exit=1"
    expect "failure report says UNHEALTHY" contains "$out" "Result: UNHEALTHY"
}

test_skip_when_config_unusable() {
    local dir="" out=""
    dir="$(mkproj skip-health)"
    write_config "$dir" 'garbage\n'
    out="$(inproc "$dir" '
        C2_TEST_FAKE_GH=1
        doctor_run_all
        echo "valid=$(doctor_status_of config_valid)"
        echo "health=$(doctor_status_of health)|$(doctor_detail_of health)"
        echo "exit=$(c2_doctor_exit_code)"
    ')" || true
    expect "health checks are skipped when the configuration is unusable" \
        contains "$out" "health=skip|the project configuration is not usable"
    expect "the configuration failure is kept" contains "$out" "valid=fail"
    expect "the skip does not hide the failure" contains "$out" "exit=1"
}

test_mixed_results() {
    local out="" file="$C2_TEST_SANDBOX/mixed.txt"
    out="$(inproc "$C2_TEST_SANDBOX" '
        c2_doctor_reset
        c2_doctor_record S one ok   "Check one"   "fine"
        c2_doctor_record S two ok   "Check two"   "fine"
        c2_doctor_record S three warn "Check three" "meh" "why" "do this"
        c2_doctor_record S four fail "Check four" "bad" "why" "fix that"
        c2_doctor_record S five skip "Check five"
        _c2_workflows_doctor_print_report false
        echo "exit=$(c2_doctor_exit_code)|result=$(c2_doctor_result)|total=$(c2_doctor_total)"
        echo "---"
        c2_doctor_reset
        c2_doctor_record S a ok   "A"
        c2_doctor_record S b warn "B" "x"
        c2_doctor_record S c skip "C" "not needed"
        echo "warnskip exit=$(c2_doctor_exit_code)|result=$(c2_doctor_result)"
        c2_doctor_reset
        c2_doctor_record S a fail "A" "x"
        c2_doctor_record S b skip "B" "because A failed"
        echo "failskip exit=$(c2_doctor_exit_code)|result=$(c2_doctor_result)"
    ')" || true
    printf '%s\n' "$out" >"$file"
    expect "mixed report counts passed checks" bash -c 'grep -Eq "Passed +2" "$1"' _ "$file"
    expect "mixed report counts warnings" bash -c 'grep -Eq "Warnings +1" "$1"' _ "$file"
    expect "mixed report counts failures" bash -c 'grep -Eq "Failed +1" "$1"' _ "$file"
    expect "mixed report counts skips" bash -c 'grep -Eq "Skipped +1" "$1"' _ "$file"
    expect "mixed report exit status is 1" contains "$out" "exit=1|result=unhealthy|total=5"
    expect "a skip without a reason gets a default reason" contains "$out" "a prerequisite is not available"
    expect "warnings and skips alone exit 0" contains "$out" "warnskip exit=0|result=warnings"
    expect "a skip never erases a failure" contains "$out" "failskip exit=1|result=unhealthy"
    expect "failed and warned checks print their suggestions" \
        bash -c 'grep -q "do this" "$1" && grep -q "fix that" "$1"' _ "$file"
}

test_verbose_report() {
    local out=""
    out="$(inproc "$C2_TEST_SANDBOX" '
        c2_doctor_reset
        c2_doctor_record S ok1 ok "Fine check" "detail" "Explanation text." "A suggestion."
        _c2_workflows_doctor_print_report true
    ')" || true
    expect "verbose shows explanations" contains "$out" "Explanation text."
    expect "verbose shows suggestions for passing checks" contains "$out" "A suggestion."
    expect "verbose omits the --verbose hint" eq "${out/Run c2 doctor --verbose/}" "$out"
}

test_guard_records_internal_errors() {
    local out=""
    out="$(inproc "$C2_TEST_SANDBOX" '
        c2_doctor_reset
        _c2_doctor_check_broken() { return 1; }
        _c2_workflows_doctor_guard _c2_doctor_check_broken
        _c2_workflows_doctor_guard _c2_doctor_check_bash
        echo "internal=$(doctor_status_of internal_broken)|bash=$(doctor_status_of bash)|exit=$(c2_doctor_exit_code)"
    ')" || true
    expect "a broken check becomes a failure and the report continues" \
        contains "$out" "internal=fail|bash=ok|exit=1"
}

test_json_output() {
    local out="" tricky=""
    out="$(inproc "$C2_TEST_SANDBOX" '
        c2_doctor_reset
        ctl="$(printf "\001")"
        c2_doctor_record "SEC" id1 ok   "Name \"quoted\"" "back\\slash and tab	here"
        c2_doctor_record "SEC" id2 fail "Second" "line1
line2 ${ctl} end" "" "remedy"
        _c2_workflows_doctor_print_json
    ')" || true
    expect "JSON output is valid (quotes, backslashes, newlines, control characters)" json_valid "$out"
    expect "JSON carries the result" contains "$out" "\"result\": \"unhealthy\""
    expect "JSON carries the exit code" contains "$out" "\"exit_code\": 1"
    expect "JSON carries the summary" contains "$out" "\"summary\": {\"passed\": 1, \"warnings\": 0, \"failed\": 1, \"skipped\": 0}"
    expect "JSON escapes quotes" contains "$out" 'Name \"quoted\"'
}

# ==============================================================================
# END TO END
# ==============================================================================

test_e2e_help_and_usage() {
    local dir=""
    dir="$(mkproj e2e-usage)"
    run_c2_in "$dir" doctor --help
    expect "doctor --help succeeds" eq "$RC" "0"
    expect "doctor --help shows usage and options" contains "$OUT" "--json"
    run_c2_in "$dir" workflow doctor --help
    expect "workflow doctor --help is the same command" contains "$OUT" "Usage:"

    run_c2_in "$dir" doctor --bogus
    expect "unknown option exits 2" eq "$RC" "2"
    expect "unknown option is named" contains "$ERR" "Unknown option: --bogus"
    run_c2_in "$dir" doctor extra
    expect "positional arguments are rejected" eq "$RC" "2"
    if [[ ! -e "$dir/.c2" ]]; then
        assert_ok "help and usage errors never create configuration" 0
    else
        assert_ok "help and usage errors never create configuration" 1
    fi
}

test_e2e_bootstrap_missing_config() {
    local dir="" n=0
    dir="$(mkproj e2e-bootstrap)"
    run_c2_in "$dir" doctor
    if ((RC == 124)); then
        assert_ok "non-interactive doctor does not hang waiting for input" 1
    else
        assert_ok "non-interactive doctor does not hang waiting for input" 0
    fi
    expect "missing configuration is created and doctor continues (exit 0)" eq "$RC" "0"
    expect "configuration file was created" test -f "$dir/.c2/config"
    expect "report is printed after the bootstrap" contains "$OUT" "SUMMARY"
    expect "configuration is validated after bootstrap" contains "$OUT" "Configuration is valid"
    n="$(printf '%s\n%s\n' "$OUT" "$ERR" | grep -c 'has not been initialized' || true)"
    expect "bootstrap runs exactly once" eq "$n" "1"

    run_c2_in "$dir" doctor
    n="$(printf '%s\n%s\n' "$OUT" "$ERR" | grep -c 'has not been initialized' || true)"
    expect "valid configuration: no bootstrap, no prompts" eq "$n" "0"
    expect "valid configuration: doctor succeeds" eq "$RC" "0"
}

test_e2e_skip_bootstrap_reports_missing() {
    local dir=""
    dir="$(mkproj e2e-skipboot)"
    RC=0
    (cd "$dir" && C2_SKIP_INIT_BOOTSTRAP=true run_timeout bash "$ROOT/c2.sh" doctor </dev/null \
        >"$C2_TEST_SANDBOX/so" 2>"$C2_TEST_SANDBOX/se") || RC=$?
    OUT="$(<"$C2_TEST_SANDBOX/so")"
    expect "without bootstrap, a missing configuration is a failure" eq "$RC" "1"
    expect "the failure says how to fix it" contains "$OUT" "Run: c2 init"
    if [[ ! -e "$dir/.c2/config" ]]; then
        assert_ok "doctor itself never creates configuration" 0
    else
        assert_ok "doctor itself never creates configuration" 1
    fi
}

test_e2e_invalid_config_untouched() {
    local dir="" before="" after="" count=0
    dir="$(mkproj e2e-invalid)"
    write_config "$dir" 'broken\n'
    before="$(cksum <"$dir/.c2/config")"
    run_c2_in "$dir" doctor
    after="$(cksum <"$dir/.c2/config")"
    expect "invalid configuration: doctor still reports (exit 1)" eq "$RC" "1"
    expect "invalid configuration: result is UNHEALTHY" contains "$OUT" "Result: UNHEALTHY"
    expect "invalid configuration: reason is shown" contains "$OUT" "expected KEY=VALUE"
    expect "invalid configuration: recovery direction is given" contains "$OUT" "c2 init"
    expect "invalid configuration file is byte-for-byte unchanged" eq "$before" "$after"
    count="$(find "$dir/.c2" -type f | wc -l | tr -d ' ')"
    expect "no backup or temporary file is left behind" eq "$count" "1"
    expect "no duplicate 'unexpected command failed' noise" \
        eq "${ERR/unexpected command failed/}${OUT/unexpected command failed/}" "$ERR$OUT"
    count="$(printf '%s\n' "$OUT" | grep -c 'Configuration is valid' || true)"
    expect "the configuration failure is reported once" eq "$count" "1"

    local dir2=""
    dir2="$(mkproj e2e-unsupported)"
    write_config "$dir2" 'version=99\ninitialized=true\n'
    run_c2_in "$dir2" doctor
    expect "unsupported schema: exit 1" eq "$RC" "1"
    expect "unsupported schema: reported" contains "$OUT" "Unsupported configuration version: 99"
}

test_e2e_bootstrap_failure() {
    local dir=""
    dir="$(mkproj e2e-bootfail)"
    printf 'not a directory\n' >"$dir/.c2"
    run_c2_in "$dir" doctor
    expect "bootstrap failure stops doctor with the validation status (4)" eq "$RC" "4"
    if [[ "$OUT" != *SUMMARY* ]]; then
        assert_ok "no report is printed after a failed bootstrap" 0
    else
        assert_ok "no report is printed after a failed bootstrap" 1
    fi
}

test_bootstrap_cancelled() {
    local dir="" rc=0
    dir="$(mkproj e2e-cancel)"
    ROOT="$ROOT" D="$dir" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"
        c2_bootstrap
        source "$ROOT/lib/core/router.sh"
        cd "$D"
        c2_load_module init bootstrap
        c2_is_interactive() { return 0; }
        ASSUME_YES=false
        printf "3\n" | c2_init_router_bootstrap workflows doctor >/dev/null 2>&1
    ' && rc=0 || rc=$?
    expect "cancelled bootstrap returns the cancelled status (7)" eq "$rc" "7"
    if [[ ! -e "$dir/.c2/config" ]]; then
        assert_ok "cancelled bootstrap writes nothing" 0
    else
        assert_ok "cancelled bootstrap writes nothing" 1
    fi
}

test_e2e_not_a_repo() {
    local plain="$C2_TEST_SANDBOX/e2e-plain"
    mkdir -p "$plain"
    run_c2_in "$plain" doctor
    expect "outside a repository: exit 1" eq "$RC" "1"
    expect "outside a repository: says so" contains "$OUT" "not inside a Git repository"
    expect "outside a repository: environment is still checked" contains "$OUT" "Bash version"
    if [[ ! -e "$plain/.c2" ]]; then
        assert_ok "outside a repository nothing is created" 0
    else
        assert_ok "outside a repository nothing is created" 1
    fi
}

test_e2e_json() {
    local dir="" file="$C2_TEST_SANDBOX/json.txt"
    dir="$(mkproj e2e-json)"
    run_c2_in "$dir" doctor --json
    expect "JSON (with bootstrap) exits 0" eq "$RC" "0"
    expect "JSON stdout starts with an object" eq "${OUT:0:1}" "{"
    expect "JSON stdout is valid, bootstrap messages stay on stderr" json_valid "$OUT"
    expect "JSON has the checks array" contains "$OUT" "\"checks\": ["

    write_config "$dir" 'broken\n'
    run_c2_in "$dir" doctor --json
    expect "JSON reports failure with exit 1" eq "$RC" "1"
    expect "JSON with a failure is valid" json_valid "$OUT"
    expect "JSON matches the exit code" contains "$OUT" "\"exit_code\": 1"
}

test_e2e_verbose_and_secrets() {
    local dir=""
    dir="$(mkproj e2e-secret)"
    write_config "$dir" "$FULL_CONFIG"
    git -C "$dir" remote add origin https://user:s3cr3tT0ken@example.com/team/app.git
    run_c2_in "$dir" doctor --verbose
    expect "verbose explains checks" contains "$OUT" "C2 is written for Bash"
    expect "verbose omits the verbose hint" eq "${OUT/Run c2 doctor --verbose/}" "$OUT"
    expect "credentials in remote URLs are never printed" \
        eq "${OUT/s3cr3tT0ken/}${ERR/s3cr3tT0ken/}" "$OUT$ERR"
    expect "environment variables are not dumped" \
        eq "${OUT/HOME=/}" "$OUT"
    run_c2_in "$dir" doctor
    expect "default report hides credentials too" \
        eq "${OUT/s3cr3tT0ken/}${ERR/s3cr3tT0ken/}" "$OUT$ERR"
}

test_e2e_github_required_exit() {
    local dir=""
    dir="$(mkproj e2e-gh)"
    write_config "$dir" "$FULL_CONFIG"
    RC=0
    (cd "$dir" && C2_GITHUB_CLI_REQUIRED=true run_timeout bash "$ROOT/c2.sh" doctor </dev/null \
        >"$C2_TEST_SANDBOX/so" 2>"$C2_TEST_SANDBOX/se") || RC=$?
    if command -v gh >/dev/null 2>&1; then
        expect "GITHUB_CLI_REQUIRED=true with gh installed does not fail on gh" eq "$(grep -c 'GitHub CLI.*not installed' "$C2_TEST_SANDBOX/so" || true)" "0"
    else
        expect "GITHUB_CLI_REQUIRED=true without gh fails the command" eq "$RC" "1"
    fi
}

test_e2e_read_only() {
    local dir="" before="" after="" head_before="" head_after="" cfg_before="" cfg_after=""
    dir="$(mkproj e2e-readonly)"
    write_config "$dir" "$FULL_CONFIG"
    # A project that would do something visible if doctor ever ran its scripts.
    printf '{"name":"t","scripts":{"postinstall":"touch EXECUTED","start":"touch STARTED"}}\n' >"$dir/package.json"
    printf 'SECRET=1\n' >"$dir/.env"
    printf 'node_modules\n' >"$dir/.gitignore"
    printf 'FROM scratch\n' >"$dir/Dockerfile"
    printf 'services: {}\n' >"$dir/docker-compose.yml"
    git -C "$dir" add -A
    git -C "$dir" commit -q -m "fixture"
    snapshot() { (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | xargs cksum); }
    before="$(snapshot "$dir")"
    head_before="$(git -C "$dir" rev-parse HEAD)"
    cfg_before="$(git -C "$dir" config --local --list)"

    run_c2_in "$dir" doctor
    run_c2_in "$dir" doctor --verbose
    run_c2_in "$dir" doctor --json

    after="$(snapshot "$dir")"
    head_after="$(git -C "$dir" rev-parse HEAD)"
    cfg_after="$(git -C "$dir" config --local --list)"
    expect "no project file was created, changed or removed" eq "$before" "$after"
    expect "project scripts were not executed" test ! -e "$dir/EXECUTED" -a ! -e "$dir/STARTED"
    expect "HEAD is unchanged" eq "$head_before" "$head_after"
    expect "Git configuration is unchanged" eq "$cfg_before" "$cfg_after"
    expect "nothing is staged or modified" eq "$(git -C "$dir" status --porcelain)" ""
    expect ".env and .gitignore are unchanged (part of the snapshot)" contains "$after" ".env"
}

# ==============================================================================
# REPOSITORY CHECKS
# ==============================================================================

# repo_checks <dir> [full] [script before the checks]; prints "id=status|detail|remedy"
repo_checks() {
    inproc "$1" "${3:-}"'
        c2_doctor_reset
        _c2_doctor_check_repository
        _c2_doctor_check_repository_state "$C2_DOCTOR_ROOT" '"${2:-false}"'
        for i in "${!_C2_DOCTOR_ID[@]}"; do
            printf "%s=%s|%s|%s\n" "${_C2_DOCTOR_ID[$i]}" "${_C2_DOCTOR_STATUS[$i]}" \
                "${_C2_DOCTOR_DETAIL[$i]}" "${_C2_DOCTOR_REMEDY[$i]}"
        done
    '
}

with_remote() {
    local dir=""
    dir="$(mkproj "$1")"
    git init -q --bare "$dir.git"
    git -C "$dir" remote add origin "$dir.git"
    git -C "$dir" push -q -u origin main 2>/dev/null
    printf '%s' "$dir"
}

test_identity() {
    local out="" script='
        c2_doctor_reset; _c2_doctor_check_identity
        printf "%s|%s|%s\n" "$(doctor_status_of identity)" "$(doctor_detail_of identity)" "${_C2_DOCTOR_REMEDY[0]}"'
    out="$(inproc "$C2_TEST_SANDBOX" "$script")" || true
    expect "identity set" contains "$out" "ok|user.name and user.email are set|"
    expect "the name and email are not printed" eq "${out/c2-test@/}" "$out"
    : >"$C2_TEST_SANDBOX/empty.gitconfig"
    out="$(inproc "$C2_TEST_SANDBOX" '
        export GIT_CONFIG_GLOBAL="$D/empty.gitconfig"
        unset EMAIL GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL'"$script")" || true
    expect "missing identity warns and names both keys" contains "$out" "warn|not set: user.name user.email|"
    expect "missing identity suggests the command" contains "$out" "c2 git-config set --global user.email"
}

test_upstream() {
    local dir="" out=""
    dir="$(with_remote up)"
    git -C "$dir" commit -q --allow-empty -m two
    out="$(repo_checks "$dir")" || true
    expect "upstream ok with counts" contains "$out" "upstream=ok|origin/main (ahead 1, behind 0)|"
    git -C "$dir" switch -q -c feature
    out="$(repo_checks "$dir")" || true
    expect "no upstream warns with the push command" \
        contains "$out" "upstream=warn|feature has no upstream|Run: c2 push -u origin feature"
    git -C "$dir" push -q -u origin feature 2>/dev/null
    git -C "$dir" update-ref -d refs/remotes/origin/feature
    out="$(repo_checks "$dir")" || true
    expect "gone upstream warns" contains "$out" "upstream=warn|the upstream of feature is gone"
    git -C "$dir" switch -q --detach
    out="$(repo_checks "$dir")" || true
    expect "detached HEAD skips upstream" contains "$out" "upstream=skip|HEAD is detached|"
    out="$(repo_checks "$(mkproj up-none)")" || true
    expect "no remote skips upstream" contains "$out" "upstream=skip|no remote is configured|"
    git init -q "$C2_TEST_SANDBOX/up-empty"
    out="$(repo_checks "$C2_TEST_SANDBOX/up-empty")" || true
    expect "no commits skips upstream" contains "$out" "upstream=skip|there are no commits yet|"
}

test_operation() {
    local dir="" out=""
    dir="$(mkproj op)"
    out="$(repo_checks "$dir")" || true
    expect "no operation" contains "$out" "operation=ok|none|"
    git -C "$dir" switch -q -c other
    printf 'a\n' >"$dir/README.md"
    git -C "$dir" commit -q -am a
    git -C "$dir" switch -q main
    printf 'b\n' >"$dir/README.md"
    git -C "$dir" commit -q -am b
    git -C "$dir" merge other >/dev/null 2>&1 || true
    out="$(repo_checks "$dir")" || true
    expect "a conflicted merge warns" \
        contains "$out" "operation=warn|merge; 1 conflicted file(s)|Run: c2 merge continue (or: c2 merge abort)"
    git -C "$dir" merge --abort
    git -C "$dir" bisect start >/dev/null 2>&1
    out="$(repo_checks "$dir")" || true
    expect "a bisect warns" contains "$out" "operation=warn|bisect|Run: c2 bisect reset"
}

test_remote_configured() {
    local dir="" out=""
    dir="$(mkproj rem-none)"
    out="$(repo_checks "$dir")" || true
    expect "no remote warns" contains "$out" "remote=warn|no remote|Run: c2 remote add origin <url>"
    write_config "$dir" "$VALID_CONFIG"
    out="$(inproc "$dir" 'doctor_run_all
        echo "h=$(doctor_status_of health_remote) r=$(doctor_status_of remote)"')" || true
    expect "a missing remote is warned about once" contains "$out" "h=warn r=skip"
    git -C "$dir" remote add upstream "$dir"
    out="$(repo_checks "$dir")" || true
    expect "a remote is listed by name" contains "$out" "remote=ok|upstream|"
}

test_remote_reachable() {
    local dir="" out=""
    dir="$(with_remote reach)"
    out="$(repo_checks "$dir")" || true
    expect "no network without --full" contains "$out" "remote_reachable=skip|needs c2 doctor --full|"
    out="$(repo_checks "$dir" true)" || true
    expect "local remote is reachable" contains "$out" "remote_reachable=ok|1 of 1|"
    git -C "$dir" remote add gone "file://user:s3cr3t@/no/such/repo"
    out="$(repo_checks "$dir" true)" || true
    expect "unreachable remote warns by name" \
        contains "$out" "remote_reachable=warn|unreachable: gone|Check the URL, your network and your access. Run: c2 remote health gone"
    expect "the URL and its password are not printed" eq "${out/s3cr3t/}" "$out"
}

test_remote_probe_never_hangs() {
    local dir="" out="" fake="$C2_TEST_SANDBOX/slow-ssh"
    dir="$(mkproj reach-slow)"
    git -C "$dir" remote add origin ssh://example.invalid/repo.git
    cat >"$fake" <<'SH'
#!/bin/sh
echo "$$ prompt=$GIT_TERMINAL_PROMPT args=$*" >>"$FAKE_SSH_LOG"
exec sleep 60
SH
    chmod +x "$fake"
    local start=$SECONDS
    out="$(FAKE_SSH_LOG="$C2_TEST_SANDBOX/ssh.log" GIT_SSH_COMMAND="$fake" \
        repo_checks "$dir" true 'C2_DOCTOR_NET_TIMEOUT=2
')" || true
    expect "a remote that does not answer is stopped" contains "$out" "unreachable: origin (no answer in 2s)"
    expect "the time limit is applied" test $((SECONDS - start)) -lt 30
    out="$(<"$C2_TEST_SANDBOX/ssh.log")"
    expect "ssh cannot prompt" contains "$out" "-oBatchMode=yes"
    expect "git cannot prompt" contains "$out" "prompt=0"
    sleep 1
    local pid="${out%% *}" alive=no
    if kill -0 "$pid" 2>/dev/null; then alive=yes; fi
    expect "the ssh process is stopped too" eq "$alive" "no"
}

test_lfs_check() {
    local dir="" out="" fake="$C2_TEST_SANDBOX/fakebin"
    mkdir -p "$fake"
    cp "$ROOT/tests/lfs/fake-lfs" "$fake/git-lfs"
    chmod +x "$fake/git-lfs"
    dir="$(mkproj lfs)"
    export FAKE_LFS_LOG="$C2_TEST_SANDBOX/lfs.log" FAKE_LFS_MISSING=""
    out="$(repo_checks "$dir")" || true
    expect "LFS not used is fine" contains "$out" "lfs=ok|not used by this repository|"
    mkdir "$dir/assets"
    printf '# *.x filter=lfs\n*.bin filter=lfs diff=lfs merge=lfs -text\n' >"$dir/assets/.gitattributes"
    git -C "$dir" add assets
    out="$(PATH="$fake:$PATH" FAKE_LFS_MISSING=yes repo_checks "$dir")" || true
    expect "LFS used but not installed fails" contains "$out" "lfs=fail|used by this repository, but git-lfs is not installed|"
    out="$(PATH="$fake:$PATH" repo_checks "$dir")" || true
    expect "LFS not set up warns" contains "$out" "lfs=warn|installed but not set up, so large files go into Git|Run: c2 lfs install"
    git -C "$dir" config filter.lfs.clean "git-lfs clean -- %f"
    out="$(PATH="$fake:$PATH" repo_checks "$dir")" || true
    expect "no pre-push hook warns" contains "$out" "lfs=warn|no pre-push hook"
    printf '#!/bin/sh\nexit 0\n' >"$dir/.git/hooks/pre-push"
    chmod +x "$dir/.git/hooks/pre-push"
    out="$(PATH="$fake:$PATH" repo_checks "$dir")" || true
    expect "a hook that does not upload warns" contains "$out" "lfs=warn|the pre-push hook does not upload LFS files|"
    expect "somebody else's hook: the upload command is offered" contains "$out" "c2 lfs sync --push"
    mkdir "$dir/.githooks"
    cp "$ROOT/templates/hooks/pre-push" "$dir/.githooks/pre-push"
    chmod +x "$dir/.githooks/pre-push"
    git -C "$dir" config core.hooksPath .githooks
    out="$(PATH="$fake:$PATH" repo_checks "$dir/assets")" || true
    expect "C2's hook in core.hooksPath uploads (from a subfolder)" contains "$out" "lfs=ok|set up, pre-push hook uploads files|"
}

test_hooks_check() {
    local dir="" out=""
    dir="$(mkproj hooks)"
    out="$(repo_checks "$dir")" || true
    expect "no hooks is fine" contains "$out" "hooks=ok|none installed|Optional: c2 hooks install --all"
    cp "$ROOT/templates/hooks/pre-commit" "$dir/.git/hooks/pre-commit"
    chmod +x "$dir/.git/hooks/pre-commit"
    printf '#!/bin/sh\n' >"$dir/.git/hooks/commit-msg.disabled"
    out="$(repo_checks "$dir")" || true
    expect "C2 hooks and disabled hooks are listed" contains "$out" "hooks=ok|pre-commit (c2); disabled: commit-msg|"
    chmod -x "$dir/.git/hooks/pre-commit"
    out="$(repo_checks "$dir")" || true
    expect "a hook that is not executable warns" contains "$out" "hooks=warn|not executable, so Git ignores: pre-commit|Run: chmod +x "
}

test_integrity_size_and_large_files() {
    local dir="" out="" blob=""
    dir="$(mkproj health)"
    out="$(repo_checks "$dir")" || true
    expect "fsck only with --full" contains "$out" "integrity=skip|needs c2 doctor --full|"
    expect "large file scan only with --full" contains "$out" "large_files=skip|needs c2 doctor --full|"
    expect "size is always checked" contains "$out" "size=ok|"
    out="$(repo_checks "$dir" false 'C2_DOCTOR_MAX_REPO_KIB=0
')" || true
    expect "a repository over the limit warns" contains "$out" "size=warn|"
    expect "the size warning names real commands" contains "$out" "c2 maintenance repository-size"
    out="$(repo_checks "$dir" true)" || true
    expect "healthy repository passes fsck" contains "$out" "integrity=ok|"
    expect "no large files" contains "$out" "large_files=ok|none over 10 MB|"

    head -c 2000000 /dev/zero >"$dir/big file.bin"
    git -C "$dir" add -A
    git -C "$dir" commit -q -m big
    git -C "$dir" rm -q "big file.bin"
    git -C "$dir" commit -q -m gone
    git -C "$dir" config c2.maxFileSizeMB 1
    out="$(repo_checks "$dir" true)" || true
    expect "a large file in history warns" \
        contains "$out" "large_files=warn|1 over 1 MB in history, largest: big file.bin (1.9 MB)|"
    git -C "$dir" config remote.origin.promisor true
    out="$(repo_checks "$dir" true)" || true
    expect "a partial clone is not scanned" contains "$out" "large_files=skip|this is a partial clone|"

    blob="$(git -C "$dir" rev-parse HEAD:README.md)"
    rm -f "$dir/.git/objects/${blob:0:2}/${blob:2}"
    out="$(repo_checks "$dir" true)" || true
    expect "a missing object fails" contains "$out" "integrity=fail|git fsck reported problems|Run: c2 maintenance fsck --full"
}

test_e2e_full_read_only() {
    local dir="" plain="$C2_TEST_SANDBOX/full-plain" before="" after=""
    dir="$(with_remote e2e-full)"
    write_config "$dir" "$FULL_CONFIG"
    printf '*.bin filter=lfs diff=lfs merge=lfs -text\n' >"$dir/.gitattributes"
    all_files() { find "$dir" "$dir.git" "$C2_TEST_SANDBOX/gitconfig" -type f -print | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done; }
    before="$(all_files)"
    run_c2_in "$dir" doctor
    expect "default doctor does not contact the remote" contains "$OUT" "needs c2 doctor --full"
    run_c2_in "$dir" doctor --full
    expect "--full checks the remote" contains "$OUT" "1 of 1"
    run_c2_in "$dir" doctor --full --json
    expect "--full JSON is valid" json_valid "$OUT"
    expect "JSON lists the new checks" contains "$OUT" "\"id\": \"integrity\", \"section\": \"REPOSITORY\""
    after="$(all_files)"
    expect "nothing in the repository, remote or Git config is modified" eq "$before" "$after"

    mkdir -p "$plain"
    run_c2_in "$plain" doctor --full
    expect "outside a repository the repository checks are skipped" contains "$OUT" "Repository checks"
    expect "outside a repository nothing new fails" contains "$OUT" "Failed               1"
}

# --- run ---------------------------------------------------------------------
# C2_TEST_ONLY=json runs only the tests whose name contains "json".
run_test() {
    if [[ -z "${C2_TEST_ONLY:-}" || "$1" == *"$C2_TEST_ONLY"* ]]; then
        "$1"
    fi
}

run_test test_bash_version
run_test test_bash_startup_check
run_test test_git_checks
run_test test_utilities
run_test test_github_cli
run_test test_config_states
run_test test_config_never_sourced
run_test test_project_checks_skip_without_repo
run_test test_all_pass_report
run_test test_warning_only_report
run_test test_health_failure_report
run_test test_skip_when_config_unusable
run_test test_mixed_results
run_test test_verbose_report
run_test test_guard_records_internal_errors
run_test test_json_output
run_test test_e2e_help_and_usage
run_test test_e2e_bootstrap_missing_config
run_test test_e2e_skip_bootstrap_reports_missing
run_test test_e2e_invalid_config_untouched
run_test test_e2e_bootstrap_failure
run_test test_bootstrap_cancelled
run_test test_e2e_not_a_repo
run_test test_e2e_json
run_test test_e2e_verbose_and_secrets
run_test test_e2e_github_required_exit
run_test test_e2e_read_only
run_test test_identity
run_test test_upstream
run_test test_operation
run_test test_remote_configured
run_test test_remote_reachable
run_test test_remote_probe_never_hangs
run_test test_lfs_check
run_test test_hooks_check
run_test test_integrity_size_and_large_files
run_test test_e2e_full_read_only

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
