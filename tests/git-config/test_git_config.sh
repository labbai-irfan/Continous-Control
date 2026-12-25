#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/git-config/test_git_config.sh
# c2 git-config: show / get / set / unset / list
#
# Every test runs against throwaway repositories and an isolated Git
# configuration (see prelude.sh). Nothing touches the real ~/.gitconfig.
# ==============================================================================
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/prelude.sh"

# ------------------------------------------------------------------------------
# get
# ------------------------------------------------------------------------------

test_get_value_and_precedence() {
    local repo=""
    repo="$(new_repo get-precedence)"
    git -C "$repo" config --local user.name "Local Name"

    c2_run "$repo" git-config get user.name
    ok "get: effective value is the local one" is "$OUT" "Local Name"
    ok "get: exit 0" is "$RC" 0

    c2_run "$repo" git-config get --global user.name
    ok "get --global reads the global value" is "$OUT" "C2 Test"
    c2_run "$repo" git-config get --local user.name
    ok "get --local reads the local value" is "$OUT" "Local Name"
}

test_get_unset_is_not_a_failure() {
    local repo=""
    repo="$(new_repo get-unset)"
    c2_run "$repo" git-config get nothing.here
    ok "get unset: exit 4 (validation, not Git failure)" is "$RC" 4
    ok "get unset: stdout stays empty" is "$OUT" ""
    ok "get unset: says the setting is not set" has "$ERR" "not set"
}

test_get_unset_locally_points_to_other_scope() {
    local repo=""
    repo="$(new_repo get-hint)"
    c2_run "$repo" git-config get --local user.email
    ok "get --local unset but global set: exit 4" is "$RC" 4
    ok "get --local hint names the global scope" has "$ERR" "global"
}

test_get_invalid_key() {
    local repo=""
    repo="$(new_repo get-invalid)"
    c2_run "$repo" git-config get foo
    ok "get invalid name: exit 2" is "$RC" 2
    c2_run "$repo" git-config get "user email"
    ok "get name with a space: exit 2" is "$RC" 2
    c2_run "$repo" git-config get
    ok "get without a name: exit 2" is "$RC" 2
    c2_run "$repo" git-config get a.b c.d
    ok "get with two names: exit 2" is "$RC" 2
}

test_get_real_git_failure_is_distinct() {
    local repo="" saved="$GIT_CONFIG_GLOBAL"
    repo="$(new_repo get-corrupt)"
    printf '[broken\n' >"$C2_TEST_SANDBOX/corrupt.cfg"
    export GIT_CONFIG_GLOBAL="$C2_TEST_SANDBOX/corrupt.cfg"
    c2_run "$repo" git-config get user.name
    export GIT_CONFIG_GLOBAL="$saved"
    ok "get with a corrupt config file: exit 5 (Git failure)" is "$RC" 5
    ok "get failure is not reported as 'not set'" lacks "$ERR" "is not set"
}

test_get_origin_and_all() {
    local repo=""
    repo="$(new_repo get-origin)"
    c2_run "$repo" git-config get --origin user.email
    ok "get --origin shows the scope" has "$OUT" "global"
    ok "get --origin shows the file" has "$OUT" "gitconfig"
    ok "get --origin shows the value" has "$OUT" "c2-test@example.com"

    git -C "$repo" config --local --add remote.x.fetch one
    git -C "$repo" config --local --add remote.x.fetch two
    c2_run "$repo" git-config get remote.x.fetch
    ok "get on a multi-valued setting prints the effective (last) value" is "$OUT" "two"
    c2_run "$repo" git-config get --all remote.x.fetch
    ok "get --all prints every value" is "$OUT" $'one\ntwo'
}

test_get_outside_repository() {
    local plain=""
    plain="$(new_dir get-plain)"
    c2_run "$plain" git-config get user.name
    ok "get outside a repo reads the global value" is "$OUT" "C2 Test"
    c2_run "$plain" git-config get --local user.name
    ok "get --local outside a repo: exit 8 (repository state)" is "$RC" 8
    ok "get --local outside a repo explains why" has "$ERR" "not a Git repository"
}

# ------------------------------------------------------------------------------
# show
# ------------------------------------------------------------------------------

test_show() {
    local repo="" plain=""
    repo="$(new_repo show-repo)"
    plain="$(new_dir show-plain)"
    git -C "$repo" config --local user.name "Local Name"

    c2_run "$repo" git-config
    ok "bare 'c2 git-config' shows the summary" has "$OUT" "Git configuration"
    ok "show lists the winning value" has "$OUT" "Local Name"
    ok "show names the scope" has "$OUT" "[local, overrides global]"
    ok "show reports settings that are not set" has "$OUT" "(not set)"

    c2_run "$repo" git-config show --global
    ok "show --global shows the global value" has "$OUT" "C2 Test"
    ok "show --global hides the local value" lacks "$OUT" "Local Name"

    c2_run "$plain" git-config show
    ok "show works outside a repository" is "$RC" 0
    ok "show outside a repo says so" has "$OUT" "not inside a repository"

    c2_run "$repo" git-config show user.name
    ok "show rejects a setting name (points to get)" is "$RC" 2
}

# ------------------------------------------------------------------------------
# list
# ------------------------------------------------------------------------------

test_list() {
    local repo="" plain=""
    repo="$(new_repo list-repo)"
    plain="$(new_dir list-plain)"
    c2_run "$repo" git-config list
    ok "list shows global settings with their scope" has "$OUT" "global  user.email=c2-test@example.com"
    ok "list shows local settings with their scope" has "$OUT" "local   core.bare=false"
    c2_run "$repo" git-config list --global
    ok "list --global has no local entries" lacks "$OUT" "local "
    c2_run "$repo" git-config list --local
    ok "list --local has no global entries" lacks "$OUT" "global "
    c2_run "$repo" git-config list --origin
    ok "list --origin shows files" has "$OUT" ".git/config"
    c2_run "$plain" git-config list
    ok "list works outside a repository" has "$OUT" "user.name=C2 Test"
    c2_run "$plain" git-config list --local
    ok "list --local outside a repo: exit 8" is "$RC" 8
}

test_list_empty_scope_is_not_an_error() {
    local repo="" saved="$GIT_CONFIG_GLOBAL"
    repo="$(new_repo list-empty)"
    export GIT_CONFIG_GLOBAL="$C2_TEST_SANDBOX/does-not-exist.cfg"
    c2_run "$repo" git-config list --global
    export GIT_CONFIG_GLOBAL="$saved"
    ok "list --global with no global file yet: exit 0" is "$RC" 0
    ok "list --global with no global file says so" has "$OUT$ERR" "No Git settings"
}

# ------------------------------------------------------------------------------
# set: scope, safety, confirmation
# ------------------------------------------------------------------------------

test_set_defaults_to_local() {
    local repo="" before=""
    repo="$(new_repo set-local)"
    before="$(<"$GLOBAL_CFG")"
    c2_run "$repo" git-config set user.name "Local Only"
    ok "set: exit 0" is "$RC" 0
    ok "set writes to the local config" is "$(local_value "$repo" user.name)" "Local Only"
    ok "set leaves the global config untouched" is "$(<"$GLOBAL_CFG")" "$before"
    ok "set reports the scope" has "$OUT$ERR" "[local]"
}

test_set_global_needs_confirmation_without_terminal() {
    local repo="" before=""
    repo="$(new_repo set-global-refuse)"
    before="$(<"$GLOBAL_CFG")"
    c2_run "$repo" git-config set --global user.name "Should Not Happen"
    ok "set --global without terminal or --yes: exit 2" is "$RC" 2
    ok "set --global refusal explains how to confirm" has "$ERR" "--yes"
    ok "set --global refusal explains the effect" has "$ERR" "every repository"
    ok "set --global refusal changes nothing" is "$(<"$GLOBAL_CFG")" "$before"
}

test_set_global_with_yes() {
    local repo=""
    repo="$(new_repo set-global-yes)"
    c2_run "$repo" git-config set --global user.name "Via Yes Flag" --yes
    ok "set --global --yes: exit 0" is "$RC" 0
    ok "set --global --yes writes the global config" is "$(global_value user.name)" "Via Yes Flag"
    ok "set --global --yes leaves the local config alone" is "$(local_value "$repo" user.name)" ""

    c2_run "$repo" --yes git-config set --global user.name "Via Global Flag"
    ok "global --yes before the command also confirms" is "$(global_value user.name)" "Via Global Flag"
    git config --global user.name "C2 Test"
}

test_set_system() {
    local repo=""
    repo="$(new_repo set-system)"
    : >"$SYSTEM_CFG"
    unset GIT_CONFIG_NOSYSTEM
    export GIT_CONFIG_SYSTEM="$SYSTEM_CFG"

    c2_run "$repo" git-config set --system c2test.sys value
    ok "set --system without --yes: exit 2" is "$RC" 2
    ok "set --system refusal changes nothing" is "$(git config --system --get c2test.sys 2>/dev/null || true)" ""

    c2_run "$repo" git-config set --system c2test.sys value --yes
    ok "set --system --yes: exit 0" is "$RC" 0
    ok "set --system --yes writes the system file" is "$(git config --system --get c2test.sys)" "value"

    c2_run "$repo" git-config get --system c2test.sys
    ok "get --system reads the system value" is "$OUT" "value"
    c2_run "$repo" git-config unset --system c2test.sys --yes
    ok "unset --system --yes removes it" is "$(git config --system --get c2test.sys 2>/dev/null || true)" ""

    unset GIT_CONFIG_SYSTEM
    export GIT_CONFIG_NOSYSTEM=1
}

test_set_values_are_literal() {
    local repo="" evil=""
    repo="$(new_repo set-literal)"

    c2_run "$repo" git-config set c2test.spaces "two words  and   gaps"
    ok "value with spaces is stored literally" is "$(local_value "$repo" c2test.spaces)" "two words  and   gaps"

    c2_run "$repo" git-config set c2test.quotes "say \"hi\" and 'bye' \\ end"
    ok "value with quotes and backslash is stored literally" \
        is "$(local_value "$repo" c2test.quotes)" "say \"hi\" and 'bye' \\ end"

    evil='$(touch PWNED) `touch PWNED2` ; touch PWNED3'
    c2_run "$repo" git-config set c2test.evil "$evil"
    ok "shell syntax in a value is stored, not executed" is "$(local_value "$repo" c2test.evil)" "$evil"
    ok "no command from a value was run" test ! -e "$repo/PWNED" -a ! -e "$repo/PWNED2" -a ! -e "$repo/PWNED3"

    c2_run "$repo" git-config set c2test.empty ""
    ok "empty value can be set" is "$RC" 0

    c2_run "$repo" git-config set c2test.dash -- -w
    ok "value that starts with a dash works after --" is "$(local_value "$repo" c2test.dash)" "-w"
    c2_run "$repo" git-config set c2test.dash2 -w
    ok "value that starts with a dash without -- is a usage error" is "$RC" 2

    c2_run "$repo" git-config set 'c2test.sub section.key' one
    ok "subsection names with spaces are accepted" is "$RC" 0
}

test_set_any_key() {
    local repo=""
    repo="$(new_repo set-anykey)"
    c2_run "$repo" git-config set custom.thing.deep 42
    ok "set accepts a setting that no C2 list knows" is "$RC" 0
    c2_run "$repo" git-config get custom.thing.deep
    ok "get reads it back" is "$OUT" "42"
    c2_run "$repo" git-config unset custom.thing.deep
    ok "unset removes it" is "$(local_value "$repo" custom.thing.deep)" ""
}

test_set_usage_errors() {
    local repo="" before=""
    repo="$(new_repo set-usage)"
    before="$(git -C "$repo" config --local --list)"

    c2_run "$repo" git-config set user.name
    ok "set without a value: exit 2" is "$RC" 2
    c2_run "$repo" git-config set
    ok "set without anything: exit 2" is "$RC" 2
    c2_run "$repo" git-config set a.b c d
    ok "set with three arguments: exit 2" is "$RC" 2
    c2_run "$repo" git-config set notakey value
    ok "set with an invalid name: exit 2" is "$RC" 2
    c2_run "$repo" git-config set --local --global a.b c
    ok "two scopes together: exit 2" is "$RC" 2
    ok "two scopes message names the problem" has "$ERR" "one scope"
    c2_run "$repo" git-config set --bogus a.b c
    ok "unknown option: exit 2" is "$RC" 2
    c2_run "$repo" git-config set --origin a.b c
    ok "option that belongs to another action: exit 2" is "$RC" 2
    ok "usage errors change nothing" is "$(git -C "$repo" config --local --list)" "$before"
}

test_set_outside_repository() {
    local plain="" repo=""
    plain="$(new_dir set-plain)"
    repo="$(new_repo set-plain-target)"

    c2_run "$plain" git-config set user.name Nobody
    ok "set (local) outside a repo: exit 8" is "$RC" 8
    ok "set outside a repo does not touch the global config" is "$(global_value user.name)" "C2 Test"

    c2_run "$plain" git-config set --path "$repo" user.name ViaPath
    ok "set --path targets that repository" is "$(local_value "$repo" user.name)" "ViaPath"

    c2_run "$plain" git-config set --global user.name FromPlain --yes
    ok "set --global works outside a repo" is "$(global_value user.name)" "FromPlain"
    git config --global user.name "C2 Test"

    c2_run "$plain" git-config set --path "$plain/missing" a.b c
    ok "--path to a missing directory: exit 2" is "$RC" 2
}

test_set_multivalued_is_a_clear_failure() {
    local repo="" before=""
    repo="$(new_repo set-multi)"
    git -C "$repo" config --local --add c2test.multi one
    git -C "$repo" config --local --add c2test.multi two
    before="$(git -C "$repo" config --local --get-all c2test.multi)"
    c2_run "$repo" git-config set c2test.multi three
    ok "set on a multi-valued setting: exit 5" is "$RC" 5
    ok "set on a multi-valued setting explains why" has "$ERR" "several values"
    ok "set on a multi-valued setting changes nothing" \
        is "$(git -C "$repo" config --local --get-all c2test.multi)" "$before"
}

test_dry_run() {
    local repo="" before_g=""
    repo="$(new_repo set-dry)"
    before_g="$(<"$GLOBAL_CFG")"

    c2_run "$repo" --dry-run git-config set user.name DryName
    ok "dry-run set: exit 0" is "$RC" 0
    ok "dry-run set prints what would run" has "$OUT" "[dry-run] would run:"
    ok "dry-run set changes nothing" is "$(local_value "$repo" user.name)" ""

    c2_run "$repo" --dry-run git-config set --global user.name DryGlobal
    ok "dry-run set --global does not need a terminal" is "$RC" 0
    ok "dry-run set --global changes nothing" is "$(<"$GLOBAL_CFG")" "$before_g"

    git -C "$repo" config --local c2test.keep yes
    c2_run "$repo" --dry-run git-config unset c2test.keep
    ok "dry-run unset keeps the value" is "$(local_value "$repo" c2test.keep)" "yes"
}

# ------------------------------------------------------------------------------
# confirmation prompt (in-process, so the terminal check can be controlled)
# ------------------------------------------------------------------------------

# confirm_with ANSWER -> OUT/RC of c2_git_config_confirm_write global ... as if
# a terminal were attached and the user typed ANSWER (empty = end of input).
confirm_with() {
    local answer="$1"
    RC=0
    OUT="$(
        printf '%s' "$answer" | ROOT="$ROOT" bash --norc --noprofile -c '
            set -Eeuo pipefail
            source "$ROOT/lib/core/common.sh"
            c2_bootstrap
            c2_load_module git-config common
            c2_is_interactive() { return 0; }
            c2_git_config_confirm_write global "set a.b = c"
            echo PROCEEDED
        ' 2>&1
    )" || RC=$?
    ERR=""
}

test_confirmation_prompt() {
    confirm_with $'y\n'
    ok "answering yes proceeds" has "$OUT" "PROCEEDED"
    ok "the prompt explained the change" has "$OUT" "Change:   set a.b = c"

    confirm_with $'n\n'
    ok "answering no cancels with exit 7" is "$RC" 7
    ok "answering no does not proceed" lacks "$OUT" "PROCEEDED"

    confirm_with $'\n'
    ok "Enter alone means no (default N)" is "$RC" 7

    confirm_with ""
    ok "end of input cancels instead of hanging" is "$RC" 7
}

# ------------------------------------------------------------------------------
# unset
# ------------------------------------------------------------------------------

test_unset() {
    local repo=""
    repo="$(new_repo unset-basic)"
    git -C "$repo" config --local c2test.gone value

    c2_run "$repo" git-config unset c2test.gone
    ok "unset: exit 0" is "$RC" 0
    ok "unset removes the local value" is "$(local_value "$repo" c2test.gone)" ""

    c2_run "$repo" git-config unset c2test.gone
    ok "unset of a missing setting: exit 4" is "$RC" 4
    ok "unset of a missing setting says nothing changed" has "$ERR" "Nothing was changed"

    c2_run "$repo" git-config unset user.email
    ok "unset (local) of a global-only setting: exit 4" is "$RC" 4
    ok "unset points to the scope where it is set" has "$ERR" "unset --global user.email"
    ok "unset (local) leaves the global value alone" is "$(global_value user.email)" "c2-test@example.com"
}

test_unset_global_needs_confirmation() {
    local repo=""
    repo="$(new_repo unset-global)"
    git config --global c2test.globalkey value

    c2_run "$repo" git-config unset --global c2test.globalkey
    ok "unset --global without terminal or --yes: exit 2" is "$RC" 2
    ok "unset --global refusal changes nothing" is "$(global_value c2test.globalkey)" "value"

    c2_run "$repo" git-config unset --global c2test.globalkey --yes
    ok "unset --global --yes: exit 0" is "$RC" 0
    ok "unset --global --yes removes the value" is "$(global_value c2test.globalkey)" ""
}

test_unset_multivalued() {
    local repo=""
    repo="$(new_repo unset-multi)"
    git -C "$repo" config --local --add c2test.multi one
    git -C "$repo" config --local --add c2test.multi two

    c2_run "$repo" git-config unset c2test.multi
    ok "unset on a multi-valued setting: exit 4" is "$RC" 4
    ok "unset on a multi-valued setting suggests --all" has "$ERR" "--all"
    ok "unset on a multi-valued setting changes nothing" \
        is "$(git -C "$repo" config --local --get-all c2test.multi | wc -l | tr -d ' ')" "2"

    c2_run "$repo" git-config unset --all c2test.multi
    ok "unset --all: exit 0" is "$RC" 0
    ok "unset --all removes every value" is "$(local_value "$repo" c2test.multi)" ""
}

# ------------------------------------------------------------------------------
# secrets
# ------------------------------------------------------------------------------

test_secrets_are_never_printed() {
    local repo="" secret="TOPSECRET-VALUE-12345" logfile="$C2_TEST_SANDBOX/secret.log" all=""
    repo="$(new_repo secrets)"

    c2_run "$repo" git-config set http.token "$secret"
    all="$OUT$ERR"
    ok "set of a secret succeeds" is "$RC" 0
    ok "set output hides the secret" lacks "$all" "$secret"
    ok "the secret really was stored" is "$(local_value "$repo" http.token)" "$secret"

    c2_run "$repo" git-config get http.token
    ok "get masks a secret" is "$OUT" "***"
    c2_run "$repo" git-config get --origin http.token
    ok "get --origin masks a secret" lacks "$OUT" "$secret"

    c2_run "$repo" git-config list
    ok "list masks a secret" lacks "$OUT" "$secret"
    ok "list still shows the entry" has "$OUT" "http.token=***"

    c2_run "$repo" --dry-run git-config set http.extraHeader "Authorization: Bearer $secret"
    all="$OUT$ERR"
    ok "dry-run output hides a secret" lacks "$all" "$secret"
    ok "dry-run still shows the command shape" has "$all" "http.extraHeader"

    c2_run "$repo" git-config set http.extraHeader "Authorization: Bearer $secret"
    c2_run "$repo" git-config list --origin
    ok "extraHeader values are masked" lacks "$OUT" "$secret"

    export C2_LOG_FILE="$logfile"
    c2_run "$repo" -v git-config set credential.password "$secret"
    unset C2_LOG_FILE
    all="$OUT$ERR"
    ok "verbose output hides the secret" lacks "$all" "$secret"
    ok "the log file was written (with the command, minus the secret)" has "$(<"$logfile")" "credential.password"
    ok "the log file hides the secret" lacks "$(<"$logfile")" "$secret"

    c2_run "$repo" git-config unset http.token
    ok "unset message hides nothing it should show" has "$OUT$ERR" "Removed http.token"
}

test_url_credentials_are_hidden() {
    local repo=""
    repo="$(new_repo urls)"
    git -C "$repo" config --local remote.cred.url "https://alice:pw123456@example.com/r.git"
    c2_run "$repo" git-config list
    ok "list hides URL credentials" lacks "$OUT" "pw123456"
    ok "list shows the masked URL" has "$OUT" "https://***@example.com/r.git"
    c2_run "$repo" git-config get remote.cred.url
    ok "get hides URL credentials" lacks "$OUT" "pw123456"
    ok "get still shows the host" has "$OUT" "example.com/r.git"
    git -C "$repo" config --local remote.cred.url >/dev/null
    ok "the stored URL was not modified" \
        is "$(local_value "$repo" remote.cred.url)" "https://alice:pw123456@example.com/r.git"
}

# ------------------------------------------------------------------------------
# help
# ------------------------------------------------------------------------------

test_help() {
    local repo="" action=""
    repo="$(new_repo help)"
    for action in show get set unset list; do
        c2_run "$repo" git-config "$action" --help
        ok "git-config $action --help: exit 0" is "$RC" 0
        ok "git-config $action --help has usage" has "$OUT" "Usage:"
    done
    c2_run "$repo" git-config set --help
    ok "set help documents the local default" has "$OUT" "[default]"
    ok "set help documents the global confirmation" has "$OUT" "--global"
}

test_get_value_and_precedence
test_get_unset_is_not_a_failure
test_get_unset_locally_points_to_other_scope
test_get_invalid_key
test_get_real_git_failure_is_distinct
test_get_origin_and_all
test_get_outside_repository
test_show
test_list
test_list_empty_scope_is_not_an_error
test_set_defaults_to_local
test_set_global_needs_confirmation_without_terminal
test_set_global_with_yes
test_set_system
test_set_values_are_literal
test_set_any_key
test_set_usage_errors
test_set_outside_repository
test_set_multivalued_is_a_clear_failure
test_dry_run
test_confirmation_prompt
test_unset
test_unset_global_needs_confirmation
test_unset_multivalued
test_secrets_are_never_printed
test_url_credentials_are_hidden
test_help

finish
