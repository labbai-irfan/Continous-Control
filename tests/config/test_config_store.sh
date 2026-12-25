#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/config/test_config_store.sh — .c2/config persistence and validation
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

test_store_roundtrip_multivalue() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        git -C \"\$d\" init -q
        c2_load_module config store
        c2_project_profile_reset
        c2_project_profile_set type_id node
        c2_project_profile_set runtime 'Node.js'
        c2_project_profile_set language 'TypeScript, JavaScript'
        c2_project_profile_set framework 'React, Express'
        c2_project_profile_set package_manager pnpm
        c2_project_profile_set confidence 96
        c2_config_store_write_profile \"\$d\"
        grep -q 'languages=TypeScript, JavaScript' \"\$d/.c2/config\"
        grep -q 'frameworks=React, Express' \"\$d/.c2/config\"
        grep -q 'package_managers=pnpm' \"\$d/.c2/config\"
        c2_project_profile_reset
        c2_config_store_hydrate_profile \"\$d\"
        [[ \$(c2_project_profile_get package_manager) == pnpm ]]
        [[ \$(c2_project_profile_get confidence) == 96 ]]
    "
    assert_ok "multi-value profile round-trip" $?
}

test_store_rejects_malformed() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        mkdir -p \"\$d/.c2\"
        printf 'not a valid line\n' > \"\$d/.c2/config\"
        c2_load_module config store
        c2_config_store_validate \"\$d\" >/dev/null 2>&1
    " && rc=0 || rc=$?
    if ((rc != 0)); then
        assert_ok "malformed config rejected" 0
    else
        assert_ok "malformed config rejected" 1
    fi
}

test_store_rejects_unsupported_version() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        mkdir -p \"\$d/.c2\"
        cat > \"\$d/.c2/config\" <<'EOF'
version=99
initialized=true
type_id=generic
confidence=50
EOF
        c2_load_module config state
        [[ \$(c2_config_state \"\$d\") == unsupported ]]
    "
    assert_ok "unsupported version detected" $?
}

test_store_no_source_execution() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        mkdir -p \"\$d/.c2\"
        printf 'initialized=true\nversion=2\ntype_id=\$(touch \"%s/.pwned\")\nconfidence=10\n' \"\$d\" > \"\$d/.c2/config\"
        c2_load_module config store
        c2_config_store_get \"\$d\" type_id >/dev/null
        [[ ! -f \"\$d/.pwned\" ]]
    "
    assert_ok "config values are data not shell code" $?
}

test_store_duplicate_key() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        mkdir -p \"\$d/.c2\"
        cat > \"\$d/.c2/config\" <<'EOF'
version=2
initialized=true
version=2
type_id=generic
confidence=10
EOF
        c2_load_module config store
        c2_config_store_validate \"\$d\" >/dev/null 2>&1
    " && rc=0 || rc=$?
    if ((rc != 0)); then
        assert_ok "duplicate keys rejected" 0
    else
        assert_ok "duplicate keys rejected" 1
    fi
}

test_store_bad_confidence() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        mkdir -p \"\$d/.c2\"
        printf 'version=2\ninitialized=true\ntype_id=generic\nconfidence=140\n' > \"\$d/.c2/config\"
        c2_load_module config store
        c2_config_store_validate \"\$d\" >/dev/null 2>&1
    " && rc=0 || rc=$?
    if ((rc != 0)); then
        assert_ok "confidence above 100 rejected" 0
    else
        assert_ok "confidence above 100 rejected" 1
    fi
}

test_store_bad_list() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        mkdir -p \"\$d/.c2\"
        printf 'version=2\ninitialized=true\ntype_id=node\nconfidence=10\nframeworks=React,,Express\n' > \"\$d/.c2/config\"
        c2_load_module config store
        c2_config_store_validate \"\$d\" >/dev/null 2>&1
    " && rc=0 || rc=$?
    if ((rc != 0)); then
        assert_ok "empty list entries rejected" 0
    else
        assert_ok "empty list entries rejected" 1
    fi
}

test_store_preserves_on_invalid_write() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        git -C \"\$d\" init -q
        c2_load_module config store
        c2_project_profile_reset
        c2_project_profile_set type_id node
        c2_project_profile_set framework 'React, Express'
        c2_project_profile_set confidence 40
        c2_config_store_write_profile \"\$d\"
        cp \"\$d/.c2/config\" \"\$d/.c2/config.good\"
        c2_project_profile_set confidence 'not-a-number'
        wrote=0
        c2_config_store_write_profile \"\$d\" && wrote=1 || wrote=0
        [[ \"\$wrote\" -eq 0 ]]
        cmp -s \"\$d/.c2/config\" \"\$d/.c2/config.good\"
    " && rc=0 || rc=$?
    assert_ok "failed write keeps the previous configuration" "$rc"
}

test_store_deterministic_fields() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        c2_load_module config store
        c2_project_profile_reset
        c2_project_profile_set type_id node
        c2_project_profile_set runtime 'Node.js'
        c2_project_profile_set language 'TypeScript, JavaScript'
        c2_project_profile_set platform 'Web'
        c2_project_profile_set environment_file '.env.example'
        c2_project_profile_set confidence 80
        c2_config_store_write_profile \"\$d\"
        c2_project_profile_reset
        c2_config_store_hydrate_profile \"\$d\"
        [[ \$(c2_project_profile_get platform) == Web ]]
        [[ \$(c2_project_profile_get environment_file) == .env.example ]]
        [[ \$(c2_project_profile_get language) == 'TypeScript, JavaScript' ]]
        grep -q '^version=2' \"\$d/.c2/config\"
        grep -q '^platform=Web' \"\$d/.c2/config\"
    "
    assert_ok "platform and environment survive a round trip" $?
}

test_store_symlink_refused() {
    bash --norc --noprofile -c "
        set -e
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        d=\$(mktemp -d)
        mkdir -p \"\$d/.c2\" \"\$d/real\"
        printf 'version=2\ninitialized=true\ntype_id=generic\nconfidence=1\n' > \"\$d/real/config\"
        ln -s \"\$d/real/config\" \"\$d/.c2/config\"
        if [[ ! -L \"\$d/.c2/config\" ]]; then
            echo 'symlink not supported on this filesystem'
            exit 0
        fi
        c2_load_module config store
        c2_project_profile_reset
        c2_project_profile_set type_id node
        c2_project_profile_set confidence 20
        wrote=0
        c2_config_store_write_profile \"\$d\" && wrote=1 || wrote=0
        [[ \"\$wrote\" -eq 0 ]]
        grep -q 'type_id=generic' \"\$d/real/config\"
    " && rc=0 || rc=$?
    assert_ok "symlink config is not overwritten" "$rc"
}

# A configured repository with one extra raw line in .c2/config.
_make_configured() {
    local dir="$1"
    c2_test_make_repo "$dir"
    mkdir -p "$dir/.c2"
    printf 'version=2\ninitialized=true\ntype_id=generic\nconfidence=1\nframeworks=%s\n' "${2:-React}" \
        >"$dir/.c2/config"
}

test_store_rewrite_keeps_mode() {
    local dir="$C2_TEST_SANDBOX/mode" before="" rc=0
    _make_configured "$dir"
    chmod 600 "$dir/.c2/config"
    before="$(ls -l "$dir/.c2/config" | cut -c1-10)"
    if [[ "$before" != -rw------- ]]; then
        return 0 # chmod has no effect here
    fi
    (
        # BSD chmod: no --reference.
        chmod() { [[ "$1" != --reference* ]] || return 1; command chmod "$@"; }
        export -f chmod
        cd "$dir" && "$ROOT/c2.sh" config set framework Vue >/dev/null 2>&1
    ) || rc=$?
    assert_ok "config set succeeds" "$rc"
    [[ "$(ls -l "$dir/.c2/config" | cut -c1-10)" == "$before" ]] && rc=0 || rc=1
    assert_ok "rewriting .c2/config keeps mode 0600" "$rc"
}

test_store_output_escapes_controls() {
    local dir="$C2_TEST_SANDBOX/escape" out="" rc=0 cmd=""
    _make_configured "$dir" $'evil\x1b]0;owned\x07'
    for cmd in show "get frameworks"; do
        rc=0
        # shellcheck disable=SC2086
        out="$(cd "$dir" && "$ROOT/c2.sh" --no-color config $cmd 2>&1)" || rc=$?
        [[ $rc -eq 0 && "$out" == *'evil\x1b'* && "$out" != *$'\x1b'* && "$out" != *$'\x07'* ]] && rc=0 || rc=1
        assert_ok "config $cmd does not print raw escape sequences" "$rc"
    done
    printf 'version=\x1b[2J\ninitialized=true\n' >"$dir/.c2/config"
    out="$(cd "$dir" && "$ROOT/c2.sh" --no-color config validate 2>&1)" || true
    [[ "$out" != *$'\x1b'* ]] && rc=0 || rc=1
    assert_ok "validation errors do not print raw escape sequences" "$rc"
}

test_store_set_dry_run() {
    local dir="$C2_TEST_SANDBOX/set-dry" rc=0
    _make_configured "$dir"
    cp "$dir/.c2/config" "$dir/before"
    (cd "$dir" && "$ROOT/c2.sh" --dry-run config set framework Vue >/dev/null 2>&1) || rc=$?
    assert_ok "config set --dry-run exits 0" "$rc"
    rc=0
    cmp -s "$dir/before" "$dir/.c2/config" || rc=1
    assert_ok "config set --dry-run writes nothing" "$rc"
}

# $1 = stand-in that makes one step of the save fail.
_write_with_failure() {
    local dir="$1" stub="$2"
    _make_configured "$dir"
    cp "$dir/.c2/config" "$dir/before"
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module config store
        c2_config_store_hydrate_profile '$dir'
        c2_project_profile_set platform Web
        $stub
        rc=0
        c2_config_store_write_profile '$dir' >/dev/null 2>&1 || rc=\$?
        ((rc != 0))
    " && cmp -s "$dir/before" "$dir/.c2/config"
}

test_store_reports_failed_save() {
    local rc=0
    _write_with_failure "$C2_TEST_SANDBOX/verify" \
        'c2_config_store_verify_written() { return 1; }' || rc=1
    assert_ok "failed verification is reported and the old file restored" "$rc"
    rc=0
    _write_with_failure "$C2_TEST_SANDBOX/short" \
        'printf() { [[ "$1" != "%s=%s\\n" || "${2:-}" != platform ]] || return 1; builtin printf "$@"; }' || rc=1
    assert_ok "a failed line write does not replace the file" "$rc"
}

test_store_roundtrip_multivalue
test_store_rejects_malformed
test_store_rejects_unsupported_version
test_store_no_source_execution
test_store_duplicate_key
test_store_bad_confidence
test_store_bad_list
test_store_preserves_on_invalid_write
test_store_deterministic_fields
test_store_symlink_refused
test_store_rewrite_keeps_mode
test_store_output_escapes_controls
test_store_set_dry_run
test_store_reports_failed_save

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
