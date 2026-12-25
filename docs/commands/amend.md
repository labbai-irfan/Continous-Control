# C2 amend

## Command

```bash
c2 amend [-m|--message MSG | --no-edit]     # same as: c2 commits amend
```

**`c2 amend`** replaces your last commit: with a new message, with the changes you
have **staged** added to it, or both.

## Options

| Flag | Effect |
|------|--------|
| `-m`, `--message MSG` | New message. Replaces the whole old message |
| `--no-edit` | Keep the message and only add the staged changes |
| `-h`, `--help` | Usage |

## Behavior

- **Staged changes are always included**, also with `-m`. C2 lists them first.
- **No option:** C2 asks for the message; Enter keeps the current one, body
  included. Without a terminal, `-m` or `--no-edit` is required (exit 2).
- **Nothing to change** (nothing staged and the message kept): exit 8.
- **Conventional commits and hooks** work as in [`c2 commit`](commit.md).

## Safety

- **Always asks.** Without a terminal, pass `--yes` before the command; otherwise
  it cancels (exit 7).
- **Already pushed?** If a remote branch, as of your last fetch, contains the
  commit, you must type `yes`, and you need `c2 push --force` afterwards.
- **Undo:** C2 prints `git reset --soft <old commit>`, which brings the old commit
  back and leaves your files as they are.
- **`--dry-run`** changes nothing.

## Exit codes

| Code | When |
|------|------|
| 0 | Amended (or dry-run preview) |
| 2 | Bad arguments; no `-m`/`--no-edit` without a terminal; empty or non-conventional message |
| 5 | Git or a hook refused, for example because the commit would become empty |
| 7 | Declined; nothing changed |
| 8 | Not a repository, no commits, detached HEAD, an operation in progress, or nothing to change |

## Tests

`tests/commits/test_amend.sh`
