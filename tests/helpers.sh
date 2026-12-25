#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/helpers.sh
# ==============================================================================
if [[ -n "${_C2_TEST_HELPERS_LOADED:-}" ]]; then return 0; fi
_C2_TEST_HELPERS_LOADED=1

C2_TEST_SANDBOX=""

# Git Bash on Windows: no permission bits, no * ? : in file names, and "ln -s"
# makes a copy.
C2_TEST_WINDOWS=false
case "${OSTYPE:-}" in msys* | cygwin*) C2_TEST_WINDOWS=true ;; esac

c2_test_setup() {
    C2_TEST_SANDBOX="$(mktemp -d)"
    export HOME="$C2_TEST_SANDBOX/home"
    export XDG_CONFIG_HOME="$C2_TEST_SANDBOX/config"
    export GIT_CONFIG_GLOBAL="$C2_TEST_SANDBOX/gitconfig"
    export GIT_CONFIG_NOSYSTEM=1
    export GIT_TERMINAL_PROMPT=0
    mkdir -p "$HOME"
    git config --global user.email "c2-test@example.com"
    git config --global user.name "C2 Test"
    git config --global init.defaultBranch main
    # Git tidies up after a commit in a background process, which can still be busy
    # when the next test command starts. Let it finish first.
    git config --global maintenance.autoDetach false
    git config --global gc.autoDetach false
}

c2_test_teardown() {
    [[ -n "${C2_TEST_SANDBOX:-}" ]] && rm -rf "$C2_TEST_SANDBOX"
    C2_TEST_SANDBOX=""
}

c2_test_make_repo() {
    local dir="${1:-}"
    [[ -n "$dir" ]] || return 1
    git init "$dir" >/dev/null 2>&1
    printf 'init\n' >"$dir/README.md"
    git -C "$dir" add README.md
    git -C "$dir" commit -m "init" >/dev/null 2>&1
}

c2_test_assert_eq() {
    local exp="${1:-}" got="${2:-}" msg="${3:-assert_eq}"
    if [[ "$exp" == "$got" ]]; then
        return 0
    fi
    echo "FAIL: $msg (expected '$exp', got '$got')" >&2
    return 1
}
