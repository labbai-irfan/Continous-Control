# C2 recovery

The `recovery` group undoes mistakes and rescues lost work. Shipped:
**recover**, **reset**, **revert**, **cherry-pick** — each with a top-level
shortcut (`c2 recover`, `c2 reset`, `c2 revert`, `c2 cherry-pick`). All local —
no network.

## c2 recover

```bash
c2 recover
c2 recover <SHA> [new-branch]
```

With no argument it lists recent `HEAD` positions (the reflog) and any **dangling
commits** that may be lost (`git fsck`), each with its date and subject. With a
`SHA` it restores that commit as a new branch — it only ever *creates* a branch,
so it never needs confirmation and can't lose anything. The branch defaults to
`recovered-<short-sha>`. Exit: 0, 4 (no such commit, or the branch name is
invalid/taken), 8 (not a repo). No commits yet → exit 0 with a note.

## c2 reset

```bash
c2 reset [--soft | --mixed | --hard] [TARGET]
```

Moves the current branch to `TARGET` (default `HEAD`):

| Mode | Effect |
|------|--------|
| `--soft` | move the branch, keep the changes **staged** |
| `--mixed` (default) | move the branch, keep the changes **unstaged** |
| `--hard` | move the branch and **discard** commits and uncommitted changes |

The command to undo the branch move (`git reset --soft`, `git reset` or `git reset --keep`, matching the mode, so uncommitted work is safe, via the
reflog) is printed first. `--soft`/`--mixed` confirm normally; **`--hard`
requires typing `yes`** (committed work it drops is recoverable from the reflog;
uncommitted work it drops is not). Exit: 0, 2 (more than one target), 4 (no such
target), 7 (declined), 8 (not a repo, or an operation in progress). `--dry-run`
shows the command and changes nothing; `--yes` satisfies the confirmation.

## c2 revert

```bash
c2 revert <commit...> [--no-commit] [--mainline N]
c2 revert --continue | --abort | --skip
```

Creates **new commits that undo** earlier ones — safe for history others already
have (it never rewrites). Shows the commits first and asks on a terminal.
`--no-commit` stages the undo without committing; `--mainline N` is required to
revert a merge commit (the parent to keep, usually 1). On a conflict it stops
(exit 8) with next steps; `--continue`/`--abort`/`--skip` manage the in-progress
revert. Uses `git revert` (editor suppressed) — never `git commit`. Exit: 0, 2
(no commit named, bad `--mainline`, or a state flag with arguments), 4 (no such
commit), 5 (failed — e.g. a merge commit without `--mainline`), 7 (declined /
abort declined), 8 (not a repo, conflicts, or no revert in progress).

## c2 cherry-pick

```bash
c2 cherry-pick <commit...> [-x] [--no-commit]
c2 cherry-pick --continue | --abort | --skip
```

**Copies** commits from elsewhere onto the current branch. `-x` records the
original commit id in the message; `--no-commit` applies without committing. Same
conflict flow as revert (stop at exit 8, then `--continue`/`--abort`/`--skip`).
Uses `git cherry-pick` (editor suppressed) — never `git commit`. Exit: 0, 2 (no
commit named, or a state flag with arguments), 4 (no such commit), 5 (failed), 7
(declined / abort declined), 8 (not a repo, conflicts, or no cherry-pick in
progress).

## Tests

`tests/recovery/test_recovery.sh` (46): recover lists reflog + a dangling commit and
restores a SHA as a branch (invalid SHA→4, duplicate branch→4); reset `--soft`
keeps changes staged, `--mixed` unstaged, `--hard` discards (decline→7, `--yes`
performs it, dangling commit then recoverable via `c2 recover`); bad target→4;
dry-run changes nothing; prints the undo command. cherry-pick: no-op state
cmd→8, no-commit→2, unknown→4, dry-run no-op, happy path brings the file, a
conflict stops (→8, `--continue` guidance) and `--abort` (decline→7, `--yes`
restores). revert: happy path undoes and commits, unknown→4, no-arg→2,
`--mainline 0`→2, `--continue` with nothing in progress→8, dry-run no commit.
