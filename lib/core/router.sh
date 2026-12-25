#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer | command router tables and resolution
# File: lib/core/router.sh
# Loaded by c2.sh (not every test harness).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_ROUTER_LOADED:-}" ]]; then return 0; fi
_C2_ROUTER_LOADED=1

declare -gA C2_SHORTCUT=()
declare -ga C2_SHORTCUT_ORDER=() # the same words, in the order help shows them
declare -gA C2_GROUP_ALIAS=()
declare -gA C2_ACTION_ALIAS=()
declare -gA C2_GROUP_DEFAULT=()
# "<group> <action>" run for the bare group (and for a first word that is not one of
# the group's actions) when that action lives in ANOTHER group:
#   c2 sync        -> workflows sync   (the workflow)
#   c2 sync fetch  -> sync fetch       (the group's own action)
declare -gA C2_GROUP_DEFAULT_ROUTE=()
declare -gA C2_GROUP_TITLE=()
declare -gA C2_GROUP_ACTIONS=()
declare -gA C2_ACTION_DESC=()
declare -gA C2_IMPLEMENTED_ACTIONS=()

C2_ROUTE_GROUP=""
C2_ROUTE_ACTION=""
C2_GLOBAL_FLAG_ARGS=()

c2_router_init() {
    if [[ -n "${_C2_ROUTER_INIT_DONE:-}" ]]; then return 0; fi
    _C2_ROUTER_INIT_DONE=1

    local -a groups=(
        "init:Init"
        "config:Config"
        "git-config:Git config"
        "preferences:Preferences"
        "repository:Repository"
        "staging:Staging"
        "commits:Commits"
        "branches:Branches"
        "remotes:Remotes"
        "sync:Sync"
        "merge:Merge"
        "rebase:Rebase"
        "stash:Stash"
        "history:History"
        "recovery:Recovery"
        "tags:Tags"
        "worktree:Worktrees"
        "submodules:Submodules"
        "lfs:Git LFS"
        "hooks:Hooks"
        "security:Security"
        "maintenance:Maintenance"
        "github:GitHub"
        "workflows:Workflows"
    )
    local entry="" g="" t=""
    for entry in "${groups[@]}"; do
        g="${entry%%:*}"
        t="${entry#*:}"
        C2_GROUP_TITLE[$g]="$t"
    done

    C2_GROUP_ACTIONS[init]="init"
    C2_GROUP_ACTIONS[config]="config"
    C2_GROUP_ACTIONS[git-config]="show get set unset list"
    C2_GROUP_ACTIONS[preferences]="preferences"
    C2_GROUP_ACTIONS[repository]="init clone status info"
    C2_GROUP_ACTIONS[staging]="stage unstage restore diff"
    C2_GROUP_ACTIONS[commits]="commit amend history show"
    C2_GROUP_ACTIONS[branches]="list create switch rename delete compare cleanup"
    C2_GROUP_ACTIONS[remotes]="list add remove update health"
    C2_GROUP_ACTIONS[sync]="fetch pull push"
    C2_GROUP_ACTIONS[merge]="merge conflicts continue abort"
    C2_GROUP_ACTIONS[rebase]="rebase interactive continue skip abort"
    C2_GROUP_ACTIONS[stash]="create list apply pop cleanup"
    C2_GROUP_ACTIONS[history]="log reflog bisect search"
    C2_GROUP_ACTIONS[recovery]="recover reset revert cherry-pick"
    C2_GROUP_ACTIONS[tags]="create list delete push"
    C2_GROUP_ACTIONS[worktree]="list create remove prune"
    C2_GROUP_ACTIONS[submodules]="init update sync status"
    C2_GROUP_ACTIONS[lfs]="install track status sync"
    C2_GROUP_ACTIONS[hooks]="install status manage"
    C2_GROUP_ACTIONS[security]="secrets sensitive-files security-check"
    C2_GROUP_ACTIONS[maintenance]="gc fsck prune repository-size"
    C2_GROUP_ACTIONS[github]="auth repository pull-request issues actions releases"
    C2_GROUP_ACTIONS[workflows]="save sync feature release cleanup doctor run"

    C2_ACTION_DESC[init/init]="Initialize a Git project for C2 (.c2/config)"
    C2_ACTION_DESC[config/config]="Show or edit the stored C2 configuration"
    C2_ACTION_DESC[preferences/preferences]="Show or change global C2 preferences (interaction mode)"
    C2_ACTION_DESC[repository/init]="Create a new Git repository (git init)"
    C2_ACTION_DESC[git-config/show]="Show common Git settings and where each comes from"
    C2_ACTION_DESC[git-config/get]="Read one Git setting"
    C2_ACTION_DESC[git-config/set]="Change a Git setting (local by default)"
    C2_ACTION_DESC[git-config/unset]="Remove a Git setting"
    C2_ACTION_DESC[git-config/list]="List all Git settings (secrets hidden)"
    C2_ACTION_DESC[repository/clone]="Clone a remote repository"
    C2_ACTION_DESC[repository/status]="Working tree status"
    C2_ACTION_DESC[repository/info]="What this repository is: location, revision, remotes, counts"
    C2_ACTION_DESC[staging/stage]="Prepare changes for commit"
    C2_ACTION_DESC[staging/unstage]="Remove files from the next commit (edits are kept)"
    C2_ACTION_DESC[staging/restore]="Discard uncommitted changes (previewed and confirmed)"
    C2_ACTION_DESC[staging/diff]="View changes"
    C2_ACTION_DESC[commits/commit]="Save prepared changes"
    C2_ACTION_DESC[commits/amend]="Change the last commit (confirmed; typed yes if pushed)"
    C2_ACTION_DESC[commits/show]="Show a commit's details and changes (read-only)"
    C2_ACTION_DESC[commits/history]="Short one-line commit history (read-only)"
    C2_ACTION_DESC[github/auth]="Show or manage your GitHub CLI login"
    C2_ACTION_DESC[lfs/install]="Set up Git LFS (needs git-lfs)"
    C2_ACTION_DESC[lfs/track]="List or choose the files that LFS stores"
    C2_ACTION_DESC[lfs/status]="Show LFS files and settings (read-only)"
    C2_ACTION_DESC[lfs/sync]="Download LFS files; --push also uploads (confirmed)"
    C2_ACTION_DESC[github/repository]="View, create, clone or open a GitHub repository (alias: repo)"
    C2_ACTION_DESC[github/issues]="List, open, view or close issues"
    C2_ACTION_DESC[github/actions]="See, watch or rerun GitHub Actions runs"
    C2_ACTION_DESC[github/releases]="List, view or publish GitHub releases"
    C2_ACTION_DESC[github/pull-request]="List, open, view or check out pull requests (alias: pr)"
    C2_ACTION_DESC[workflows/save]="Initialize if needed, stage and commit"
    C2_ACTION_DESC[workflows/sync]="Pull, then push, in one flow"
    C2_ACTION_DESC[sync/fetch]="Download remote commits and branches (no working-tree change)"
    C2_ACTION_DESC[sync/pull]="Bring remote commits into the current branch (fast-forward by default)"
    C2_ACTION_DESC[sync/push]="Publish local commits (no force by default; force needs confirmation)"
    C2_ACTION_DESC[branches/list]="List branches with upstream and ahead/behind"
    C2_ACTION_DESC[branches/create]="Create a branch and switch to it"
    C2_ACTION_DESC[branches/switch]="Switch to another branch"
    C2_ACTION_DESC[branches/delete]="Delete a local branch (confirmed; --force for unmerged)"
    C2_ACTION_DESC[branches/rename]="Rename a branch (local)"
    C2_ACTION_DESC[branches/compare]="Compare two branches (read-only)"
    C2_ACTION_DESC[branches/cleanup]="Delete local branches merged into the base (confirmed)"
    C2_ACTION_DESC[remotes/list]="List remotes and their URLs (credentials hidden)"
    C2_ACTION_DESC[remotes/add]="Add a remote"
    C2_ACTION_DESC[remotes/remove]="Remove a remote (confirmed)"
    C2_ACTION_DESC[remotes/update]="Change a remote's URL (confirmed)"
    C2_ACTION_DESC[remotes/health]="Check remotes are reachable (read-only)"
    C2_ACTION_DESC[tags/list]="List tags, newest first (read-only)"
    C2_ACTION_DESC[tags/create]="Create a tag on HEAD or a ref"
    C2_ACTION_DESC[tags/delete]="Delete a tag locally (and optionally on a remote; confirmed)"
    C2_ACTION_DESC[tags/push]="Publish one tag or all tags to a remote"
    C2_ACTION_DESC[stash/create]="Set uncommitted changes aside (save/push)"
    C2_ACTION_DESC[stash/list]="List stash entries (read-only)"
    C2_ACTION_DESC[stash/apply]="Restore a stash and keep it"
    C2_ACTION_DESC[stash/pop]="Restore a stash and remove it"
    C2_ACTION_DESC[stash/cleanup]="Drop one stash or clear all (confirmed)"
    C2_ACTION_DESC[history/log]="Readable commit history with filters (read-only)"
    C2_ACTION_DESC[history/reflog]="Where HEAD/a branch has been (read-only)"
    C2_ACTION_DESC[history/bisect]="Find the commit that brought a bug (binary search)"
    C2_ACTION_DESC[history/search]="Search messages, code, files or authors (read-only)"
    C2_ACTION_DESC[merge/merge]="Merge a branch into the current one"
    C2_ACTION_DESC[merge/conflicts]="List conflicted files (optionally open the tool)"
    C2_ACTION_DESC[merge/continue]="Finish a merge after resolving conflicts"
    C2_ACTION_DESC[merge/abort]="Cancel an in-progress merge (confirmed)"
    C2_ACTION_DESC[recovery/recover]="List lost commits / restore one as a branch"
    C2_ACTION_DESC[recovery/reset]="Move the branch (--hard needs typed yes; prints undo)"
    C2_ACTION_DESC[recovery/revert]="Undo commits with new commits (safe for shared history)"
    C2_ACTION_DESC[recovery/cherry-pick]="Copy commits onto the current branch"
    C2_ACTION_DESC[rebase/rebase]="Replay commits onto another branch (rewrites history)"
    C2_ACTION_DESC[rebase/interactive]="Edit, reorder, squash or drop recent commits in your editor"
    C2_ACTION_DESC[rebase/continue]="Continue a rebase after resolving conflicts"
    C2_ACTION_DESC[rebase/skip]="Drop the current commit and continue (confirmed)"
    C2_ACTION_DESC[rebase/abort]="Cancel an in-progress rebase (confirmed)"
    C2_ACTION_DESC[worktree/list]="List linked working folders (read-only)"
    C2_ACTION_DESC[worktree/create]="Check out a branch in a second folder"
    C2_ACTION_DESC[worktree/remove]="Remove a linked worktree (confirmed)"
    C2_ACTION_DESC[worktree/prune]="Clean up records of deleted worktrees (confirmed)"
    C2_ACTION_DESC[maintenance/gc]="Compact the object database (deep mode confirmed)"
    C2_ACTION_DESC[maintenance/fsck]="Check the object database (read-only)"
    C2_ACTION_DESC[maintenance/prune]="Delete unreachable objects (confirmed)"
    C2_ACTION_DESC[maintenance/repository-size]="Show repo size and largest files (read-only)"
    C2_ACTION_DESC[hooks/status]="Show which hooks are installed (read-only)"
    C2_ACTION_DESC[hooks/install]="Install example hooks from templates"
    C2_ACTION_DESC[hooks/manage]="Enable, disable, remove or show a hook"
    C2_ACTION_DESC[security/secrets]="Scan tracked files for likely secrets (read-only)"
    C2_ACTION_DESC[security/sensitive-files]="Find filenames that suggest credentials (read-only)"
    C2_ACTION_DESC[security/security-check]="Run every security check (read-only)"
    C2_ACTION_DESC[submodules/status]="Show each submodule's state (read-only)"
    C2_ACTION_DESC[submodules/init]="Register submodules from .gitmodules"
    C2_ACTION_DESC[submodules/sync]="Update submodule URLs from .gitmodules"
    C2_ACTION_DESC[submodules/update]="Download submodules / check out expected commits"
    C2_ACTION_DESC[workflows/doctor]="Check that C2 and this project are healthy"
    C2_ACTION_DESC[workflows/run]="Run a user-defined workflow (.c2/workflows/<name>)"
    C2_ACTION_DESC[workflows/feature]="Start a feature branch from the base (normalized name)"
    C2_ACTION_DESC[workflows/release]="Tag a release and optionally publish it"
    C2_ACTION_DESC[workflows/cleanup]="Prune remotes, delete merged branches, maintain"

    C2_GROUP_ALIAS[repo]=repository
    C2_GROUP_ALIAS[branch]=branches
    C2_GROUP_ALIAS[remote]=remotes
    C2_GROUP_ALIAS[tag]=tags
    C2_GROUP_ALIAS[worktrees]=worktree
    C2_GROUP_ALIAS[submodule]=submodules
    C2_GROUP_ALIAS[hook]=hooks
    C2_GROUP_ALIAS[maint]=maintenance
    C2_GROUP_ALIAS[gh]=github
    C2_GROUP_ALIAS[workflow]=workflows
    C2_GROUP_ALIAS[prefs]=preferences
    C2_GROUP_ALIAS[preference]=preferences

    C2_ACTION_ALIAS[github:pr]=pull-request
    C2_ACTION_ALIAS[github:repo]=repository
    C2_ACTION_ALIAS[github:issue]=issues
    C2_ACTION_ALIAS[github:release]=releases
    C2_ACTION_ALIAS[github:run]=actions
    C2_ACTION_ALIAS[github:runs]=actions
    C2_ACTION_ALIAS[branches:ls]=list
    C2_ACTION_ALIAS[branches:new]=create
    C2_ACTION_ALIAS[branches:checkout]=switch
    C2_ACTION_ALIAS[stash:save]=create
    C2_ACTION_ALIAS[stash:push]=create
    C2_ACTION_ALIAS[tags:ls]=list

    C2_GROUP_DEFAULT[init]=init
    C2_GROUP_DEFAULT[config]=config
    C2_GROUP_DEFAULT[git-config]=show
    C2_GROUP_DEFAULT[preferences]=preferences
    C2_GROUP_DEFAULT[branches]=list
    C2_GROUP_DEFAULT[remotes]=list
    C2_GROUP_DEFAULT[tags]=list
    C2_GROUP_DEFAULT[stash]=list
    C2_GROUP_DEFAULT[history]=log
    C2_GROUP_DEFAULT[recovery]=recover
    C2_GROUP_DEFAULT[worktree]=list
    C2_GROUP_DEFAULT[maintenance]=repository-size
    C2_GROUP_DEFAULT[hooks]=status
    C2_GROUP_DEFAULT[security]=security-check
    C2_GROUP_DEFAULT[submodules]=status
    C2_GROUP_DEFAULT_ROUTE[sync]="workflows sync"
    C2_GROUP_DEFAULT[merge]=merge
    C2_GROUP_DEFAULT[rebase]=rebase

    local -a sc=(
        "status:repository status"
        "info:repository info"
        "init:init init"
        "config:config config"
        "save:workflows save"
        "git-init:repository init"
        "clone:repository clone"
        "doctor:workflows doctor"
        "add:staging stage"
        "stage:staging stage"
        "unstage:staging unstage"
        "restore:staging restore"
        "diff:staging diff"
        "commit:commits commit"
        "amend:commits amend"
        "show:commits show"
        "log:history log"
        "reflog:history reflog"
        "bisect:history bisect"
        "search:history search"
        "fetch:sync fetch"
        "pull:sync pull"
        "push:sync push"
        "reset:recovery reset"
        "revert:recovery revert"
        "cherry-pick:recovery cherry-pick"
        "recover:recovery recover"
        "switch:branches switch"
        "pr:github pull-request"
        "run:workflows run"
        "feature:workflows feature"
        "release:workflows release"
    )
    local pair="" w="" rest=""
    for pair in "${sc[@]}"; do
        w="${pair%%:*}"
        rest="${pair#*:}"
        C2_SHORTCUT[$w]="$rest"
        C2_SHORTCUT_ORDER+=("$w")
    done

    local impl="" key=""
    for impl in \
        init/init \
        config/config \
        git-config/show git-config/get git-config/set git-config/unset git-config/list \
        preferences/preferences \
        sync/fetch sync/pull sync/push \
        branches/list branches/create branches/switch \
        branches/delete branches/rename branches/compare branches/cleanup \
        remotes/list remotes/add remotes/remove remotes/update remotes/health \
        tags/list tags/create tags/delete tags/push \
        stash/create stash/list stash/apply stash/pop stash/cleanup \
        history/log history/reflog history/bisect history/search \
        merge/merge merge/conflicts merge/continue merge/abort \
        recovery/recover recovery/reset recovery/revert recovery/cherry-pick \
        rebase/rebase rebase/interactive rebase/continue rebase/skip rebase/abort \
        worktree/list worktree/create worktree/remove worktree/prune \
        maintenance/gc maintenance/fsck maintenance/prune maintenance/repository-size \
        hooks/status hooks/install hooks/manage \
        security/secrets security/sensitive-files security/security-check \
        submodules/init submodules/update submodules/sync submodules/status \
        workflows/save workflows/doctor workflows/run workflows/sync workflows/feature \
        workflows/release workflows/cleanup \
        lfs/install lfs/track lfs/status lfs/sync \
        github/auth github/repository github/pull-request github/issues github/actions github/releases \
        commits/commit commits/amend commits/show commits/history \
        repository/clone repository/status repository/info repository/init \
        staging/stage staging/unstage staging/restore staging/diff; do
        C2_IMPLEMENTED_ACTIONS[$impl]=1
    done
}

c2_router_list_implemented_groups() {
    local g="" a=""
    c2_router_init
    for g in init config git-config preferences repository staging commits branches remotes sync merge rebase stash history recovery tags worktree submodules lfs hooks security maintenance github workflows; do
        for a in $(c2_router_list_implemented_actions "$g"); do
            printf '%s\n' "$g"
            break
        done
    done
}

c2_router_group_menu_label() {
    local group="${1:-}"
    case "$group" in
        repository) printf '%s' "Repository — clone, status, info, init" ;;
        staging)    printf '%s' "Staging — stage, diff, unstage, restore" ;;
        *)          printf '%s' "${C2_GROUP_TITLE[$group]:-$group}" ;;
    esac
}

# Prints the shortcuts that work, wrapped and indented. Built from the routing
# tables, so help cannot drift from what is really implemented.
c2_router_implemented_shortcuts() {
    local w="" group="" action="" line=" "
    c2_router_init
    for w in "${C2_SHORTCUT_ORDER[@]}"; do
        read -r group action <<<"${C2_SHORTCUT[$w]}"
        c2_router_action_implemented "$group" "$action" || continue
        if ((${#line} + ${#w} + 1 > 76)); then
            printf '%s\n' "$line"
            line=" "
        fi
        line+=" $w"
    done
    printf '%s\n' "$line"
}

c2_router_implemented_shortcuts_help() {
    printf 'Shortcuts that work now:\n%s\n' "$(c2_router_implemented_shortcuts)"
    printf 'All groups and actions: c2 help, c2 help <group>\n'
}

c2_router_action_implemented() {
    local group="${1:-}" action="${2:-}" key=""
    c2_router_init
    key="${group}/${action}"
    [[ -n "${C2_IMPLEMENTED_ACTIONS[$key]:-}" ]]
}

c2_router_list_implemented_actions() {
    local group="${1:-}" a=""
    c2_router_init
    for a in ${C2_GROUP_ACTIONS[$group]:-}; do
        if c2_router_action_implemented "$group" "$a"; then
            printf '%s\n' "$a"
        fi
    done
}

c2_router_normalize_group() {
    local g="${1:-}"
    if [[ -n "${C2_GROUP_ALIAS[$g]:-}" ]]; then
        g="${C2_GROUP_ALIAS[$g]}"
    fi
    if [[ -n "${C2_GROUP_TITLE[$g]:-}" ]]; then
        printf '%s' "$g"
        return 0
    fi
    return 1
}

c2_router_normalize_action() {
    local group="${1:-}" action="${2:-}"
    local key="${group}:${action}"
    if [[ -n "${C2_ACTION_ALIAS[$key]:-}" ]]; then
        action="${C2_ACTION_ALIAS[$key]}"
    fi
    local a="" found=0
    for a in ${C2_GROUP_ACTIONS[$group]:-}; do
        if [[ "$a" == "$action" ]]; then
            found=1
            break
        fi
    done
    if ((found)); then
        printf '%s' "$action"
        return 0
    fi
    return 1
}

# Sets C2_ROUTE_GROUP, C2_ROUTE_ACTION; prints remaining args (quoted-safe via array ref not used — use global)
C2_ROUTE_ARGS=()

c2_router_resolve() {
    local -a args=("$@")
    local w1="" group="" action=""
    C2_ROUTE_GROUP=""
    C2_ROUTE_ACTION=""
    C2_ROUTE_ARGS=()

    c2_router_init

    w1="${args[0]:-}"
    if [[ -z "$w1" ]]; then
        return 1
    fi

    if [[ -n "${C2_SHORTCUT[$w1]:-}" ]]; then
        read -r C2_ROUTE_GROUP C2_ROUTE_ACTION <<<"${C2_SHORTCUT[$w1]}"
        if ! c2_router_action_implemented "$C2_ROUTE_GROUP" "$C2_ROUTE_ACTION"; then
            c2_die "$E_GENERAL" "Shortcut not implemented yet: c2 $w1" \
                "" "$(c2_router_implemented_shortcuts_help)"
        fi
        if ((${#args[@]} > 1)); then
            C2_ROUTE_ARGS=("${args[@]:1}")
        fi
        return 0
    fi

    if ! group="$(c2_router_normalize_group "$w1")"; then
        return 1
    fi

    C2_ROUTE_GROUP="$group"

    # Retired route: "repository config" was only ever a placeholder for Git
    # settings. It is not an alias (one engine only): point to the real commands.
    if [[ "$group" == "repository" && "${args[1]:-}" == "config" ]]; then
        c2_die "$E_USAGE" "c2 repository config no longer exists." \
            "" "Git settings (user.name, user.email, ...):  c2 git-config" \
            "C2 project settings (.c2/config):            c2 config"
    fi

    if ((${#args[@]} < 2)); then
        if [[ -n "${C2_GROUP_DEFAULT_ROUTE[$group]:-}" ]]; then
            read -r C2_ROUTE_GROUP C2_ROUTE_ACTION <<<"${C2_GROUP_DEFAULT_ROUTE[$group]}"
        elif [[ -n "${C2_GROUP_DEFAULT[$group]:-}" ]]; then
            C2_ROUTE_ACTION="${C2_GROUP_DEFAULT[$group]}"
        else
            C2_ROUTE_ACTION=""
        fi
        C2_ROUTE_ARGS=()
        return 0
    fi

    action="${args[1]}"
    if resolved="$(c2_router_normalize_action "$group" "$action")"; then
        C2_ROUTE_ACTION="$resolved"
        if ((${#args[@]} > 2)); then
            C2_ROUTE_ARGS=("${args[@]:2}")
        fi
        return 0
    fi

    if [[ -n "${C2_GROUP_DEFAULT_ROUTE[$group]:-}" ]]; then
        read -r C2_ROUTE_GROUP C2_ROUTE_ACTION <<<"${C2_GROUP_DEFAULT_ROUTE[$group]}"
        C2_ROUTE_ARGS=("${args[@]:1}")
        return 0
    fi
    if [[ -n "${C2_GROUP_DEFAULT[$group]:-}" ]]; then
        C2_ROUTE_ACTION="${C2_GROUP_DEFAULT[$group]}"
        C2_ROUTE_ARGS=("${args[@]:1}")
        return 0
    fi

    return 1
}

c2_router_dispatch() {
    local group="${1:-}" action="${2:-}"
    shift 2 || true
    local fn=""
    fn="$(c2_module_function "$group" "$action")"
    if [[ "${1:-}" != "-h" && "${1:-}" != "--help" ]]; then
        if ! c2_router_action_implemented "$group" "$action"; then
            c2_die "$E_GENERAL" "Command not implemented yet: c2 $group $action" \
                "" "$(c2_router_implemented_shortcuts_help)"
        fi
    fi
    c2_load_module "$group" "$action"
    if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
        if declare -F "${fn}_help" >/dev/null 2>&1; then
            "${fn}_help"
            return 0
        fi
    fi
    if ! declare -F "$fn" >/dev/null 2>&1; then
        c2_die "$E_GENERAL" "Command not implemented yet: c2 $group $action" \
            "" "$(c2_router_implemented_shortcuts_help)"
    fi
    "$fn" "$@"
}

c2_router_run_child() {
    local group="${1:-}" action="${2:-}"
    shift 2 || true
    local -a cmd=("$BASH" "$C2_ROOT/c2.sh")
    if ((${#C2_GLOBAL_FLAG_ARGS[@]} > 0)); then
        cmd+=("${C2_GLOBAL_FLAG_ARGS[@]}")
    fi
    cmd+=("$group" "$action" "$@")
    "${cmd[@]}"
}

c2_router_group_help() {
    local group="${1:-}"
    group="$(c2_router_normalize_group "$group" 2>/dev/null || true)"
    if [[ -z "$group" ]]; then
        c2_die "$E_USAGE" "Unknown group: ${1:-}"
    fi
    c2_section "${C2_GROUP_TITLE[$group]:-$group}"
    local a="" key="" desc=""
    for a in ${C2_GROUP_ACTIONS[$group]:-}; do
        key="${group}/${a}"
        desc="${C2_ACTION_DESC[$key]:-}"
        if ! c2_router_action_implemented "$group" "$a"; then
            desc="${desc:+$desc }(not built yet)"
        fi
        if [[ -n "$desc" ]]; then
            printf '  %-22s %s\n' "$a" "$desc"
        else
            printf '  %s\n' "$a"
        fi
    done
    # A group whose only action has its name (init, config, preferences) is run
    # without an action word: "c2 init init --help" would be an error.
    if [[ "${C2_GROUP_ACTIONS[$group]:-}" == "$group" ]]; then
        printf '\nRun: c2 %s --help\n' "$group"
    else
        printf '\nRun: c2 %s <action> --help\n' "$group"
    fi
}

c2_router_help() {
    cat <<'USAGE'
Usage: c2 [global options] <command> [args]

Global options:
  -h, --help       Help (c2 help [group])
  -V, --version    Version
  -v, --verbose    Debug logging
  -q, --quiet      Errors only
  -n, --dry-run    Print commands, do not run
  -y, --yes        Assume yes to confirmations
  --interactive    Force menus and prompts for this run
  --direct         No menus or prompts for this run (same as --no-interactive)
  --no-color       Disable color

Built-in:
  menu             Interactive menu (same as bare `c2` on a TTY)
  help [group]     List groups or actions in a group

Examples:
  c2 init
  c2 config                       (C2 project settings, .c2/config)
  c2 git-config                   (Git settings: user.name, user.email, ...)
  c2 clone
  c2 git-init my-app --gitignore nodejs
  c2 stage --all
  c2 save -m "WIP: login form"
  c2 branch create my-feature
  c2 sync
  c2 help staging                 (actions in one group)
USAGE
    printf '\nShortcuts (c2 <name>):\n'
    c2_router_implemented_shortcuts
    printf '\n%sGroups (more: c2 help <group>):%s\n' "$C_BOLD" "$C_RESET"
    local g=""
    for g in init config git-config preferences repository staging commits branches remotes sync merge rebase stash history recovery tags worktree submodules lfs hooks security maintenance github workflows; do
        printf '  %-14s %s\n' "$g" "${C2_GROUP_TITLE[$g]:-}"
    done
}

c2_group_menu() {
    local group="${1:-}" choice=0 a=""
    local -a actions=()
    group="$(c2_router_normalize_group "$group")" || return 1

    C2_MENU_ZERO="Back"
    mapfile -t actions < <(c2_router_list_implemented_actions "$group")

    if ((${#actions[@]} == 0)); then
        c2_warn "No implemented commands in this group yet."
        c2_info "Try: c2 clone, c2 status, c2 stage, c2 diff"
        c2_pause
        return 0
    fi

    while true; do
        # c2_menu draws the title + numbered list (same pattern as staging menus).
        c2_menu choice "${C2_GROUP_TITLE[$group]:-$group}" "${actions[@]}"
        if [[ "$choice" -eq 0 ]]; then
            return 0
        fi
        a="${actions[$((choice - 1))]}"
        c2_router_run_child "$group" "$a" || c2_pause
    done
}

c2_interactive() {
    local choice=0
    local -a groups=() labels=() g=""
    c2_router_init
    C2_MENU_ZERO="Exit"

    mapfile -t groups < <(c2_router_list_implemented_groups | sort -u)
    labels=()
    for g in "${groups[@]}"; do
        labels+=("$(c2_router_group_menu_label "$g")")
    done
    labels+=("Help — all groups and shortcuts")

    while true; do
        c2_banner
        if ((${#labels[@]} == 1)); then
            c2_warn "No command groups are fully implemented yet."
            c2_router_help
            c2_pause
            return 0
        fi
        c2_menu choice "What do you want to do?" "${labels[@]}"
        if [[ "$choice" -eq 0 ]]; then
            return 0
        fi
        if [[ "$choice" -eq ${#labels[@]} ]]; then
            c2_router_help
            c2_pause
            continue
        fi
        g="${groups[$((choice - 1))]}"
        c2_group_menu "$g"
    done
}
