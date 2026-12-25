# C2 stash

The `stash` group sets uncommitted work aside and brings it back. Shipped:
**create**, **list**, **apply**, **pop**, **cleanup**. Bare `c2 stash` runs
`list`; `c2 stash save` and `c2 stash push` are aliases of `create`. A stash
reference is `stash@{n}`; everywhere a reference is taken, a bare number `n`
means `stash@{n}` and the default is the newest (`stash@{0}`). Anything else, such as
a branch name, is refused with exit 4.

## c2 stash create

```bash
c2 stash create [-m MSG | --message MSG] [-u | --include-untracked] [--keep-index]
```

Saves tracked modifications (and, with `-u`/`--include-untracked`, new untracked
files) onto the stash, leaving a clean working tree. `--keep-index` leaves staged
changes in place. A clean tree stashes nothing and says so. Not destructive — the
work returns with `pop`/`apply`. Exit: 0, 8 (not a repo, no commits yet, or an
operation in progress).

## c2 stash list

```bash
c2 stash list
```

Read-only. Lists each entry by reference and description. Exit: 0, 8 (not a repo).

## c2 stash apply

```bash
c2 stash apply [stash@{n} | n]
```

Re-applies an entry onto the working tree and **keeps** it in the stash. May
produce conflicts; the entry is left untouched, so nothing is lost. To undo a
conflicted apply, run `git reset --merge`: it keeps unstaged edits but discards
everything staged. Exit: 0, 4 (no such entry), 5 (conflicts/failed — entry
unchanged), 8 (not a repo / operation in progress / unresolved conflicts).

## c2 stash pop

```bash
c2 stash pop [stash@{n} | n]
```

Re-applies an entry and **removes** it on success. On a conflict Git keeps the
entry, so nothing is lost. Exit: 0, 4 (no such entry), 5 (conflicts/failed — entry
kept), 8 (not a repo / operation in progress / unresolved conflicts).

## c2 stash cleanup

```bash
c2 stash cleanup --drop <stash@{n} | n>
c2 stash cleanup --clear
```

Deletes entries, after confirmation. `--drop` removes one and prints the commit
id you can recover it from (until Git prunes it); `--clear` removes them all. An
empty stash is a no-op. Exit: 0, 2 (no `--drop`/`--clear` given), 4 (no such
entry), 7 (declined), 8 (not a repo).

> **Destructive.** Dropped stashes are hard to recover. Both forms ask first;
> `--dry-run` changes nothing, and `--yes` performs the delete without a prompt.

## Tests

`tests/stash/test_stash.sh` (40): empty list; create on a clean tree (no entry) /
with a change (clean tree + one entry) / a second entry; list + bare-group
default; apply keeps the entry / pop removes it; unknown ref→4 for both; `-u`
takes and restores an untracked file; dry-run create makes no entry; cleanup
`--drop` decline→7 / dry-run no-op / `--yes` removes one / unknown→4 / no-mode→2;
`--clear` empties the stash; drop on an empty stash is a no-op; create with no
commits→8.
