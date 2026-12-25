# C2

C2 is a Bash CLI for Git projects: clone, configure, inspect, stage, and save work with a consistent command router.

## Commands

```bash
./c2.sh --help
./c2.sh init
./c2.sh init --yes --no-setup
./c2.sh config
./c2.sh git-config
./c2.sh git-config set user.email me@example.com
./c2.sh save -m "WIP: login form"
./c2.sh undo
./c2.sh git-init my-app --gitignore nodejs
./c2.sh clone https://github.com/owner/repo.git my-app --no-setup
./c2.sh status
./c2.sh info
./c2.sh stage --all
./c2.sh diff
./c2.sh doctor
```

`c2 init` initializes a Git project: it detects the stack and writes `.c2/config`. `c2 config` shows and edits that stored file. It does not initialize a project, and `c2 config init` is not a command.

`c2 save` saves your work in one step and `c2 undo` takes back the last step; both need Git only. `c2 doctor` initializes the project when `.c2/config` is missing, then runs a read-only health check of C2 and the project; it never repairs anything and never replaces an invalid `.c2/config`. `c2 clone` does not need a local configuration before cloning; it writes `.c2/config` after a successful clone. `c2 git-init` only creates the Git repository.

`c2 status` shows what is happening in the repository right now (changed files, ahead/behind). `c2 info` shows what the repository is (location, revision, latest commit, remotes with credentials hidden, commit/tag/stash counts). Both are read-only; `info` never uses the network and needs no `.c2/config`. `c2 doctor` checks the environment.

**Two kinds of configuration, two commands.** `c2 config` is C2's own project configuration (`.c2/config`). `c2 git-config` is Git's configuration (`user.name`, `user.email`, `init.defaultBranch`, ...): it wraps `git config`, writes to the repository (local) scope by default, and asks before it changes your global or system settings. Neither command touches the other's data, and the old `c2 repository config` route no longer exists. See [docs/commands/git-config.md](docs/commands/git-config.md).

## Layout

`c2.sh` loads `lib/core`, resolves the command in `lib/core/router.sh`, and dispatches one module.

| Folder | Owns |
|--------|------|
| `lib/init/` | `c2 init`: workflow, screens, diff, automatic bootstrap (`c2_init_router_bootstrap`, `c2_init_ensure_project`) |
| `lib/config/` | `.c2/config` and `c2 config`: store, state, validation |
| `lib/git-config/` | `c2 git-config` (`show`, `get`, `set`, `unset`, `list`): Git settings through `git config`, never `.c2/config` |
| `lib/project/` | Shared by init and clone: profile, detect, select, setup, health |
| `lib/clone/` | `c2 clone` only |
| `lib/info/` | `c2 info` only: collect (read Git) and render (text, JSON) |
| `lib/workflows/` | Guided commands: `save`, `doctor` (options, report, exit status) |
| `lib/doctor/` | The `c2 doctor` checks and result store (a library, not a command) |
| `lib/changes/` | Changed-file lists shared by `status` and the staging commands |
| `lib/core/settings.sh` | Install-wide settings (`LOG_LEVEL`, ...), separate from the project's `.c2/config` |

Router group folders (`repository`, `staging`, `workflows`, ...) hold commands only; anything shared lives in a support folder. See [lib/LIBRARY.md](lib/LIBRARY.md).

## Testing

```bash
bash tests/run-tests.sh
shellcheck --severity=warning c2.sh   # or any other script; CI checks them all
```

CI runs ShellCheck and the suite on Linux for every push and pull request. macOS and Windows also run, but do not block yet.

## Docs

- [c2 init](docs/commands/init.md)
- [c2 config](docs/commands/config.md)
- [c2 doctor](docs/commands/doctor.md)
- [c2 info](docs/commands/info.md)
- [All commands](docs/commands.md)
- [Installation](docs/installation.md)
- [Changelog](CHANGELOG.md)
- [Settings and project configuration](docs/configuration.md)
- [Library layout](lib/LIBRARY.md)
- [Init modules](lib/init/README.md)
- [Config modules](lib/config/README.md)
- [Project modules](lib/project/README.md)
- [Clone layout](lib/clone/README.md)
