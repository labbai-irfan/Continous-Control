# C2: Roadmap

## Implementation status (2026-12-25)

**Built:** 83 of 96 routed actions, listed in [`docs/commands.md`](docs/commands.md). `C2_IMPLEMENTED_ACTIONS` in [`lib/core/router.sh`](lib/core/router.sh) is the authority.

**Not built (help text only):**

- `c2 commits amend`
- `c2 history bisect`, `c2 rebase interactive`
- the `github` group: auth, repository, pull-request, issues, actions, releases (and so `c2 release --draft`)
- the `lfs` group: install, track, status, sync
- `c2 doctor` checks: Git identity, upstream, operation in progress, remote, LFS, hooks, fsck, size

**Other open work:**

- CI on macOS and Windows has never run yet; once a system passes, make it required in [`tests.yml`](.github/workflows/tests.yml)
- `LICENSE` still has its `<year> <copyright holders>` placeholder; there is no `CHANGELOG.md`

**Design reference, not synced to code:** [`BLUEPRINT.md`](BLUEPRINT.md), [`docs/clone-full-reference.md`](docs/clone-full-reference.md). Check `lib/` before copying from them.

The phases below are the original build guide. A ticked box is built, or covered by the test suite; an unticked one is not built or has not been checked.

---

Where to start, what to build in which order, and how to know each phase is done.

- **What** each file should do is in the comments inside that file.
- **How** (exact commands, patterns, constants) is in `BLUEPRINT.md`. Section numbers below refer to it.

---

## The best path, in one line

**Core → Entry point → one working command → one module group at a time → workflows → hooks/security → GitHub → docs → final validation.**

Why this order:
- Every module depends on `lib/core`, so build that first.
- Get one command working all the way through (`status`) before writing 69 modules. That proves the router, core and error handling work together.
- Build the simplest, read-only modules first. Leave the risky ones (reset, force push, cleanup) until confirmations and dry-run are proven.
- Workflows come late because they reuse other modules.
- Write each test as you finish each phase, not at the end.

---

## Phase 0: Setup (30 min)

**Goal:** a safe place to work and test.

- [x] `cd c2 && git init`. Commit the skeleton so you can always diff and roll back.
- [x] Fill in `.gitattributes` first. The patterns are listed in its comments. It keeps scripts on LF line endings, and Windows CRLF endings break Bash scripts.
- [ ] Create a **throwaway playground repo** outside the project (for example `~/c2-playground`) for manual testing. Never test on real repos.
- [ ] Optional: install ShellCheck (`scoop install shellcheck`, `brew install shellcheck` or `apt install shellcheck`).
- [ ] Read `BLUEPRINT.md` sections 1, 3 and 11 once, start to finish.

**Done when:** the project is a git repo with a first commit, and the playground repo exists.

---

## Phase 1: Core layer (`lib/core/`)

**Goal:** the shared foundation every module uses. Build it in this order, because each file uses the ones before it.

| # | File | Status | Key functions |
|---|------|--------|---------------|
| 1 | `colors.sh` | done | `c2_colors_init`, `C_*`, `C2_SYM_*` |
| 2 | `logger.sh` | done | `c2_info`, `c2_warn`, `c2_redact`, `c2_format_cmd` |
| 3 | `errors.sh` | done | exit codes, `c2_die`, traps, `c2_mktemp` |
| 4 | `common.sh` | done | version, paths, `c2_load_settings`, Git state helpers |
| 5 | `ui.sh` | done | `c2_section`, `c2_kv`, `c2_status`, `c2_menu`, `c2_prompt_required` |
| 6 | `validation.sh` | done | `c2_is_valid_branch_name`, `c2_require_repo`, ... |
| 7 | `confirmation.sh` | done | `c2_confirm`, `c2_confirm_destructive`, `c2_confirm_force` |
| 8 | `command.sh`, `git.sh`, `github.sh` | done | `c2_run`, `c2_capture` (command); `c2_git`, `c2_git_read` (git); `c2_gh_require` (github) |

Reference: BLUEPRINT sections 2 (constants and config) and 3 (API).

Tips:
- The finished files show the comment style and the patterns to copy.
- In `common.sh`, begin with version and paths, then the sourcing order, then config, then the Git helpers.
- Test each function by hand as you write it:
  `bash -c 'source lib/core/common.sh; c2_bootstrap; c2_is_valid_branch_name "a b" && echo ok || echo bad'`

**Done when:**
- [x] `source lib/core/common.sh` works from any directory with no output.
- [x] Inside the playground, `c2_current_branch`, `c2_ahead_behind` and `c2_operation_in_progress` return correct values.
- [x] `DRY_RUN=true`: `c2_run touch x` prints `[dry-run] ...` and creates nothing.
- [x] `echo n | c2_confirm "ok?"` returns 1.
- [x] Outside a repo, `c2_require_repo` prints the full "requires a Git repository" message and exits 8.

---

## Phase 2: Entry point, router and launcher

**Goal:** `./c2.sh <anything>` reaches the right module function.

- [x] `c2.sh`, in order:
  1. Bash 4 check.
  2. `set -Eeuo pipefail`.
  3. Resolve the root directory, following symlinks.
  4. Source core and run `c2_bootstrap`.
  5. Parse the global flags.
  6. Routing tables (BLUEPRINT section 4).
  7. `c2_dispatch`.
  8. `c2_help`, then `c2_group_help`.
  9. Interactive menu. Build this last, since it depends on everything above.
- [x] `bin/c2`: a small launcher.
- [ ] `config/defaults.conf`: uncomment the settings once the config loader works.

**Done when:**
- [x] `./c2.sh --version` prints `0.1.0`, and `--help` prints usage.
- [x] `./c2.sh nonsense` exits with code 2 and a clear message.
- [x] `bin/c2 --version` works from **another directory**.
- [x] `./c2.sh branch --help` lists the branch actions, even though the modules are still empty.
- [ ] `./c2.sh` with no arguments shows the numbered 20-group menu, and `0` exits.

---

## Phase 3: First vertical slice (read-only commands)

**Goal:** prove the whole chain on commands that can't damage anything.

- [x] `repository/status.sh` + the shared parser `lib/changes/files.sh`: `c2 status [--long|-s|--json]`, read-only, no network, see [`docs/commands/status.md`](docs/commands/status.md) (shipped; `tests/repository/test_status.sh`)
- [x] `repository/info.sh` + `lib/info/` (`collect.sh`, `render.sh`): `c2 info [--verbose] [--json]`, read-only, no network (shipped; `tests/info/test_info.sh`)
- [x] `lib/git-config/` (`show`, `get`, `set`, `unset`, `list`, `common`): `c2 git-config`, Git settings through `git config`, local write scope by default, global/system writes confirmed, secrets never printed (shipped; `tests/git-config/`). `c2 repository config` was removed; `c2 config` stays the `.c2/config` command
- [x] `lib/doctor/` (`results.sh`, `checks.sh`): the check functions and result store, used by `c2 doctor` (shipped; the Git-identity, upstream, operation-state, remote, LFS, hooks, fsck and size checks from `BLUEPRINT.md` are not built yet)
- [x] `commits/history.sh`, `commits/show.sh`
- [x] `staging/diff.sh`
- [x] `branches/list.sh`, `branches/compare.sh`
- [x] `remotes/list.sh`
- [x] `stash/list.sh`, `tags/list.sh`, `worktree/list.sh`
- [x] `history/log.sh`, `history/reflog.sh`, `history/search.sh`

Pattern for every module:
1. Library guard.
2. Help function.
3. Argument parsing loop.
4. `c2_require_*` checks.
5. The work itself.
6. A final message.

Once `status.sh` works, copy its structure into the others.

**Done when:** every command above runs in the playground, and each one's `--help` works.
Start `tests/helpers.sh` and `tests/core/test_core.sh` now.

---

## Phase 4: Everyday changes (low-risk mutating commands)

**Goal:** the commands people use daily.

- [x] Staging: `stage.sh`, `unstage.sh`
- [x] Commits: `commit.sh`
- [ ] Commits: `amend.sh`
- [x] Branches: `create.sh`, `switch.sh`, `rename.sh`
- [x] Remotes: `add.sh`, `update.sh`, `health.sh`
- [x] Sync: `fetch.sh`, `pull.sh`, `push.sh` (the no-force path first)
- [x] Repository: `init.sh`, `clone.sh` (`config.sh` became `c2 config` and `c2 git-config`)
- [x] Stash: `create.sh`, `apply.sh`, `pop.sh`

Tip: for sync testing, create a **local bare repo** as a fake origin:
`git init --bare /tmp/origin.git && git remote add origin /tmp/origin.git`

**Done when:**
- [ ] In the playground you can go through this loop using only this tool: create branch → stage → commit → push → pull.
- [ ] Every command also works with `--dry-run`, and nothing changes.
- [x] Tests written: `tests/repository`, `tests/commits`, `tests/branches`, `tests/remotes`.

---

## Phase 5: Destructive and history-changing commands

**Goal:** the dangerous commands, each protected by the right confirmation level.

- [x] Branches: `delete.sh`, `cleanup.sh`
- [x] Remotes: `remove.sh`
- [x] Staging: `restore.sh`
- [x] Stash: `cleanup.sh`
- [x] Sync: `push.sh --force` (force-with-lease plus `c2_confirm_force`), then the sync workflow (`workflows/sync.sh`, see Phase on workflows)
- [x] Merge: `merge.sh`, `conflicts.sh`, `continue.sh`, `abort.sh`
- [ ] Rebase: `interactive.sh`
- [x] Rebase: `rebase.sh`, `continue.sh`, `skip.sh`, `abort.sh`
- [x] Recovery: `recover.sh`, `reset.sh`, `revert.sh`, `cherry-pick.sh`
- [x] Tags: `create.sh`, `delete.sh`, `push.sh`
- [ ] History: `bisect.sh`

For every command, test all three answers to the confirmation:
- `n`: exits 7 and nothing changes.
- `--yes`: runs.
- `--dry-run`: prints the commands and changes nothing.

To make a conflict on purpose: edit the same line on two branches, then merge them.

**Done when:**
- [ ] No destructive command can run without a confirmation (or `--yes`).
- [x] `reset --hard` prints a recovery command before running.
- [x] A merge conflict shows the conflicted files and the next steps.
- [x] Tests written: `tests/sync`, `tests/merge`, `tests/rebase`, `tests/recovery`.

---

## Phase 6: Advanced Git features

**Goal:** the less common groups. They're independent, so build them in any order.

- [x] Worktree: `create.sh`, `remove.sh`, `prune.sh`
- [x] Submodules: `init.sh`, `update.sh`, `sync.sh`, `status.sh`
- [ ] LFS: `install.sh`, `track.sh`, `status.sh`, `sync.sh` (check that `git-lfs` exists first)
- [x] Maintenance: `fsck.sh`, `repository-size.sh`, `gc.sh`, `prune.sh`

**Done when:** each command runs in the playground and fails politely when its dependency is missing.

---

## Phase 7: Hooks, security and templates

**Goal:** the protective features.

- [x] Fill in the `templates/gitignore/*.gitignore` files (BLUEPRINT section 9), then connect `init --gitignore`.
- [x] Write the hook templates `pre-commit`, `commit-msg` and `pre-push` (BLUEPRINT section 8). Use POSIX `sh` only.
- [x] `hooks/install.sh`, `status.sh`, `manage.sh`
- [x] `security/sensitive-files.sh`, then `secrets.sh`, then `security-check.sh` (BLUEPRINT section 7)

Test by committing a fake `.env` and a fake `AKIA...` key in the playground and checking they get caught.

**Done when:**
- [x] Hooks block a fake secret, and `--no-verify` bypasses them.
- [x] `security security-check` exits 4 when it finds something, 0 when clean, and never prints the secret text.

---

## Phase 8: GitHub integration

**Goal:** `gh`-based features. They must degrade gracefully when `gh` is missing.

- [x] `c2_gh_require` in `lib/core/github.sh`. Make sure it's finished and tested first.
- [ ] `github/auth.sh` → `repository.sh` → `pull-request.sh` → `issues.sh` → `actions.sh` → `releases.sh`

Use a **throwaway private GitHub repo** for manual testing.

**Done when:**
- [ ] With `gh` removed from PATH, every github command exits 3 with install hints.
- [ ] `github pr create` offers to push the branch first.
- [ ] Nothing is published without a confirmation.
- [ ] `tests/github` covers routing and the missing-`gh` case, with no network access.

---

## Phase 9: Workflows

**Goal:** the high-level commands. They should mostly **call existing modules**, not repeat their logic.

Build them in this order:
1. [x] `doctor.sh`: reuses the `lib/doctor/` checks and `lib/project/health.sh`. Read-only; automatic repair is deliberately not included and would be a separate, explicit command.
2. [x] `feature.sh`: branch-name normalizing plus create.
3. [x] `save.sh`: stage → commit (pushing is `c2 sync` or `c2 push`).
4. [x] `sync.sh`: the sync workflow, built on `c2_sync_fetch`, `c2_sync_pull` and `c2_sync_push` (there is no `sync/sync.sh`; `c2 sync` is routed here).
5. [x] `cleanup.sh`: branch cleanup, worktree prune and gc.
6. [x] `release.sh`: the most steps, so do it last.

**Done when:**
- [x] Each workflow runs start to finish in the playground.
- [x] `--dry-run workflow cleanup` changes nothing. To confirm, compare `git for-each-ref` output before and after.
- [x] `workflow release` never pushes or publishes without asking.

---

## Phase 10: Documentation

**Goal:** docs that match the real commands. Write them **from the finished code**, not from memory.

- [x] `docs/commands.md` (the largest). For each command: Purpose, Syntax, Arguments, Examples, Danger level, Dependencies.
- [x] `docs/workflows.md`, `docs/configuration.md`, `docs/installation.md`, `docs/troubleshooting.md`
- [x] `docs/README.md` (the index)
- [x] Root `README.md`. The outline and the example list are in its comments.
- [ ] `LICENSE`: fill in the year and copyright holder.

**Done when:** you have run every example in the README and docs, and each one works.

---

## Phase 11: Final validation

Run this checklist at the end:

- [x] `for f in $(find . -name '*.sh') bin/c2; do bash -n "$f"; done` shows no errors.
- [x] `shellcheck --severity=warning` is clean on all scripts (CI enforces it).
- [x] `bash tests/run-tests.sh` passes every test.
- [ ] `--help`, `--version` and the interactive menu (enter a group, run an action, go back, exit) all work.
- [x] It works when called from another directory, through `bin/`, and through a symlink.
- [ ] The dry-run and confirmation behaviour is correct.
- [ ] No secrets or machine-specific paths: `grep -rnE "ghp_|AKIA|/Users/|C:\\\\" .` finds only the documented patterns.
- [ ] It works on Git Bash (your machine) and, if possible, on Linux or WSL.
- [ ] `CHANGELOG.md` matches what you shipped.

---

## Habits for every phase

1. **Commit after every working module:** small commits, easy rollback.
2. **Always test in the playground repo, never on real work.**
3. **Run `bash -n` on every file you touch.**
4. **Check `--dry-run` on every mutating command** as you write it, not later.
5. **Check BLUEPRINT section 11 (pitfalls) when something exits for no clear reason.** It's usually `&&` on the last line, `local x=$(...)`, or a pipe into `head`.
6. **Copy structure, not logic:** if you're about to copy code between modules, it belongs in `lib/core`.

---

## Progress at a glance

| Phase | Area | Status |
|------:|------|--------|
| 0 | Setup | Done |
| 1 | Core | Done |
| 2 | Entry, router, launcher | Done |
| 3 | Read-only slice | Done |
| 4 | Everyday changes | Done except `commits amend` |
| 5 | Destructive and history | Done except `rebase interactive` and `history bisect` |
| 6 | Advanced Git | Done except LFS |
| 7 | Hooks, security, templates | Done |
| 8 | GitHub | Not started (only the `gh` wrapper in `lib/core/github.sh`) |
| 9 | Workflows | Done except GitHub releases |
| 10 | Documentation | Done except `LICENSE` and a changelog |
| 11 | Final validation | Open: macOS, Windows, interactive menus |
