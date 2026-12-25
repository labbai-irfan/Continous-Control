# C2 commit

## Command

```bash
c2 commit [-m|--message MSG] [-a|--all] [--allow-secrets]
```

**`c2 commit`** creates a commit from what you have **staged**. It is the single
commit implementation in C2 and is also what [`c2 save`](save.md) calls — there
is no second commit path.

It does **not** stage files for you unless you pass `--all`, and it does **not**
push.

## Options

| Flag | Effect |
|------|--------|
| `-m`, `--message MSG` | Commit message |
| `-a`, `--all` | Stage all tracked and new changes first (like `c2 stage --all`), then commit |
| `--allow-secrets` | Commit even if something looks like a password or key |
| `-h`, `--help` | Usage |

## Behavior

- **Message:** without `-m` on a terminal, C2 prompts; an empty answer cancels
  (exit 7). Without a terminal, `-m` is required (exit 2).
- **Nothing staged:** C2 stops and explains how to stage (exit 8); it never
  auto-stages unless `--all` is given.
- **Passwords and keys:** C2 looks at what you added, as [`c2 save`](save.md) does. On a
  terminal it asks; otherwise it stops with exit 4, also with `--yes`.
- **Name and email:** if Git does not know them, C2 asks on a terminal and stores them,
  for all projects or only this one. Without a terminal it exits 2 and says how to set
  them, unless Git can find them by itself.
- **Conventional commits:** with `CONVENTIONAL_COMMITS=true` the message must look
  like `type(scope): text` (e.g. `fix(auth): handle expired tokens`), otherwise
  it is rejected (exit 2).
- **Hooks:** Git hooks run as usual. If a hook rejects the commit, C2 reports the
  failure (exit 5) and does not claim success.
- **`--dry-run`:** commits nothing.
- After committing, C2 verifies HEAD actually moved.

## Exit codes

| Code | When |
|------|------|
| 0 | Commit created (or dry-run preview) |
| 2 | Bad arguments; no message without a terminal; or the message fails the conventional-commits format when it is enabled |
| 4 | Something looks like a password or key, and it could not ask |
| 5 | A Git command or hook failed |
| 7 | Empty message / cancelled — no commit |
| 8 | Not a work tree, nothing staged, or an operation in progress |

## Related

[`c2 amend`](amend.md) (change the last commit), [`c2 stage`](stage.md), [`c2 save`](save.md) (stage + commit in one step),
[`c2 status`](status.md).

## Tests

`tests/commits/test_commits.sh` (covers `c2 commit` and `c2 save`, including the
message-required-without-terminal and hook-failure paths).
