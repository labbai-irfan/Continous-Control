# Installation

C2 is a Bash program. There is nothing to compile.

## Requirements

| Need | Notes |
|------|-------|
| Bash **4.4 or newer** | Older Bash stops with a clear message |
| Git **2.23 or newer** | `c2 unstage` and `c2 restore` use `git restore`, which first appeared in 2.23. `git init -b` (2.28) is used when available, with a fallback for older versions. `c2 git-config` needs **2.26** |
| `awk`, `sed`, `grep`, `sort`, `mktemp` | Present on every normal Linux, macOS and Git Bash install |
| `gh` (GitHub CLI), `git-lfs` | Optional. `gh` is needed for `c2 pr` and `c2 github`; `git-lfs` for `c2 lfs`; `c2 doctor` reports whether `gh` is available |

## Install

```bash
git clone <this repository> ~/c2
chmod +x ~/c2/bin/c2 ~/c2/c2.sh
mkdir -p ~/.local/bin
ln -s ~/c2/bin/c2 ~/.local/bin/c2
```

On Git Bash (Windows), do not use `ln -s`: see [below](#per-platform).

Make sure `~/.local/bin` is on your `PATH`. `bin/c2` follows the symlink back to the install folder, so the command works from any directory.

Without a symlink you can run `~/c2/c2.sh` directly.

## Tab completion

With it, the Tab key completes commands, options, branches, tags and remotes.

Bash (needs the `bash-completion` package):

```bash
mkdir -p ~/.local/share/bash-completion/completions
c2 completion bash > ~/.local/share/bash-completion/completions/c2
```

Zsh: add `source <(c2 completion zsh)` to `~/.zshrc`, after `compinit`.

Then open a new terminal. Branch and tag names with characters that a shell could
run as code are not offered.

## Per platform

**Linux.** The steps above.

**macOS.** The system Bash is 3.2, which is too old.

```bash
brew install bash git
```

Then make sure the new Bash comes first in `PATH`, and follow the steps above.

**WSL.** Install inside the Linux distribution and keep the folder in the Linux file system (`~`), not under `/mnt/c`, which is much slower.

**Git Bash (Windows).** Run C2 from Git Bash. Here `ln -s` makes a copy, and a copy of `bin/c2` cannot find `c2.sh`. Add the `bin` folder to `PATH` instead, then open a new window:

```bash
echo 'export PATH="$HOME/c2/bin:$PATH"' >> ~/.bashrc
```

Keep line endings as LF: the repository's `.gitattributes` forces LF for scripts, and `git config --global core.autocrlf false` is recommended. See [Troubleshooting](troubleshooting.md) if you see `bad interpreter` or `\r` errors.

## Verify

```bash
c2 --version
cd path/to/any/git/project
c2 status
```

To run the project's own tests: `bash tests/run-tests.sh`.

## First use in a project

```bash
cd path/to/your/project
c2 init        # detect the stack and write .c2/config
c2 config      # look at what was saved
```

See [commands](commands.md) and [configuration](configuration.md).

## Update

```bash
c2 update
```

It shows what is new and asks before it installs. See
[`c2 update`](commands/maintenance.md#c2-update).

## Uninstall

Remove the symlink (`rm ~/.local/bin/c2`; on Git Bash, the `PATH` line in `~/.bashrc`) and the install folder (`rm -rf ~/c2`).

These stay until you remove them:

- **Your settings and global workflows:** `~/.config/c2` (or `$XDG_CONFIG_HOME/c2`).
- **Git hooks installed by C2:** they are copies in each project's `.git/hooks` and keep running without C2. Before you uninstall, run `c2 hooks manage remove <name>` in each project (`pre-commit`, `commit-msg`, `pre-push`), or delete the files later. `c2 hooks status` shows what is installed.
- **Project files:** each project keeps `.c2/config`; delete its `.c2` folder if you want it gone too.
