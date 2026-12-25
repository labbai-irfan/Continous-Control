# C2 submodule

The `submodule` group manages Git submodules (nested repositories checked out
inside this one). Shipped: **status**, **init**, **sync**, **update**. Alias:
`c2 submodules`; bare `c2 submodule` runs `status`.

> A plain `git clone` leaves submodule folders **empty**. `status` will show
> them as "not initialized" until you run `init` + `update` (or `update` alone
> — it implies `init`).

## c2 submodule status

```bash
c2 submodule status
```

Read-only. For each submodule: **not initialized**, **in sync**, **different
commit than expected**, or **merge conflict**. Says so if there is no
`.gitmodules` file. Exit: 0, 8 (not a repo).

## c2 submodule init

```bash
c2 submodule init [path]
```

Registers the submodule(s) listed in `.gitmodules` (writes to `.git/config`).
Purely local — downloads nothing. Exit: 0, 5 (unknown path — Git refuses), 8
(not a repo, or no `.gitmodules`).

## c2 submodule sync

```bash
c2 submodule sync
```

Updates recorded submodule URLs in `.git/config` after they changed in
`.gitmodules`. Purely local. Exit: 0, 8 (not a repo, or no `.gitmodules`).

## c2 submodule update

```bash
c2 submodule update [--remote] [--no-recursive]
```

Downloads submodules and checks out the commit this repository expects
(implies `init`, so a separate `c2 submodule init` is not required first).
`--remote` instead moves each submodule to the **latest** commit of its branch
— this changes what the repository records, so commit the result afterwards.
Contacts the network, so it authorizes first (confirm, or `--yes`; no terminal
and no `--yes` exits 2). Never changes Git config. Exit: 0, 2 (no terminal to
authorize), 5 (download failed), 7 (declined — `--remote` always asks), 8 (not
a repo, or no `.gitmodules`).

## Tests

`tests/submodules/test_submodules.sh`: a fresh clone shows "not initialized"
and an empty folder; init (plain / specific path / unknown path→5); update
no-`--yes`-no-TTY→2, dry-run downloads nothing, `--yes` checks out the content
and status then shows "in sync"; sync; `update --remote` decline→7, `--yes`
pulls the newer commit and mentions committing the pointer; a repo with no
`.gitmodules` — status says so (exit 0), init/sync/update all exit 8.
