# Troubleshooting

Exit codes are listed in [commands.md](commands.md#exit-codes). Re-run with `c2 --verbose ...` for debug output.

Not sure what is wrong? Run **`c2 doctor`** in the project. It checks Bash, Git, the required tools, `.c2/config` and the project, and tells you what to do about each problem. It changes nothing. See [commands/doctor.md](commands/doctor.md).

## "C2 requires Bash 4.2 or newer"

You are running an old Bash (macOS ships 3.2).

```bash
brew install bash
```

Then make sure the new Bash comes first in `PATH`. See [installation](installation.md).

## "This command needs a Git repository" (exit 8)

You are not inside a Git work tree, or you are inside the C2 install folder. Do one of:

```bash
cd path/to/project        # open an existing repository
c2 clone <url>            # download one
c2 git-init my-app        # create a new one
```

A **bare** repository is also refused by `c2 init` (exit 8): C2 needs a working tree.

## "This project has no C2 configuration" (exit 4)

`c2 config` only works with an existing `.c2/config` and never creates one. Run:

```bash
c2 init
```

`c2 save` initializes the project automatically.

## ".c2/config exists but is invalid / unsupported / not readable" (exit 4)

C2 never overwrites these files on its own, because it cannot tell whether the content is yours.

- **Invalid:** open `.c2/config` and fix it, or delete it and run `c2 init`.
- **Unsupported version:** the file was written by a newer C2. Update C2, or delete the file and run `c2 init`.
- **Not readable:** fix the file or folder permissions on `.c2/`.

`c2 config validate` tells you which case you are in.

## "Interactive guide needs a terminal"

You ran a command that normally asks questions (for example `c2 stage`) from a script or a pipe. Pass what it needs:

```bash
c2 stage --all
c2 stage src/app.js
```

## "No input available (non-interactive). Use --yes to confirm automatically."

A confirmation could not be asked because there is no terminal. Add `--yes` (before the command: `c2 --yes ...`) only if you are sure, or run the command from a terminal.

## "Git command failed" (exit 5)

C2 prints the exact command, its exit code and the folder it ran in. Run that command by hand to see Git's own message.

## Exit code 7

The operation was cancelled (you answered no, left a prompt empty, or chose Cancel). Nothing was changed.

## `bad interpreter` or `$'\r': command not found` (Windows)

Windows line endings (CRLF) got into the scripts. Fix:

```bash
git config --global core.autocrlf false
git rm --cached -r . && git reset --hard      # re-checkout with LF (commit or stash your work first)
```

or convert one file with `sed -i 's/\r$//' file`.

## "Permission denied" when running `c2.sh` or `bin/c2`

```bash
chmod +x bin/c2 c2.sh
git update-index --chmod=+x bin/c2 c2.sh      # keep the bit in Git
```

## `c2 init --yes` did not change my configuration

By design. A valid `.c2/config` is kept. To replace it with fresh detection:

```bash
c2 init --yes --redetect
```

## A command says "not implemented yet"

Only the commands listed in [commands.md](commands.md) work today. `c2 help <group>` marks the others "(not built yet)".
