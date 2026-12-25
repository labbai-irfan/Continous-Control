# C2 info

## Command

```bash
c2 info [--verbose] [--json]
c2 repository info [--verbose] [--json]
```

**`c2 info`** answers one question: *what is this repository, where is it, how is it connected to other repositories, and what does its recent history look like?*

It is read-only, never uses the network, and needs no `.c2/config`.

| Command | Question it answers |
|---------|---------------------|
| `c2 info` | What is this repository? (identity, location, revision, remotes, counts) |
| [`c2 status`](../commands.md) | What is happening right now? (changed files, ahead/behind, merge/rebase state) |
| [`c2 doctor`](doctor.md) | Is C2 and the project healthy? (tools, versions, configuration) |
| [`c2 config`](config.md) | The saved `.c2/config` file |
| [`c2 git-config`](git-config.md) | Git settings (`user.name`, `user.email`, ...) |

`info` does not list changed files and does not run any health check.

## Options

| Flag | Purpose |
|------|---------|
| `-v`, `--verbose` | Add the full commit id and time, working directory, linked-worktree and shallow flags, extra remote URLs and the commit-count scope. `c2 -v info` does the same |
| `--json` | Print everything as one JSON object on stdout (see below) |
| `-h`, `--help` | Usage |

Anything else is rejected with exit status 2.

## What it shows

```text
C2 INFO
------------------------------------

Repository
------------------------------------
  Name                 my-project
  Root                 /path/to/my-project
  Git directory        /path/to/my-project/.git
  Type                 Working repository

Current revision
------------------------------------
  Branch               feature/example
  HEAD                 a82f61d
  Latest commit        Add payment validation
  Author               Developer
  Commit date          2026-10-13

Remotes
------------------------------------
  origin               https://***@example.com/owner/my-project.git

Statistics
------------------------------------
  Commits              125
  Tags                 8
  Stashes              2
```

The values above are only an illustration. Everything is read from the repository.

A detail that cannot be read is shown as `(unavailable)` (text) or `null` (JSON). It is never shown as `0`. Warnings about such details go to stderr, so they never mix with the report or the JSON.

## Repository kinds

| Situation | What `info` does |
|-----------|------------------|
| Normal working repository | Shows everything. Works from any subdirectory |
| Bare repository | Shows the Git directory, type, revision, remotes and counts. No `Root` (there is no working tree) |
| Inside the `.git` directory | Type is "Git directory"; no root |
| Linked worktree | Works. The name comes from the main repository, never from `.git/worktrees/<id>`. `--verbose` shows the common Git directory |
| Submodule | Works. `.git` may be a file; `info` uses Git itself to find the real directory |
| No commit yet (unborn branch) | Branch is shown, `HEAD` is `(no commit yet)`, commits/tags/stashes are `0` |
| Detached HEAD | Branch is `(detached HEAD)`; the commit is still shown |
| Shallow clone | The commit count says "local history only" |

## What the numbers mean

| Field | Definition |
|-------|------------|
| Commits | Commits reachable from `HEAD`, local branches, tags and remote-tracking branches **that exist in this repository** (`git rev-list --count`). Stashes and notes are not counted. In a shallow clone only the fetched history is counted. Nothing is fetched to improve the number |
| Tags | Local tags (`refs/tags`) |
| Stashes | Local stash entries. No stash is `0`, not an error |
| Commit date | Committer date of the latest commit |

On a very large history the commit count is the slowest part; it reads local data only.

## Remote URLs

`info` shows each remote exactly as it is configured locally. It never runs `fetch`, `pull`, `push` or `ls-remote`, so a remote that does not exist or cannot be reached is still listed.

The fetch URL is shown. The push URL is shown only when it is configured separately (`pushurl`) or differs from the fetch URL. If a remote has several fetch URLs, the first is shown and `--verbose` says how many more exist.

**Redaction policy** (text and JSON alike, and in debug logs):

- `scheme://user:password@host/...` and `scheme://token@host/...` become `scheme://***@host/...`. Everything before the last `@` of the authority is hidden, which is how Git reads the URL. This also hides plain user names such as `ssh://git@host/...`.
- Query values whose name contains `token`, `secret`, `pass`, `key`, `auth`, `sig` or `credential` become `name=***`.
- GitHub token shapes (`ghp_...`, `github_pat_...`) are masked.
- scp-style addresses (`git@github.com:owner/repo.git`) and local paths carry no secret and are shown unchanged.

Only the displayed text is changed. The Git configuration is never rewritten. Environment variables and other settings are never shown.

## JSON output

`--json` prints one JSON object and nothing else on stdout. It always contains the full detail, with or without `--verbose`.

```json
{
  "schema_version": 1,
  "repository": {
    "name": "my-project",
    "root": "/path/to/my-project",
    "working_directory": "/path/to/my-project",
    "git_dir": "/path/to/my-project/.git",
    "common_git_dir": "/path/to/my-project/.git",
    "type": "working",
    "linked_worktree": false,
    "shallow": false,
    "branch": "feature/example",
    "head": "a82f61d",
    "head_full": "a82f61d0c3...",
    "detached": false,
    "has_initial_commit": true
  },
  "latest_commit": {
    "id": "a82f61d",
    "id_full": "a82f61d0c3...",
    "subject": "Add payment validation",
    "author": "Developer",
    "date": "2026-10-13T10:15:00+05:30"
  },
  "remotes": [
    {"name": "origin", "fetch_url": "https://***@example.com/owner/my-project.git", "push_url": "https://***@example.com/owner/my-project.git", "additional_fetch_urls": 0}
  ],
  "statistics": {"commits": 125, "tags": 8, "stashes": 2}
}
```

| Field | Notes |
|-------|-------|
| `type` | `working`, `bare` or `git-dir` |
| `root`, `working_directory` | `null` unless `type` is `working` |
| `branch` | `null` when detached |
| `has_initial_commit` | `false` for an unborn branch; `null` if unknown |
| `latest_commit` | `null` when there is no commit |
| `push_url` | The same as `fetch_url` when no separate push URL is configured |
| `statistics.*` | `null` when the count could not be read (never `0` in that case) |
| any string | `null` when unavailable. Strings are escaped as JSON |

Compatibility: `schema_version` is `1`. New fields may be added in later versions; existing fields keep their meaning. Errors print nothing on stdout; check the exit status.

## Exit codes

| Code | When |
|------|------|
| 0 | Success (an unreadable optional detail is reported as unavailable) |
| 2 | Unknown option or unexpected argument |
| 3 | Git is not installed |
| 5 | Git cannot read the repository (permissions, "dubious ownership", damaged metadata, unreadable `HEAD` or latest commit) |
| 8 | Not inside a Git repository |

A damaged repository is an error, not a warning. "Not a repository" is only reported when Git says so.

Outside a repository:

```text
ERROR: No Git repository was found in the current directory.

Available options:
  c2 clone       Clone an existing repository
  c2 git-init    Initialize a new repository

Nothing was changed.
```

## Read-only guarantee

`c2 info` only runs local, read-only Git queries (`rev-parse`, `symbolic-ref`, `log -1`, `remote get-url`, `config --get-all`, `for-each-ref`, `show-ref`, `rev-list`). It does not create or edit files, change Git settings, stage, commit, switch branches, create stashes or tags, fetch, push, run project scripts, or touch `.c2/config`. It never runs `git status`, so the index is not refreshed.

## Limits of this version

- It does not report the working-tree state or upstream tracking; use `c2 status`.
- It does not check the environment; use `c2 doctor`.
- Only the first fetch and push URL of a remote are shown.
- The repository name of a bare repository is its folder name without `.git`.
