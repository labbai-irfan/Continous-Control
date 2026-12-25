# `c2 clone` reference

This page describes how `c2 clone` works. The code under `lib/` is the source of truth; this page no longer carries a copy of it (an earlier version did, and it drifted).

Module map and naming rules: [`lib/clone/README.md`](../lib/clone/README.md).

## Usage

```bash
c2 clone                                   # interactive
c2 clone https://github.com/owner/repo.git
c2 clone git@github.com:owner/repo.git my-app --branch develop --setup
```

| Option | Meaning |
|--------|---------|
| `--branch NAME` | Branch to check out (default: the remote's HEAD) |
| `--path DIR` | Destination (same as the positional directory) |
| `--type ID` | Project type slug, skips auto-detection |
| `--setup` / `--no-setup` | Run setup after cloning, or skip it (default for the CLI with a URL) |
| `--depth N` | Shallow clone (not prompted interactively) |

`CLONE_PROJECTS_DIR` sets the default parent folder (default `~/Projects`); missing parent folders are created. Options may stand before or after the URL. With `--yes`, confirmations are accepted and nothing is prompted.

## Where the code is

| Step | File |
|------|------|
| Router entry `c2_repository_clone` | `lib/repository/clone.sh` |
| Orchestration (`c2_clone_execute_plan`, interactive and CLI front ends) | `lib/clone/workflow.sh` |
| Remote URL parsing and `git ls-remote` probe (no prompts) | `lib/clone/remote.sh` |
| `git clone` itself (`c2_clone_git`) | `lib/clone/git.sh` |
| Errors, clone summary, `C2 READY` panel | `lib/clone/ui.sh` |
| Detect, choose type, setup, health (shared with `c2 init`) | `lib/project/*.sh` |
| Stack detectors | `lib/detectors/*.sh` |
| Write `.c2/config` | `lib/config/store.sh` |

## Flow (`c2_clone_execute_plan`)

1. **Check the remote.** `c2_clone_remote_probe` runs `git ls-remote --symref URL HEAD` (cached per URL). Without `--branch`, Git itself follows the remote's HEAD, so a detached or missing HEAD works as in `git clone`. The probe records the default branch and classifies failures: `auth_failed`, `not_found`, `network`, `remote_unreachable`.
2. **Resolve the destination.** `c2_clone_validate_directory` returns one of `ok_new`, `ok_empty`, `is_git`, `not_empty`, `not_dir`, `missing_parent`, `not_writable`. Interactively you can pick another location, or reuse an existing repository (skip the clone). Without a terminal, anything but `ok_new` / `ok_empty` is an error.
3. **Validate the branch** against `git ls-remote --heads`.
4. **Confirm** the summary (skipped with `--yes`).
5. **Clone** (`c2_clone_git`), with a spinner or progress bar when enabled.
6. **Detect** the stack and show the profile panel. In interactive mode you may change the project type.
7. **Setup** (`interactive`, `auto` or `skip`): `.env` from a template, `.gitignore` audit, dependency install.
8. **Write `.c2/config`.** There is no second configuration wizard.
9. **Health check.** Then either the `C2 READY` panel, or a failure.

## Exit behaviour

`C2 READY` is printed only when the clone, the config write and the health check all succeeded.

| Situation | Result |
|-----------|--------|
| Remote unreachable | `E_GIT`, before anything is confirmed; Git's message is shown |
| Missing option value, or a third argument | `E_USAGE` |
| `--branch` starting with `-` or `+` | `E_VALIDATION` |
| The remote has no commit on its default branch | Success, with the warning "Nothing was checked out" |
| Destination unusable, or you cancel the destination menu | `E_CANCELLED` (after the `dest_not_empty` message when there is no terminal) |
| Branch missing on the remote | `E_VALIDATION` |
| Declined at the confirmation | `E_CANCELLED` |
| Config write failed, or a blocking health failure | `E_GENERAL`, no `C2 READY` |
| Setup failed in `--setup` mode | `E_GENERAL` |

With `--no-setup`, missing dependencies are a warning, not a failure. They become a failure only when an install was attempted (`C2_SETUP_DEPS_ATTEMPTED`).

## Detectors

All detectors run; there is no winner-takes-all. Order: `node`, `python`, `java`, `flutter`, `dotnet`, `php`, `ruby`, `go`, `rust`, `cpp`, `swift`, `android`, `docker`, `kubernetes`, `terraform`, `ansible`, `helm`, `database`, `cloud`, `cicd`. Each is a read-only `_c2_detector_<name>_run` in `lib/detectors/<name>.sh`, registered by `lib/detectors/common.sh`.

## Tests

| File | Covers |
|------|--------|
| `tests/clone/test_clone.sh` | Module loading, URL validation, `c2_clone_git` against a local bare repo, `.gitignore` audit, clone writes `.c2/config`, a failed clone does not print `C2 READY` |
| `tests/detectors/test_detectors.sh` | Detectors against the fixtures in `tests/detectors/fixtures` |
| `tests/project/test_project.sh` | Health (warning versus blocking), profile helpers, detect checklist |
