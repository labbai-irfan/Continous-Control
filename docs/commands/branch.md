# C2 branch

The `branch` group manages branches. Shipped: **list**, **create**, **switch**,
**delete**, **rename**, **compare**, **cleanup**. Alias: `c2 branch` ≡
`c2 branches`; bare `c2 branch` runs `list`.

## c2 branch list

```bash
c2 branch list [--all | --remote]
```

Read-only. Lists branches, most recently updated first; marks the current branch
with `*` and shows each branch's remote branch and how many commits there are to send
or get, as of the last sync or fetch.

| Flag | Effect |
|------|--------|
| `--all` | Local and remote-tracking branches |
| `--remote` | Remote-tracking branches only |

Exit: 0 (listed), 2 (bad args), 8 (not a repo).

## c2 branch create

```bash
c2 branch create <name> [start-point] [--no-switch]
```

Creates a branch and switches to it. `start-point` (a branch, tag or commit)
branches from somewhere other than the current HEAD. `--no-switch` creates it
but stays put.

- The name is validated; an existing branch is refused.
- Creating a branch changes no files.

Exit: 0 (created), 2 (missing name / bad args), 4 (invalid name or already
exists), 5 (Git failed), 8 (not a repo).

## c2 branch switch / c2 switch

```bash
c2 switch [name]
c2 branch switch [name]
```

Switches to another branch. With no name on a terminal, pick from a menu; with
no terminal and no name it exits 2. If the branch only exists on a remote, Git
creates a local tracking branch. Uncommitted changes move with you; Git refuses
the switch (and C2 reports it) if they would be overwritten — nothing is
discarded.

Exit: 0 (switched), 2 (no name without a terminal / bad args), 5 (no such branch
or Git refused), 7 (menu cancelled), 8 (not a repo).

## c2 branch delete

```bash
c2 branch delete <name> [-f | --force]
```

Deletes a **local** branch. Destructive, so it always confirms. A safe delete
(`git branch -d`) refuses an unmerged branch; `--force` discards unmerged commits
and asks you to **type the branch name** (`c2_confirm_force`). The current branch
cannot be deleted. After a delete C2 prints the tip SHA so you can recover it
(`git branch <name> <sha>`). To delete a branch on the remote:
`c2 push origin --delete <name>`.

Exit: 0 (deleted), 2 (missing name), 4 (no such branch), 7 (declined), 8 (current
branch, checked out in another worktree, or unmerged without `--force`).

## c2 branch rename

```bash
c2 branch rename [old] <new>
```

Renames a branch (the current one if only `<new>` is given). The **remote**
branch is not renamed — afterwards `c2 push -u origin <new>` and delete the old
remote branch yourself.

Exit: 0, 2 (missing name), 4 (invalid/duplicate name or no such branch), 8 (not a
repo / detached).

## c2 branch compare

```bash
c2 branch compare <a> [b]
```

Read-only. Shows how far `a` is ahead/behind `b` (default `b` = current branch),
the commits unique to each side, and the files that differ.

Exit: 0, 2 (missing argument), 4 (no such branch), 8 (not a repo / detached).

## c2 branch cleanup

```bash
c2 branch cleanup [--base B]
```

Destructive, bulk. Lists local branches already merged into the base (default
`DEFAULT_BASE_BRANCH`) and deletes them after one confirmation. The base, the
current branch, and `PROTECTED_BRANCHES` are never touched; only **merged**
branches are removed, so no unmerged commits are lost. `--dry-run` shows the
list and deletes nothing. A branch checked out in another worktree is skipped. If
Git refuses one branch, C2 continues with the others and exits 5.

Exit: 0 (cleaned, or nothing to clean), 2 (bad args), 4 (base not found), 5
(some branches could not be deleted), 7 (declined), 8 (not a repo / detached).

## Tests

`tests/branches/test_branches.sh` covers every action: list
(incl. the bare-group default); create/`--no-switch`/existing/invalid-name/
dry-run; switch/missing→5/no-name-no-terminal→2; compare + unknown→4; rename +
duplicate→4; delete decline→7, merged delete, current→8, missing→4, unmerged→8,
`--force` delete.
