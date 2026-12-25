#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/git-config/test_git_config_routing.sh
#
# The boundary between `c2 config` (C2 project settings, .c2/config) and
# `c2 git-config` (Git settings), the retired `c2 repository config` route, the
# module loader's handling of the hyphenated group, and the bootstrap rules:
# status, info, git-init, clone and git-config never need or create .c2/config.
# ==============================================================================
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/prelude.sh"

# ------------------------------------------------------------------------------
# Router and loader
# ------------------------------------------------------------------------------

test_group_is_routed() {
    local repo=""
    repo="$(new_repo route)"
    c2_run "$repo" help
    ok "help lists the git-config group" has "$OUT" "git-config"
    c2_run "$repo" help git-config
    ok "help git-config: exit 0" is "$RC" 0
    local action=""
    for action in show get set unset list; do
        ok "help git-config lists '$action'" has "$OUT" "$action"
    done
    c2_run "$repo" git-config bogus
    ok "an unknown action does not run anything (usage error)" is "$RC" 2
}

test_module_naming() {
    local out=""
    out="$(ROOT="$ROOT" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"
        c2_bootstrap
        printf "%s\n" "$(c2_module_function git-config show)" "$(c2_module_function config config)" \
            "$(c2_module_function recovery cherry-pick)"
    ' 2>&1)" || true
    ok "git-config/show maps to c2_git_config_show" has "$out" "c2_git_config_show"
    ok "config/config is unchanged" has "$out" "c2_config_config"
    ok "action hyphens still map to underscores" has "$out" "c2_recovery_cherry_pick"
}

test_loader_rejects_bad_names() {
    local name="" rc=0
    for name in "../core" "Git-Config" "git_config" "-config" "git config" "git-config/../core"; do
        rc=0
        ROOT="$ROOT" BAD="$name" bash --norc --noprofile -c '
            source "$ROOT/lib/core/common.sh"
            c2_bootstrap
            c2_load_module "$BAD" common
        ' >/dev/null 2>&1 || rc=$?
        ok "loader rejects group name '$name'" test "$rc" -ne 0
    done
    rc=0
    ROOT="$ROOT" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"
        c2_bootstrap
        c2_load_module git-config common
        declare -F c2_git_config_parse_args >/dev/null
    ' >/dev/null 2>&1 || rc=$?
    ok "loader accepts the hyphenated group git-config" is "$rc" 0
}

# ------------------------------------------------------------------------------
# Legacy route: c2 repository config
# ------------------------------------------------------------------------------

test_repository_config_is_retired() {
    local repo=""
    repo="$(new_repo legacy)"
    c2_run "$repo" repository config
    ok "c2 repository config: usage error (exit 2)" is "$RC" 2
    ok "c2 repository config points to git-config" has "$ERR" "c2 git-config"
    ok "c2 repository config points to config" has "$ERR" "c2 config"
    c2_run "$repo" repository config --help
    ok "c2 repository config --help gives the same guidance" has "$ERR" "no longer exists"
    c2_run "$repo" repository config set user.name X
    ok "c2 repository config set does not change anything" is "$(local_value "$repo" user.name)" ""
    c2_run "$repo" help repository
    ok "help repository no longer lists config" lacks "$OUT" "Git settings"
    ok "there is no second implementation file" test ! -e "$ROOT/lib/repository/config.sh"
}

# ------------------------------------------------------------------------------
# c2 config and c2 git-config stay separate
# ------------------------------------------------------------------------------

test_config_never_touches_git_settings() {
    local repo="" before_local="" before_global=""
    repo="$(new_repo cfg-separate)"
    "$ROOT/c2.sh" init --path "$repo" --yes --no-setup >/dev/null 2>&1
    before_local="$(git -C "$repo" config --local --list)"
    before_global="$(<"$GLOBAL_CFG")"

    c2_run "$repo" config get user.email
    ok "c2 config get does not read Git settings (user.email is a Git key)" is "$RC" 4
    c2_run "$repo" config set user.name Hacker
    ok "c2 config set does not accept Git settings" is "$RC" 2
    c2_run "$repo" config set package_managers pnpm
    ok "c2 config set still edits project settings" is "$RC" 0
    ok "c2 config changed neither the local Git config" is "$(git -C "$repo" config --local --list)" "$before_local"
    ok "c2 config changed neither the global Git config" is "$(<"$GLOBAL_CFG")" "$before_global"

    c2_run "$repo" config --help
    ok "c2 config help points to c2 git-config" has "$OUT" "c2 git-config"
    ok "c2 config help no longer mentions repository config" lacks "$OUT" "repository config"
}

test_git_config_never_touches_project_config() {
    local repo="" before=""
    repo="$(new_repo gc-separate)"
    "$ROOT/c2.sh" init --path "$repo" --yes --no-setup >/dev/null 2>&1
    before="$(<"$repo/.c2/config")"

    c2_run "$repo" git-config set package_managers pnpm
    ok "git-config set of a one-word name is rejected (it is not a Git setting name)" is "$RC" 2
    c2_run "$repo" git-config set c2.packagemanagers pnpm
    ok "git-config set only edits Git config, even for a c2.* name" is "$(local_value "$repo" c2.packagemanagers)" "pnpm"
    ok ".c2/config is byte-for-byte unchanged by git-config" is "$(<"$repo/.c2/config")" "$before"
    c2_run "$repo" config get package_managers
    ok "c2 config get does not see Git's c2.packagemanagers" lacks "$OUT" "pnpm"
    c2_run "$repo" git-config set package_managers pnpm
    ok "underscores are not valid in Git setting names (exit 2)" is "$RC" 2
}

# ------------------------------------------------------------------------------
# Bootstrap rules
# ------------------------------------------------------------------------------

test_git_config_does_not_need_or_create_project_config() {
    local repo="" plain="" cmd=""
    repo="$(new_repo bootstrap-repo)"
    plain="$(new_dir bootstrap-plain)"

    for cmd in "git-config" "git-config show" "git-config list" "git-config get user.name" \
        "git-config set c2test.a b" "git-config unset c2test.a"; do
        # shellcheck disable=SC2086
        c2_run "$repo" $cmd
        ok "'c2 $cmd' works without .c2/config" is "$RC" 0
        ok "'c2 $cmd' does not create .c2/config" test ! -e "$repo/.c2"
    done
    c2_run "$plain" git-config show
    ok "git-config works outside a repository" is "$RC" 0
    ok "git-config outside a repository creates nothing" test ! -e "$plain/.c2"
}

test_other_commands_still_bootstrap_free() {
    local repo=""
    repo="$(new_repo bootstrap-others)"
    c2_run "$repo" status
    ok "c2 status works without .c2/config" is "$RC" 0
    c2_run "$repo" info
    ok "c2 info works without .c2/config" is "$RC" 0
    ok "status and info did not create .c2/config" test ! -e "$repo/.c2"

    local fresh="$C2_TEST_SANDBOX/git-init-target"
    c2_run "$C2_TEST_SANDBOX" --yes git-init "$fresh"
    ok "c2 git-init works without .c2/config" is "$RC" 0
    ok "git-init did not create .c2/config" test ! -e "$fresh/.c2"

    c2_run "$repo" init --help
    ok "c2 init is untouched" is "$RC" 0
    c2_run "$repo" config init
    ok "'c2 config init' is still rejected" is "$RC" 2
    c2_run "$repo" doctor --help
    ok "c2 doctor still routes" is "$RC" 0
}

test_group_is_routed
test_module_naming
test_loader_rejects_bad_names
test_repository_config_is_retired
test_config_never_touches_git_settings
test_git_config_never_touches_project_config
test_git_config_does_not_need_or_create_project_config
test_other_commands_still_bootstrap_free

finish
