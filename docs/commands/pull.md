# C2 pull

## Command

```bash
c2 pull [remote] [branch] [--rebase | --merge | --ff-only]
```

**`c2 pull`** brings remote commits into your current branch. By default it only
**fast-forwards**, so your history is never rewritten or merged silently: if the
branches have diverged it stops and tells you to choose `--rebase` or `--merge`.

It reaches the network, so it authorizes first (like [fetch](fetch.md)). On a
conflict it **stops and shows the next commands** — it never auto-aborts. It
**never changes Git config** (the strategy is passed on the command line, so
`pull.rebase` is left untouched).

## Options

| Flag | Effect |
|------|--------|
| `remote` `branch` | What to pull (default: the configured upstream of the current branch) |
| `--ff-only` | Only fast-forward (the **default**); stop if the branches diverged |
| `--rebase` | Replay your local commits on top of the remote ones |
| `--merge` | Combine the two histories with a merge commit |
| `-h`, `--help` | Usage |

## Behavior

- **Preconditions:** inside a repo, on a branch (not detached), no merge/rebase
  already in progress. With no `remote` argument it uses the branch's upstream;
  if none is set it exits 8 and shows how to set one.
- **Network authorization:** with a terminal it confirms; with no terminal or in
  `--direct` mode, pass `--yes` **before** the command (`c2 --yes pull`) or it
  exits 2 and does not contact the remote. `--dry-run` prints the command and
  pulls nothing.
- **Diverged (default ff-only):** exits 8 with the `--rebase` / `--merge` choice;
  nothing changes.
- **Conflict (`--rebase`/`--merge`):** stops, leaves the merge/rebase in
  progress, and prints how to finish (`git <op> --continue`) or cancel
  (`git <op> --abort`). It does not abort for you.
- The `SYNC_STRATEGY` setting is **not** used here, only by `c2 sync`: choose
  with the flags above.
- **Branch names starting with `-` or `+` are refused**, so a name cannot act as
  a Git option or force an update.

## Exit codes

| Code | When |
|------|------|
| 0 | Pulled (or dry-run preview) |
| 2 | Bad arguments; or no terminal and no `--yes` (nothing pulled) |
| 4 | Named remote does not exist |
| 5 | The fetch failed, or Git could not update your branch (for example, local changes are in the way) |
| 7 | Declined at the prompt |
| 8 | Not a repo / detached HEAD / no upstream / unresolved conflicts / branches diverged under `--ff-only` / conflict during the pull |

## Examples

```bash
c2 pull                  # fast-forward the current branch from its upstream
c2 pull --rebase
c2 pull origin main
c2 --yes pull --rebase   # no prompt (CI)
```

## Tests

`tests/sync/test_pull.sh` (local bare remote): fast-forward with `--yes`; no
terminal + no `--yes` → exit 2 and no pull; `--dry-run` pulls nothing; diverged
under the default → exit 8; `--rebase` integrates a divergence; no upstream → 8;
unknown remote → 4.
