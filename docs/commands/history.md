# C2 history

The `history` group answers "what happened in this repository". Shipped:
**log**, **reflog**, **search** (interactive **bisect** is planned). Each has a
top-level shortcut (`c2 log`, `c2 reflog`, `c2 search`); bare `c2 history` runs
`log`. All three are read-only, make no network call, and print straight to
stdout (no pager).

## c2 log

```bash
c2 log [-n N] [--graph] [--author A] [--since DATE] [-- path]
```

A readable history: short hash, date, author, subject. `-n` limits the count
(default `HISTORY_LIMIT`, 20); `--graph` draws branch/merge lines; `--author`
and `--since` filter; paths go **after `--`** (`c2 log -- src/app.js`). A bare
positional is rejected with guidance (use `--` for paths). Exit: 0, 2 (bad `-n`
or a bare positional), 8 (not a repo). No commits yet → exit 0 with a note.

## c2 reflog

```bash
c2 reflog [-n N] [ref]
```

Every position `HEAD` (or a named branch) has been at — including commits that
look lost, which is how you undo mistakes (see [`c2 recover`](recovery.md)). `-n`
limits the entries. Exit: 0, 2 (bad `-n`), 4 (no such ref), 8 (not a repo).

## c2 search

```bash
c2 search message|code|content|file|author <text>
```

Five searches:

| Mode | Finds |
|------|-------|
| `message` | commits whose message matches |
| `code` | commits that added or removed the text (pickaxe `-S`) |
| `content` | matching lines in the current tracked files (`git grep`) |
| `file` | the history of a path (follows renames) |
| `author` | commits by an author |

An empty result prints `No matches` and exits 0 (not an error). Exit: 0, 2
(missing/unknown mode or missing text), 5 (search failed), 8 (not a repo).

## Tests

`tests/history/test_history.sh` (32): log default / `-n` count / `--author`
filter / `-- path` / bad `-n`→2 / bare positional→2; reflog shows HEAD positions
/ `-n` / unknown ref→4; search each of the five modes finds its target, empty
message & content searches say "No matches" (exit 0), unknown mode→2, missing
text→2, missing mode→2.
