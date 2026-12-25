# C2 doctor

## Command

```bash
c2 doctor [--full] [--verbose] [--json]
c2 workflow doctor [--full] [--verbose] [--json]
```

**`c2 doctor`** answers one question: *is C2 and this project healthy, and if not, what needs attention?*
It runs a fixed set of checks, prints one report, and sets the exit status. It repairs nothing.

It is different from [`c2 status`](../commands.md): `status` shows where your work is (branch, changes). `doctor` checks that the tools, the configuration and the project are in good shape.

## Options

| Flag | Purpose |
|------|---------|
| `--full` | Also run the slow checks and contact the remotes: reachability, `git fsck`, large files in history |
| `-v`, `--verbose` | Explain every check and show every suggestion. `c2 -v doctor` does the same |
| `--json` | Print the report as JSON on stdout (see below) |
| `-h`, `--help` | Usage |

Anything else is rejected with exit status 2 and does not start the setup described below.

## What it checks

| Section | Check | Required? | Fails when |
|---------|-------|-----------|------------|
| Environment | Bash version | yes | older than 4.4 |
| | Git installed | yes | `git` is missing or cannot run |
| | Git version | yes | older than 2.23 (`c2 unstage` and `c2 restore` use `git restore`) |
| | Required utilities | yes | `awk`, `sed`, `grep`, `sort` or `mktemp` is missing |
| | GitHub CLI (`gh`) | only if `GITHUB_CLI_REQUIRED=true` | missing and required. Otherwise a **warning** |
| | Git identity | no | warns when `user.name` or `user.email` is not set. The values are never printed |
| Project configuration | Git repository | yes | not inside a Git work tree |
| | Configuration exists | yes | no `.c2/config` |
| | Configuration is valid | yes | cannot be parsed, unsupported version, `version` or `initialized` missing, unknown key, bad value |
| | Project profile | yes | the stored profile cannot be loaded |
| Project health | Runtime, package manager | no | never fails (skipped when not detected) |
| | Remote | no | warns when there is no `origin`. Credentials in the URL are hidden |
| | Branch | no | warns on a detached HEAD |
| | Dependencies | see note | warns when not installed. A failure only if C2 itself tried to install them and the install did not finish (never in `doctor`) |
| | Environment (`.env`) | no | warns when `.env` exists but is not ignored by Git, or only a template exists |
| | Project structure | no | warns when only a generic project was detected |

The project health checks are the ones `c2 init` and `c2 clone` already use (`lib/project/health.sh`). They read files and Git metadata. They never install, start or run project code.

### Repository

| Check | Fails or warns when |
|-------|---------------------|
| Upstream branch | warns when the branch has no upstream, or the upstream is gone. Shows ahead/behind as of the last fetch. Skipped on a detached HEAD, with no commits, or with no remote |
| Operation in progress | warns on an unfinished merge, rebase, `am`, cherry-pick, revert or bisect, and on conflicted files |
| Remote configured | warns when there is no remote (skipped when Project health already warned) |
| Git LFS | only when a `.gitattributes` uses `filter=lfs`. **Fails** when `git-lfs` is not installed; warns when it is not set up, or the `pre-push` hook is missing, does not upload LFS files or is not executable |
| Git hooks | warns when a hook is not executable. Lists installed, C2-managed and disabled hooks; having none is fine |
| Repository size | warns when the Git database is over 1 GB |
| Remote reachable (`--full`) | warns when a remote does not answer `git ls-remote`. No password prompt (terminal, askpass or SSH), and each remote is stopped after 15 seconds. Only remote names are shown |
| Repository integrity (`--full`) | **fails** when `git fsck --connectivity-only` reports problems |
| Large files (`--full`) | warns about files in history over `c2.maxFileSizeMB` (default 10, as in the `pre-commit` hook). Skipped in a partial clone |

Without `--full`, the last three are shown as `skip`. Outside a repository the whole section is one `skip`.

GitHub login is **not** checked. `doctor` only checks that `gh` is installed. Without `--full` it uses no network.

## Results

| Status | Meaning | Effect on exit status |
|--------|---------|-----------------------|
| `ok` | The requirement is met | none |
| `warn` | Something optional needs attention | none (exit 0) |
| `fail` | A required check failed | exit 1 |
| `skip` | The check could not or need not run; the reason is shown | none, and it never hides a failure |

A failing prerequisite is reported once. Checks that depend on it are skipped with the reason, not failed again. Example: if Git is missing, "Git installed" fails and the repository, configuration and health checks are skipped as "Git is not installed". Outside a Git repository, "Git repository" fails and the configuration and health checks are skipped.

If the stored configuration is not usable, the project health checks are skipped, because they are read from the saved profile.

Overall result:

| Result | When |
|--------|------|
| `HEALTHY` | nothing failed and nothing warned |
| `HEALTHY WITH WARNINGS` | nothing failed, at least one warning |
| `UNHEALTHY` | at least one check failed |

## Example

```text
C2 DOCTOR
------------------------------------

ENVIRONMENT
  OK Bash version             5.2.21
  OK Git installed
  OK Git version              2.43.0
  OK Required utilities       awk sed grep sort mktemp
  !  GitHub CLI               not installed (optional)
    > Install it from https://cli.github.com if you want the GitHub commands.

PROJECT CONFIGURATION
  ...

SUMMARY
  Passed               11
  Warnings             2
  Failed               0
  Skipped              1

Result: HEALTHY WITH WARNINGS

Run c2 doctor --verbose for details.
```

The counts come from the checks that actually ran. Symbols fall back to `OK`, `!`, `X` and `o` when the terminal has no Unicode. Color is off in pipes, with `NO_COLOR`, or with `--no-color`.

## Configuration bootstrap

`c2 doctor` needs project metadata, so the CLI runs the same setup as `c2 init` first when `.c2/config` is missing, then continues. This happens once, before `doctor` starts, in the same place as for `c2 save`.

| Situation | What happens |
|-----------|--------------|
| `.c2/config` exists and is valid | No setup, no questions |
| `.c2/config` is missing | The init workflow runs in-process (a menu in a terminal; the detected configuration is saved without questions when there is no terminal or with `--yes`), then `doctor` continues |
| Setup is cancelled | Exit 7, nothing written, no report |
| Setup cannot write (for example `.c2` is a file, or not writable) | Exit 4 with the reason, no report |
| `.c2/config` exists but is invalid, unsupported or unreadable | **Not** replaced. `doctor` runs and reports the problem with a recovery suggestion |
| Not a Git repository, or Git or a required tool is missing | No setup attempted. `doctor` reports it |
| `--help`, or an unknown option | No setup attempted |

`C2_SKIP_INIT_BOOTSTRAP=true` skips the setup entirely; a missing configuration is then reported as a failure.

After the setup, `doctor` validates the file that is on disk, so the report always shows its real state.

## Invalid configuration

`doctor` never edits, replaces, or backs up `.c2/config`. For an invalid file it shows the reason from the validator (for example `Missing configuration version`, `Unsupported configuration version: 99`, `Invalid .c2/config line (expected KEY=VALUE)`) and suggests, without doing it:

```bash
mv .c2/config .c2/config.bak    # keep a copy
c2 init                         # write a new one
```

The file is read as plain text. It is never run as shell code.

## Exit codes

| Code | When |
|------|------|
| 0 | No check failed (warnings and skips are fine) |
| 1 | At least one check failed |
| 2 | Unknown option or argument |
| 4 | Setup of a missing configuration failed |
| 7 | Setup of a missing configuration was cancelled |

## Non-interactive use

`doctor` never asks questions itself. In CI, with no terminal and closed stdin, it does not wait for input:

```bash
c2 doctor --json > doctor.json || echo "doctor reported failures"
```

A missing `.c2/config` is created from the detected values, as `c2 save` does. To forbid that in a pipeline, run `C2_SKIP_INIT_BOOTSTRAP=true c2 doctor`. `--yes` only answers confirmations; it does not authorize installing anything.

## JSON output

`--json` prints one JSON object and nothing else on stdout. Any setup messages go to stderr.

```json
{
  "tool": "c2",
  "c2_version": "0.1.0",
  "result": "healthy_with_warnings",
  "exit_code": 0,
  "summary": {"passed": 11, "warnings": 2, "failed": 0, "skipped": 1},
  "checks": [
    {"id": "git_version", "section": "ENVIRONMENT", "name": "Git version", "status": "ok", "detail": "2.43.0", "remedy": ""}
  ]
}
```

`result` is `healthy`, `healthy_with_warnings` or `unhealthy`. `status` is `ok`, `warn`, `fail` or `skip`. The process exit status equals `exit_code`.

## Read-only guarantee

`c2 doctor` does not install anything, edit `.c2/config`, `.env` or `.gitignore`, change Git settings, stage, commit, switch branches, fetch, pull, start containers, run migrations, or run scripts from the project. The only thing that can be written is the first-time `.c2/config` created by the bootstrap above, and only when the file does not exist.

There is no automatic repair. Every problem comes with a suggestion you run yourself.

## Limits of this version

- Upstream ahead/behind is not refreshed; `doctor` never fetches.
- `--full` does not check every object's content (`c2 maintenance fsck --full` does).
- "Project profile" means the saved profile loads from `.c2/config`. It is not compared with a fresh detection; use `c2 init` to see changes.
- Authentication with GitHub is not checked.

## Manual fixes

| Report says | Do this |
|-------------|---------|
| Bash version too old | macOS: `brew install bash`, then put it first in `PATH` |
| Git missing or too old | macOS `brew install git`; Debian/Ubuntu/WSL `sudo apt install git`; Windows `winget install --id Git.Git` |
| Required utilities missing | Install them with your package manager |
| GitHub CLI missing | https://cli.github.com, or set `GITHUB_CLI_REQUIRED=false` |
| Not inside a Git repository | `cd` into the project, or `c2 git-init`, or `c2 clone` |
| No `.c2/config` | `c2 init` |
| Configuration invalid | Fix the line the report names, or move the file aside and run `c2 init` |
| Remote missing | `c2 remote add origin <url>` |
| Git identity not set | `c2 git-config set --global user.name "..."`, and the same for `user.email` |
| No upstream | `c2 push -u <remote> <branch>` |
| Operation in progress | `c2 merge continue` or `c2 merge abort` (likewise `rebase`), `c2 cherry-pick --abort`, `c2 bisect reset` |
| Git LFS | `c2 lfs install`, `c2 hooks install pre-push` |
| Dependencies not installed | `npm install`, or `pip install -r requirements.txt` |
| `.env` not ignored | Add `.env` to `.gitignore` |
