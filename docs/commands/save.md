# C2 save

## Command

```bash
c2 save [-m MSG]
c2 workflow save [-m MSG]
```

**`c2 save`** is the quick "save my work" workflow: ensure the C2 project
configuration exists, show status, stage changes, and commit — in one step. It
reuses the real operations ([`c2 stage`](stage.md) and [`c2 commit`](commit.md));
it does **not** contain its own commit logic, and it does not push.

## Options

| Flag | Effect |
|------|--------|
| `-m MSG` | Commit message (required in non-interactive mode) |
| `-y`, `--yes` | Same as the global `--yes`, also accepted after `save` |
| `-h`, `--help` | Usage |

Global `--yes` and `--dry-run` apply.

## Behavior

- **Bootstrap:** if `.c2/config` is missing, C2 initializes the project
  automatically first (the same workflow as `c2 init`, in-process). An invalid or
  unreadable `.c2/config` is never overwritten — `save` stops with an error.
- **Message first:** without a message and without a terminal, `save` exits 2
  **before** staging anything.
- **Staging:** on a terminal it runs the interactive stage; with `--yes` or no
  terminal it stages everything. It then commits through `c2 commit`.
- A declined confirmation or empty message leaves the repository unchanged
  (exit 7).

## Exit codes

| Code | When |
|------|------|
| 0 | Work saved (commit created), or nothing to commit |
| 2 | No message without a terminal, or bad arguments |
| 4 | `.c2/config` is invalid and cannot be used |
| 5 | A Git command or hook failed |
| 7 | Cancelled / empty message — nothing committed |
| 8 | Not a work tree, or an operation in progress |

## Related

[`c2 commit`](commit.md), [`c2 stage`](stage.md), [`c2 status`](status.md),
[`c2 init`](init.md).

## Tests

`tests/commits/test_commits.sh`.
