# C2: Blueprint

**Status:** Long-range specification. For what is actually implemented today, see [ROADMAP.md](ROADMAP.md) (Implementation status) and [lib/LIBRARY.md](lib/LIBRARY.md).

Reference only. Converted from `BLUEPRINT.txt`.

```text
Sections
  1.  Architecture & execution flow
  2.  Constants to hard-code (version, exit codes, config keys, defaults)
  3.  Core API contract (lib/core/*.sh)
  4.  Router tables (groups, actions, aliases, shortcuts)
  5.  Module reference (every command -> git/gh calls -> danger level)
  6.  Workflows (save, sync, feature, release, cleanup, doctor)
  7.  Security heuristics (filenames + content patterns)
  8.  Hook templates
  9.  .gitignore template contents
  10. Tests plan
  11. Bash pitfalls under `set -Eeuo pipefail`
  12. Build order checklist


```

## 1. ARCHITECTURE & EXECUTION FLOW

```text
  user
   |-- bin/c2      tiny launcher: resolve its own real path
   |                           (follow symlinks with a readlink loop, since
   |                           macOS has no `readlink -f`), then
   |                           `exec bash <root>/c2.sh "$@"`
   v
  c2.sh            entry point + router
   1. Check Bash >= 4 (BASH_VERSINFO[0]); else exit 3 with
      "macOS: brew install bash".
   2. set -Eeuo pipefail
   3. Resolve C2_ROOT (same symlink loop).
   4. source lib/core/common.sh   (common.sh sources the other core files)
   5. c2_bootstrap: platform -> config -> traps -> colors -> logger
   6. Parse global flags (only BEFORE the command):
        -h --help | -V --version | -v --verbose | -q --quiet
        -n --dry-run | -y --yes | --no-color | --  (end of flags)
      Unknown flag -> exit 2.
      Re-run colors/logger init after flags.
   7. No command left -> interactive menu (if stdin+stdout are TTYs),
      otherwise print help.
   8. Resolve command -> (group, action, remaining args)  [section 4]
   9. Dispatch:
        - source lib/<group>/<action>.sh (only once)
        - function name = c2_<group>_<action with - replaced by _>
            e.g. recovery/cherry-pick.sh -> c2_recovery_cherry_pick
        - if any arg before "--" is -h/--help -> call <fn>_help
        - else call <fn> "$@"
  10. Exit with the function's status.

  Module files are LIBRARIES (sourced, not executed). Each one:
    - has the standard header comment block
    - refuses direct execution (compare BASH_SOURCE[0] with $0)
    - defines exactly: c2_<group>_<action> and c2_<group>_<action>_help
    - may define private helpers named _c2_<group>_<action>_*
    - uses ONLY core functions for prompts, confirmation, logging,
      validation and running commands.

  Cross-module reuse (no duplication):
    workflows/sync     -> calls c2_sync_fetch / c2_sync_pull / c2_sync_push (there is no sync/sync;
                          `c2 sync` is routed to workflows/sync, `c2 sync fetch|pull|push` to the group)
    workflows/cleanup  -> calls c2_branches_cleanup, worktree prune, gc
    workflows/doctor   -> reuses check functions from lib/doctor/checks.sh
    security/security-check -> reuses secrets.sh + sensitive-files.sh
    Load another module with a core helper: c2_load_module <group> <action>

  Interactive menu:
    Main menu = 20 groups (numbered 1..20, 0 = Exit).
    Group menu = its actions with descriptions (0 = Back).
    Selected action runs as a CHILD PROCESS:
      bash <root>/c2.sh <passthrough flags> <group> <action>
    so a fatal error (exit) returns to the menu instead of killing it.
    Actions prompt for missing required arguments when interactive.
    After each action: "Press Enter to continue".


```

## 2. CONSTANTS TO HARD-CODE

```text
Version (ONE place only, lib/core/common.sh):
  C2_VERSION="0.1.0"
  C2_PROG="c2"          (name shown in help text)

Paths (common.sh, derived from C2_ROOT, never machine-specific):
  C2_LIB_DIR=$C2_ROOT/lib   C2_CORE_DIR=$C2_LIB_DIR/core
  C2_TEMPLATES_DIR=$C2_ROOT/templates   C2_CONFIG_DIR=$C2_ROOT/config

Exit codes (lib/core/errors.sh - already written):
  0 E_SUCCESS   1 E_GENERAL    2 E_USAGE       3 E_DEPENDENCY
  4 E_VALIDATION 5 E_GIT       6 E_GITHUB      7 E_CANCELLED
  8 E_REPO_STATE

Config keys (whitelist - ignore anything else with a warning):
  KEY                      DEFAULT        MEANING
  LOG_LEVEL                info           debug|info|warn|error
  LOG_FILE                 (empty)        path to append a plain log
  COLOR_ENABLED            auto           auto|true|false
  AUTO_FETCH               true           fetch before status/sync/release
  AUTO_PRUNE               true           add --prune to fetch
  DEFAULT_REMOTE           origin
  DEFAULT_BASE_BRANCH      main           base for feature/compare/cleanup
  PROTECTED_BRANCHES       "main master develop"  never auto-deleted,
                                          extra warning on force push
  CONFIRM_DESTRUCTIVE      true           false = warn but skip [y/N]
                                          (force ops STILL prompt)
  DRY_RUN                  false
  GITHUB_ENABLED           true           false disables github group
  GITHUB_CLI_REQUIRED      false          true = doctor fails without gh
  HOOKS_ENABLED            true           false = hooks install refuses
  SYNC_STRATEGY            rebase         rebase|merge|ff-only (diverged)
  CONVENTIONAL_COMMITS     false          validate "type(scope): msg"
  LARGE_FILE_THRESHOLD_MB  10             security/size checks
  HISTORY_LIMIT            20             default -n for log/history
  RELEASE_CHECK_COMMAND    (empty)        e.g. "make test", run before tag
  SHOW_BANNER              true
  NEVER in config: ASSUME_YES (only via --yes), tokens, usernames, repos.

Config load order (later wins):
  1. built-in defaults in common.sh (so a missing file still works)
  2. $C2_ROOT/config/defaults.conf
  3. ${XDG_CONFIG_HOME:-$HOME/.config}/c2/config
  4. file named by env C2_CONFIG
  5. env vars C2_<KEY>  (e.g. C2_LOG_LEVEL=debug)
  6. CLI flags (--verbose, --quiet, --dry-run, --no-color)
  Do NOT load a per-repository config file: a cloned repo could inject
  RELEASE_CHECK_COMMAND and run code.

Config parser rules (never `source` the file):
  read line by line; strip trailing \r (Windows editors); skip blank/#;
  match ^KEY=VALUE with KEY [A-Z_][A-Z0-9_]*; strip "..." or '...';
  unquoted value: cut at #, trim spaces; assign only whitelisted keys
  with printf -v.

Booleans accepted everywhere: true|yes|1|on|y   (case-insensitive)

Platform detection (C2_OS):
  MSYSTEM env set            -> gitbash
  uname -s Linux + (WSL_DISTRO_NAME set or /proc/version has
           "microsoft")      -> wsl
  Linux -> linux   Darwin -> macos   CYGWIN* -> cygwin   else unknown

Required commands (doctor/dependency check): git awk sed grep sort mktemp
Optional: gh, git-lfs, shellcheck (dev only), du


```

## 3. CORE API CONTRACT

```text
Rule: query helpers ALWAYS return 0 and print "" when absent (safe inside
$(...)); predicates (c2_is_*/c2_has_*) return 0/1 for use in `if`;
c2_require_*/c2_validate_* print a readable error and EXIT.

---- errors.sh (written) ------------------------------------------------------
  c2_die <code> <message> [detail lines...]  -> "ERROR: message" + details
  c2_cancelled [message]                      -> exit 7
  c2_register_cleanup <function-name>         (names only, no eval)
  c2_mktemp <varname> [-d]                    (auto-deleted on exit)
  c2_errors_init                              installs ERR/EXIT/INT/TERM traps

---- colors.sh (written) ------------------------------------------------------
  c2_colors_init; C_SUCCESS C_ERROR C_WARNING C_INFO C_MUTED C_HEADING
  C_BOLD C_RESET; C2_SYM_OK/FAIL/WARN/INFO/ARROW/BULLET/RULE/SKIP
  c2_paint <role> <text>   (role: success|error|warning|info|muted|heading|bold)

---- logger.sh (written) ------------------------------------------------------
  c2_debug c2_info c2_success c2_warn c2_error  (all to stderr)
  c2_log_cmd <cmd...>  c2_format_cmd <cmd...>  c2_redact <text>
  c2_logger_init  c2_log_file_write <level> <msg>

---- common.sh ----------------------------------------------------------------
  c2_bootstrap                 platform, config, traps, colors, logger
  c2_load_settings               see section 2
  c2_detect_platform           sets C2_OS
  c2_is_true <value>
  c2_has_command <name>        command -v
  c2_missing_dependencies      prints missing required commands
  c2_load_module <group> <action>   source once; die if file missing
  c2_cwd                       prints $PWD
  c2_is_git_repo               git rev-parse --is-inside-work-tree
  c2_repo_root                 git rev-parse --show-toplevel
  c2_git_dir                   git rev-parse --absolute-git-dir
  c2_has_commits               git rev-parse --verify -q HEAD
  c2_current_branch            git branch --show-current ("" = detached)
  c2_upstream                  git rev-parse --abbrev-ref
                                 --symbolic-full-name @{upstream}
  c2_ahead_behind [ref]        git rev-list --left-right --count HEAD...<ref>
                                 -> "ahead behind"
  c2_is_dirty [--no-untracked] git status --porcelain [--untracked-files=no]
  c2_branch_exists <name>      git show-ref --verify -q refs/heads/<name>
  c2_remote_branch_exists <remote> <name>   refs/remotes/<remote>/<name>
  c2_tag_exists <name>         refs/tags/<name>
  c2_operation_in_progress     prints merge|rebase|am|cherry-pick|revert|
                               bisect|"" by checking in the git dir:
                                 rebase-merge/ or rebase-apply/ -> rebase
                                 rebase-apply/applying          -> am
                                 MERGE_HEAD -> merge
                                 CHERRY_PICK_HEAD -> cherry-pick
                                 REVERT_HEAD -> revert
                                 BISECT_LOG -> bisect
  c2_conflicted_files          git diff --name-only --diff-filter=U
  c2_is_protected_branch <name>  word match in PROTECTED_BRANCHES
  c2_default_base_branch       DEFAULT_BASE_BRANCH, else remote HEAD
                                 (git symbolic-ref refs/remotes/origin/HEAD)

---- ui.sh --------------------------------------------------------------------
  c2_banner                    "C2 v0.1.0" + rule (SHOW_BANNER)
  c2_rule [width=36]           line of C2_SYM_RULE
  c2_section <title>           blank line, heading, rule
  c2_kv <key> <value>          "  %-20s %s"
  c2_status <ok|warn|fail|info|skip> <label> [detail]   doctor-style line
  c2_step <n> <total> <text>   "[n/total] text" progress
  c2_table <header> <rows...>  fields separated by TAB; pad to widest
  c2_menu <var> <title> <options...>   numbered 1..N, 0 = C2_MENU_ZERO
                               ("Back"/"Exit"); re-ask on bad input;
                               EOF -> 0; result via printf -v
  c2_prompt <var> <question> [default]  prompt to stderr; EOF -> return 1
  c2_prompt_required <var> <label> [current]  use current if set, else
                               prompt; still empty -> die E_USAGE
                               "Missing required argument: <label>"
  c2_pause                     "Press Enter to continue"
  c2_is_interactive            [[ -t 0 && -t 1 ]]
  NOTE: print prompts with printf >&2, then read. `read -p` does not show
  the prompt when stdin is not a terminal.

---- picker.sh ----------------------------------------------------------------
  Multi-select numbered lists (items + optional labels). Callers set arrays,
  then print/pick. Result in _C2_PICKER_SELECTED.
  c2_picker_reset
  c2_print_numbered_list [empty-msg] [max-rows]  truncates at C2_PICKER_LIST_MAX (40)
  c2_pick_by_numbers [prompt]          Enter or "all" = all items; else 1 3 ...
  c2_pick_one_interactive [title]      fzf, else Up/Down+Enter, else type one number
  c2_pick_files_interactive [title] [skip-list=1]  menu: All | one (arrows) | several
  Change file lists: lib/changes/files.sh (support library, not routed). It is the
  one parser of `git status --porcelain=v1 -z --branch` (two-column XY, rename/copy
  two-record entries, unmerged states, branch/upstream/ahead-behind, counts); status
  renders from it and staging uses its lists. See docs/commands/status.md.
  c2 status and staging load it via c2_load_module changes files.
  Numbered-list UI: lib/core/picker.sh (always via core bootstrap).

---- spinner.sh ---------------------------------------------------------------
  Activity indicator on stderr while external commands run (interactive TTY).
  SHOW_SPINNER=true (config); off for --dry-run, --quiet (LOG_LEVEL=error), non-TTY.
  c2_spinner_enabled  c2_spinner_message_for "$@"
  c2_spinner_start <msg>  c2_spinner_stop [code]
  c2_spinner_run <msg> -- <cmd> ...   |   c2_loader_run (alias)
  Wired into c2_run, c2_run_read, c2_capture via _c2_run_exec_with_spinner.
  Static workflow steps: c2_step in ui.sh (not a spinner).

---- progress.sh --------------------------------------------------------------
  Determinate bars and indeterminate bar loader (stderr).
  PROGRESS_STYLE=bar uses c2_progress_bar_run in _c2_run_exec_with_spinner.
  c2_activity_ui_enabled (same as c2_spinner_enabled)
  c2_progress_bar <cur> <total> [label] [width]
  c2_progress_bar_line / c2_progress_step (with c2_step)
  c2_progress_bar_start | stop | run  |  c2_loader_bar_run

---- validation.sh ------------------------------------------------------------
  Predicates (0/1):
    c2_is_valid_branch_name <n>   not empty, not starting "-",
                                  git check-ref-format --branch <n>
    c2_is_valid_tag_name <t>      not starting "-",
                                  git check-ref-format refs/tags/<t>
    c2_is_valid_url <u>           ^(https?|ssh|git|file)://  or
                                  scp-like ^[^@]+@[^:]+:.+  or existing dir
    c2_is_positive_int <n>        ^[1-9][0-9]*$
    c2_is_valid_semver <v>        ^v?[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$
  Enforcers (die with E_VALIDATION unless noted):
    c2_validate_branch_name, c2_validate_tag_name, c2_validate_url,
    c2_validate_repo_path (dir exists or parent exists)
    c2_require_arg <label> <value>        -> E_USAGE
    c2_require_command <cmd> [hint]       -> E_DEPENDENCY
    c2_require_repo                       -> E_REPO_STATE, message:
        ERROR: This operation requires a Git repository.
        Current directory:
          <pwd>
        Initialize a repository with:
          git init
        or run the command from an existing repository.
    c2_require_commits                    -> E_REPO_STATE
    c2_require_branch                     not detached -> E_REPO_STATE
    c2_require_no_operation               merge/rebase/... -> E_REPO_STATE
                                          (tell user continue/abort cmd)
    c2_require_clean_worktree [--allow-untracked]  -> E_REPO_STATE

---- confirmation.sh ----------------------------------------------------------
  c2_confirm <question> [default N|Y]  -> 0 yes / 1 no
      --yes -> 0.  dry-run -> 0 (note "[dry-run] would ask: ...").
      EOF on stdin -> 1 and warn "non-interactive; use --yes".
      Accept y/yes/n/no/"" (default); re-ask otherwise.
  c2_confirm_or_cancel <question>      no -> c2_cancelled
  c2_confirm_destructive <warning> <operation string>
      prints:
        WARNING: <warning>
        Operation:
          <operation>
        Continue? [y/N]
      dry-run -> continue (nothing runs anyway).
      --yes -> continue, log "auto-confirmed by --yes".
      CONFIRM_DESTRUCTIVE=false -> warning shown, no prompt.
      no -> c2_cancelled.
  c2_confirm_force <warning> <operation>
      force push / reset --hard / rewrite of pushed history:
      must TYPE "yes" (not just y). Only --yes bypasses. Ignores
      CONFIRM_DESTRUCTIVE=false.

---- command.sh / git.sh / github.sh ------------------------------------------
  (implemented as three files: command.sh = generic runner, git.sh = c2_git*, github.sh = c2_gh*)
  c2_run <cmd...>        MUTATING. log; dry-run -> print
                         "[dry-run] would run: <cmd>" and return 0;
                         else run and return the real exit status.
  c2_run_read <cmd...>   READ-ONLY. always runs (even in dry-run).
  c2_capture <cmd...>    always runs; sets C2_CMD_STDOUT, C2_CMD_STDERR,
                         C2_CMD_STATUS via temp files; returns status.
                         Do not call inside $(...).
  c2_git <args...>       mutating git; on failure die E_GIT with:
                           Command / Exit code / Directory lines
  c2_git_try <args...>   mutating git; returns status (caller handles,
                         e.g. merge conflicts)
  c2_git_read <args...>  read-only git
  c2_git_version_ge <maj> <min>   parse `git --version`
  c2_git_switch [-c] <branch> [start]  uses `git switch` if git >= 2.23,
                         else `git checkout [-b]`
  c2_gh <args...>        mutating gh; failure -> die E_GITHUB
  c2_gh_read <args...>   read-only gh
  c2_gh_require [--no-auth]
      GITHUB_ENABLED=false -> die E_GITHUB "GitHub integration disabled"
      gh missing -> die E_DEPENDENCY with install hints:
        macOS: brew install gh | Debian/Ubuntu/WSL: apt install gh
        Windows: winget install --id GitHub.cli | https://cli.github.com
      `gh auth status` fails -> die E_GITHUB "Run: gh auth login"
      NEVER ask for a token in the terminal.
  c2_is_dry_run          c2_is_true "$DRY_RUN"

Dry-run policy: mutating commands (including fetch, since it rewrites
remote-tracking refs) are printed not run; read-only queries still run so
the preview is real. Never fake command output.


```

## 4. ROUTER TABLES (c2.sh + lib/core/router.sh)

Implementation: **`lib/core/router.sh`** (`c2_router_init`, `c2_router_resolve`, `c2_interactive`, `c2_group_menu`).  
`c2.sh` parses global flags and calls into the router.


```text
Group order + menu titles:
  1 repository  Repository      11 recovery    Recovery
  2 staging     Staging         12 tags        Tags
  3 commits     Commits         13 worktree    Worktrees
  4 branches    Branches        14 submodules  Submodules
  5 remotes     Remotes         15 lfs         Git LFS
  6 sync        Sync            16 hooks       Hooks
  7 merge       Merge           17 security    Security
  8 rebase      Rebase          18 maintenance Maintenance
  9 stash       Stash           19 github      GitHub
 10 history     History         20 workflows   Workflows

Actions per group:
  repository  init clone status info doctor
  staging     stage unstage restore diff
  commits     commit amend history show
  branches    list create switch rename delete compare cleanup
  remotes     list add remove update health
  sync        fetch pull push sync
  merge       merge conflicts continue abort
  rebase      rebase interactive continue skip abort
  stash       create list apply pop cleanup
  history     log reflog bisect search
  recovery    recover reset revert cherry-pick
  tags        create list delete push
  worktree    list create remove prune
  submodules  init update sync status
  lfs         install track status sync
  hooks       install status manage
  security    secrets sensitive-files security-check
  maintenance gc fsck prune repository-size
  github      auth repository pull-request issues actions releases
  workflows   save sync feature release cleanup doctor

Two configuration groups sit next to the 20 menu groups and are never merged:
  config      config                       C2 project configuration (.c2/config)
  git-config  show get set unset list      Git configuration (via git config)
"repository config" no longer exists (it was a placeholder); the router answers
it with a pointer to git-config and config. The group name has a hyphen, so
c2_module_function maps it to c2_git_config_<action>.

Group aliases:
  repo->repository  branch->branches  remote->remotes  tag->tags
  worktrees->worktree  submodule->submodules  hook->hooks
  maint->maintenance  gh->github  workflow->workflows

Action aliases:
  github: pr->pull-request repo->repository issue->issues
          release->releases run|runs->actions
  branches: ls->list new->create checkout->switch
  stash: save|push->create   tags: ls->list

Top-level shortcuts (single word -> group/action):
  status info init clone config doctor   -> repository/*
  add stage unstage restore diff         -> staging/*   (add->stage)
  commit amend show                      -> commits/*
  log reflog bisect search               -> history/*
  fetch pull push                        -> sync/*
  reset revert cherry-pick recover       -> recovery/*
  switch -> branches/switch    pr -> github/pull-request

Default action when the next word is not a known action:
  sync->sync  merge->merge  rebase->rebase
  (so `sync`, `merge feature/x`, `rebase main` work)
Other groups with no action: TTY -> group menu, else group help.

Built-in commands: help [group], version, menu.

Resolution algorithm:
  w1 = first word
  if w1 in shortcuts          -> group/action from table, rest = args
  elif w1 is group or alias   -> w2 = action or action alias?
                                 yes -> that action, rest = args after w2
                                 no  -> default action (if any) with all
                                        remaining args, else menu/help
  else die E_USAGE "Unknown command: w1" + "Run: c2 --help"

`github pr create` -> github/pull-request with args "create": the github
modules take a sub-command as their first argument.


```

## 5. MODULE REFERENCE

```text
Format: action [syntax]  -> commands  -> danger (none/low/confirm/DESTRUCTIVE/FORCE)
"confirm" = c2_confirm, DESTRUCTIVE = c2_confirm_destructive,
FORCE = c2_confirm_force.  All mutating calls go through c2_git/c2_run.

---- repository ---------------------------------------------------------------
init [dir] [--branch NAME] [--gitignore TEMPLATE]
  refuse if dir is already a repo root (git -C dir rev-parse --show-toplevel)
  git init <dir>; git -C <dir> symbolic-ref HEAD refs/heads/<branch>
    (portable alternative to `git init -b`, which needs git >= 2.28)
  copy templates/gitignore/<t>.gitignore -> .gitignore (confirm overwrite)
  danger: low
clone <url> [dir] [--depth N] [--branch B]
  c2_validate_url; git clone [--depth N] [--branch B] <url> [dir]   low
status [--long]
  header: branch, upstream, ahead/behind, operation in progress
  AUTO_FETCH is NOT applied here (status must stay read-only/fast)
  git status --short --branch | --long: git status                 none
info [--verbose] [--json]
  (shipped; details in docs/commands/info.md, layout in lib/info/README.md)
  identity: git rev-parse --absolute-git-dir --is-bare-repository
    --is-inside-work-tree --show-toplevel --git-common-dir --is-shallow-repository
  revision: symbolic-ref --short HEAD; rev-parse --verify HEAD (unborn and
    detached HEAD handled); git log -1 --format with %x1f separators
  remotes: git remote; remote get-url [--push] --all; config --get-all
    remote.<name>.pushurl. Local config only, never contacts a remote;
    credentials in URLs are redacted (scheme://***@host)
  counts: rev-list --count HEAD --branches --tags --remotes (local history
    only in a shallow clone); for-each-ref refs/tags; rev-list --walk-reflogs
    refs/stash. An unreadable count is "unavailable", never 0
  no operation-in-progress or changed-file output (that is c2 status)
  exit: 0; 2 usage; 3 no git; 5 git cannot read the repo; 8 not a repository
  danger: none
doctor
  quick repo checks (identity, remote, branch, upstream, operation state,
  git fsck --connectivity-only). Define the checks as reusable functions
  (_c2_doctor_check_*) so workflows/doctor can call them.            none

---- git-config (shipped; docs/commands/git-config.md, lib/git-config/README.md) -
[show] [--local|--global|--system] [--origin]
  git config [scope] --list -z --show-scope --show-origin; fixed convenience key
  list for display only                                              none
get KEY [scope] [--all] [--origin]      git config [scope] -z --get[-all] KEY
  unset key = exit 4 (E_VALIDATION); Git failure = exit 5 (E_GIT)   none
set KEY VALUE [scope] [--yes]           git config <scope> -- KEY VALUE
  default scope local; --global/--system explain + c2_confirm; no terminal and
  no --yes = exit 2 (never prompts into the void); -n prints a redacted command
unset KEY [scope] [--all] [--yes]       git config <scope> --unset[-all] -- KEY
list [scope] [--origin]                 secret-looking values print ***
  rules: git config only (no own parser, no eval, argument arrays); no key
  allow-list (shape check only); secrets/URL credentials never printed or
  logged (c2_git_config_display_value, c2_git_config_apply); never needs or
  creates .c2/config

---- staging ------------------------------------------------------------------
stage [paths...] [--all] [--patch]
  no args: show `git status --short`, confirm "Stage all changes?" ->
  git add -A ; paths: git add -- <paths> ; --patch: git add -p   low
unstage [paths...]
  git restore --staged -- <paths> (no args: confirm, pathspec ".")
  repo without commits: git rm -r --cached -q -- <paths>          low
restore <paths...> | --all [--source REF] [--untracked]
  preview: git diff --stat -- <paths>
  git restore [--source REF] -- <paths>                     DESTRUCTIVE
  --untracked: preview git clean -nd, then git clean -fd    DESTRUCTIVE
diff [--staged] [--stat] [ref] [-- paths]
  git diff [--cached] [--stat]                                      none

---- commits ------------------------------------------------------------------
commit [-m MSG] [--all] [--no-verify is NOT offered]
  nothing staged (git diff --cached --quiet) -> offer stage all (confirm)
  c2_prompt_required message; CONVENTIONAL_COMMITS -> validate regex:
    ^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-z0-9._/-]+\))?!?: .+
  git commit -m MSG                                                 low
amend [-m MSG] [--no-edit]
  if HEAD already on remote (git branch -r --contains HEAD not empty)
    -> FORCE (you'll need a force push); else confirm
  git commit --amend [-m MSG | --no-edit]
history [-n N] [--graph] [REF]
  git log --oneline --decorate [--graph] -n N [REF]                 none
show [REF=HEAD] [--stat]
  git show [--stat] REF                                             none

---- branches -----------------------------------------------------------------
list [--all|--remote] [--merged [B]|--no-merged [B]]
  git branch -vv [--all|-r] [--merged B]
  or git for-each-ref --format='%(refname:short)%09%(upstream:short)%09
    %(upstream:track)%09%(committerdate:relative)' refs/heads -> c2_table
create <name> [start-point] [--no-switch]
  validate; exists -> E_VALIDATION
  c2_git_switch -c name [start]  | --no-switch: git branch name [start] low
switch [name]
  no name + TTY -> c2_menu of local branches
  local exists -> git switch name
  only <remote>/name exists -> git switch --track <remote>/name
  dirty tree -> warn (git refuses if it would overwrite)            low
rename [old] <new>
  git branch -m [old] new; if old had upstream, tell user the remote
  branch was NOT renamed (push new + delete old manually)           confirm
delete <name> [--force] [--remote]
  refuse current branch; protected -> extra warning
  merged (git branch --merged | contains) -> git branch -d   DESTRUCTIVE
  unmerged needs --force -> git branch -D                     FORCE
  --remote -> git push <remote> --delete <name>               DESTRUCTIVE
compare <a> [b=current]
  git rev-list --left-right --count a...b
  git log --oneline b..a ; git log --oneline a..b
  git diff --stat a...b                                             none
cleanup [--base B]
  git fetch --prune (unless dry-run)
  merged: git branch --merged B, minus current, B, PROTECTED_BRANCHES
  gone:   git for-each-ref --format='%(refname:short) %(upstream:track)'
          refs/heads  -> lines containing "[gone]"
  show both lists; merged -> git branch -d (DESTRUCTIVE, once for list)
  gone & unmerged -> git branch -D (FORCE, per branch)

---- remotes ------------------------------------------------------------------
list            git remote -v (redacted)                            none
add <name> <url>  validate url; exists -> E_VALIDATION; git remote add low
remove <name>   git remote remove <name>                     DESTRUCTIVE
update <name> <new-url> -> git remote set-url               confirm
update [name]   (no url) -> git remote update [name] --prune        low
health [name]
  per remote: url (redacted), protocol, credentials-in-URL -> WARN,
  GIT_TERMINAL_PROMPT=0 git ls-remote --heads <remote> via c2_capture
  -> reachable / unreachable, remote HEAD branch                    none

---- sync ---------------------------------------------------------------------
fetch [remote|--all] [--prune]  git fetch [--prune if AUTO_PRUNE]  low
pull [remote] [branch] [--rebase|--merge]
  c2_require_no_operation; default git pull --ff-only
  ff fails (diverged) -> explain and suggest --rebase / --merge
  --rebase: git pull --rebase --autostash                     confirm
  --merge:  git pull --no-rebase (refuse if dirty)            confirm
push [remote] [branch] [--force] [--set-upstream] [--tags]
  no upstream -> confirm, git push -u <remote> <branch>
  --force -> git push --force-with-lease (never plain --force)  FORCE
           protected branch -> extra warning
  --tags -> git push <remote> --tags                         confirm
sync   (the engine used by workflows/sync)
  require branch + no operation
  git fetch <remote> [--prune]
  no upstream -> offer `push -u`, stop
  ahead/behind:
    0/0        -> "Up to date"
    A>0,B=0    -> confirm push -> git push
    A=0,B>0    -> git merge --ff-only @{upstream}
    A>0,B>0    -> SYNC_STRATEGY:
                  rebase  -> git rebase --autostash @{upstream} (confirm)
                  merge   -> git merge --no-edit @{upstream} (clean tree)
                  ff-only -> stop, explain
                  conflicts -> list c2_conflicted_files, print
                    "resolve then: c2 rebase continue / abort"
                    exit E_GIT
                  success -> confirm push
  never force-push

---- merge --------------------------------------------------------------------
merge <branch> [--no-ff|--ff-only|--squash]
  require no operation; branch exists; preview git log --oneline HEAD..b
  confirm; git merge [opt] b (c2_git_try); conflicts -> list + guidance
conflicts [--tool]
  operation type; c2_conflicted_files; per file count of lines
  matching ^<<<<<<< ; --tool -> git mergetool                       none
continue [--no-edit]
  unmerged files remain -> E_REPO_STATE; git add is user's job
  git merge --continue  (--no-edit: run with env GIT_EDITOR=true)   low
abort   git merge --abort                                   DESTRUCTIVE

---- rebase -------------------------------------------------------------------
rebase <upstream> [--onto NEWBASE] [--autostash]
  commits to be replayed: git log --oneline upstream..HEAD
  any of them on a remote? -> FORCE, else DESTRUCTIVE (history rewrite)
  git rebase [--onto X] [--autostash] upstream; conflicts -> guidance
interactive [BASE | -n N]
  requires TTY + editor; BASE default HEAD~N or @{upstream}
  git rebase -i BASE                                        DESTRUCTIVE
continue [--no-edit]  git rebase --continue (GIT_EDITOR=true)     low
skip   git rebase --skip (drops current commit)             DESTRUCTIVE
abort  git rebase --abort                                        confirm

---- stash --------------------------------------------------------------------
create [-m MSG] [--include-untracked] [--keep-index]
  nothing to stash -> info, exit 0; git stash push [...] [-m MSG]   low
list   git stash list --format='%gd%x09%cr%x09%gs'                  none
apply [stash@{n}|n]   git stash apply <ref>; conflicts -> guidance  low
pop [ref]             git stash pop <ref>                           low
cleanup --drop <ref> | --clear
  show git stash show --stat <ref> / git stash list
  git stash drop <ref> | git stash clear                    DESTRUCTIVE
  (normalise "2" -> "stash@{2}" everywhere)

---- history ------------------------------------------------------------------
log [-n N] [--graph] [--author A] [--since D] [-- path]
  git log --graph --decorate --format='%h %ad %an %s' --date=short   none
reflog [-n N] [ref]   git reflog -n N [ref]                          none
bisect start <bad> <good> | good [rev] | bad [rev] | skip | reset | log |
       run <cmd> [args...]   (args passed as array, never eval)
  git bisect <sub> ...                                  low (reset: confirm)
search message <text>  git log --all -i --grep=<text> --oneline
       code <text>     git log --all -S<text> --oneline   (pickaxe)
       content <regex> git grep -n -I -E <regex>
       file <path>     git log --all --follow --oneline -- <path>
       author <name>   git log --all --author=<name> --oneline      none

---- recovery -----------------------------------------------------------------
recover [SHA [new-branch]]
  no args: git reflog -n 30 ; git fsck --unreachable --no-reflogs
           (lists dangling commits, read-only; do NOT use --lost-found)
  SHA: git cat-file -t SHA == commit; git branch <name> SHA         low
reset [--soft|--mixed|--hard] [TARGET=HEAD]
  print current HEAD sha as recovery point:
    "Undo with: git reset --hard <old sha>"
  show commits dropped: git log --oneline TARGET..HEAD
  soft/mixed -> confirm ; --hard -> FORCE (also lists dirty files)
revert <commit...> [--no-commit] [--mainline N]
  git revert --no-edit [-n] [-m N] <commits>                     confirm
cherry-pick <commit...> [-x] [--no-commit] | --continue | --abort | --skip
  git cherry-pick [-x] [-n] <commits>                            confirm
  --abort DESTRUCTIVE

---- tags ---------------------------------------------------------------------
create <name> [ref] [-m MSG] [--lightweight] [--sign]
  validate + not existing; annotated default: git tag -a name -m MSG ref
  --sign: git tag -s ; --lightweight: git tag name ref               low
list [pattern]
  git tag -l --sort=-creatordate --format='%(refname:short)%09
    %(creatordate:short)%09%(subject)' [pattern]                    none
delete <name> [--remote [R]]
  git tag -d name                                           DESTRUCTIVE
  --remote: git push R --delete refs/tags/name              DESTRUCTIVE
push [name|--all] [remote]
  git push R refs/tags/name | git push R --tags                  confirm

---- worktree -----------------------------------------------------------------
list    git worktree list                                           none
create <path> [branch] | <path> --new-branch NAME [start]
  git worktree add <path> <branch> | git worktree add -b NAME <path> start
remove <path> [--force]   show its status first
  git worktree remove [--force] <path>                      DESTRUCTIVE
prune    preview git worktree prune --dry-run -v
         git worktree prune -v                              DESTRUCTIVE

---- submodules ---------------------------------------------------------------
init [path]   no .gitmodules -> info; git submodule init [path]      low
update [--remote] [--no-recursive]
  git submodule update --init --recursive [--remote]
  --remote moves pins to latest remote commits -> confirm
sync          git submodule sync --recursive                        low
status        git submodule status --recursive; explain prefixes:
              "-" not initialized, "+" checked-out differs from pin,
              "U" merge conflicts                                   none

---- lfs (c2_require_command git-lfs; check `git lfs version`) ----------------
install [--local]  git lfs install [--local]
                   (global form edits ~/.gitconfig -> confirm)
track [patterns...]  none: git lfs track (list)
                     git lfs track "<pattern>"; remind to commit
                     .gitattributes, offer git add .gitattributes      low
status   git lfs status ; git lfs ls-files ; git lfs env (summary)   none
sync [--push]  git lfs fetch ; git lfs checkout   (= git lfs pull)
               --push: git lfs push <remote> <branch>              confirm

---- hooks --------------------------------------------------------------------
hooks dir = git config core.hooksPath, else git rev-parse --git-path hooks
marker line in templates: "# managed-by: c2"
install [NAME|--all] [--force]
  HOOKS_ENABLED=false -> die E_VALIDATION
  templates/hooks/<NAME> -> hooks dir, chmod +x
  existing different hook -> back up to <name>.bak.<YYYYmmddHHMMSS>  confirm
status   for pre-commit commit-msg pre-push (+ any other present):
         installed? executable? managed? disabled (.disabled)?        none
manage enable|disable|remove|show <NAME>
  disable: mv NAME NAME.disabled ; enable: reverse               confirm
  remove: rm (backup first)                                 DESTRUCTIVE

---- security (section 7) ------------------------------------------------------
secrets [--history]          content heuristics; never print the secret,
                             only file:line + rule name
sensitive-files              tracked filenames matching patterns
security-check               both + large files + history filenames
                             + summary; exit 4 if findings (CI-friendly)
ALWAYS print: "Heuristic checks only - not a complete secret scanner.
               Nothing is uploaded; all checks run locally."

---- maintenance --------------------------------------------------------------
gc [--aggressive] [--prune-now]
  git gc                                                        confirm
  --aggressive / --prune=now (drops recoverable objects)    DESTRUCTIVE
fsck [--full]   git fsck [--full] --no-progress                     none
prune [--reflog]
  preview git prune --dry-run -v ; git prune -v             DESTRUCTIVE
  --reflog: git reflog expire --expire=now --all             FORCE
repository-size
  git count-objects -vH ; du -sh <git dir>
  top 10 blobs:
    git rev-list --objects --all |
    git cat-file --batch-check='%(objecttype) %(objectname) %(objectsize) %(rest)'
    -> keep "blob", sort -k3 -n -r, awk 'NR<=10' (NOT head: SIGPIPE)  none

---- github (every action starts with c2_gh_require) ---------------------------
auth [status|login|logout|setup-git]
  gh auth status | gh auth login (web flow) | gh auth logout (confirm)
  | gh auth setup-git ; c2_gh_require --no-auth for login
repository [view [R] | create [NAME] [--public|--private] [--push] |
            clone <R> [dir] | browse]
  gh repo view | gh repo create NAME --private --source . [--push] (confirm,
  default private) | gh repo clone | gh repo view --web
pull-request [list | create [--base B] [--title T] [--body B] [--draft]
              [--fill] | view [N] | checkout <N> | status]      default: list
  create: branch has no upstream -> offer git push -u first (confirm)
  gh pr list | gh pr create ... (confirm) | gh pr view | gh pr checkout |
  gh pr status
issues [list | create [--title T] [--body B] | view <N> | close <N>]
  gh issue list | create (confirm) | view | close (confirm)   default: list
actions [list [--limit N] | view <run-id> [--log] | watch <id> |
         rerun <id> | workflows]
  gh run list | gh run view [--log] | gh run watch | gh run rerun (confirm)
  | gh workflow list                                          default: list
releases [list | view <tag> | create <tag> [--notes T] [--draft]
          [--prerelease] [--generate-notes]]
  gh release list | view | create (confirm: "publishes publicly")


```

## 6. WORKFLOWS (lib/workflows/*.sh)

```text
Each workflow: c2_section per phase, c2_step n/total progress,
final summary. All confirmations/commands via core. Honour --dry-run/--yes.

---- save ---------------------------------------------------------------------
 1 c2_require_repo ; c2_require_no_operation
 2 show branch (detached -> warn, confirm continue)
 3 git status --short ; nothing to commit -> "Nothing to save", exit 0
 4 stage: confirm "Stage all changes?" -> git add -A
          no -> "Stage specific paths" via c2_prompt (space separated)
 5 c2_prompt_required message (arg -m allowed) ; conventional check
 6 git commit -m MSG
 7 upstream? confirm "Push to <upstream>?" -> git push
   none -> confirm "Publish branch to <DEFAULT_REMOTE>?" -> git push -u
   push rejected (behind) -> suggest `workflow sync`, do NOT force
 8 final git status --short --branch

---- sync ---------------------------------------------------------------------
 1 require repo, branch, no operation
 2 show branch + upstream
 3 (fetch -> dirty detection -> ahead/behind -> strategy ->
   conflicts report -> push if ahead), built from c2_sync_fetch/pull/push
 4 final: branch, ahead/behind, git status --short --branch

---- feature ------------------------------------------------------------------
 1 require repo + commits; no operation
 2 dirty tree -> warn: "changes will follow you to the new branch";
   confirm, or offer git stash push
 3 name: arg or prompt "Feature name"
 4 normalise: lowercase; spaces/_ -> -; strip chars not [a-z0-9./-];
   squeeze --; trim -/.; prefix "feature/" unless it already has a
   prefix like feature/ fix/ chore/ ; c2_validate_branch_name
 5 exists -> E_VALIDATION
 6 base: --base or DEFAULT_BASE_BRANCH; AUTO_FETCH -> git fetch;
   start = <remote>/<base> if it exists, else local <base>, else HEAD
 7 c2_git_switch -c <branch> <start>  (no upstream tracking of base:
   use --no-track so the first push sets the right upstream)
 8 show: branch, base, start commit (git log -1 --oneline)
   hint: "Publish with: c2 push --set-upstream"

---- release ------------------------------------------------------------------
 1 require repo + commits + no operation
 2 require clean tree (untracked allowed? no - release from clean tree)
 3 current branch != DEFAULT_BASE_BRANCH -> warn + confirm
 4 AUTO_FETCH -> git fetch --tags ; behind upstream -> die E_REPO_STATE
   "pull first"
 5 RELEASE_CHECK_COMMAND set -> run with bash -c (user's own config;
   document that it executes); fail -> die E_VALIDATION
 6 last tag: git describe --tags --abbrev=0 (empty ok)
   suggest next patch: vX.Y.Z -> vX.Y.(Z+1); first release -> v0.1.0
   prompt version (default = suggestion); c2_is_valid_semver warn-only;
   c2_validate_tag_name ; tag exists -> E_VALIDATION
 7 notes: git log --oneline <last>..HEAD  (shown + used as tag message)
 8 confirm -> git tag -a <v> -m "Release <v>" (+ changelog lines)
 9 confirm "Push tag?" -> git push <remote> refs/tags/<v>
10 GITHUB_ENABLED + gh installed + authed + tag pushed ->
   confirm "Create GitHub release (public)?" ->
   gh release create <v> --title <v> --generate-notes [--draft option]
   NEVER without confirmation

---- cleanup ------------------------------------------------------------------
 1 require repo
 2 git fetch --all --prune          (report stale refs removed)
 3 c2_branches_cleanup --base DEFAULT_BASE_BRANCH  (merged + gone lists,
   confirm before any delete, protected never listed)
 4 confirm "Prune stale worktrees?" -> worktree prune flow
 5 confirm "Run maintenance (git gc)?" -> gc flow (non-aggressive)
 6 summary: deleted N branches, pruned worktrees, gc yes/no
 dry-run example: --dry-run workflow cleanup prints each would-run command

---- doctor -------------------------------------------------------------------
IMPLEMENTED (first version): see docs/commands/doctor.md. What exists today:
  - Entry: shortcut `doctor` -> `workflows doctor` (`lib/workflows/doctor.sh`:
    options, report, exit status, JSON). The checks live in
    `lib/doctor/checks.sh` (`_c2_doctor_check_*`) and
    `lib/doctor/results.sh` (result store). `lib/doctor/` is a support folder,
    not a router group; there is no `c2 repository doctor`.
  - Project health is reused from `lib/project/health.sh` through
    `C2_HEALTH_REPORTER`; there is no second diagnostic system.
  - Checks built: Bash >= 4.2, Git installed, Git >= 2.23 (FAIL, not warn:
    C2 uses `git restore`), awk/sed/grep/sort/mktemp, `gh` installed (warn, or
    fail with GITHUB_CLI_REQUIRED=true; no auth check, no network), repository,
    `.c2/config` exists and valid, profile, project health.
  - Statuses ok/warn/fail/skip; a dependent check is skipped with a reason, it
    never hides the failure that caused it. Exit 0 unless something failed.
  - Bootstrap exception: a missing `.c2/config` is created once by the CLI
    (like `save`); an invalid one is reported, never replaced.
  - Strictly read-only. No automatic repair.
  NOT built yet (still the plan below): OS line, Identity, Branch/Upstream/
  Working tree, Operation, Remotes + reachability, `gh auth status`, LFS,
  Hooks, fsck, Size.

Original design:
Output: one c2_status line per check, then totals "N ok, N warnings,
N failures"; exit 0 if no failures else E_GENERAL (report never aborts
mid-way - run each check even if an earlier one failed).
  Environment:  bash version, OS (C2_OS), required commands
  Git:          installed, version (warn < 2.23: no switch/restore)
  Identity:     git config user.name / user.email (fail if missing)
  Repository:   inside repo? root, git dir
  Branch:       current branch / detached
  Upstream:     @{upstream}, ahead/behind
  Working tree: clean / N changed / N untracked
  Operation:    merge/rebase/... in progress -> warn with continue/abort
  Remotes:      configured? credentials in URL -> warn;
                GIT_TERMINAL_PROMPT=0 git ls-remote reachable?
  GitHub CLI:   installed (fail only if GITHUB_CLI_REQUIRED), gh auth status
  Git LFS:      installed? repo uses LFS (filter=lfs in .gitattributes)
                but not installed -> fail
  Hooks:        hooks dir, installed hooks, core.hooksPath
  Health:       git fsck --connectivity-only --no-progress
  Size:         git count-objects -vH size-pack; > 1 GiB -> warn


```

## 7. SECURITY HEURISTICS

```text
Sensitive FILENAMES (match against `git ls-files`, basename/path globs):
  .env  .env.*   (EXCLUDE .env.example .env.sample .env.template .env.dist)
  id_rsa id_dsa id_ecdsa id_ed25519 (and *_rsa etc. without .pub)
  *.pem *.key *.p12 *.pfx *.jks *.keystore *.ppk *.asc(private) *.gpg
  credentials credentials.json credentials.yml .aws/credentials
  service-account*.json *-sa.json  client_secret*.json
  .npmrc .pypirc .netrc _netrc .git-credentials .htpasswd .dockercfg
  .docker/config.json  secrets.* secret.* *.tfstate *.tfvars
  terraform.tfstate.backup  wp-config.php  *.kdbx  *.sqlite/*.db (warn)
Content check for service account JSON:
  git grep -l -I '"type": *"service_account"'

Secret CONTENT patterns (git grep -n -I -E, tracked files only):
  aws-access-key     AKIA[0-9A-Z]{16}
  private-key        -----BEGIN ([A-Z]+ )?PRIVATE KEY-----
  github-token       gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,}
  slack-token        xox[baprs]-[A-Za-z0-9-]{10,}
  google-api-key     AIza[0-9A-Za-z_-]{35}
  stripe-key         (sk|rk)_live_[0-9a-zA-Z]{24,}
  jwt                eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.
  generic-assignment (password|passwd|secret|api_?key|token)["']?\s*[:=]\s*["'][^"']{8,}["']
                     (case-insensitive, highest false-positive rate)
  url-credentials    [a-z]+://[^/:@[:space:]]+:[^/@[:space:]]+@
Output: "path:line  rule" - NEVER print the matched text.

History (--history):
  filenames ever added:
    git log --all --diff-filter=A --name-only --format=  | sort -u
    -> match filename patterns (catches deleted-but-still-in-history)
  content: git log --all -G'<regex>' --oneline  per rule (slow; opt-in)
  Advise: rotate the credential; rewriting history (git filter-repo) is
  the user's decision - never do it automatically.

Large files: git ls-files -z | size of each (wc -c or stat) >
  LARGE_FILE_THRESHOLD_MB ; suggest Git LFS.
.gitignore coverage: git check-ignore -q .env -> warn if not ignored.


```

## 8. HOOK TEMPLATES (templates/hooks/*, POSIX sh or bash, chmod +x)

```text
All three: "# managed-by: c2" marker; assume only git + sh.
Bypass note in comments: git commit --no-verify (user's own choice).
Optional commands come from git config (set by the repo owner):
  c2.preCommitCommand   e.g. "make lint"
  c2.prePushCommand     e.g. "make test"
  c2.conventionalCommits true|false
  c2.maxFileSizeMB      default 10

pre-commit
  - staged files: git diff --cached --name-only --diff-filter=ACM
  - block sensitive filenames (section 7 list, minus examples)
  - block staged content matching "BEGIN .*PRIVATE KEY" / AKIA...
  - block conflict markers ^(<<<<<<<|>>>>>>>) in staged content
  - warn/block files > maxFileSizeMB
  - run preCommitCommand if set (sh -c), fail -> exit 1
commit-msg ($1 = message file)
  - strip comment lines (^#) and blank lines -> empty -> exit 1
  - conventionalCommits=true -> regex from section 5 commits,
    allow "Merge ", "Revert ", "fixup! ", "squash! " prefixes
pre-push (stdin lines: <local ref> <local sha> <remote ref> <remote sha>)
  - refuse if merge/rebase in progress
  - warn when pushing to a protected branch name (main/master)
  - zero sha 0000000... = branch deletion -> just warn
  - run prePushCommand if set, fail -> exit 1


```

## 9. .GITIGNORE TEMPLATES (templates/gitignore/)

```text
generic   OS: .DS_Store Thumbs.db desktop.ini ._* ; IDE: .idea/ .vscode/*
          (!.vscode/extensions.json) *.swp *~ ; logs: *.log logs/ ;
          tmp: *.tmp *.bak tmp/ ; env: .env .env.* !.env.example
nodejs    generic + node_modules/ npm-debug.log* yarn-error.log*
          pnpm-debug.log* .npm/ dist/ build/ out/ coverage/ .nyc_output/
          .cache/ .next/ .nuxt/ *.tsbuildinfo
python    generic + __pycache__/ *.py[cod] *.egg-info/ build/ dist/
          venv/ .venv/ env/ .pytest_cache/ .mypy_cache/ .ruff_cache/
          .tox/ .coverage htmlcov/ .ipynb_checkpoints/
react     nodejs essentials + build/ dist/ .vite/ coverage/
          .env.local .env.*.local
flutter   generic + .dart_tool/ build/ .flutter-plugins
          .flutter-plugins-dependencies .packages .pub-cache/ .pub/
          *.g.dart? (NO - usually committed; comment instead) *.iml
          ios/Pods/ ios/.symlinks/ android/.gradle/ android/local.properties
          **/generated_plugin_registrant.*
java      generic + target/ build/ out/ *.class *.jar(!gradle-wrapper.jar)
          *.war *.ear .gradle/ !gradle/wrapper/gradle-wrapper.jar
          .classpath .project .settings/ *.iml hs_err_pid*


```

## 10. TESTS PLAN (tests/<area>/test_*.sh + tests/run-tests.sh)

```text
Isolation for EVERY test (never touch the user's repo or config):
  TMP=$(mktemp -d); export HOME=$TMP/home
  export GIT_CONFIG_GLOBAL=$TMP/gitconfig GIT_CONFIG_NOSYSTEM=1
  export XDG_CONFIG_HOME=$TMP/xdg GIT_TERMINAL_PROMPT=0
  git config --global user.name "Test" / user.email "test@example.invalid"
  git config --global init.defaultBranch main
  run CLI as: bash <root>/c2.sh --no-color --yes ...
  feed answers via stdin: printf 'n\n' | ... (to test cancellation)
Tiny assert helpers: assert_eq, assert_contains, assert_status, assert_file
Runner: find tests -name 'test_*.sh', run each in its own bash, count
  pass/fail, exit non-zero on any failure. Skip tests/github/*integration*
  unless RUN_INTEGRATION=1.

core/        colors off when piped; NO_COLOR; c2_is_valid_branch_name
             (good: feature/x ; bad: "a b", "-x", "a..b", "x.lock");
             tag names; urls; c2_run dry-run prints and does not run;
             c2_capture stdout/stderr/status; exit codes of c2_die;
             config parser (quotes, comments, CRLF, unknown key ignored)
repository/  c2_is_git_repo inside/outside; require_repo message + exit 8;
             init creates repo + .gitignore; status runs
branches/    create/switch/list/rename; delete merged with --yes;
             delete unmerged without --force fails; cancel with 'n' -> 7
commits/     stage + commit -m; empty message -> 2; amend
remotes/     add/list/remove with a local bare repo as URL
sync/        bare "origin" + two clones: push, fetch, pull ff,
             diverged -> rebase strategy; sync reports up to date
merge/       clean merge; conflicting merge -> exit 5 + conflicts listed;
             abort restores state
rebase/      rebase onto main; abort
recovery/    reset --soft keeps changes; reset --hard with 'n' -> 7 and
             nothing lost; recover lists reflog
github/      gh missing -> exit 3 (PATH without gh); router maps
             `github pr` -> pull-request (use --help, no network);
             integration tests (real account) opt-in only
workflow routing: `workflow --help`, `workflow feature --help`,
             unknown command -> exit 2, `--dry-run workflow cleanup`
             changes nothing (compare git for-each-ref before/after)


```

## 11. BASH PITFALLS UNDER `set -Eeuo pipefail`

```text
 - `cond && action` as the LAST line of a function returns 1 when cond is
   false -> caller dies. Use if/fi.
 - `local x=$(cmd)` hides cmd's failure. Declare, then assign.
 - `((i++))` returns 1 when i was 0 -> dies. Use i=$((i + 1)).
 - `git log | head` -> SIGPIPE 141 with pipefail. Use -n / awk 'NR<=N'.
 - `grep -q` at the end of a pipe can also SIGPIPE the producer; prefer
   [[ $(cmd) == *text* ]] or grep on a file.
 - Empty arrays with `set -u` on old bash: "${arr[@]+"${arr[@]}"}".
 - `${1:-@{upstream}}` breaks on the braces; put '@{upstream}' in a
   variable first.
 - Temp files created inside $(...) are lost to the cleanup registry
   (subshell) - use c2_mktemp <var>.
 - read from a pipe: `IFS= read -r line || [[ -n $line ]]` for last line
   without newline; strip \r for Windows files.
 - ERR trap fires in $(...) too with -E: exit silently when
   BASH_SUBSHELL > 0 and let the parent report (already in errors.sh).
 - Never eval. Pass user commands (bisect run, check commands) as arrays
   or explicitly via bash -c on the user's OWN config value, documented.
 - Git Bash: paths from git look like C:/Users/..., [[ -d ]] handles them.
 - Windows checkouts: add .gitattributes `*.sh text eol=lf`,
   `bin/* text eol=lf`, `templates/hooks/* text eol=lf`; set exec bit
   in git with `git update-index --chmod=+x <file>` (NTFS ignores chmod).
 - macOS default bash is 3.2 -> require 4+ with a clear message.


```

## 12. BUILD ORDER CHECKLIST

```text
 [x] lib/core/errors.sh  colors.sh  logger.sh   (already written)
 [ ] lib/core/common.sh (version, paths, config, platform, git queries,
     sources the other core files in order: colors, logger, errors, ui,
     validation, confirmation, command)
 [ ] lib/core/ui.sh picker.sh spinner.sh progress.sh validation.sh confirmation.sh command.sh git.sh github.sh settings.sh
 [ ] c2.sh (flags, router tables, dispatch, help, menu)
 [ ] bin/c2 (launcher only)
 [ ] config/defaults.conf (every key documented, no secrets)
 [ ] modules, simplest first: repository/status+info -> staging ->
     commits -> branches -> remotes -> sync -> merge/rebase -> stash ->
     history -> recovery -> tags -> worktree -> submodules -> lfs ->
     hooks -> security -> maintenance -> github -> workflows
 [ ] templates (gitignore x6, hooks x3)
 [ ] tests + tests/run-tests.sh
 [ ] docs (README, installation, commands, workflows, configuration,
     troubleshooting), root README, CHANGELOG 0.1.0 (2026-09-30),
     LICENSE MIT with "Copyright (c) <year> <copyright holders>"
 [ ] .gitignore, .gitattributes
 [ ] validate: bash -n on every .sh ; shellcheck if installed ;
     run tests ; --help ; --version ; menu ; dry-run ; confirmations ;
     run from another directory ; run via bin/ launcher and a symlink
```
