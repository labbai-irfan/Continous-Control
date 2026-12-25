# C2 save

## Command

```bash
c2 save [-m MSG] [--allow-secrets]
c2 workflow save [-m MSG] [--allow-secrets]
```

**`c2 save`** saves your work in one step: choose the changes, write a message,
done. It reuses the real operations ([`c2 stage`](stage.md) and
[`c2 commit`](commit.md)), does **not** contain its own commit logic, and does not
push. At the end it lists what was saved and how to take it back
([`c2 undo`](recovery.md#c2-undo)).

## Options

| Flag | Effect |
|------|--------|
| `-m MSG`, `--message MSG` | Commit message (required in non-interactive mode) |
| `--allow-secrets` | Save even if something looks like a password or key |
| `-y`, `--yes` | Same as the global `--yes`, also accepted after `save` |
| `-h`, `--help` | Usage |

Global `--yes` and `--dry-run` apply.

## Behavior

- **No setup needed:** `save` does not read or create `.c2/config`.
- **Message first:** without a message and without a terminal, `save` exits 2
  **before** staging anything.
- **Staging:** on a terminal it runs the interactive stage; with `--yes` or no
  terminal it stages everything. It then commits through `c2 commit`.
- **Passwords and keys:** before the commit, `save` looks at what you added: new
  files such as `.env` or private keys, and new lines that look like a password,
  key or token. It shows the file and line, never the text. On a terminal it asks
  (Enter means no); otherwise it stops with exit 4, also with `--yes`. Your
  changes stay staged. It uses the patterns of
  [`c2 security secrets`](security.md) and cannot find every secret. `c2 commit` has
  the same check, and the `pre-commit` hook a similar one, which `--allow-secrets`
  does not skip. In a merge, only what neither branch had is checked.
- **Name and email:** asked for once if Git does not know them, as in
  [`c2 commit`](commit.md).
- A declined confirmation or empty message leaves the repository unchanged
  (exit 7).

## Exit codes

| Code | When |
|------|------|
| 0 | Work saved (commit created), or nothing to commit |
| 2 | No message without a terminal, or bad arguments |
| 4 | Something looks like a password or key, and it could not ask |
| 5 | A Git command or hook failed |
| 7 | Cancelled / empty message — nothing committed |
| 8 | Not a work tree, or an operation in progress |

## Related

[`c2 commit`](commit.md), [`c2 stage`](stage.md), [`c2 status`](status.md),
[`c2 init`](init.md).

## Tests

`tests/commits/test_commits.sh`, `tests/security/test_save_secrets.sh`.
