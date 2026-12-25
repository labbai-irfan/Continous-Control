# Configuration

C2 has two kinds of its own configuration, described below. They are stored, loaded and edited differently.

A third thing is **not** C2 configuration: **Git's own settings** (`user.name`, `user.email`, `init.defaultBranch`, ...). Those live in Git's config files and are read and changed with [`c2 git-config`](commands/git-config.md), a wrapper over `git config`. `c2 config` (project configuration) and `c2 git-config` (Git configuration) never touch each other's data.

| | Settings | Project configuration |
|--|----------|-----------------------|
| About | How the `c2` tool behaves on this machine | What this repository is (stack, package manager, ...) |
| File | `config/defaults.conf`, user file, `$C2_CONFIG`, `C2_<KEY>` variables | `.c2/config` inside the repository |
| Created by | You (optional) | `c2 init`, `c2 clone` |
| Edited with | A text editor, environment variables, and `c2 preferences` for `INTERACTION_MODE` | `c2 config set` |
| Code | `lib/core/settings.sh` | `lib/config/` |

## Settings

Loaded in this order (later wins):

1. Built-in defaults (`c2_settings_defaults`)
2. `config/defaults.conf` (shipped; every line is commented out because the defaults already match)
3. `${XDG_CONFIG_HOME:-$HOME/.config}/c2/config`
4. The file named by `$C2_CONFIG`
5. `C2_<KEY>` environment variables (for example `C2_LOG_LEVEL=debug`)
6. Command-line flags (`--verbose`, `--dry-run`, ...)

Files are **parsed**, never sourced, so they cannot run code. A per-repository settings file is deliberately **not** loaded: a cloned repository could otherwise set `RELEASE_CHECK_COMMAND` and run arbitrary code.
Unknown keys are ignored with a warning. Invalid values fall back to the default with a warning. One exception: an invalid `DRY_RUN` becomes `true`, so a typo cannot change anything.

| Key | Default | Effect |
|-----|---------|--------|
| `LOG_LEVEL` | `info` | `debug`, `info`, `warn`, `error` |
| `LOG_FILE` | empty | Plain-text log file (empty = none) |
| `COLOR_ENABLED` | `auto` | `auto`, `true`, `false` |
| `INTERACTION_MODE` | `auto` | `auto`, `interactive`, `direct` — how commands prompt. Edit with [`c2 preferences`](commands/preferences.md); override one run with `--interactive` / `--direct` |
| `AUTO_PRUNE` | `true` | Add `--prune` to fetches |
| `DEFAULT_REMOTE` | `origin` | Remote used when none is given |
| `DEFAULT_BASE_BRANCH` | `main` | Base branch for `c2 feature`, `c2 branch cleanup`, `c2 workflow cleanup` and `c2 pr create`; first branch of `c2 git-init`. Not used by releases or `c2 branch compare` |
| `PROTECTED_BRANCHES` | `main master develop` | Never auto-deleted, extra warnings |
| `CONFIRM_DESTRUCTIVE` | `true` | Ask before destructive operations |
| `DRY_RUN` | `false` | Same as `--dry-run` |
| `GITHUB_ENABLED` | `true` | Allow the [GitHub commands](commands/github.md) |
| `GITHUB_CLI_REQUIRED` | `false` | Missing `gh` is a failure in `c2 doctor` (a warning when `false`) |
| `HOOKS_ENABLED` | `true` | Allow installing Git hooks |
| `SYNC_STRATEGY` | `ff-only` | How `c2 sync` pulls: `ff-only` (stop if the branches diverged), `rebase` or `merge`. A flag on the command wins. `c2 pull` does not use it |
| `CONVENTIONAL_COMMITS` | `false` | Enforce Conventional Commits messages |
| `LARGE_FILE_THRESHOLD_MB` | `10` | Larger files are reported by `c2 security security-check`. Nothing else reads it |
| `HISTORY_LIMIT` | `20` | Commits shown by history |
| `RELEASE_CHECK_COMMAND` | empty | Run (with `bash -c`) before tagging a release |
| `SHOW_BANNER` | `true` | Banner in interactive mode |
| `SHOW_SPINNER` | `true` | Spinner while git runs (terminal only) |
| `PROGRESS_STYLE` | `spinner` | `spinner`, `bar`, `none` |

`ASSUME_YES` is not a setting. It can only be turned on with `--yes`.

Never put secrets, tokens or repository names in a settings file.

## Project configuration

`.c2/config` is a plain KEY=VALUE file (schema version 2). Create it with [`c2 init`](commands/init.md); view or change it with [`c2 config`](commands/config.md).

It is project metadata, not a secret, and C2 never rewrites your `.gitignore` just to hide it.
