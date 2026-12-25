# C2 status

## Command

```bash
c2 status [--long | -s | --short | --json]
```

**`c2 status`** answers one question: *where is my work right now?* Branch, commit, upstream, uncommitted changes, conflicts and any operation in progress.

It is read-only, never fetches, and works without `.c2/config`. It is different from [`c2 doctor`](doctor.md), which checks that the tools and the project are healthy.

## Options

| Flag | Output |
|------|--------|
| *(none)* | One line about the branch, the changed files, and what to do next (see below). At most 50 files are listed, then `... and N more` |
| `--long` | Every detail: REPOSITORY, CHANGES (counts), FILES, NEXT ACTIONS, the root path, the full commit id, and Git's own `git status` text |
| `-s`, `--short` | One `XY path` line per file, no headings. Nothing is printed for a clean tree |
| `--json` | One JSON document on stdout and nothing else |
| `-h`, `--help` | Usage |

Combining two output modes, a positional argument, `-- x` or an unknown option exits with status 2. Repeating the same mode is accepted. A bare `--` is accepted.

All informational output goes to stdout. stderr is used only for errors and warnings.

## Default output

```text
On main  ·  2 changes to save  ·  1 commit to send

  changed   a.txt
  new       new.txt

Next:
  c2 save                Save your work
  c2 diff                See what changed inside the files
  c2 sync                Send your commits
```

- "to send" and "to get" are ahead and behind, as of the last sync or fetch. "Not
  published yet" means that a remote exists but the branch has no upstream.
- If only some files are staged, they are listed as "Prepared for the next save", and
  the rest as "Other changes".
- During a merge or a similar operation, "Next" shows how to finish or cancel it.
- Scripts should use `--json` or `--short`. The default text can change.

## What `--long` reports

- **Repository**: branch (or "Detached HEAD"), commit (short id; full id in `--long`), upstream, relation to the upstream, operation in progress.
- **Upstream**: `Not configured` when there is none (a state, not an error). `Up to date`, `Ahead N, behind M`, `(diverged)`, or `Unknown (...)` with the reason (no upstream, detached HEAD, upstream branch no longer exists). Unknown is never shown as 0.
- **No fetch**: counts use the remote-tracking branch as last fetched. Run `c2 fetch` to refresh them. Status does not do it.
- **Operations**: merge, rebase, am, cherry-pick, revert, bisect. Detection is file-based (`MERGE_HEAD`, `rebase-merge/`, `rebase-apply/`, `CHERRY_PICK_HEAD`, `REVERT_HEAD`, `BISECT_LOG`) in the work tree's own Git directory, so a linked worktree reports its own operation. A multi-commit cherry-pick or revert that has stopped between commits (sequencer only) is not detected.

## Counting rules

| Count | Counts |
|-------|--------|
| Staged | paths with a change in the index (first letter of `XY`), conflicts excluded |
| Unstaged | tracked paths with a work-tree change (second letter), conflicts excluded |
| Untracked | `??` entries. An untracked folder is one entry (`dir/`) |
| Conflicts | unmerged paths. Never also counted as staged or unstaged |
| unique paths (JSON) | one per path |

A path with both an index and a work-tree change (`MM`, `AM`, `RM`) counts once as staged and once as unstaged. A rename or copy is one path (the destination).

## Status letters

`XY`: `X` is the index, `Y` the work tree. `M` modified, `A` added, `D` deleted, `R` renamed, `C` copied, `T` type change, `??` untracked.

FILES labels (`--long`): `new`, `modified`, `deleted`, `added` (intent to add), `typechange`, `renamed`, `copied`, `staged-new`, `staged-modified`, `staged-deleted`, `staged-renamed`, `staged-copied`, `staged-typechange`, `staged+unstaged`, `conflict`.

Conflicts use both letters: `UU` both modified, `AA` both added, `DD` both deleted, `AU` added by us, `UA` added by them, `DU` deleted by us, `UD` deleted by them. With conflicts `--long` explains how to resolve them (edit, `c2 stage <path>`, then the Git continue or abort command for the active operation). It never resolves, aborts or saves anything. It suggests no `c2 save` while conflicts exist.

## Short output versus `git status --short`

Same `XY path` lines, with these differences: no quoting of names with spaces or non-ASCII characters; control characters in a name (tab, newline, ...) are written as `\t`, `\n`, `\xNN`; no color; a rename is `R  old -> new`.

Paths in the text modes are relative to the current folder (`../top.txt` from a sub-folder). Paths in JSON are relative to the repository root.

## JSON

```json
{
  "schema_version": 1,
  "repository": { "root": "...", "branch": "main", "detached": false,
                  "head": "<full id>", "head_short": "abc1234", "has_initial_commit": true },
  "upstream":   { "configured": true, "name": "origin/main", "gone": false,
                  "ahead": 0, "behind": 0, "counts_available": true, "relation": "up_to_date" },
  "changes":    { "staged": 0, "unstaged": 0, "untracked": 0, "conflicts": 0,
                  "unique_paths": 0, "clean": true },
  "operation":  { "merge": false, "rebase": false, "am": false,
                  "cherry_pick": false, "revert": false, "bisect": false },
  "files": [ { "path": "...", "orig_path": null, "xy": " M", "index": " ", "worktree": "M",
               "kind": "modified", "staged": false, "unstaged": true, "untracked": false,
               "conflict": false, "conflict_type": null } ],
  "limitations": []
}
```

`relation` is `up_to_date`, `ahead`, `behind`, `diverged` or `unknown`. Unavailable values are `null` (`branch` when detached, `head` before the first commit, `ahead`/`behind` without an upstream). All strings are escaped. `files` lists every file (no cap). On errors nothing is printed to stdout.

## Exit codes

| Code | When |
|------|------|
| 0 | Status printed, including a dirty tree, conflicts, detached HEAD or no upstream |
| 2 | Bad arguments |
| 5 | Git could not read the status |
| 8 | Not inside a Git repository, or a bare repository (it has no work tree, so there is no working-tree status) |

## Read-only guarantee

Status runs `git status` with `GIT_OPTIONAL_LOCKS=0`, so Git does not even refresh the index file. It does not fetch, stage, commit, resolve, create `.c2`, or run project scripts.

## Suggested commands

Only commands that exist are suggested: `c2 diff`, `c2 stage`, `c2 save`, `c2 unstage`. Push, pull and sync are never suggested.

## Shared parser

The changed-file lists used by `c2 stage`, `c2 unstage`, `c2 restore` and `c2 diff` come from the same parser (`lib/changes/files.sh`, `git status --porcelain=v1 -z --branch`). Consequences:

- Renames and copies are recognised, and both paths are kept. A staged rename appears twice in the `c2 unstage` list (the new name and the old name), so unstaging it restores both.
- The unstage list leaves out untracked and conflicted paths. Git refuses to unstage unmerged paths: `c2 unstage --all` during a conflict stops with a Git error (exit 5) and changes nothing.
- File names with spaces, tabs, newlines, quotes, backslashes, non-ASCII characters and leading dashes are handled exactly. Nothing is passed through `eval`.

## Tests

`tests/repository/test_status.sh`. Parser cases use synthetic `-z` streams, because some file systems (NTFS) cannot create names with a tab, newline, quote or backslash.
