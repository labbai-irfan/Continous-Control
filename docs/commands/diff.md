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

## Output

Control characters in file contents are shown as text (`\x1b`), so a file cannot
change your terminal. Colour codes are the exception on a terminal: they cannot be
told apart from Git's own. Long output opens in the pager that Git would use.
Redirected output is filtered too, so use `git diff` to make a patch file.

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

`tests/staging/test_output_safety.sh`, and the shared-parser consumer cases in
`tests/repository/test_status.sh`.
