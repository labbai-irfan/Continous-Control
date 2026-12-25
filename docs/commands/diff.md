# C2 diff

## Command

```bash
c2 diff [--staged] [--stat] [REF] [-- paths]
```

**`c2 diff`** shows what changed. It is read-only. With no options and no paths
on a terminal, an interactive guide lets you choose what to view.

## Options

| Flag | Effect |
|------|--------|
| `--staged` | Show changes prepared for the next save (index vs HEAD) |
| `--stat` | Short per-file summary instead of the full line-by-line diff |
| `REF` | Compare the working tree (or the index, with `--staged`) against a branch, tag or commit |
| `-- paths` | Limit the diff to those paths |
| `-h`, `--help` | Usage |

## Exit codes

| Code | When |
|------|------|
| 0 | Diff shown (including an empty diff) |
| 2 | Bad arguments |
| 4 | Unknown branch, tag or commit |
| 5 | A Git command failed |
| 8 | Not inside a work tree |

## Related

[`c2 status`](status.md) (counts and file list), [`c2 stage`](stage.md),
[`c2 unstage`](unstage.md). Read-only, no network.

## Tests

Covered through the shared-parser consumer cases in
`tests/repository/test_status.sh`.
