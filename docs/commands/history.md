# C2 history

The `history` group answers "what happened in this repository":
**log**, **today**, **reflog**, **search** and **bisect**. Each has a top-level shortcut
(`c2 log`, `c2 today`, `c2 reflog`, `c2 search`, `c2 bisect`); bare `c2 history` runs `log`.
All except bisect are read-only, make no network call, and print straight to
stdout (no pager).

## c2 log

```bash
c2 log [-n N] [--graph] [--author A] [--since DATE] [-- path]
```

A readable history: short hash, date, author, subject. On a terminal the date is
"2 hours ago", and commits that are not sent yet have a mark (`↑`). Redirected output
has the date as `2026-01-31` and no marks. `-n` (or `--number`) limits the count
(default `HISTORY_LIMIT`, 20); `--graph` draws branch/merge lines; `--author`
and `--since` filter; paths go **after `--`** (`c2 log -- src/app.js`). A bare
positional is rejected with guidance (use `--` for paths). Exit: 0, 2 (bad `-n`
or a bare positional), 8 (not a repo). No commits yet → exit 0 with a note.

## c2 today

```bash
c2 today
```

Your day in this project: the commits you saved since midnight, on every local branch,
then what is not saved or sent yet and what to do next. A mark (`↑`) means "not sent
yet". Only commits with your own Git email are listed. Read-only, no network.

Exit: 0, 2 (bad usage), 8 (not a repo).

## c2 reflog

```bash
c2 reflog [-n N] [ref]
```

Every position `HEAD` (or a named branch) has been at — including commits that
look lost, which is how you undo mistakes (see [`c2 recover`](recovery.md)). `-n`
(or `--number`) limits the entries. Exit: 0, 2 (bad `-n`), 4 (no such ref), 8 (not a repo).

## c2 commits history

```bash
c2 commits history [-n N | --number N] [--graph] [REF]
```

A short, one-line history. Read-only; [`c2 log`](#c2-log) is the dated view.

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

## c2 bisect

```bash
c2 bisect start <bad> <good>          # c2 bisect start HEAD v1.0.0
c2 bisect good [rev] | bad [rev] | skip [rev]
c2 bisect run <command> [args...]     # let a test decide
c2 bisect log
c2 bisect reset                       # finish and go back
```

Finds the commit that brought a bug. After `start`, C2 checks out a commit halfway;
test it, mark it, and repeat until C2 names the commit. `c2 bisect` alone shows where
you are.

- **run** repeats the command in the project's top folder. Exit code 0 means good, 125
  skip, any other up to 127 bad.
- **start** refuses local changes. **reset** asks first; without a terminal, pass
  `--yes` before the command.

Exit: 0; 2 (usage); 4 (unknown commit, or good and bad the wrong way round); 5 (Git
failed); 7 (declined); 8 (no bisect running, one already running, local changes, or
only skipped commits left).

## Tests

`tests/history/test_bisect.sh` covers bisect.

`tests/history/test_history.sh` (32): log default / `-n` count / `--author`
filter / `-- path` / bad `-n`→2 / bare positional→2; reflog shows HEAD positions
/ `-n` / unknown ref→4; search each of the five modes finds its target, empty
message & content searches say "No matches" (exit 0), unknown mode→2, missing
text→2, missing mode→2.
