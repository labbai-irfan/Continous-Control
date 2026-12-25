# C2 rebase

The `rebase` group replays your commits on top of another branch and helps
through conflicts: **rebase**, **interactive**, **continue**, **skip**, **abort**.
Bare `c2 rebase <upstream>` runs the rebase. All local — rebasing never pushes for
you.

> **Rebase rewrites history.** If the branch's commits are already pushed, you
> will need `c2 push --force` afterwards (prefer this only on branches others
> are not building on).

## c2 rebase

```bash
c2 rebase <upstream> [--onto NEWBASE] [--autostash]
```

Replays the current branch's commits (those not already in `<upstream>`) on top
of it. `--onto NEWBASE` moves them onto a different base; `--autostash` sets
local changes aside and restores them after. The commits to replay are listed
first.

Because this rewrites history, it confirms: if the branch **tracks an upstream**
(so the commits may be published) it requires typing **`yes`** and points to
`c2 push --force`; otherwise it asks normally. Without a terminal, pass `--yes`
before the command, or it cancels. If the branch is already based on
`<upstream>`, it does nothing. On conflicts it stops (exit 8) with the next
steps — it never force-resolves.

Exit: 0; 2 (no upstream named, or more than one); 4 (no such upstream/`--onto`);
5 (rebase failed); 7 (declined); 8 (not a repo, an operation in progress, or
conflicts to resolve). `--dry-run` shows the command and changes nothing.

## c2 rebase interactive

```bash
c2 rebase interactive [BASE | -n N]
```

Opens the list of commits in your editor, where you change `pick` to `reword`,
`edit`, `squash`, `fixup` or `drop`, or move lines. `-n N` takes the last N commits;
`BASE` takes everything after BASE, and moves it on top of BASE when that is another
branch. With neither, it takes the commits that are not in the upstream yet.

- **Asks first.** If a remote, as of your last fetch, has any of the commits, you
  must type `yes`, and you need `c2 push --force` afterwards.
- **Merge commits** in the range disappear; C2 warns about them.
- **Undo:** C2 prints the `git reset --keep` command when the rebase finishes without
  stopping. After a stop, find the old commit with `c2 reflog`.
- **An `edit` step** pauses the rebase (exit 0): change and stage files, then
  `c2 rebase continue`.
- **In a script**, set `GIT_SEQUENCE_EDITOR` and pass `--yes`.

Exit: 0; 2 (usage, or no terminal); 4 (unknown base, or fewer than N commits); 5 (Git
failed, or you emptied the list); 7 (declined); 8 (local changes, an operation in
progress, or conflicts).

## c2 rebase continue

```bash
c2 rebase continue [--no-edit]
```

Resumes the rebase after you resolved and **staged** the conflicts. The editor opens
only for the steps of an interactive rebase that need it; `--no-edit` prevents that. If a later commit also conflicts, it stops again with the same
guidance. Exit: 0, 5 (could not continue), 8 (no rebase in progress, or
conflicts or unstaged changes remain).

## c2 rebase skip

```bash
c2 rebase skip
```

**Drops** the commit currently being replayed and continues. Destructive (that
commit's changes leave the branch), so it confirms first. Exit: 0, 5, 7
(declined), 8 (no rebase in progress).

## c2 rebase abort

```bash
c2 rebase abort
```

Cancels the rebase; the branch returns to exactly how it was before it started.
Confirms first. Exit: 0, 7 (declined), 8 (no rebase in progress).

## Tests

`tests/rebase/test_interactive.sh` covers interactive. `tests/rebase/test_rebase.sh`: no-upstream→2, unknown upstream→4, nothing-to-rebase,
a clean rebase replays commits, dry-run changes nothing; a conflict stops (→8,
guidance) and `abort` (decline→7, `--yes` restores) / `continue` after
resolve+stage completes / `skip` drops the commit; `continue`/`skip`/`abort`
with no rebase in progress→8; a branch tracking an upstream requires typed "yes"
(no `--yes`→7, `--yes` performs it and mentions `c2 push --force`).
