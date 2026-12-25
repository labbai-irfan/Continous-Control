# C2 git-init

## Command

```bash
c2 git-init [dir] [--branch NAME] [--gitignore TEMPLATE]
```

`c2 git-init` is an alias of `c2 repository init`.

**`c2 git-init`** creates a new Git repository, optionally with a `.gitignore`
template. It only creates the repository — it does **not** detect the stack or
write `.c2/config`. To adopt an existing repo into C2 (detect + `.c2/config`),
use [`c2 init`](init.md).

## Options

| Flag | Effect |
|------|--------|
| `dir` | Directory to initialize (default: current folder) |
| `--branch NAME` | Name of the first branch (default: `DEFAULT_BASE_BRANCH`, usually `main`) |
| `--gitignore TEMPLATE` | Add a `.gitignore`: `nodejs`, `python`, `react`, `flutter`, `java`, `generic` |
| `-h`, `--help` | Usage |

The initial branch is set with `git init -b` on Git 2.28+; on older Git the repo
is created and the unborn branch renamed. All Git mutations go through C2's Git
wrapper, so `--dry-run` prints the commands and creates nothing.

## Behavior

- Refuses if the folder is already a Git repository (exit 4).
- Asks before overwriting an existing `.gitignore` (declining keeps it, exit 0).
- An unknown template name exits 2; an invalid branch name exits 4.

## Exit codes

| Code | When |
|------|------|
| 0 | Repository created (or dry-run preview) |
| 2 | Bad arguments / unknown `.gitignore` template |
| 4 | Already a repository, or an invalid branch name |
| 5 | `git init` failed |

## Related

[`c2 init`](init.md) (adopt an existing repo), [`c2 clone`](../../lib/clone/README.md),
[`c2 status`](status.md).

## Tests

`tests/repository/test_repository.sh` (creation, refuses existing, non-directory
destination, `--dry-run` creates nothing).
