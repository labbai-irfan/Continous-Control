# C2 push

## Command

```bash
c2 push [remote] [branch] [-u | --set-upstream] [--force] [--tags]
```

**`c2 push`** publishes the commits on your current branch to a remote. It is
**safe by default**: a normal push never rewrites remote history, and anything
that could do so is gated.

## Options

| Flag | Effect |
|------|--------|
| `remote` `branch` | Where to push (default: the configured upstream of the current branch) |
| `-u`, `--set-upstream` | Set the upstream while pushing (the first push of a new branch) |
| `-f`, `--force` | Overwrite the remote branch — uses `--force-with-lease` and asks you to **type the branch name**. Never a plain `git push --force` |
| `--tags` | Also push tags |
| `-h`, `--help` | Usage |

## Safety

- **Never a bare `--force`.** `--force` maps to `git push --force-with-lease`,
  which refuses if the remote moved in a way you have not fetched.
- **Force needs a strong confirmation** via `c2_confirm_force`: you type the
  branch name. On a `PROTECTED_BRANCHES` branch the warning says so. With no
  terminal and no `--yes`, a force push **refuses** (exit 7) and changes nothing.
- **A rejected normal push STOPS** — C2 never force-pushes on your behalf. It
  tells you to `c2 pull --rebase` first, then push.
- **A branch that is on no remote yet:** on a terminal, C2 offers to publish it and
  sets the upstream. Without a terminal, or with `--yes`, it exits 8 and shows the
  command (`-u`), so a script never publishes a branch by accident. With no remote
  at all it exits 8 and shows how to add one.
- **Network authorization** (normal push): confirm with a terminal; otherwise
  pass `--yes` **before** the command (`c2 --yes push`), or it exits 2 without
  contacting the remote. `--dry-run` pushes nothing.
- **Pushes the current branch, even when its upstream has another name**
  (`work` tracking `origin/topic` updates `topic`). If that other name is in
  `PROTECTED_BRANCHES`, C2 refuses (exit 8) and suggests `c2 push -u`.
- **Branch names starting with `-` or `+` are refused**, so a name cannot act
  as a Git option or force a push.
- **Never changes Git config.**

## Exit codes

| Code | When |
|------|------|
| 0 | Pushed (or dry-run preview) |
| 2 | Bad arguments; or a normal push with no terminal and no `--yes` |
| 4 | Named remote does not exist |
| 5 | Push rejected (non-fast-forward) or failed; force-with-lease refused |
| 7 | Declined — including a force push without authorization |
| 8 | Not a repo / detached HEAD / no upstream / would push onto a protected branch with a different name |

## Examples

```bash
c2 push                  # publish the current branch to its upstream
c2 push -u origin main   # first push of a new branch (sets the upstream)
c2 --yes push            # no prompt (CI)
c2 push --force          # overwrite with force-with-lease (type the branch name)
```

## Tests

`tests/sync/test_push.sh` (local bare remotes): normal push with `--yes`; no
terminal + no `--yes` → exit 2 and no push; `--dry-run` pushes nothing; no
upstream → 8; `-u` sets the upstream and pushes; unknown remote → 4; a
non-fast-forward is rejected (exit 5) and the remote is not overwritten; a force
push without authorization refuses (exit 7) and changes nothing; `--force` with
`--yes` overwrites via force-with-lease after a local rewrite.
