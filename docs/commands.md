# C2 commands

Every command listed here works.
`c2 help` lists every group; `c2 <command> --help` shows the full help of one command.

## Global options

Put them before the command: `c2 -y clone ...`

| Option | Meaning |
|--------|---------|
| `-h`, `--help` | Help (`c2 help [group]`) |
| `-V`, `--version` | Version |
| `-v`, `--verbose` | Debug logging |
| `-q`, `--quiet` | Errors only |
| `-n`, `--dry-run` | Print commands, do not run them |
| `-y`, `--yes` | Assume yes to confirmations (does **not** change interaction style) |
| `--interactive` | Force interactive behavior for this run |
| `--direct`, `--no-interactive` | Force non-interactive behavior for this run (no menus/prompts) |
| `--no-color` | Disable color |

## Shipped commands

| Command | Purpose | Details |
|---------|---------|---------|
| `c2 init [path]` | Detect the stack and write `.c2/config` | [init.md](commands/init.md) |
| `c2 config [show\|get\|set\|validate]` | Work with the saved `.c2/config` | [config.md](commands/config.md) |
| `c2 git-config [show\|get\|set\|unset\|list]` | Read and change **Git** settings (`user.name`, `user.email`, ...) through `git config` | [git-config.md](commands/git-config.md), local scope by default, global/system writes ask first |
| `c2 preferences [show\|get\|set]` | Show/change **global** C2 preferences (`interaction.mode`) | [preferences.md](commands/preferences.md), stored per machine, separate from `.c2/config` and Git config |
| `c2 clone [url] [dir]` | Clone, detect, write `.c2/config`, optional setup | [lib/clone/README.md](../lib/clone/README.md) |
| `c2 git-init [dir]` | Create a Git repository (alias of `c2 repository init`) | [git-init.md](commands/git-init.md), `--branch NAME`, `--gitignore TEMPLATE` |
| `c2 status [--long\|-s\|--json]` | Branch, upstream, ahead/behind, change counts, changed files, conflicts, operation in progress | [status.md](commands/status.md), read-only, no network |
| `c2 info [--verbose] [--json]` | What this repository is: location, revision, latest commit, remotes (credentials hidden), commit/tag/stash counts | [info.md](commands/info.md), read-only, no network |
| `c2 stage [paths] [--all] [--select]` | Prepare changes for the next save | [stage.md](commands/stage.md), alias `add` |
| `c2 unstage [paths] [--all] [--select]` | Remove files from the next save list | [unstage.md](commands/unstage.md), edits stay on disk |
| `c2 restore [paths] [options]` | Discard uncommitted changes | [restore.md](commands/restore.md), **destructive**, always previews and confirms |
| `c2 diff [--staged] [--stat] [REF] [-- paths]` | View changes | [diff.md](commands/diff.md), read-only |
| `c2 commit [-m MSG] [-a] [--allow-secrets]` | Commit what is staged (`-a` stages tracked and new files first). Needs a message (prompt, or `-m` without a terminal); nothing staged exits 8; `--dry-run` commits nothing | [commit.md](commands/commit.md), the one commit implementation, used by `c2 save` |
| `c2 amend [-m MSG \| --no-edit]` | Change the last commit: new message and/or add staged changes | [amend.md](commands/amend.md), **rewrites history**, confirmed; typed "yes" if already pushed |
| `c2 save [-m MSG] [--allow-secrets]` | Stage and commit in one step (through `c2 commit`), then show what was saved. Asks first if you added what looks like a password or key | [save.md](commands/save.md), also `c2 workflow save` |
| `c2 doctor [--full] [--verbose] [--json]` | Check that C2 and the project are healthy | [doctor.md](commands/doctor.md), read-only, also `c2 workflow doctor` |
| `c2 run [NAME]` | Run a user-defined workflow (a file of C2 commands); no NAME lists them | [run.md](commands/run.md), shows the steps; changes are confirmed once (default No for workflows from the repository); destructive and network steps are refused |
| `c2 fetch [remote] [--all] [--prune] [--tags]` | Download remote commits/branches (updates remote-tracking refs; no working-tree change) | [fetch.md](commands/fetch.md), asks before the network; `c2 --yes fetch` in CI |
| `c2 pull [remote] [branch] [--rebase\|--merge\|--ff-only]` | Bring remote commits into the current branch (fast-forward by default) | [pull.md](commands/pull.md), asks before the network; stops on divergence/conflict with guidance |
| `c2 push [remote] [branch] [-u] [--force] [--tags]` | Publish local commits (no force by default; `--force` = force-with-lease, confirmed) | [push.md](commands/push.md), offers to publish a new branch (without a terminal it refuses and says how); rejected push guides to pull first |
| `c2 sync [remote] [branch] [--rebase\|--merge\|--ff-only] [--no-push]` | Pull then push, in one authorized flow (reuses pull + push) | [workflows.md](workflows.md#c2-sync), also `c2 workflow sync`; never force-pushes |
| `c2 branch [list\|create\|switch\|delete\|rename\|compare\|upstream\|cleanup]` | Manage branches (delete/cleanup confirmed; compare read-only) | [branch.md](commands/branch.md); bare `c2 branch` lists |
| `c2 switch [name]` | Switch to another branch (menu if no name) | alias of `c2 branch switch`, see [branch.md](commands/branch.md) |
| `c2 feature [name] [--base B] [--no-switch]` | Start a feature branch from the base (normalized name) | [workflows.md](workflows.md#c2-feature), also `c2 workflow feature`; reuses `c2 branch create` |
| `c2 release [version] [--draft]` | Tag a release on a clean tree and optionally publish it | [workflows.md](workflows.md#c2-release), also `c2 workflow release`; reuses `c2 tag create`/`push` |
| `c2 workflow cleanup [--base B]` | Prune remotes, delete merged branches, run maintenance | [workflows.md](workflows.md#c2-workflow-cleanup); reuses `c2 fetch --prune`/`c2 branch cleanup` |
| `c2 remote [list\|add\|remove\|rename\|update\|prune\|health]` | Manage remotes (remove/update confirmed; credentials hidden; health is a read-only reachability check) | [remote.md](commands/remote.md); bare `c2 remote` lists |
| `c2 tag [list\|create\|delete\|push]` | Mark releases with tags (annotated by default; delete confirmed; push asks before the network) | [tag.md](commands/tag.md); bare `c2 tag` lists |
| `c2 stash [create\|list\|show\|apply\|pop\|branch\|drop\|clear\|cleanup]` | Set uncommitted work aside and bring it back (cleanup confirmed; `save`/`push` alias `create`) | [stash.md](commands/stash.md); bare `c2 stash` lists |
| `c2 log [-N] [--oneline] [--graph] [--all] [filters] [REF] [-- path]` | Readable commit history with filters | [history.md](commands/history.md#c2-log), read-only, also `c2 history log` |
| `c2 blame <file> [-L A,B] [REF]` | Who last changed each line | read-only, also `c2 history blame` |
| `c2 contributors [REF] [--since DATE]` | Who made how many commits | read-only, also `c2 history contributors` |
| `c2 today` | What you saved today, what is not saved or sent yet, and what to do next | [history.md](commands/history.md#c2-today), read-only, also `c2 history today` |
| `c2 reflog [-n N] [ref]` | Where HEAD/a branch has been (recover lost commits) | [history.md](commands/history.md#c2-reflog), read-only, also `c2 history reflog` |
| `c2 bisect start\|good\|bad\|skip\|run\|log\|reset` | Find the commit that brought a bug | [history.md](commands/history.md#c2-bisect), also `c2 history bisect`; reset confirmed |
| `c2 search message\|code\|content\|file\|author <text>` | Search messages, code, files or authors | [history.md](commands/history.md#c2-search), read-only, also `c2 history search` |
| `c2 merge <branch> [--no-ff\|--ff-only\|--squash]` | Merge a branch into the current one (stops with guidance on conflicts) | [merge.md](commands/merge.md); `c2 merge conflicts` solves conflicts step by step; `continue\|abort` end the merge |
| `c2 recover [SHA [new-branch]]` | List lost commits / restore one as a branch | [recovery.md](commands/recovery.md#c2-recover), read-only unless restoring |
| `c2 undo` | Take back the last step: commit, amend, merge, pull, rebase, reset, cherry-pick, revert or switch | [recovery.md](commands/recovery.md#c2-undo); asks first, keeps your files, run twice to go back |
| `c2 reset [--soft\|--mixed\|--hard] [TARGET]` | Move the current branch (--hard needs typed "yes"; prints an undo command) | [recovery.md](commands/recovery.md#c2-reset), **destructive** |
| `c2 revert <commit...> [--no-commit] [--mainline N]` | Undo commits with new commits (safe for shared history) | [recovery.md](commands/recovery.md#c2-revert); `--continue\|--abort\|--skip` on conflict |
| `c2 cherry-pick <commit...> [-x] [--no-commit]` | Copy commits onto the current branch | [recovery.md](commands/recovery.md#c2-cherry-pick); `--continue\|--abort\|--skip` on conflict |
| `c2 rebase interactive [BASE \| -n N]` | Edit, reorder, squash or drop recent commits | [rebase.md](commands/rebase.md#c2-rebase-interactive); needs a terminal; pushed commits need typed "yes" |
| `c2 rebase <upstream> [--onto NEWBASE] [--autostash]` | Replay commits on top of another branch (rewrites history) | [rebase.md](commands/rebase.md); `c2 rebase continue\|skip\|abort`; upstream-tracked needs typed "yes"; without a terminal it needs `--yes` |
| `c2 show [REF] [--stat]` | Show a commit's details and changes | read-only, also `c2 commits show`; default HEAD |
| `c2 commits history [-n N] [--graph] [REF]` | Short one-line commit history | read-only; the dated view is `c2 log` |
| `c2 worktree [list\|create\|remove\|prune]` | Manage extra working folders (several branches at once) | [worktree.md](commands/worktree.md); remove/prune confirmed; bare `c2 worktree` lists |
| `c2 maintenance [gc\|fsck\|prune\|repository-size]` | Keep the object database healthy and small | [maintenance.md](commands/maintenance.md); alias `c2 maint`; deep gc/prune confirmed |
| `c2 update [--check]` | Get the newest version of C2 itself | [maintenance.md](commands/maintenance.md#c2-update); asks first, also `c2 maintenance update` |
| `c2 hooks [status\|install\|manage]` | Install & manage Git hooks from C2 templates | [hooks.md](commands/hooks.md); alias `c2 hook`; remove confirmed; bare `c2 hooks` = status |
| `c2 security [secrets\|sensitive-files\|security-check]` | Local, heuristic checks for secrets/credentials | [security.md](commands/security.md); read-only, nothing uploaded; bare `c2 security` = security-check |
| `c2 submodule [status\|add\|init\|sync\|update]` | Manage Git submodules | [submodules.md](commands/submodules.md); alias `c2 submodules`; update asks before network; bare `c2 submodule` = status |
| `c2 github auth [status\|login\|logout\|setup-git]` | Show or manage your GitHub CLI login | [github.md](commands/github.md#c2-github-auth); needs `gh`; logout and setup-git confirmed |
| `c2 pr [list\|status\|create\|view\|checkout]` | Pull requests | [github.md](commands/github.md#c2-pr); needs `gh`; create pushes the branch if needed, asks before each step |
| `c2 move <file> <new name>` | Rename or move files | alias `mv`; `--force` confirmed |
| `c2 remove <path> [--keep] [-r] [-f]` | Delete files, or only stop tracking them | alias `rm`; confirmed |
| `c2 clean [-d] [-x\|-X] [-e PATTERN]` | Delete files Git does not track | **destructive**, listed and confirmed |
| `c2 patch create\|apply` | Commits as files to send, or apply such files | `--continue\|--skip\|--abort` on conflict |
| `c2 export <file.zip> [REF]` | One version as a zip or tar file | asks before replacing a file |
| `c2 note [show\|add\|remove\|list]` | Extra text on a commit | remove confirmed |
| `c2 git <git command>` | Any Git command with any option; Git's exit code | [git-comparison.md](git-comparison.md); risky ones ask first; no password check |
| `c2 lfs install\|track\|status\|sync` | Keep large files out of Git history with Git LFS | [lfs.md](commands/lfs.md); needs `git-lfs` |
| `c2 github cli <gh command>` | Any `gh` command with any option | [git-comparison.md](git-comparison.md#5-github-every-gh-command); changes confirmed |
| `c2 github repo [view\|create\|clone\|browse]` | GitHub repositories | [github.md](commands/github.md#c2-github-repo); create is private by default |
| `c2 github issues [list\|create\|view\|close]` | Issues | [github.md](commands/github.md#c2-github-issues); create and close confirmed |
| `c2 github actions [list\|view\|watch\|rerun\|workflows]` | GitHub Actions runs | [github.md](commands/github.md#c2-github-actions); rerun confirmed |
| `c2 github releases [list\|view\|create]` | GitHub releases | [github.md](commands/github.md#c2-github-releases); create confirmed; the tag must be pushed first |

`c2 init` and `c2 config` are separate on purpose: **init** creates the file, **config** works with it.
`c2 config init` is rejected.

## The menu, typing mistakes and the Tab key

- `c2` alone opens a menu with the everyday tasks and one line about the
  repository. The most useful action comes first, so the order changes with the state of
  your work. **All commands** leads to every group.
- A mistyped command stops with exit 2 and a suggestion: `c2 statsu` answers
  "Did you mean: c2 status". Nothing runs by itself.
- `c2 completion bash` and `c2 completion zsh` print a script for the Tab key. See
  [Installation](installation.md#tab-completion).

## Which command answers which question?

| Command | Question | Reads / writes | Needs `.c2/config` |
|---------|----------|----------------|--------------------|
| `c2 status` | What is changing right now? | Reads Git state | No |
| `c2 info` | What is this repository? | Reads Git state | No |
| `c2 doctor` | Are C2 and the project healthy? | Reads only | No, but it checks more with it |
| `c2 config` | What is C2's saved project profile? | `.c2/config` | Yes (stops and says `c2 init`) |
| `c2 git-config` | What are my Git settings, and change them | Git's own config files, via `git config` | No |
| `c2 preferences` | How should C2 behave on this machine (interaction mode)? | `$XDG_CONFIG_HOME/c2/config` | No |
| `c2 init` | Detect the stack and create the project profile | Writes `.c2/config` | Creates it |
| `c2 git-init` | Create a Git repository | Creates `.git` | No |

`c2 repository config` was a placeholder for Git settings. It was never implemented and has been removed; running it prints a pointer to `c2 git-config` and `c2 config`.

## Commands that need `.c2/config`

Only `c2 config`. Everything else works with Git only. `c2 doctor` skips the checks that need the file when it is missing, and reports an invalid one without changing it.

## Exit codes

| Code | Name | Meaning |
|------|------|---------|
| 0 | success | Done |
| 1 | general | Unexpected failure |
| 2 | usage | Unknown option, missing value, wrong arguments |
| 3 | dependency | A required tool is missing |
| 4 | validation | Invalid input or an invalid `.c2/config` |
| 5 | git | A Git command failed, or Git cannot read the repository |
| 6 | github | A GitHub command failed |
| 7 | cancelled | Declined or cancelled; nothing was changed |
| 8 | repository state | Not a work tree, bare repository, or an operation in progress |

## Non-interactive use

Without a terminal, or with `--yes`, commands never prompt. Commands that need a choice say what to pass instead, for example `c2 stage --all` or `c2 stage <files...>`.
