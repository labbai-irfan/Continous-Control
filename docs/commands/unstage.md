# C2 unstage

## Command

```bash
c2 unstage [paths...] [-a|--all] [-p|--select|--patch]
```

**`c2 unstage`** removes files from the next save list (the staging area). Your
files on disk are **not** changed — only what is prepared for commit. With no
paths and no `--all` on a terminal, it opens an interactive guide listing the
prepared files and asking what to remove.

## Options

| Flag | Effect |
|------|--------|
| `paths...` | Unstage exactly those files/folders |
| `-a`, `--all` | Clear the whole staged list without asking |
| `-p`, `--select`, `--patch` | Advanced: remove parts inside a file (`git restore -p --staged`); needs a terminal |
| `-h`, `--help` | Usage |

With no paths, no `--all`, and no terminal, a choice-needed invocation exits 2.

## Behavior notes

- The staged list leaves out untracked and conflicted paths. Git refuses to
  unstage unmerged paths, so `c2 unstage --all` during a conflict stops with a
  Git error (exit 5) and changes nothing.
- A staged rename appears twice in the list (new name and old name); unstaging it
  restores both.

## Exit codes

| Code | When |
|------|------|
| 0 | Unstaged, or nothing was staged |
| 2 | Bad arguments; or a choice is needed without a terminal |
| 5 | A Git command failed (e.g. unstaging during a conflict) |
| 8 | Not inside a work tree |

## Related

[`c2 stage`](stage.md) (reverse), [`c2 diff --staged`](diff.md),
[`c2 status`](status.md).

## Tests

`tests/staging/test_staging_smoke.sh`, plus consumer cases in
`tests/repository/test_status.sh`.
