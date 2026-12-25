# C2 remote

The `remote` group manages the remotes a repository talks to. Shipped: **list**,
**add**, **remove**, **update**, **health**. Alias: `c2 remote` ≡ `c2 remotes`;
bare `c2 remote` runs `list`. Credentials in URLs are hidden in all output.

## c2 remote list

```bash
c2 remote list
```

Read-only. Lists each remote with its fetch URL (and push URL when it differs),
credentials hidden. Exit: 0, 8 (not a repo).

## c2 remote add

```bash
c2 remote add <name> <url>
```

Adds a remote. The name is checked; the URL is stored as given (Git validates it
on the first fetch/pull/push, so SSH, HTTPS and local paths all work). Refuses a
duplicate name. Exit: 0, 2 (missing name/URL), 4 (invalid name or already
exists), 8 (not a repo).

> A URL containing a password is stored in plain text — prefer SSH URLs.

## c2 remote remove

```bash
c2 remote remove <name>
```

Removes a remote and its remote-tracking branches, after confirmation. No
commits are lost, and you can add it back. Exit: 0, 2 (missing name), 4 (no such
remote), 7 (declined), 8 (not a repo).

## c2 remote update

```bash
c2 remote update <name> <new-url>
```

Changes where a remote points, after confirmation. This only edits the URL — to
download updates use [`c2 fetch`](fetch.md). Exit: 0, 2 (missing name/URL), 4 (no
such remote), 7 (declined), 8 (not a repo).

## c2 remote health

```bash
c2 remote health [name]
```

Checks that remotes are reachable, read-only: contacts each with `git ls-remote`
(no refs change, no working-tree change) and never asks for a password
(`GIT_TERMINAL_PROMPT=0`). With no name it checks every remote; with a name it
checks that one. Also warns when a URL carries an embedded password — prefer SSH
or a credential helper. Exit: 0 (all reachable), 4 (no such remote), 5 (one or
more unreachable), 8 (not a repo). `--dry-run` reports what it would check
without contacting anything.

## Tests

`tests/remotes/test_remotes.sh` (32): empty list; add + duplicate→4 +
invalid-name + missing-URL→2; list + bare-group default; update + unknown→4 +
missing-URL→2 + dry-run-no-op; remove decline→7, with `--yes`, missing→4; health
none/reachable (local bare remote)/unknown→4/unreachable→5/embedded-password
warning (dry-run, password never printed).
