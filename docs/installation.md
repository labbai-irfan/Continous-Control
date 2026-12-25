# Installation

C2 is a Bash program. There is nothing to compile.

## Requirements

| Need | Notes |
|------|-------|
| Bash **4.2 or newer** | Older Bash stops with a clear message |
| Git **2.23 or newer** | `c2 unstage` and `c2 restore` use `git restore`, which first appeared in 2.23. `git init -b` (2.28) is used when available, with a fallback for older versions |
| `awk`, `sed`, `grep`, `sort`, `mktemp` | Present on every normal Linux, macOS and Git Bash install |
| `gh` (GitHub CLI), `git-lfs` | Optional. `gh` is needed for `c2 pr` and `c2 github`; the LFS commands are not built yet; `c2 doctor` reports whether `gh` is available |

## Install

```bash
git clone <this repository> ~/c2
chmod +x ~/c2/bin/c2 ~/c2/c2.sh
mkdir -p ~/.local/bin
ln -s ~/c2/bin/c2 ~/.local/bin/c2
```

Make sure `~/.local/bin` is on your `PATH`. `bin/c2` follows the symlink back to the install folder, so the command works from any directory.

Without a symlink you can run `~/c2/c2.sh` directly.

## Per platform

**Linux.** The steps above.

**macOS.** The system Bash is 3.2, which is too old.

```bash
brew install bash git
```

Then make sure the new Bash comes first in `PATH`, and follow the steps above.

**WSL.** Install inside the Linux distribution and keep the folder in the Linux file system (`~`), not under `/mnt/c`, which is much slower.

**Git Bash (Windows).** Run C2 from Git Bash. Keep line endings as LF: the repository's `.gitattributes` forces LF for scripts, and `git config --global core.autocrlf false` is recommended. See [Troubleshooting](troubleshooting.md) if you see `bad interpreter` or `\r` errors.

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

## Uninstall

Remove the symlink (`rm ~/.local/bin/c2`) and the install folder (`rm -rf ~/c2`). Projects keep their `.c2/config` files; delete a project's `.c2` folder if you want them gone too.
