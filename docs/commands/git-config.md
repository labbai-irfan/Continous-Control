# C2 git-config

## Command

```bash
c2 git-config [show] [--local | --global | --system] [--origin]
c2 git-config get   [scope] [--all] [--origin] KEY
c2 git-config set   [scope] [--yes] [--] KEY VALUE
c2 git-config unset [scope] [--all] [--yes] KEY
c2 git-config list  [scope] [--origin]
```

**`c2 git-config`** reads and changes **Git's** configuration (`user.name`, `user.email`, `init.defaultBranch`, `pull.rebase`, ...). It is a thin, safe layer over `git config`.

It is **not** [`c2 config`](config.md), which is C2's own project configuration in `.c2/config`. The two never read or change each other's data.

| | `c2 config` | `c2 git-config` |
|---|-------------|-----------------|
| Data | `.c2/config` (project profile) | Git's config files |
| Example keys | `languages`, `package_managers` | `user.name`, `init.defaultBranch` |
| Needs `.c2/config` | Yes | No |
| Works outside a repository | No | Yes (global/system settings) |

## Scopes

Git keeps settings in three places. A scope flag chooses which one a command works with.

| Flag | File | Applies to |
|------|------|------------|
| `--local` | `.git/config` | This repository only |
| `--global` | `~/.gitconfig` | Your user account, every repository |
| `--system` | system Git config | Everyone on this computer |

- **Reading** without a flag shows the value Git actually uses. Precedence is local, then global, then system.
- **Writing** (`set`, `unset`) defaults to **`--local`**. A normal `c2 git-config set user.email ...` only ever changes the current repository.
- `--local` needs a repository. Outside one the command stops with exit 8 and tells you to use `--global`, `--path DIR`, or `c2 git-init`.

## Actions

| Action | What it does |
|--------|--------------|
| `show` (default) | A summary of the common settings, the scope each value comes from, and what it overrides. Read-only |
| `get KEY` | Print one value, nothing else (script friendly). `--all` prints every value of a multi-valued setting; `--origin` prints `scope<TAB>file<TAB>value` |
| `set KEY VALUE` | Write one setting |
| `unset KEY` | Remove one setting (`--all` removes every value of a multi-valued one) |
| `list` | Every setting Git knows, as `scope  name=value`, in the order Git reads them. `--origin` adds the file |

`show` displays a fixed set of commonly used settings as a convenience. `get`, `set`, `unset` and `list` accept **any** setting name: C2 only checks that it looks like `section.name` or `section.subsection.name`. C2 does not keep a list of allowed keys. Git itself does not allow `_` in setting names, so `package_managers` is not a valid Git name.

## Changing global or system settings

`--global` and `--system` change files outside the repository, so C2 explains the change and asks first:

```text
This changes your global Git configuration.
  Affects:  every repository on this computer for your user account
  File:     ~/.gitconfig
  Change:   set user.name = Ada Lovelace

Apply this change to the global Git configuration? [y/N]
```

- The default answer is **no**.
- **Without a terminal** (scripts, CI, a pipe) C2 never waits for an answer. It stops with exit 2 and shows how to confirm in advance: add `--yes` (`c2 git-config set --global KEY VALUE --yes`, or the global option `c2 --yes git-config set --global ...`).
- `--dry-run` shows what would run, asks nothing and changes nothing.
- `--system` usually needs administrator rights. If Git cannot write the file, the error says so.
- Local writes never ask.

## Secrets

Settings whose name suggests a secret (containing `token`, `password`, `passwd`, `secret`, `apikey`, `authorization`, `bearer`, `extraheader`, `cookie`, `privatekey`) are stored normally but are **never printed**: `get`, `list`, messages, dry-run output, `--verbose` output and the log file show `***`. Credentials inside URLs (`https://user:token@host/...`) are shown as `https://***@host/...`. The stored value is never changed. To see a secret, use `git config` directly.

## Exit codes

| Code | Name | When |
|------|------|------|
| 0 | success | Shown, read, written or removed |
| 2 | usage | Invalid setting name, missing key or value, two scopes, unknown option, or a global/system change without confirmation and without a terminal |
| 3 | dependency | Git is missing or older than 2.26 |
| 4 | validation | **The setting is not set** (`get`, `unset`), or `unset` met several values without `--all`. Nothing was changed |
| 5 | git | Git itself failed: unreadable or corrupt config file, file not writable, a multi-valued setting that `set` cannot replace |
| 7 | cancelled | You answered no to the global/system prompt |
| 8 | repository state | `--local` outside a repository |

An unset setting (4) and a real Git failure (5) are deliberately different, so scripts can tell them apart.

## How it works

C2 runs `git config` with argument arrays. It never parses `~/.gitconfig` or `.git/config` itself, never uses `eval`, and treats keys and values as plain data (a value such as `$(rm -rf x)` is stored as text). Use `--` before a value that starts with `-`:

```bash
c2 git-config set core.editor -- -w
```

## Examples

```bash
c2 git-config                                   # summary
c2 git-config get user.email
c2 git-config get --origin init.defaultBranch   # which file does it come from?
c2 git-config set user.email me@work.example    # this repository only
c2 git-config set --global user.name "Ada Lovelace"
c2 git-config set --global init.defaultBranch main --yes
c2 git-config unset user.signingKey
c2 git-config list --global
```

## Related

- [`c2 config`](config.md) — C2 project configuration (`.c2/config`)
- [`c2 info`](info.md) — what this repository is (remotes, revision)
- `c2 git-init` — create a Git repository
