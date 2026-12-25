# C2 fetch

## Command

```bash
c2 fetch [remote | --all] [--prune] [--tags]
```

**`c2 fetch`** downloads new commits, branches and tags from a remote and
updates your remote-tracking branches (`origin/main`, …). It changes **nothing**
in your working tree, staging area, or Git configuration.

Because it contacts the network, C2 authorizes it first (see below). It is the
first piece of the sync backbone; `pull` and `push` build on it.

## Options

| Flag | Effect |
|------|--------|
| `remote` | Remote to fetch (default: `DEFAULT_REMOTE`, usually `origin`) |
| `--all` | Fetch from every configured remote |
| `--prune` | Drop remote-tracking branches deleted on the remote (already on when `AUTO_PRUNE=true`, the default) |
| `--tags` | Also fetch all tags |
| `-h`, `--help` | Usage |

## Authorizing the network call

Global flags go **before** the command (`c2 --yes fetch`), like everywhere in C2.

- **With a terminal (auto/interactive mode):** C2 shows the remote and the exact
  `git fetch` command, then asks to continue (default yes). Declining exits 7
  and fetches nothing.
- **No terminal (CI, a pipe), or `--direct` mode:** C2 does not prompt. Pass
  `--yes` to allow the fetch; without it, C2 exits **2** and does **not** contact
  the remote.
- **`--dry-run`:** prints the `git fetch` command and fetches nothing (exit 0).
- Credentials never block it (`GIT_TERMINAL_PROMPT=0`), so automation cannot
  hang waiting for a password.

## Exit codes

| Code | When |
|------|------|
| 0 | Fetched (or dry-run preview) |
| 2 | Bad arguments; or no terminal and no `--yes` (nothing fetched) |
| 4 | Named remote does not exist |
| 5 | `git fetch` failed (network, URL, or credentials) |
| 7 | Declined at the prompt |
| 8 | Not a repository, or no remotes configured |

## Examples

```bash
c2 fetch                 # confirm, then fetch origin (+ --prune by default)
c2 fetch upstream
c2 fetch --all --prune
c2 --dry-run fetch       # show what would run, fetch nothing
c2 --yes fetch           # allow the network call without a prompt (CI)
```

## Tests

`tests/sync/test_fetch.sh` (local bare remote, no network): `--yes` advances the
remote-tracking ref; no terminal + no `--yes` → exit 2 and no fetch; `--dry-run`
fetches nothing; unknown remote → 4; no remotes → 8.
