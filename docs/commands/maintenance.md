# C2 maintenance

The `maintenance` group keeps the repository's object database healthy and small.
Shipped: **gc**, **fsck**, **prune**, **repository-size**, and **update** for C2 itself. Alias: `c2 maint`;
bare `c2 maintenance` runs `repository-size`. All local — no network, never
touches the working tree.

## c2 maintenance repository-size

```bash
c2 maintenance repository-size [-n N | --number N]
```

Read-only. Shows the on-disk object counts and sizes (`git count-objects -vH`)
and the `N` largest files in history (default 10). Exit: 0, 2 (bad `-n`), 8 (not
a repo).

## c2 maintenance fsck

```bash
c2 maintenance fsck [--full]
```

Read-only. Checks the object database for missing or corrupted objects; `--full`
also checks packed objects. "dangling" notices are normal (see `c2 recover`).
Exit: 0 (healthy), 5 (problems found), 8 (not a repo).

## c2 maintenance gc

```bash
c2 maintenance gc [--aggressive] [--prune-now]
```

Compacts the object database. **Plain `gc` is safe** — it keeps recent
unreachable objects (so `c2 recover` still works) and runs without a prompt.
`--aggressive` (stronger compression) and `--prune-now` (drop unreachable objects
immediately) **permanently remove** unreachable objects, so they confirm first.
Exit: 0, 7 (declined a deep gc), 8 (not a repo). `--dry-run` shows the command
and changes nothing; `--yes` satisfies the confirmation.

## c2 maintenance prune

```bash
c2 maintenance prune [--reflog]
```

Deletes unreachable loose objects. By default objects still reachable from the
reflog are **kept** (confirmed once). `--reflog` expires the reflog first — which
removes the safety net `c2 recover` relies on — so it requires typing **"yes"**.
Stash entries are kept.
Exit: 0, 7 (declined), 8 (not a repo). `--dry-run` / `--yes` as elsewhere.

## c2 update

```bash
c2 update [--check]
```

Gets the newest version of **C2 itself**. It never touches your project; to get new
commits for a project, use `c2 sync`. It lists what is new and asks before it installs.
Without a terminal it needs `--yes`. `--check` only says whether there is a new version.

It works when C2 was installed with `git clone`, and only moves forward to the version
on its remote. It changes nothing when C2's own files were changed or have extra commits.
If the new version does not start on your computer, C2 goes back to the old one.

Exit: 0 (updated, or already up to date), 1 (the new version does not start), 2 (no
terminal and no `--yes`), 5 (no connection, or Git failed), 7 (declined), 8 (not a
clone, no remote, or changed files).

## Tests

`tests/maintenance/test_update.sh`: `c2 update`.


`tests/maintenance/test_maintenance.sh`: fsck healthy / `--full` / bad-arg→2;
repository-size shows size + largest files / `-n` / `-n 0`→2 / bare-group
default; plain gc runs without a prompt, `gc --aggressive` declines→7 / dry-run /
`--yes`, `gc --prune-now --yes`; prune declines→7 / dry-run / `--yes`,
`prune --reflog` declines→7 (typed-yes) / `--yes`.
