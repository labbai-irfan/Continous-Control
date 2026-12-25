#!/usr/bin/env bash
# ==============================================================================
# C2 — tests/clone/test_clone.sh
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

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

assert_eq() {
    local exp="${1:-}" got="${2:-}" msg="${3:-}"
    if [[ "$exp" == "$got" ]]; then
        ((_pass++)) || true
        return 0
    fi
    echo "FAIL: $msg (expected '$exp', got '$got')" >&2
    ((_fail++)) || true
    return 1
}

# Sandboxed HOME and Git configuration for the tests below.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/home" "$TMP/tmp" "$TMP/projects"
export CLONE_PROJECTS_DIR="$TMP/projects"
export HOME="$TMP/home" GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=T GIT_AUTHOR_EMAIL=t@t.invalid GIT_COMMITTER_NAME=T GIT_COMMITTER_EMAIL=t@t.invalid
git config --file "$GIT_CONFIG_GLOBAL" init.defaultBranch main

# A bare repository with one commit on main. $1 - path
make_remote() {
    local bare="$1" wt="$1.wt"
    git init -q --bare "$bare"
    git init -q "$wt"
    echo hi >"$wt/README"
    git -C "$wt" add README
    git -C "$wt" commit -q -m init
    git -C "$wt" push -q "$bare" HEAD:refs/heads/main
}

# Runs c2 with no terminal. It is killed after 20 s, so that a hang fails the
# test instead of stopping the suite (macOS has no `timeout`). Sets RC and OUT.
# The loop it guards against is inside one shell, so killing that shell is enough.
run_c2() {
    local pid="" watcher=""
    (cd "$TMP" && echo "$BASHPID" >"$TMP/c2.pid" && exec bash "$ROOT/c2.sh" "$@" </dev/null >"$TMP/out" 2>&1) &
    pid=$!
    (
        for ((i = 0; i < 200; i++)); do
            kill -0 "$pid" 2>/dev/null || exit 0
            sleep 0.1
        done
        kill -9 "$pid" 2>/dev/null
    ) >/dev/null 2>&1 &
    watcher=$!
    RC=0
    wait "$pid" 2>/dev/null || RC=$?
    wait "$watcher" 2>/dev/null || true
    OUT="$(head -c 20000 "$TMP/out")"
}

# $1 - message, $2 - expected exit code, $3 - text the output must contain
expect() {
    if [[ "$RC" == "$2" && "$OUT" == *"${3:-}"* ]]; then
        assert_ok "$1" 0
    else
        printf '%s\n' "$OUT" | tail -n 15 >&2
        assert_ok "$1 (rc=$RC, wanted $2)" 1 || true
    fi
}

branch_of() { git -C "$1" symbolic-ref --short -q HEAD || echo DETACHED; }

test_default_branch_without_option() {
    make_remote "$TMP/def.git"
    run_c2 -y clone "file://$TMP/def.git" "$TMP/def"
    expect "clone without --branch" 0 "C2 READY"
    assert_eq main "$(branch_of "$TMP/def")" "default branch checked out" || true
}

test_detached_unborn_and_missing_head() {
    make_remote "$TMP/det.git"
    git -C "$TMP/det.git.wt" commit -q --allow-empty -m second
    git -C "$TMP/det.git.wt" push -q "$TMP/det.git" HEAD:refs/heads/main
    git -C "$TMP/det.git.wt" rev-parse HEAD~1 >"$TMP/det.git/HEAD"
    run_c2 -y clone "file://$TMP/det.git" "$TMP/det"
    expect "clone with a detached remote HEAD" 0 "C2 READY"
    assert_eq DETACHED "$(branch_of "$TMP/det")" "stays detached, as git does" || true

    git -c init.defaultBranch=trunk init -q --bare "$TMP/empty.git"
    run_c2 -y clone "file://$TMP/empty.git" "$TMP/empty"
    expect "clone an empty repository" 0 "Nothing was checked out"
    git clone -q "file://$TMP/empty.git" "$TMP/empty.ref" 2>/dev/null
    assert_eq "$(branch_of "$TMP/empty.ref")" "$(branch_of "$TMP/empty")" "same unborn branch as git" || true

    make_remote "$TMP/gone.git"
    echo "ref: refs/heads/nothere" >"$TMP/gone.git/HEAD"
    run_c2 -y clone "file://$TMP/gone.git" "$TMP/gone"
    expect "clone with HEAD naming a missing branch" 0 "Nothing was checked out"
}

test_options_in_any_position() {
    make_remote "$TMP/opt.git"
    run_c2 --yes clone "file://$TMP/opt.git" --branch main
    expect "URL then --branch, no directory" 0 "C2 READY"
    run_c2 --yes clone --branch main "file://$TMP/opt.git" "$TMP/o2"
    expect "--branch before the URL" 0 "C2 READY"
    run_c2 --yes clone "file://$TMP/opt.git" --path "$TMP/o3"
    expect "URL then --path" 0 "C2 READY"
    run_c2 --yes clone "file://$TMP/opt.git" --depth 1
    expect "destination left to default with --depth" 7 "Destination is not available"
    run_c2 --yes clone "file://$TMP/opt.git" --depth 1 "$TMP/o4"
    expect "--depth between URL and directory" 0 "C2 READY"
    assert_eq true "$(git -C "$TMP/o4" rev-parse --is-shallow-repository 2>/dev/null)" "shallow" || true
    run_c2 --yes clone "file://$TMP/opt.git" -- -dash
    expect "directory starting with a dash" 0 "C2 READY"
}

test_missing_option_value() {
    local opt=""
    for opt in --branch --path --depth --type; do
        run_c2 --yes clone "file://$TMP/x.git" "$opt"
        expect "$opt without a value" 2 "Missing value for $opt"
    done
    run_c2 --yes clone "file://$TMP/x.git" --branch --setup
    expect "--branch followed by another option" 2 "Missing value for --branch"

    # The workflow is also an entry point of its own.
    cat >"$TMP/wf.sh" <<SH
source '$ROOT/lib/core/common.sh'
c2_bootstrap
c2_load_module clone workflow
c2_clone_workflow_cli file:///x --branch
SH
    run_script "$TMP/wf.sh"
    expect "workflow: --branch without a value" 2 "Missing value for --branch"
}

# Like run_c2, for a script.
run_script() {
    local pid="" watcher=""
    bash --norc --noprofile "$1" </dev/null >"$TMP/out" 2>&1 &
    pid=$!
    (
        for ((i = 0; i < 200; i++)); do
            kill -0 "$pid" 2>/dev/null || exit 0
            sleep 0.1
        done
        kill -9 "$pid" 2>/dev/null
    ) >/dev/null 2>&1 &
    watcher=$!
    RC=0
    wait "$pid" 2>/dev/null || RC=$?
    wait "$watcher" 2>/dev/null || true
    OUT="$(head -c 20000 "$TMP/out")"
}

test_windows_path_name() {
    local got=""
    got="$(bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module clone remote
        for u in 'C:\\x\\repo' 'C:\\x\\repo.git\\' '\\\\srv\\share\\repo' 'https://h/o/a\\b' '/tmp/a\\b'; do
            c2_clone_remote_repo_name \"\$u\"; printf ' '
        done
    ")"
    # On Windows a backslash separates folders in every local path.
    local want='repo repo repo a\b a\b '
    case "${OSTYPE:-}" in msys* | cygwin*) want='repo repo repo a\b b ' ;; esac
    assert_eq "$want" "$got" "repository name from Windows local paths only" || true
}

test_hostile_branch_names() {
    local name="" n=0
    for name in '--upload-pack=touch${IFS}pwned' --mirror +main; do
        n=$((n + 1))
        make_remote "$TMP/bad$n.git"
        cp "$TMP/bad$n.git/refs/heads/main" "$TMP/bad$n.git/refs/heads/$name"
        echo "ref: refs/heads/$name" >"$TMP/bad$n.git/HEAD"
        run_c2 -y clone "file://$TMP/bad$n.git" "$TMP/bad$n"
        expect "default branch $name clones as git does" 0 "C2 READY"
        assert_eq "$name" "$(branch_of "$TMP/bad$n")" "checked out $name" || true
        run_c2 -y clone "file://$TMP/bad$n.git" "$TMP/bad$n.b" --branch "$name"
        expect "--branch $name is refused" 4 "Refusing to use this branch name"
    done
    assert_eq "" "$(find "$TMP" -name pwned)" "no command ran from a branch name" || true

    # A branch name with a C1 control character must not reach the terminal raw.
    name=$'b\302\233x' # the bytes of U+009B, in every language setting
    make_remote "$TMP/esc.git"
    cp "$TMP/esc.git/refs/heads/main" "$TMP/esc.git/refs/heads/$name"
    echo "ref: refs/heads/$name" >"$TMP/esc.git/HEAD"
    LC_ALL=C.UTF-8 run_c2 -y clone "file://$TMP/esc.git" "$TMP/esc"
    expect "clone a branch with a control character" 0 "C2 READY"
    # The clone's own lines; the health check is printed by lib/project.
    assert_eq 0 "$(grep -E '^  (Default branch|Branch) ' "$TMP/out" | grep -cF -- "$name")" \
        "control characters in a branch name are escaped" || true
}

test_remote_failure_and_temp_files() {
    TMPDIR="$TMP/tmp" run_c2 -y clone "file://$TMP/no-such.git" "$TMP/nope"
    expect "unreadable remote stops before cloning" 5 "does not appear to be a git repository"
    assert_eq 0 "$(grep -c 'Remote accessible' "$TMP/out")" "unreadable remote is not reported accessible" || true
    make_remote "$TMP/ok.git"
    TMPDIR="$TMP/tmp" run_c2 -y clone "file://$TMP/ok.git" "$TMP/ok"
    expect "clone with its own TMPDIR" 0
    assert_eq "" "$(ls -A "$TMP/tmp")" "no temporary files left" || true
}

test_interrupt_leaves_no_temp_files() {
    local real=""
    real="$(command -v git)"
    mkdir -p "$TMP/fake" "$TMP/tmpi"
    # Stands in for Ctrl+C while the remote is being read: it signals every shell
    # from this one up to c2 itself.
    cat >"$TMP/fake/git" <<SH
#!/usr/bin/env bash
if [[ "\$1" == ls-remote ]]; then
    p=\$PPID
    chain=\$p
    while [[ "\$p" != "\$(cat '$TMP/c2.pid')" ]]; do
        p="\$(ps -o ppid= -p "\$p" | tr -d ' ')"
        [[ "\$p" -gt 1 ]] || exit 1
        chain="\$chain \$p"
    done
    kill -TERM \$chain
    exit 1
fi
exec '$real' "\$@"
SH
    chmod +x "$TMP/fake/git"
    PATH="$TMP/fake:$PATH" TMPDIR="$TMP/tmpi" run_c2 -y clone file:///x "$TMP/int"
    assert_eq "" "$(ls -A "$TMP/tmpi")" "no temporary files after an interrupt" || true
}

test_interactive_prompts() {
    cat >"$TMP/ia.sh" <<SH
source '$ROOT/lib/core/common.sh'
c2_bootstrap
c2_load_module clone workflow
c2_clone_execute_plan() { printf 'PLAN-BRANCH=<%s>\\n' "\$3"; }
c2_clone_workflow_interactive
SH
    run_script "$TMP/ia.sh"
    expect "end of input at the URL prompt cancels" 7

    # URL, auto detect, default location, default branch.
    make_remote "$TMP/ia.git"
    printf 'file://%s\n1\n\n\n' "$TMP/ia.git" >"$TMP/answers"
    sed 's|^c2_clone_workflow_interactive$|& <'"$TMP"'/answers|' "$TMP/ia.sh" >"$TMP/ia2.sh"
    run_script "$TMP/ia2.sh"
    expect "keeping the default branch leaves it to git" 0 "PLAN-BRANCH=<>"
}

test_modules_load() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module clone workflow
        c2_load_module project profile
        c2_load_module detectors common
    "
    assert_ok "load lib/clone modules" $?
}

test_url_validation() {
    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_is_valid_url 'https://github.com/o/r.git' || exit 1
        c2_is_valid_url 'git@github.com:o/r.git' || exit 1
        ! c2_is_valid_url '' || exit 1
    "
    assert_ok "URL validation" $?
}

test_local_clone() {
    local sandbox dest bare wt
    sandbox="$(mktemp -d)"
    dest="$sandbox/work"
    bare="$sandbox/remote.git"
    git init --bare "$bare" >/dev/null 2>&1
    git -C "$bare" symbolic-ref HEAD refs/heads/main >/dev/null 2>&1 || true

    wt="$sandbox/wt"
    git init "$wt" >/dev/null 2>&1
    git -C "$wt" config user.email t@t.com
    git -C "$wt" config user.name T
    echo hi >"$wt/README"
    git -C "$wt" add README
    git -C "$wt" commit -m init >/dev/null 2>&1
    git -C "$wt" branch -M main 2>/dev/null || true
    git -C "$wt" remote add origin "$bare"
    git -C "$wt" push -u origin main >/dev/null 2>&1

    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module clone git
        c2_clone_git 'file://$bare' '$dest' main ''
    "
    assert_ok "c2_clone_git local bare" $?
    [[ -d "$dest/.git" ]] || { echo "FAIL: .git missing" >&2; ((_fail++)); }
    rm -rf "$sandbox"
}

test_gitignore_env_audit() {
    local sandbox
    sandbox="$(mktemp -d)"
    git init "$sandbox" >/dev/null 2>&1
    git -C "$sandbox" config user.email t@t.com
    git -C "$sandbox" config user.name T
    printf 'KEY=x\n' >"$sandbox/.env.example"
    printf 'KEY=x\n' >"$sandbox/.env"
    printf 'node_modules/\n' >"$sandbox/.gitignore"

    bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        export ASSUME_YES=true
        c2_load_module project profile
        c2_load_module project setup
        c2_project_profile_set runtime 'Node.js'
        c2_project_setup_gitignore_audit '$sandbox'
        c2_project_gitignore_covers '$sandbox' .env && exit 0 || exit 1
    "
    assert_ok "gitignore audit adds .env rules" $?
    rm -rf "$sandbox"
}

test_detector_node() {
    local sandbox fw=""
    sandbox="$(mktemp -d)"
    printf '{"name":"t","dependencies":{"react":"18"}}' >"$sandbox/package.json"
    fw="$(bash --norc --noprofile -c "
        source '$ROOT/lib/core/common.sh'
        c2_bootstrap
        c2_load_module detectors common
        c2_load_module detectors node
        c2_detector_run_all '$sandbox'
        c2_project_profile_get framework
    ")"
    rm -rf "$sandbox"
    assert_eq "React" "$fw" "node/react detector"
}

test_clone_persists_config() {
    local sandbox dest bare wt out rc
    sandbox="$(mktemp -d)"
    dest="$sandbox/work"
    bare="$sandbox/remote.git"
    wt="$sandbox/wt"
    git init --bare "$bare" >/dev/null 2>&1
    git -C "$bare" symbolic-ref HEAD refs/heads/main >/dev/null 2>&1 || true
    git init "$wt" >/dev/null 2>&1
    git -C "$wt" config user.email t@t.com
    git -C "$wt" config user.name T
    echo hi >"$wt/README"
    git -C "$wt" add README
    git -C "$wt" commit -m init >/dev/null 2>&1
    git -C "$wt" branch -M main 2>/dev/null || true
    git -C "$wt" remote add origin "$bare"
    git -C "$wt" push -u origin main >/dev/null 2>&1
    out="$("$ROOT/c2.sh" -y clone "file://$bare" "$dest" --branch main --no-setup 2>&1)" && rc=0 || rc=$?
    if ((rc == 0)) && [[ -f "$dest/.c2/config" ]] && grep -q '^initialized=true' "$dest/.c2/config" \
        && [[ "$out" != *"What would you like to do?"* ]] && [[ "$out" == *"C2 READY"* ]]; then
        assert_ok "clone writes .c2/config without a second wizard" 0
    else
        echo "$out" >&2
        echo "rc=$rc" >&2
        assert_ok "clone writes .c2/config without a second wizard" 1
    fi
    rm -rf "$sandbox"
}

test_clone_failure_not_ready() {
    local sandbox dest out rc
    sandbox="$(mktemp -d)"
    dest="$sandbox/missing"
    out="$("$ROOT/c2.sh" -y clone "file://$sandbox/no-such-repo.git" "$dest" --no-setup 2>&1)" && rc=0 || rc=$?
    if ((rc != 0)) && [[ "$out" != *"C2 READY"* ]]; then
        assert_ok "failed clone does not report C2 READY" 0
    else
        echo "$out" >&2
        assert_ok "failed clone does not report C2 READY" 1
    fi
    rm -rf "$sandbox"
}

test_missing_parent_folders() {
    local sandbox rc=0 out=""
    sandbox="$(mktemp -d)"
    git init -q -b main "$sandbox/src"
    echo a >"$sandbox/src/a"
    git -C "$sandbox/src" add a
    git -C "$sandbox/src" -c user.name=t -c user.email=t@e commit -q -m a
    out="$(CLONE_PROJECTS_DIR="$sandbox/new/Projects" "$ROOT/c2.sh" --yes clone "file://$sandbox/src" --no-setup 2>&1 </dev/null)" || rc=$?
    [[ "$rc" == 0 && -f "$sandbox/new/Projects/src/a" ]] || { echo "$out" >&2; rc=1; }
    assert_ok "clone creates missing parent folders" "$rc"
    rc=0
    out="$("$ROOT/c2.sh" --yes clone "file://$sandbox/src" "$sandbox/src/a/b/c" --no-setup 2>&1 </dev/null)" || rc=$?
    [[ "$rc" == 7 ]] && rc=0 || rc=1
    assert_ok "clone refuses a folder below a file" "$rc"
    rm -rf "$sandbox"
}

test_modules_load
test_missing_parent_folders
test_url_validation
test_local_clone
test_gitignore_env_audit
test_detector_node
test_clone_persists_config
test_clone_failure_not_ready
test_default_branch_without_option
test_detached_unborn_and_missing_head
test_options_in_any_position
test_missing_option_value
test_windows_path_name
test_hostile_branch_names
test_remote_failure_and_temp_files
test_interrupt_leaves_no_temp_files
test_interactive_prompts

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
