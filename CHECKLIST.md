# C2 — delivery checklist (what is done so far)

Legend: `[x]` done & tested · `[~]` done with a known limitation · `[ ]` not built (future / opt-in)

## 0. Verification status

Last **completed** full-suite run (through the recovery slice): **33 suites pass,
3 skip, 1 fail** — the 1 fail is the Windows/NTFS limitation in §7 (green on Linux CI).

**Not yet re-verified by a full run** (implemented; suites written but not run here —
manual testing by the maintainer):
- `rebase` group (`tests/rebase/test_rebase.sh` passed 29/29 standalone; full-suite
  confirmation was interrupted).
- Mutating ops in `c2 run` (`tests/workflows/test_run.sh` updated; not run).
- `commits show` / `commits history` (`tests/commits/test_commits_readonly.sh`
  written + direct smoke passed; suite not run).
- `worktree` group (`tests/worktree/test_worktree.sh` written + direct smoke of
  list/create/remove passed; suite not run).
- `maintenance` group (`tests/maintenance/test_maintenance.sh` written + direct
  smoke of fsck/size/gc passed; suite not run).
- `hooks` group (`tests/hooks/test_hooks.sh` written + direct smoke of
  status/install/disable/remove/HOOKS_ENABLED passed; suite not run).
- `security` group (`tests/security/test_security.sh` written + direct smoke of
  all 3 commands, exclusions, no-secret-leaked, and the large-file check
  passed; suite not run).
- `submodules` group (`tests/submodules/test_submodules.sh` written + direct
  smoke of status/init/update/sync/update-remote against a fresh clone of a
  real local-bare-remote submodule passed; suite not run).

Run `bash tests/run-tests.sh` (Git Bash) to refresh this.

---

## 1. Core infrastructure

- [x] Entry point `c2.sh` — global-flag parsing, root resolution (symlink-safe), dispatch
- [x] Launcher `bin/c2`
- [x] Router `lib/core/router.sh` — groups, actions, aliases, shortcuts, defaults, `C2_IMPLEMENTED_ACTIONS` allow-list
- [x] Lazy module loading (`c2_load_module`, hyphen→underscore mapping)
- [x] Core libraries: `colors`, `logger`, `errors` (exit codes, `c2_die`, `c2_mktemp`, EXIT trap), `common`, `ui`, `validation`, `confirmation`, `command` (`c2_run*`), `git` (`c2_git*`), `github` (`c2_gh*`), `picker`, `spinner`, `progress`
- [x] Settings store `lib/core/settings.sh` — whitelisted keys, parsed-not-sourced, precedence (defaults → `config/defaults.conf` → user file → `$C2_CONFIG` → `C2_<KEY>` env → CLI flags), boolean/enum validation
- [x] Shared repo probes `c2_repo_identity`, `c2_is_git_repo`, `c2_repo_root`, `c2_git_dir`, `c2_has_commits`
- [x] Changed-file engine `lib/changes/files.sh` (one `git status` parse; `c2_changes_count_staged`)
- [x] CI `.github/workflows/tests.yml` (runs the suite on push/PR, Linux)

## 2. Shipped commands (43) — all routed, allow-listed, handler present

| Command | Interface | Handler | Tests | Doc page |
|---------|-----------|---------|:-----:|:--------:|
| `c2 init [path]` | detect stack, write `.c2/config` | `lib/init/init.sh` | [x] | [x] |
| `c2 config [show\|get\|set\|validate]` | read/edit `.c2/config` | `lib/config/config.sh` | [x] | [x] |
| `c2 git-config show\|get\|set\|unset\|list` | wrap `git config` | `lib/git-config/*.sh` | [x] | [x] |
| `c2 preferences [show\|get\|set]` | global prefs (`interaction.mode`) | `lib/preferences/preferences.sh` | [x] | [x] |
| `c2 clone URL [dir]` | clone + detect + config | `lib/repository/clone.sh` | [x] | [x]¹ |
| `c2 git-init [dir]` | `--branch`, `--gitignore` | `lib/repository/init.sh` | [x] | [x] |
| `c2 status [--long\|-s\|--json]` | working-tree status | `lib/repository/status.sh` | [~]² | [x] |
| `c2 info [--verbose\|--json]` | repo identity | `lib/repository/info.sh` | [x] | [x] |
| `c2 stage [paths] [--all\|--select]` | prepare changes | `lib/staging/stage.sh` | [x] | [x] |
| `c2 unstage [paths] [--all\|--select]` | unprepare | `lib/staging/unstage.sh` | [x] | [x] |
| `c2 restore [paths] [opts]` | discard (destructive) | `lib/staging/restore.sh` | [x] | [x] |
| `c2 diff [--staged\|--stat] [REF]` | view changes | `lib/staging/diff.sh` | [x] | [x] |
| `c2 commit [-m\|-a]` | commit staged | `lib/commits/commit.sh` | [x] | [x] |
| `c2 save [-m]` | init→stage→commit | `lib/workflows/save.sh` | [x] | [x] |
| `c2 doctor [--verbose\|--json]` | health check (read-only) | `lib/workflows/doctor.sh` | [x] | [x] |
| `c2 run [NAME]` | run a user workflow | `lib/workflows/run.sh` | [x] | [x] |
| `c2 fetch [remote] [--all\|--prune\|--tags]` | download remote refs (asks before network) | `lib/sync/fetch.sh` | [x] | [x] |
| `c2 pull [remote] [branch] [--rebase\|--merge\|--ff-only]` | integrate remote commits (ff by default) | `lib/sync/pull.sh` | [x] | [x] |
| `c2 push [remote] [branch] [-u\|--force\|--tags]` | publish commits (no force by default; force-with-lease, confirmed) | `lib/sync/push.sh` | [x] | [x] |
| `c2 sync [remote] [branch] [--rebase\|--merge\|--ff-only] [--no-push]` | pull then push (reuses pull+push; never force-pushes) | `lib/workflows/sync.sh` | [x] | [x] |
| `c2 branch list\|create\|switch\|delete\|rename\|compare\|cleanup` (+ `c2 switch`) | full branch management (delete/cleanup confirmed; compare read-only) | `lib/branches/*.sh` | [x] | [x] |
| `c2 feature [name] [--base B] [--no-switch]` | start a feature branch from the base (normalized name; reuses branch create) | `lib/workflows/feature.sh` | [x] | [x] |
| `c2 release [version] [--draft]` (+ `c2 workflow release`) | tag a release on a clean tree, optional publish (reuses tag create/push) | `lib/workflows/release.sh` | [x] | [x] |
| `c2 workflow cleanup [--base B]` | prune remotes, delete merged branches, maintain (reuses fetch --prune / branch cleanup) | `lib/workflows/cleanup.sh` | [x] | [x] |
| `c2 log` / `c2 reflog` / `c2 search` (= `c2 history log\|reflog\|search`) | read-only history: filtered log, reflog, five-way search | `lib/history/*.sh` | [x] | [x] |
| `c2 merge <branch>` / `c2 merge conflicts\|continue\|abort` | merge branches; stop-and-guide on conflicts; abort confirmed | `lib/merge/*.sh` | [x] | [x] |
| `c2 recover` / `c2 reset` / `c2 revert` / `c2 cherry-pick` (recovery group) | rescue lost commits; move the branch (--hard typed-yes); undo via new commits; copy commits; conflict continue/abort/skip | `lib/recovery/*.sh` | [x] | [x] |
| `c2 rebase <upstream>` / `c2 rebase continue\|skip\|abort` | replay commits onto another branch (rewrites history; upstream-tracked needs typed-yes); stop-and-guide on conflicts | `lib/rebase/{rebase,continue,skip,abort}.sh` | [x] | [x] |
| `c2 show [REF] [--stat]` / `c2 commits history` | read-only: show a commit; short one-line history (dated view = `c2 log`) | `lib/commits/{show,history}.sh` | [~]³ | [x] |
| `c2 worktree list\|create\|remove\|prune` (+ `c2 worktree` lists) | extra working folders (several branches at once; remove/prune confirmed) | `lib/worktree/*.sh` | [~]³ | [x] |
| `c2 maintenance gc\|fsck\|prune\|repository-size` (alias `c2 maint`) | object-db housekeeping (deep gc/prune confirmed; fsck/size read-only) | `lib/maintenance/*.sh` | [~]³ | [x] |
| `c2 hooks status\|install\|manage` (alias `c2 hook`) | install/manage Git hooks from templates (marker-tracked; remove confirmed) | `lib/hooks/*.sh` | [~]³ | [x] |
| `c2 security secrets\|sensitive-files\|security-check` | heuristic secret/credential scans, read-only (security-check composes the others + 2 extra checks) | `lib/security/*.sh` | [~]³ | [x] |
| `c2 submodule status\|init\|sync\|update` (alias `c2 submodules`) | manage submodules (status read-only; update asks before network) | `lib/submodules/*.sh` | [~]³ | [x] |
| `c2 remote list\|add\|remove\|update\|health` | manage remotes (remove/update confirmed; credentials hidden; health = read-only reachability probe) | `lib/remotes/*.sh` | [x] | [x] |
| `c2 tag list\|create\|delete\|push` (+ `c2 tag` lists) | mark releases (annotated by default; delete confirmed; push asks before network) | `lib/tags/*.sh` | [x] | [x] |
| `c2 stash create\|list\|apply\|pop\|cleanup` (+ `c2 stash` lists; `save`/`push`→create) | set work aside / restore (cleanup confirmed; recoverable by design) | `lib/stash/*.sh` | [x] | [x] |

¹ clone is documented via `lib/clone/README.md` + the overview table.
² status: 175/177 on Windows (2 NTFS odd-names failures, §7); green on CI.
³ show/history: `tests/commits/test_commits_readonly.sh` written + direct smoke
  passed; not yet run via the full suite (see §0).

Allow-list total: **83 actions**. Global flags: `-h -V -v -q -n -y --interactive --direct/--no-interactive --no-color`.

## 3. Interaction system (Auto / Interactive / Direct)

- [x] `INTERACTION_MODE` setting (`auto` default) in the existing store
- [x] Per-run flags `--interactive`, `--direct` (alias `--no-interactive`), distinct from `--yes`
- [x] Shared resolver: `c2_interaction_mode`, `c2_interaction_may_prompt`, `c2_interaction_prefer_menu`, `c2_interaction_is_direct`
- [x] `c2 preferences` reads/writes the mode (atomic upsert; interactive picker on a TTY)
- [x] Resolver wired into reference set: `stage`, `commit`, `save`, main menu, `restore`
- [x] Tests: `tests/core/test_interaction.sh` (23), `tests/preferences/test_preferences.sh` (21)
- [ ] Mode-awareness extended to remaining commands (clone, git-config prompts) — reference-set scope only for now

## 4. Workflow system

- [x] Built-in workflow contract documented (`docs/workflows.md`); reuse rule test-enforced (`test_one_commit_implementation`)
- [x] `save`, `doctor`, and `sync` built-in workflows (reuse operation functions, no duplication). `sync` = pull then push, authorized once, never force-pushes; `tests/workflows/test_sync.sh`
- [x] Sync backbone operations `fetch` / `pull` / `push` shipped (see §2)
- [x] v1 user-defined workflow engine `c2 run` — `.c2/workflows/` + global dir; parsed step list, **no `eval`**; approved read-only ops (`status info diff doctor`); validate-all-before-run; sequential; stop on first failure; `--dry-run` prints the plan; `tests/workflows/test_run.sh` (15)
- [x] Mutating ops in `c2 run` — a changes tier (`stage`/`unstage`/`commit`/`save`) authorized once (prompt or `--yes`; non-TTY without `--yes` → exit 2), passed through to each step; read-only tier widened to `status/info/diff/doctor/log/reflog/search`; destructive/network ops still refused; all steps validated first. Tests updated in `tests/workflows/test_run.sh` (⚠ pending a run — see §0)
- [ ] Interactive workflow editor
- [x] Built-in workflows **all done**: `save`, `doctor`, `sync`, `feature`, `release`, `cleanup` (each reuses operation functions, no git reimplemented). `release` = clean-tree check → optional confirmed `RELEASE_CHECK_COMMAND` → `tag create` → optional `tag push`; `cleanup` = `fetch --prune` → `branch cleanup` → worktree prune → maintenance. `tests/workflows/test_release_cleanup.sh` (28)

## 5. Test suites (33 pass / 3 skip / 1 fail)

- [x] core, interaction, line-endings, clone, config, config-store, detectors, doctor, git-config (×2), info, init (×2), preferences, project, repository, staging-smoke, restore, commits/save, workflows/run
- [x] sync: fetch, pull, push; workflows: sync, feature, release+cleanup; branches; remotes; tags; stash; history; merge; recovery; rebase
- [~] repository/status — 2 Windows-only failures (§7)
- [ ] skip-stubs (github and the placeholder sync/test_sync) — for unbuilt groups, not coverage

## 6. Documentation

- [x] `README.md`, `docs/commands.md`, `docs/configuration.md`, `docs/workflows.md`, `docs/troubleshooting.md`
- [x] Per-command pages: init, config, git-config, preferences, status, info, doctor, stage, unstage, restore, diff, commit, save, git-init, run, fetch, pull, push, branch, remote, tag, stash, history (log/reflog/search), merge, recovery, rebase
- [x] `MODULE-GUIDE.md`, `ROADMAP.md`, `BLUEPRINT.md`, audit (`docs/architecture/audit/`)
- [ ] README short list could link the preferences/run pages (minor)

## 7. Known limitation (not a code defect)

- [~] `tests/repository/test_status.sh` — 2 "odd names" assertions fail on Windows/NTFS (filenames with tab/newline cannot exist on NTFS). Documented in the test header; **passes on Linux CI**. Not weakened.

## 8. Not built — future / opt-in (correctly blocked by the allow-list)

- [x] Sync backbone: `fetch`, `pull`, `push` **all done** (no force by default; force-with-lease, confirmed). The `sync` built-in workflow is now unblocked.
- [x] `sync` group **done** (fetch/pull/push); `branches` group **done** (list/create/switch/delete/rename/compare/cleanup)
- [x] `remotes` group **done** (list/add/remove/update/health; health is a read-only reachability probe)
- [x] `tags` group **done** (list/create/delete/push; annotated by default; delete confirmed; push asks before network)
- [x] `stash` group **done** (create/list/apply/pop/cleanup; cleanup confirmed; recoverable by design)
- [x] `history` group **mostly done** (log/reflog/search — read-only; `bisect` still planned, its own stateful slice)
- [x] `merge` group **done** (merge/conflicts/continue/abort; stop-and-guide on conflicts; abort confirmed)
- [x] `recovery` group **done** (recover, reset, revert, cherry-pick; conflict continue/abort/skip; abort confirmed)
- [x] `rebase` group **mostly done** (rebase/continue/skip/abort; `interactive` planned — it needs an editor)
- [x] `commits show` + `commits history` done (read-only; `c2 show` shortcut)
- [x] `worktree` group done (list/create/remove/prune; remove/prune confirmed)
- [x] `maintenance` group done (gc/fsck/prune/repository-size; deep gc & prune confirmed)
- [x] `hooks` group done (status/install/manage; templates, marker-tracked, backups)
- [x] `security` group done (secrets/sensitive-files/security-check; heuristic, read-only, nothing uploaded)
- [x] `submodules` group done (status/init/sync/update; update asks before network)
- [ ] Still skeleton: lfs, github, `history bisect`, `rebase interactive`, and `commits amend` (needs routing through commit.sh to keep the one-commit rule + a suite run to verify)
- [ ] Remaining doctor checks: identity, upstream, operation-state, remote, LFS, hooks, fsck, size

---

## Deep dive — full checklist for one command: `c2 restore`

The richest shipped command (destructive, flag-heavy, interactive, mode-aware).
Every dimension below is **done**; the same template applies to every shipped
command.

### Routing & registration
- [x] `restore` in `C2_GROUP_ACTIONS[staging]`
- [x] `staging/restore` in `C2_IMPLEMENTED_ACTIONS` (allow-listed)
- [x] Shortcut `restore` → `staging restore`
- [x] Handler `c2_staging_restore` + help `c2_staging_restore_help` (`lib/staging/restore.sh`)
- [x] Library guard (refuses direct execution)

### Interface (flags/arguments)
- [x] `paths...` (positional)
- [x] `-a, --all`
- [x] `-s, --source REF` (and `--source=REF`), with value validation
- [x] `--include-staged`
- [x] `-u, --untracked`
- [x] `-p, --patch`
- [x] `-h, --help`
- [x] `--` end-of-options; unknown option → `c2_die_unknown_option`

### Behavior / logic
- [x] `c2_require_repo` guard
- [x] `--source` ref validated (`git rev-parse --verify`) → exit 4 if unknown
- [x] `--include-staged` requires a commit → exit 8 otherwise
- [x] Early "nothing to discard" exit 0 (with `--untracked` hint)
- [x] Path selection: CLI paths / `--all`→`:/` / interactive guide / require-terminal
- [x] Mode wording for unstaged vs include-staged vs `--source`
- [x] `--patch` branch (`git restore -p`) via the Git wrapper
- [x] `--untracked` branch (`git clean -nd` preview → confirm → `git clean -fd`)
- [x] Result report (restored/deleted counts, dry-run "Would…" phrasing)
- [x] Reuses shared `lib/changes/files.sh` for the file list

### Safety / confirmation
- [x] Destructive discard gated by `c2_confirm_destructive` (preview `git diff --stat` first)
- [x] Decline / EOF → exit 7, nothing changed
- [x] `--yes` performs it; `--dry-run` skips the prompt and changes nothing
- [x] Separate confirm for `--untracked` deletion

### Interaction modes
- [x] Interactive guide gated by `c2_interaction_may_prompt` (so `direct` mode requires `--all`/paths, never the guide)
- [x] `auto`/non-TTY behavior unchanged from before the mode system

### Output / UI
- [x] `c2_section`, `c2_kv`, `c2_warn`, `c2_info`, `c2_success` (no raw echo)
- [x] Informational output to stdout; prompts/warnings to stderr

### Exit codes
- [x] 0 success / nothing to do · 2 usage · 4 bad `--source` · 5 git · 7 cancelled · 8 not-a-worktree / `--include-staged` without commits

### Tests (`tests/staging/test_restore.sh`, 15 assertions)
- [x] decline/EOF → exit 7, edit kept
- [x] `--dry-run` changes nothing
- [x] `--yes` discards only the target; untracked & sibling files untouched
- [x] unknown option → 2; bad `--source` → 4; `--include-staged` without commits → 8
- [x] filename with spaces handled exactly

### Documentation
- [x] `docs/commands/restore.md` (command, options, safety contract, exit codes, tests)
- [x] Overview row in `docs/commands.md`
