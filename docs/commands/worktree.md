# C2 worktree

The `worktree` group manages extra working folders linked to one repository, so
you can have several branches checked out at once. Shipped: **list**, **create**,
**remove**, **prune**. Alias: `c2 worktrees`; bare `c2 worktree` runs `list`.
All local — no network.

## c2 worktree list

```bash
c2 worktree list
```

Read-only. Lists each linked folder with its commit and checked-out branch. Exit:
0, 8 (not a repo).

## c2 worktree create

```bash
c2 worktree create <path> [branch]
c2 worktree create <path> --new-branch NAME [start]
```

Checks out a branch in a new folder at `<path>`. With a `branch` name it checks
out that **existing** branch; with `--new-branch NAME` it creates a new branch
(optionally from `start`). The path must not already exist. A branch can be
checked out in only one worktree at a time (Git enforces this). Exit: 0, 2 (no
path), 4 (path exists, no such branch, or a `--new-branch` name already taken),
5 (Git refused — e.g. the branch is already checked out elsewhere), 8 (not a
repo). `--dry-run` creates nothing.

## c2 worktree remove

```bash
c2 worktree remove <path> [-f | --force]
```

Removes a linked worktree folder, after confirmation. Refuses when the worktree
has uncommitted changes unless `--force` (which then requires typing **"yes"**).
The main worktree cannot be removed this way. Exit: 0, 2 (no path), 4 (not a
worktree), 7 (declined), 8 (has uncommitted changes — use `--force`). `--dry-run`
removes nothing; `--yes` satisfies the normal confirmation.

## c2 worktree prune

```bash
c2 worktree prune
```

Cleans up the bookkeeping for worktrees whose folders were deleted by hand. Shows
what would be removed and asks first; removes only records, so no commits or
files are lost. A clean repo is a no-op. Exit: 0, 7 (declined), 8 (not a repo).

## Tests

`tests/worktree/test_worktree.sh`: list (+ bare-group default); create with an
existing branch / `--new-branch` / dry-run (no folder) / no-path→2 /
existing-path→4 / unknown-branch→4 / taken-new-name→4 / already-checked-out→5;
list shows the new worktree; remove decline→7, `--yes` deletes the folder,
non-worktree→4; prune removes a hand-deleted worktree's record and is a no-op
when clean.
