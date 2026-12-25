# lib/git-config

**`c2 git-config`**: Git's configuration (`user.name`, `user.email`, ...), read and written through `git config`.

This is not [`c2 config`](../config/README.md). That command owns `.c2/config`, the C2 project profile. The two never read or write each other's data, and neither needs the other.

| Command | Module | Function |
|---------|--------|----------|
| `c2 git-config [show]` | `show.sh` | `c2_git_config_show` |
| `c2 git-config get` | `get.sh` | `c2_git_config_get` |
| `c2 git-config set` | `set.sh` | `c2_git_config_set` |
| `c2 git-config unset` | `unset.sh` | `c2_git_config_unset` |
| `c2 git-config list` | `list.sh` | `c2_git_config_list` |
| (shared) | `common.sh` | `c2_git_config_*` helpers |

The group name has a hyphen. `c2_module_function` maps it to `_` (`git-config show` is `c2_git_config_show`), and `c2_load_module` accepts `^[a-z][a-z-]*$` for the group (still no `/`, `.` or uppercase, so nothing outside `lib/` can load).

## Rules

- **`git config` does the work.** No custom Git-config parser, no `eval`, arguments always in arrays. Reads use `git config --list -z --show-scope --show-origin` or `--get`, so scope and file come from Git.
- **No key allow-list.** A name only has to look like `section.name` or `section.subsection.name` (`c2_git_config_valid_key`). `show` has a fixed convenience list; the other actions do not.
- **Local is the default write scope.** `--global` and `--system` go through `c2_git_config_confirm_write`: it explains the change, then asks (default no). With no terminal it exits 2 unless `--yes` was given, so it can never hang on a prompt. `--dry-run` asks nothing and changes nothing.
- **Secrets are never shown.** `c2_git_config_display_value` is the only way values reach the screen: `***` for secret-looking names, URL credentials masked. Writes go through `c2_git_config_apply`, which logs and dry-run prints a pre-redacted description instead of the real arguments.
- **Unset is not a failure.** An unset key exits 4 (`E_VALIDATION`); a Git failure exits 5 (`E_GIT`). Key shape is validated first, so Git's exit 1 can only mean "not set".
- **No bootstrap.** `c2 git-config` never reads, requires or creates `.c2/config` (`c2_init_command_requires_bootstrap` does not list it).
- **No outside effects.** Reads are read-only. Only `set` and `unset` write, only the chosen scope's file, only through `c2_git_config_apply`.

## Not here

| Topic | Where |
|-------|-------|
| C2 project profile (`languages`, `package_managers`, ...) | `c2 config`, [`lib/config/`](../config/README.md) |
| Install-wide C2 settings (`LOG_LEVEL`, ...) | `lib/core/settings.sh` |
| What the repository is (remotes, revision) | `c2 info`, [`lib/info/`](../info/README.md) |
| Creating a repository | `c2 git-init` |
| `c2 repository config` | Removed. It was a never-implemented placeholder; the router prints a pointer to `c2 git-config` and `c2 config` |

User docs: [`docs/commands/git-config.md`](../../docs/commands/git-config.md).
