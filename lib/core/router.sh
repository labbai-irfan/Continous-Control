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
declare -gA C2_GROUP_DESC=()
declare -gA C2_GROUP_ACTIONS=()
# Every group, the everyday ones first: the order of the help and the menus.
declare -gra C2_GROUP_ORDER=(
    staging commits files branches sync history recovery stash merge rebase tags remotes github
    workflows repository worktree submodules lfs hooks security maintenance tools init config git-config preferences
)
# Groups whose default action takes no words of its own, so another word after the
# group is a mistyped action ("c2 branch lst"), not an argument.
declare -gr C2_GROUPS_STRICT=" branches remotes stash worktree hooks submodules maintenance security history "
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
        "files:Files"
        "tools:Git tools"
    )
    local entry="" g="" t=""
    for entry in "${groups[@]}"; do
        g="${entry%%:*}"
        t="${entry#*:}"
        C2_GROUP_TITLE[$g]="$t"
    done

    C2_GROUP_DESC[init]="Set up C2 for this project"
    C2_GROUP_DESC[config]="C2 settings of this project"
    C2_GROUP_DESC[git-config]="Your Git name, email and other Git settings"
    C2_GROUP_DESC[preferences]="How C2 behaves on this computer"
    C2_GROUP_DESC[repository]="Clone, create and inspect a repository"
    C2_GROUP_DESC[staging]="Choose what goes into the next commit"
    C2_GROUP_DESC[commits]="Save, change and view commits"
    C2_GROUP_DESC[branches]="List, create, switch and clean up branches"
    C2_GROUP_DESC[remotes]="The servers this project is connected to"
    C2_GROUP_DESC[sync]="Download and upload commits"
    C2_GROUP_DESC[merge]="Bring another branch into this one"
    C2_GROUP_DESC[rebase]="Move your commits on top of another branch"
    C2_GROUP_DESC[stash]="Set unfinished work aside for later"
    C2_GROUP_DESC[history]="Browse and search past commits"
    C2_GROUP_DESC[recovery]="Undo mistakes and find lost work"
    C2_GROUP_DESC[tags]="Mark versions, such as v1.0.0"
    C2_GROUP_DESC[worktree]="Work on several branches in separate folders"
    C2_GROUP_DESC[submodules]="Repositories inside this repository"
    C2_GROUP_DESC[lfs]="Store large files outside normal Git history"
    C2_GROUP_DESC[hooks]="Checks that run before a commit or push"
    C2_GROUP_DESC[security]="Look for passwords and keys in the project"
    C2_GROUP_DESC[maintenance]="Check, clean and measure the repository"
    C2_GROUP_DESC[github]="Pull requests, issues, releases and CI runs"
    C2_GROUP_DESC[files]="Move, delete and clean up files"
    C2_GROUP_DESC[tools]="Any Git command, patches, export and notes"
    C2_GROUP_DESC[workflows]="Guided steps: save, sync, feature, release"

    C2_GROUP_ACTIONS[init]="init"
    C2_GROUP_ACTIONS[config]="config"
    C2_GROUP_ACTIONS[git-config]="show get set unset list"
    C2_GROUP_ACTIONS[preferences]="preferences"
    C2_GROUP_ACTIONS[repository]="init clone status info"
    C2_GROUP_ACTIONS[staging]="stage unstage restore diff"
    C2_GROUP_ACTIONS[commits]="commit amend history show"
    C2_GROUP_ACTIONS[branches]="list create switch rename delete compare upstream cleanup"
    C2_GROUP_ACTIONS[remotes]="list add remove rename update prune health"
    C2_GROUP_ACTIONS[sync]="fetch pull push"
    C2_GROUP_ACTIONS[merge]="merge conflicts continue abort"
    C2_GROUP_ACTIONS[rebase]="rebase interactive continue skip abort"
    C2_GROUP_ACTIONS[stash]="create list show apply pop branch drop clear cleanup"
    C2_GROUP_ACTIONS[history]="log today blame contributors reflog bisect search"
    C2_GROUP_ACTIONS[recovery]="undo recover reset revert cherry-pick"
    C2_GROUP_ACTIONS[tags]="create list delete push"
    C2_GROUP_ACTIONS[worktree]="list create remove prune"
    C2_GROUP_ACTIONS[submodules]="add init update sync status"
    C2_GROUP_ACTIONS[lfs]="install track status sync"
    C2_GROUP_ACTIONS[hooks]="install status manage"
    C2_GROUP_ACTIONS[security]="secrets sensitive-files security-check"
    C2_GROUP_ACTIONS[maintenance]="gc fsck prune repository-size update"
    C2_GROUP_ACTIONS[github]="auth repository pull-request issues actions releases cli"
    C2_GROUP_ACTIONS[files]="move remove clean"
    C2_GROUP_ACTIONS[tools]="git patch export note"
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
    C2_ACTION_DESC[workflows/save]="Stage and commit in one step"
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
    C2_ACTION_DESC[history/today]="What you did today and what is not sent yet"
    C2_ACTION_DESC[history/reflog]="Where HEAD/a branch has been (read-only)"
    C2_ACTION_DESC[history/bisect]="Find the commit that brought a bug (binary search)"
    C2_ACTION_DESC[history/search]="Search messages, code, files or authors (read-only)"
    C2_ACTION_DESC[merge/merge]="Merge a branch into the current one"
    C2_ACTION_DESC[merge/conflicts]="Solve conflicts step by step"
    C2_ACTION_DESC[merge/continue]="Finish a merge after resolving conflicts"
    C2_ACTION_DESC[merge/abort]="Cancel an in-progress merge (confirmed)"
    C2_ACTION_DESC[recovery/undo]="Take back the last step (confirmed; files are kept)"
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
    C2_ACTION_DESC[maintenance/update]="Get the newest version of C2 itself"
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
    C2_ACTION_DESC[files/move]="Rename or move files (git mv)"
    C2_ACTION_DESC[files/remove]="Delete files, or stop tracking them (git rm; confirmed)"
    C2_ACTION_DESC[files/clean]="Delete files Git does not track (listed and confirmed)"
    C2_ACTION_DESC[tools/git]="Run any Git command with any option (risky ones ask first)"
    C2_ACTION_DESC[tools/patch]="Save commits as files to send, or apply such files"
    C2_ACTION_DESC[tools/export]="Save one version as a zip or tar file"
    C2_ACTION_DESC[tools/note]="Attach extra text to a commit"
    C2_ACTION_DESC[history/blame]="Who last changed each line of a file (read-only)"
    C2_ACTION_DESC[history/contributors]="Who made how many commits (read-only)"
    C2_ACTION_DESC[branches/upstream]="Show or set the remote branch of a branch"
    C2_ACTION_DESC[stash/show]="Show the changes inside a stash (read-only)"
    C2_ACTION_DESC[stash/drop]="Delete one stash entry (confirmed)"
    C2_ACTION_DESC[stash/clear]="Delete every stash entry (confirmed)"
    C2_ACTION_DESC[stash/branch]="Continue a stash on a new branch"
    C2_ACTION_DESC[remotes/rename]="Rename a remote"
    C2_ACTION_DESC[remotes/prune]="Forget branches that were deleted on the server"
    C2_ACTION_DESC[submodules/add]="Put another repository inside this one"
    C2_ACTION_DESC[github/cli]="Run any gh command with any option (changes ask first)"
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
    C2_GROUP_ALIAS[file]=files
    C2_GROUP_ALIAS[prefs]=preferences
    C2_GROUP_ALIAS[preference]=preferences

    C2_ACTION_ALIAS[github:pr]=pull-request
    C2_ACTION_ALIAS[github:repo]=repository
    C2_ACTION_ALIAS[github:issue]=issues
    C2_ACTION_ALIAS[github:release]=releases
    C2_ACTION_ALIAS[github:run]=actions
    C2_ACTION_ALIAS[github:runs]=actions
    C2_ACTION_ALIAS[files:mv]=move
    C2_ACTION_ALIAS[files:rm]=remove
    C2_ACTION_ALIAS[remotes:rm]=remove
    C2_ACTION_ALIAS[remotes:set-url]=update
    C2_ACTION_ALIAS[worktree:add]=create
    C2_ACTION_ALIAS[history:shortlog]=contributors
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
        "move:files move"
        "mv:files move"
        "remove:files remove"
        "rm:files remove"
        "clean:files clean"
        "commit:commits commit"
        "amend:commits amend"
        "show:commits show"
        "log:history log"
        "today:history today"
        "blame:history blame"
        "contributors:history contributors"
        "reflog:history reflog"
        "bisect:history bisect"
        "search:history search"
        "fetch:sync fetch"
        "pull:sync pull"
        "push:sync push"
        "undo:recovery undo"
        "update:maintenance update"
        "reset:recovery reset"
        "revert:recovery revert"
        "cherry-pick:recovery cherry-pick"
        "recover:recovery recover"
        "switch:branches switch"
        "pr:github pull-request"
        "run:workflows run"
        "feature:workflows feature"
        "release:workflows release"
        "patch:tools patch"
        "export:tools export"
        "note:tools note"
        "git:tools git"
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
        history/log history/today history/reflog history/bisect history/search \
        merge/merge merge/conflicts merge/continue merge/abort \
        recovery/undo recovery/recover recovery/reset recovery/revert recovery/cherry-pick \
        rebase/rebase rebase/interactive rebase/continue rebase/skip rebase/abort \
        worktree/list worktree/create worktree/remove worktree/prune \
        maintenance/gc maintenance/fsck maintenance/prune maintenance/repository-size maintenance/update \
        hooks/status hooks/install hooks/manage \
        security/secrets security/sensitive-files security/security-check \
        submodules/init submodules/update submodules/sync submodules/status \
        workflows/save workflows/doctor workflows/run workflows/sync workflows/feature \
        workflows/release workflows/cleanup \
        lfs/install lfs/track lfs/status lfs/sync \
        github/auth github/repository github/pull-request github/issues github/actions github/releases \
        commits/commit commits/amend commits/show commits/history \
        repository/clone repository/status repository/info repository/init \
        files/move files/remove files/clean \
        tools/git tools/patch tools/export tools/note \
        history/blame history/contributors branches/upstream \
        stash/show stash/drop stash/clear stash/branch \
        remotes/rename remotes/prune submodules/add github/cli \
        staging/stage staging/unstage staging/restore staging/diff; do
        C2_IMPLEMENTED_ACTIONS[$impl]=1
    done
}

c2_router_list_implemented_groups() {
    local g="" a=""
    c2_router_init
    for g in "${C2_GROUP_ORDER[@]}"; do
        for a in $(c2_router_list_implemented_actions "$g"); do
            printf '%s\n' "$g"
            break
        done
    done
}

c2_router_group_menu_label() {
    local group="${1:-}"
    printf '%-12s %s' "${C2_GROUP_TITLE[$group]:-$group}" "${C2_GROUP_DESC[$group]:-}"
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

    if [[ "$action" != -* && "$C2_GROUPS_STRICT" == *" $group "* ]]; then
        return 1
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

Everyday commands:
  c2               Menu
  c2 status        What has changed
  c2 save          Save your work (stage and commit)
  c2 sync          Get and send commits
  c2 switch        Go to another branch
  c2 undo          Take back the last step
  c2 log           Recent commits
  c2 today         What you did today
  c2 doctor        Check that everything is set up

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
  completion       Set up the Tab key for your shell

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
    for g in "${C2_GROUP_ORDER[@]}"; do
        printf '  %-14s %s\n' "$g" "${C2_GROUP_DESC[$g]:-}"
    done
}

c2_group_menu() {
    local group="${1:-}" choice=0 a=""
    local -a actions=()
    group="$(c2_router_normalize_group "$group")" || return 1

    C2_MENU_ZERO="Back"
    mapfile -t actions < <(c2_router_list_implemented_actions "$group")
    local -a labels=()
    for a in "${actions[@]+"${actions[@]}"}"; do
        labels+=("$(printf '%-16s %s' "$a" "${C2_ACTION_DESC[$group/$a]:-}")")
    done

    if ((${#actions[@]} == 0)); then
        c2_warn "No implemented commands in this group yet."
        c2_info "Try: c2 clone, c2 status, c2 stage, c2 diff"
        c2_pause
        return 0
    fi

    while true; do
        # c2_menu draws the title + numbered list (same pattern as staging menus).
        c2_menu choice "${C2_GROUP_TITLE[$group]:-$group}" "${labels[@]}"
        if [[ "$choice" -eq 0 ]]; then
            return 0
        fi
        a="${actions[$((choice - 1))]}"
        c2_router_run_child "$group" "$a" || true
        c2_pause
    done
}

# One line about the current repository, for the top of the menu.
# Fills _C2_HOME_ENTRIES for a repository, the most useful action first. Reads the
# result store of c2_status_collect. In the normal case there are always the same
# seven, so "All commands" and "Help" keep their numbers.
_C2_HOME_ENTRIES=()
_c2_home_entries() {
    local op="" sync="Sync: get and send commits|workflows sync" save="Save my work|workflows save"
    local see="See what changed|repository status" log="Recent commits|history log" get="" send=""
    local -a move=("Switch to another branch|branches switch" "Start a new branch|branches create"
        "Undo the last step|recovery undo")
    op="$(_c2_status_blocking_op)"

    # Nothing else works until this is finished.
    if ((_C2_CHANGES_N_CONFLICTS > 0)) || [[ -n "$op" && "$op" != am ]]; then
        _C2_HOME_ENTRIES=()
        if ((_C2_CHANGES_N_CONFLICTS > 0)); then _C2_HOME_ENTRIES+=("Solve the conflicts|merge conflicts"); fi
        case "$op" in
            merge | rebase)
                ((_C2_CHANGES_N_CONFLICTS > 0)) || _C2_HOME_ENTRIES+=("Finish the $op|$op continue")
                _C2_HOME_ENTRIES+=("Cancel the $op|$op abort")
                ;;
            cherry-pick | revert)
                ((_C2_CHANGES_N_CONFLICTS > 0)) || _C2_HOME_ENTRIES+=("Finish the $op|recovery $op --continue")
                _C2_HOME_ENTRIES+=("Cancel the $op|recovery $op --abort")
                ;;
        esac
        _C2_HOME_ENTRIES+=("$see" "$log")
        return 0
    fi

    if _c2_status_unpublished; then
        sync="Publish this branch|sync push"
    elif ((${_C2_CHANGES_AHEAD:-0} + ${_C2_CHANGES_BEHIND:-0} > 0)); then
        if ((_C2_CHANGES_BEHIND > 0)); then get="get $(_c2_status_count "$_C2_CHANGES_BEHIND" commit)"; fi
        if ((_C2_CHANGES_AHEAD > 0)); then send="send $(_c2_status_count "$_C2_CHANGES_AHEAD" commit)"; fi
        sync="Sync: $get${get:+${send:+ and }}$send|workflows sync"
    fi
    if ((${#_C2_CHANGES_REC_XY[@]} > 0)); then
        if [[ "$_C2_STATUS_HAS_REMOTE" == true ]]; then
            _C2_HOME_ENTRIES=("$save" "$sync" "$see" "${move[@]}" "$log")
        else
            _C2_HOME_ENTRIES=("$save" "$see" "${move[@]}" "$log" "$sync")
        fi
    elif [[ "$_C2_STATUS_HAS_REMOTE" == true ]]; then
        _C2_HOME_ENTRIES=("$sync" "${move[@]}" "$log" "$see" "$save")
    else
        _C2_HOME_ENTRIES=("${move[@]}" "$log" "$see" "$save" "$sync")
    fi
}

_c2_all_commands_menu() {
    local choice=0 g=""
    local -a groups=() labels=()
    mapfile -t groups < <(c2_router_list_implemented_groups)
    for g in "${groups[@]}"; do labels+=("$(c2_router_group_menu_label "$g")"); done
    while true; do
        C2_MENU_ZERO="Back"
        c2_menu choice "All commands" "${labels[@]}"
        if [[ "$choice" -eq 0 ]]; then return 0; fi
        c2_group_menu "${groups[$((choice - 1))]}"
    done
}

c2_interactive() {
    local choice=0 entry="" run=""
    local -a entries=() labels=() words=()
    c2_router_init

    while true; do
        c2_banner
        # "label|group action", or "label|:function" for a screen of the menu itself
        if c2_is_git_repo; then
            c2_load_module status collect
            c2_load_module status render
            c2_status_collect
            c2_status_line
            _c2_home_entries
            entries=("${_C2_HOME_ENTRIES[@]}")
        else
            printf 'This folder is not a Git repository.\n'
            entries=("Clone a repository|repository clone"
                "Create a repository here|repository init")
        fi
        entries+=("All commands|:_c2_all_commands_menu" "Help|:c2_router_help")
        labels=()
        for entry in "${entries[@]}"; do labels+=("${entry%%|*}"); done

        C2_MENU_ZERO="Exit"
        c2_menu choice "What do you want to do?" "${labels[@]}"
        if [[ "$choice" -eq 0 ]]; then return 0; fi
        run="${entries[$((choice - 1))]#*|}"
        if [[ "$run" == :* ]]; then
            "${run#:}"
            [[ "$run" == :_c2_all_commands_menu ]] && continue
        else
            read -r -a words <<<"$run"
            c2_router_run_child "${words[@]}" || true
        fi
        c2_pause
    done
}

# ------------------------------------------------------------------------------
# c2_router_suggest WORD CANDIDATES...
#   Prints the candidate that WORD was probably meant to be, or nothing.
#   Counts wrong, missing, extra and swapped letters: one is allowed in a short
#   word, two in a longer one. The start of a word counts too ("stat").
# ------------------------------------------------------------------------------
c2_router_suggest() {
    local word="${1:-}" cand="" best="" i=0 j=0 cost=0 v=0 limit=2 best_score=99
    shift || true
    local n=${#word} m=0
    local -a prev2=() prev=() row=()
    if ((n < 2 || n > 24)); then return 0; fi
    if ((n < 5)); then limit=1; fi
    for cand in "$@"; do
        m=${#cand}
        if ((n >= 3)) && [[ "$cand" == "$word"* ]]; then
            v=1
        elif ((m - n > limit || n - m > limit)); then
            continue
        else
            prev=()
            for ((j = 0; j <= m; j++)); do prev[j]=$j; done
            for ((i = 1; i <= n; i++)); do
                row=("$i")
                for ((j = 1; j <= m; j++)); do
                    cost=1
                    if [[ "${word:i-1:1}" == "${cand:j-1:1}" ]]; then cost=0; fi
                    v=$((prev[j - 1] + cost))
                    if ((prev[j] + 1 < v)); then v=$((prev[j] + 1)); fi
                    if ((row[j - 1] + 1 < v)); then v=$((row[j - 1] + 1)); fi
                    if ((i > 1 && j > 1)) && [[ "${word:i-1:1}" == "${cand:j-2:1}" &&
                        "${word:i-2:1}" == "${cand:j-1:1}" ]] && ((prev2[j - 2] + 1 < v)); then
                        v=$((prev2[j - 2] + 1))
                    fi
                    row[j]=$v
                done
                prev2=("${prev[@]}")
                prev=("${row[@]}")
            done
            v=${prev[m]}
        fi
        if ((v <= limit && v < best_score)); then
            best="$cand"
            best_score=$v
        fi
    done
    printf '%s' "$best"
}

# Stops with "unknown command", the likely one, and where to look.
c2_router_unknown() {
    local word="${1:-}" sub="${2:-}" group="" guess="" key="" shown=""
    if group="$(c2_router_normalize_group "$word")"; then
        local -a names=()
        read -r -a names <<<"${C2_GROUP_ACTIONS[$group]}"
        for key in "${!C2_ACTION_ALIAS[@]}"; do
            if [[ "$key" == "$group:"* ]]; then names+=("${key#*:}"); fi
        done
        guess="$(c2_router_suggest "$sub" "${names[@]}")"
        c2_display_escape "$sub"
        c2_die "$E_USAGE" "Unknown $word command: $C2_DISPLAY_OUT" ${guess:+"Did you mean:  c2 $word $guess"} \
            "" "It can be: ${C2_GROUP_ACTIONS[$group]}" "Run: c2 help $word"
    fi
    # Words from Git and other tools that have another name here.
    case "$word" in
        checkout) guess=switch ;;
        publish | upload) guess=push ;;
        download) guess=pull ;;
        shortlog) guess="contributors" ;;
        annotate) guess="blame" ;;
        format-patch | am | apply) guess="patch" ;;
        archive) guess="export" ;;
        notes) guess="note" ;;
        *)
            guess="$(c2_router_suggest "$word" "${C2_SHORTCUT_ORDER[@]}" "${C2_GROUP_ORDER[@]}" \
                "${!C2_GROUP_ALIAS[@]}" menu help version completion)"
            ;;
    esac
    c2_display_escape "$word"
    shown="$C2_DISPLAY_OUT"
    if git --list-cmds=main,nohelpers 2>/dev/null | grep -qxF -- "$word"; then
        c2_die "$E_USAGE" "C2 has no command of its own for: git $shown" ${guess:+"Did you mean:  c2 $guess"} \
            "The Git command itself, with all its options:  c2 git $shown"
    fi
    c2_die "$E_USAGE" "Unknown command: $shown" ${guess:+"Did you mean:  c2 $guess"} "Run: c2 --help"
}
