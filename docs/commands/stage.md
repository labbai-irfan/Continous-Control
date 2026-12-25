# C2 stage

## Command

```bash
c2 stage [paths...] [-a|--all] [-p|--select|--patch]
```

Alias: `c2 add`.

**`c2 stage`** prepares changes for your next save (the Git staging area / index).
It never deletes or discards work. With no paths and no `--all` on a terminal, it
opens an interactive guide listing your changed files and asking what to include.

## Options

| Flag | Effect |
|------|--------|
| `paths...` | Stage exactly those files/folders |
| `-a`, `--all` | Stage every change without asking |
| `-p`, `--select`, `--patch` | Advanced: choose parts inside a file (`git add -p`); needs a terminal. New files are not offered here — pick them by path or in the guide |
| `-h`, `--help` | Usage |

With no paths, no `--all`, and **no terminal**, the command exits 2 and tells you
to pass paths or `--all` instead of prompting. A clean tree prints "nothing to
stage" and exits 0.

## Exit codes

| Code | When |
|------|------|
| 0 | Staged, or nothing to stage |
| 2 | Bad arguments; or a choice is needed without a terminal; `--select` without a terminal |
| 5 | A Git command failed |
| 8 | Not inside a work tree |

## Related

[`c2 unstage`](unstage.md) (reverse), [`c2 diff --staged`](diff.md) (review what
is staged), [`c2 commit`](commit.md), [`c2 status`](status.md). The changed-file
list comes from the shared parser `lib/changes/files.sh`.

## Tests

`tests/staging/test_staging_smoke.sh`, plus consumer cases in
`tests/repository/test_status.sh`.
