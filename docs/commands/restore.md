# C2 restore

## Command

```bash
c2 restore [paths...] [-a|--all] [-s|--source REF] [--include-staged]
           [-u|--untracked] [-p|--patch]
```

**`c2 restore`** discards uncommitted changes. It is the destructive command in
the staging group: every path it will touch is previewed and you must confirm
before anything is lost. Try any invocation safely with `c2 --dry-run restore …`.

By default it removes only **unstaged** edits; prepared (staged) changes are
kept unless you pass `--include-staged`. New (untracked) files are deleted only
with `--untracked`.

## Options

| Flag | Effect |
|------|--------|
| *(none)*, with a terminal | Interactive guide: lists changed files, then offers discard-all / pick / everything / patch |
| `paths...` | Discard changes in those paths only |
| `-a`, `--all` | Apply to the whole repository (`:/`) |
| `-s`, `--source REF` | Replace the files with their version from `REF` (a branch, tag or commit) |
| `--include-staged` | Also discard prepared changes — back to the last commit (needs at least one commit) |
| `-u`, `--untracked` | Also delete new, untracked files and folders (`git clean -fd`), with its own preview and confirmation |
| `-p`, `--patch` | Advanced: choose which pieces to discard (`git restore -p`), needs a terminal |
| `-h`, `--help` | Usage |

With no paths, no `--all` and no `--patch`, and **no terminal**, the command
exits 2 and tells you to pass paths or `--all` rather than prompting.

All informational output goes to stdout; prompts and warnings go to stderr.

## Safety contract

- Before discarding, the affected files are shown (`git diff --stat`, or the
  `git clean -nd` list for `--untracked`), then `c2_confirm_destructive` asks to
  continue.
- **Declining, or no input (EOF / non-interactive)**, exits **7** and changes
  nothing.
- **`--dry-run`** shows what *would* be discarded and changes nothing (exit 0).
- **`--yes`** (or `CONFIRM_DESTRUCTIVE=false`) skips the prompt and performs the
  discard — use it only when you are sure.
- A plain restore keeps staged changes; the command then tells you how to drop
  them too (`c2 restore --all --include-staged`).
- Underlying work uses `git restore` / `git clean` through C2's Git wrapper, so
  `--dry-run` prints the commands instead of running them.

## Exit codes

| Code | When |
|------|------|
| 0 | Discarded as requested, or nothing to discard |
| 2 | Bad arguments; or no paths/`--all` without a terminal |
| 4 | `--source` names an unknown branch, tag or commit |
| 5 | A Git command failed |
| 7 | Declined, cancelled, or no input on a confirmation — nothing changed |
| 8 | Not a repository / bare repository; or `--include-staged` with no commit to return to |

## Related

[`c2 stage`](../commands.md), [`c2 unstage`](../commands.md),
[`c2 diff`](../commands.md), and `c2 stash create` (save work instead of
discarding it). Shared changed-file parser: see [status.md](status.md).

## Tests

`tests/staging/test_restore.sh` pins the safety contract: decline/EOF → exit 7
with nothing discarded, `--dry-run` changes nothing, `--yes` discards only the
requested paths (untracked and sibling files untouched), and the `2` / `4` / `8`
error codes above. Filenames with spaces are handled exactly.
