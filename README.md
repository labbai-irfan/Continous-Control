# C2

C2 makes everyday Git easy. Save your work, send it, and take a step back, with
plain words and a menu instead of a list of Git commands to remember.

```text
$ c2
C2  v0.1.0  Git + GitHub automation
────────────────────────────────────
On main  ·  2 changes to save  ·  1 commit to send

What do you want to do?  (number or arrow keys, then Enter)
────────────────────────────────────

 1. Save my work
 2. Sync: send 1 commit
 3. See what changed
 4. Switch to another branch
 5. Start a new branch
 6. Undo the last step
 7. Recent commits
 8. All commands
 9. Help
 0. Exit
```

## Install

You need Git 2.23 or newer and Bash 4.4 or newer.

```bash
git clone <this repository> ~/c2
mkdir -p ~/.local/bin
ln -s ~/c2/bin/c2 ~/.local/bin/c2
c2 --version
```

If `c2` is not found, `~/.local/bin` is not on your `PATH`. On macOS and Windows,
follow the [installation page](docs/installation.md). It also shows how to turn on
the Tab key.

## Your first save

```bash
cd path/to/your/project
c2 status     # what has changed
c2 save       # choose the files, write a message, done
```

Saved too early? `c2 undo` takes the last step back and keeps your files.

## Everyday commands

| Command | What it does |
|---------|--------------|
| `c2` | Opens the menu |
| `c2 status` | Shows what has changed and what to do next |
| `c2 save` | Saves your work (stage and commit) |
| `c2 sync` | Gets new commits and sends yours |
| `c2 switch` | Goes to another branch |
| `c2 undo` | Takes back the last step |
| `c2 log` | Shows recent commits, and which are not sent yet |
| `c2 today` | Shows what you did today and what is not sent yet |
| `c2 merge conflicts` | Solves conflicts step by step |
| `c2 doctor` | Checks that everything is set up |
| `c2 update` | Gets the newest version of C2 itself |

No project yet? `c2 clone <url>` copies one and `c2 git-init` starts a new one.

C2 asks before it does anything that can lose work. Put `--dry-run` before a command
to see what it would run: `c2 --dry-run save -m "test"`.

## Good to know

- C2 runs ordinary Git commands on ordinary repositories. You can use Git and C2 side
  by side, and stop using C2 at any time.
- `c2 init` is optional. It finds out what kind of project you have and writes
  `.c2/config`, which gives `c2 doctor` more to check.
- `c2 config` is about that file. `c2 git-config` is about Git's own settings, such as
  your name and email. See [git-config](docs/commands/git-config.md).

## More

- [The complete guide](docs/complete-guide.md): every command explained in plain words, from start to end
- [Git, GitHub and C2 side by side](docs/git-comparison.md): every Git and `gh` command and option, and the C2 command for it
- [Test C2 yourself](docs/testing-guide.md): try every feature in a safe practice folder
- [All commands](docs/commands.md)
- [Installation](docs/installation.md)
- [Settings](docs/configuration.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Changelog](CHANGELOG.md)
- [Working on C2 itself](docs/development.md)

License: [MIT](LICENSE)
