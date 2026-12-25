# Changelog

Changes that matter to people who use C2. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

No version has been released yet. `c2 --version` reports 0.1.0.

## Unreleased

### Added

- The C2 command line for Git: project setup (`init`, `clone`, `git-init`),
  status and diff, staging, commits, branches, remotes, fetch, pull and push,
  merge, rebase, stash, history, recovery, tags, worktrees, submodules, hooks,
  security checks and maintenance. See [the command list](docs/commands.md).
- `c2 amend` changes the last commit. It always asks.
- `c2 github` (login, repositories, issues, actions, releases) and `c2 pr` for
  pull requests. Both need `gh`.
- `c2 release` can create a GitHub release. `--draft` works.
- `c2 bisect` and `c2 rebase interactive`.
- `c2 lfs install`, `track`, `status` and `sync`. They need `git-lfs`.
- `pre-commit`, `commit-msg` and `pre-push` hooks that run real checks. The
  `pre-push` hook also uploads Git LFS files.
- `c2 doctor` also checks your Git identity, upstream, unfinished operations,
  remotes, Git LFS, hooks and repository size. `--full` adds remote
  reachability, `git fsck` and large files in history.
- `c2 undo` takes back the last step: a save, commit, amend, merge, pull, rebase,
  reset, cherry-pick, revert or branch switch. It keeps your files, and a second
  `c2 undo` brings the step back.
- `c2 merge conflicts` goes through the conflicted files one by one: keep mine,
  keep theirs, or edit. It also works for a rebase, cherry-pick, revert or stash.
  `--list` only lists them.
- `c2 save` and `c2 commit` ask for your name and email when Git does not know them.
- `c2 save` and `c2 commit` look for passwords and keys in what you added, and ask before
  saving them. Without a terminal or with `--yes` it stops with exit 4;
  `--allow-secrets` goes on.
- `c2 today` shows what you saved today and what is not sent yet.
- `c2 update` gets the newest version of C2 itself. It shows what is new, asks first,
  and goes back if the new version does not start.
- `c2 git` runs any Git command with any option, and `c2 github cli` any `gh` command.
  Both ask before a risky command.
- New commands: `move`, `remove`, `clean`, `blame`, `contributors`, `patch`, `export`,
  `note`, `branch upstream`, `stash show`, `drop`, `clear` and `branch`, `remote rename`
  and `prune`, and `submodule add`.
- The options that Git users know work on the C2 commands, such as `c2 log -10 --oneline`,
  `c2 commit -am`, `c2 commit --amend`, `c2 switch -c`, `c2 branch -d` and
  `c2 push --delete`. [Git, GitHub and C2 side by side](docs/git-comparison.md) lists all.
- `c2 amend` also looks for passwords and keys.
- Menus can be used with the arrow keys. Typing a number still works.
- `c2 completion bash` and `c2 completion zsh` set up the Tab key.
- Mistyped commands get a suggestion ("Did you mean: c2 status").

### Changed

- `c2 status` starts with one plain line, then the files and what to do next. The
  detailed view is `c2 status --long`. `--short` and `--json` are the same as before.
- `c2 doctor` no longer starts the project setup or creates `.c2/config`. A project
  without that file is healthy; the checks that need it are skipped.
- The menu puts the most useful action first and says how much there is to send or get.
  During a merge or similar, it offers to solve, finish or cancel it.
- `c2 log` on a terminal shows "2 hours ago" and marks commits that are not sent yet.
- `c2 branch list` says "1 commit to send" and "not published yet".
- Messages name the C2 command wherever there is one, instead of the Git command.
- Wait messages are in plain words and appear only when a command takes a moment.
- The menu opens with everyday tasks and one line about the repository. The full
  list is under "All commands", with a short description of each command.
- `c2 save` and `c2 sync` no longer run the project setup, and no longer create
  `.c2/config`. `c2 save` prints one result with the files it saved.
- `c2 push` and `c2 sync` offer to publish a new branch.
- `c2 branch create` asks for a name when you give none.
- C2 needs Bash 4.4 or newer.
- `c2 sync` uses the `SYNC_STRATEGY` setting when you give no strategy flag.
  The default is `ff-only`.
- The `AUTO_FETCH` setting is removed. It had no effect.
- `c2 rebase` needs `--yes` when there is no terminal.
- `c2 run` shows the steps of a workflow. For workflows that come with the
  repository, the default answer is No.
- `c2 maintenance prune --reflog` keeps stashes.
- `c2 github auth logout` and `setup-git` need `--yes` when there is no terminal.
- `c2 --dry-run init` only shows what it would do. Dry runs of `save`, `sync`,
  `config set` and `hooks install` no longer write files.
- `c2 stash apply`, `pop` and `cleanup --drop` accept only `stash@{n}` or `n`.
- `c2 hooks manage disable` refuses to replace another disabled hook.

If you installed hooks before they had checks, run `c2 hooks install --all`
again.

### Fixed

- On Windows, output lines no longer end with an extra carriage return.
- Control characters in branch names and commit messages are shown as text in every
  language setting, and on Windows too.
- `c2 log | head`, or leaving the pager early, is never an error. Writing the output to a
  full disk now is one.
- `c2 push origin HEAD` pushes the current branch, not a branch called "HEAD".
- `c2 git-init --gitignore` no longer marks the new `.gitignore` as executable.
- `c2 rebase continue` no longer reports a conflict at an edit step, opens the
  editor when a step needs it, and refuses unstaged changes.
- A tag with the same name as the current branch no longer confuses C2.
- Upstreams are read from the Git configuration, so names containing `/` work.
- `c2 help` lists the shortcuts that work.
- `c2 lfs <unknown>` names the unknown action, and `--help` works for every
  group.
- Menus and workflows run their steps with the same Bash as C2.
- `c2 clone` works without `--branch`, accepts options in any position, creates
  missing parent folders such as `~/Projects`, and shows Git's message when the
  remote cannot be read. A missing option value no longer hangs it.
- `c2 save` and `c2 commit --all` refuse files that still have conflicts. Before,
  they could commit the conflict markers.
- `c2 reset` prints an undo command that does not discard your files.
- `c2 tag delete --remote=NAME` checks the remote first. A mistyped name no longer
  deletes the local tag.
- `c2 pull`, `c2 stash apply` and `c2 stash pop` say what really failed instead of
  always reporting diverged branches or conflicts.
- `c2 branch cleanup` skips branches that another worktree uses.
- `c2 release` ignores pre-release tags when it suggests the next version.
- `hooks install`, `hooks manage`, `init`, `config` and `preferences` report an
  error when a file cannot be written.
- An invalid true/false setting falls back to its default. An invalid `DRY_RUN`
  counts as true.
- `c2 save -m` without a message exits 2 instead of hanging.
- `c2 config set` no longer refuses a valid key now and then on a busy computer.
- Project setup finds `pip3` and `python3 -m pip` when there is no `pip`.
- `c2 save --message` works like `-m`.
- `c2 diff -- <file>` no longer says "No changes to show" after the changes.
- `--help` lists short and long forms that were missing.

### Security

- A branch name can no longer act as a Git option. A cloned repository chooses
  its default branch name, so `c2 push` and `c2 pull` could delete remote
  branches or run a command. `c2 push` and `c2 pull` now refuse branch names
  that start with `-` or `+`.
- Passwords and tokens in URLs are masked in every command that C2 shows or logs.
  A new log file can be read only by you.
- Lists, history and `c2 show` print control characters in commit messages, names
  and file contents (also in `c2 diff`) as text, so a repository cannot send
  commands to your terminal there. The filter also works when you redirect the
  output: use `git show` or `git diff` to save an exact patch.
- Git's own messages from `clone`, `fetch`, `pull`, `push`, submodule and LFS
  commands no longer show tokens or parts of a password from a remote URL.
- `c2 security secrets` also finds secrets in files marked as binary and in staged
  changes.
- Project setup and `c2 run` refuse symbolic links that a repository brings.
- `c2 lfs sync` warns when a repository's `.lfsconfig` chooses the LFS server.
