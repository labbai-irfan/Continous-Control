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

### Changed

- C2 needs Bash 4.4 or newer.
- `c2 sync` uses the `SYNC_STRATEGY` setting when you give no strategy flag.
  The default is `ff-only`.
- The `AUTO_FETCH` setting is removed. It had no effect.
- `c2 rebase` needs `--yes` when there is no terminal.
- `c2 run` shows the steps of a workflow. For workflows that come with the
  repository, the default answer is No.
- `c2 maintenance prune --reflog` keeps stashes.

If you installed hooks before they had checks, run `c2 hooks install --all`
again.

### Fixed

- `c2 rebase continue` no longer reports a conflict at an edit step, opens the
  editor when a step needs it, and refuses unstaged changes.
- A tag with the same name as the current branch no longer confuses C2.
- Upstreams are read from the Git configuration, so names containing `/` work.
- `c2 help` lists the shortcuts that work.
- `c2 lfs <unknown>` names the unknown action, and `--help` works for every
  group.
- Menus and workflows run their steps with the same Bash as C2.

### Security

- A branch name can no longer act as a Git option. A cloned repository chooses
  its default branch name, so `c2 push` and `c2 pull` could delete remote
  branches or run a command. `c2 push` and `c2 pull` now refuse branch names
  that start with `-` or `+`.
