# C2 library layout

Three layers — do not mix them.

## 1. Core (`lib/core/`)

Loaded once at startup. **No command-specific business logic.**

Router tables, menus and suggestions for mistyped commands: `lib/core/router.sh` (loaded from `c2.sh` only). Tab completion: `lib/core/completion.sh`.

### UI building blocks (what exists today)

| Area | File / API | Use |
|------|------------|-----|
| **Layout** | `ui.sh`: `c2_banner`, `c2_section`, `c2_rule`, `c2_kv`, `c2_table` | Headers, summaries, tables |
| **Status lines** | `ui.sh`: `c2_status`, `c2_success`, `c2_info`, `c2_warn`, `c2_error` | Doctor, reports, feedback |
| **Input** | `ui.sh`: `c2_menu`, `c2_prompt`, `c2_pause` | Menus and questions |
| **File lists** | `picker.sh` + `changes/files.sh` | Numbered lists, multi-pick, arrows/fzf for one file |
| **Step progress** | `ui.sh`: `c2_step` | `[2/7] Phase name` in workflows. Use this by default. |
| **Step + bar** | `progress.sh`: `c2_progress_step` | `c2_step` plus a `[==== ] 28%` bar. A wrapper, not a second implementation; use it only for long flows that want the bar. |
| **Determinate bar** | `progress.sh`: `c2_progress_bar` / `_line` | When you know `current/total` (loops, file counts) |
| **Indeterminate loader** | `spinner.sh` (`\|/-\`) or `progress.sh` (sliding bar) | While `git` runs; pick via `PROGRESS_STYLE` |
| **Auto loader on commands** | `command.sh` → `_c2_run_exec_with_spinner` | All `c2_run` / `c2_run_read` / `c2_capture` |
| **Git and GitHub wrappers** | `git.sh` (`c2_git*`), `github.sh` (`c2_gh*`) | Built on `command.sh`; loaded right after it |
| **Settings** | `settings.sh` | Install-wide settings, not the project's `.c2/config` |
| **Confirm / validate** | `confirmation.sh`, `validation.sh` | Safety and input checks |

### Loader config

- `SHOW_SPINNER=true|false` — master switch (also disables bar loader).
- `PROGRESS_STYLE=spinner|bar|none` — `spinner` = rotating char; `bar` = sliding `[=== ]` on stderr.
- Off when: `--dry-run`, `--quiet`, non-TTY.

### Manual loader examples

```bash
c2_loader_run "Fetching…" -- git fetch origin
c2_loader_bar_run "Cloning…" -- git clone "$url" "$dir"
c2_progress_bar_line 3 10 "Importing branches"
c2_progress_step 2 5 "Staging changes"
```

### UI not in core (add only when a real command needs it)

- Checkbox multi-select TUI (use numbers + `all` for now).
- Percent from Git network progress (would need parsing `git clone --progress`).
- GUI / web dashboard (out of scope for this CLI).

## 2. Support libraries (`lib/<folder>/<name>.sh`)

### The folder rule

There are two kinds of folders under `lib/`, and a file's kind is decided by its folder:

| Kind | Folders | Contains |
|------|---------|----------|
| **Router group** | `repository`, `staging`, `commits`, `branches`, `remotes`, `sync`, `merge`, `rebase`, `stash`, `history`, `recovery`, `tags`, `worktree`, `submodules`, `lfs`, `hooks`, `security`, `maintenance`, `github`, `workflows` | **Commands only**: one `<action>.sh` per user action, defining `c2_<group>_<action>` and its `_help`. The one allowed extra is a group's own `common.sh` (private helpers of that group: `staging`, `lfs`, `github` and `rebase` have one) |
| **Support folder** | `core`, `init`, `config`, `git-config`, `project`, `clone`, `info`, `status`, `detectors`, `changes`, `doctor` | Libraries, never router commands. A folder named like a command (`init`, `config`) also holds that command's `<action>.sh` entry point |

So when a feature needs more than its command file, it gets its own support folder (as `clone` and `config` do), and the router group keeps only a thin entry point:

| Command | Entry point (router) | Engine (support folder) |
|---------|----------------------|-------------------------|
| `c2 clone` | `repository/clone.sh` | `lib/clone/` |
| `c2 doctor` | `workflows/doctor.sh` | `lib/doctor/` (`results.sh`, `checks.sh`), plus `lib/project/health.sh` |
| `c2 status` | `repository/status.sh` | `lib/status/` (`collect.sh`, `render.sh`), plus `lib/changes/` |
| `c2 stage`, `c2 unstage`, `c2 diff`, `c2 restore` | `staging/*.sh` | `lib/changes/` (the shared parser and changed-file lists) |

Code used by more than one group never lives inside one of the groups.

Load when needed:

```bash
c2_load_module changes files
```

| File | Purpose |
|------|---------|
| `changes/files.sh` | The one parser of `git status --porcelain=v1 -z --branch` (records, branch state, counts, rename/copy/conflict classification) plus the changed-file lists and picker (print, multi-pick, one-file, interactive sub-menu). Shared by `status` and `staging/*`. See [`docs/commands/status.md`](../docs/commands/status.md) |
| `doctor/results.sh` | `c2 doctor` result store: record, count, overall result, exit code |
| `doctor/checks.sh` | The individual `_c2_doctor_check_*` checks (read-only) |
| `staging/common.sh` | Shared by `stage` / `unstage` (and partly `restore`): flag parsing, dispatch, interactive guide, hunk runner, staged summary |

### Project folders (support libraries, one owner each)

| Folder | Owns | Map |
|--------|------|-----|
| `lib/init/` | `c2 init`: workflow, screens, diff, automatic bootstrap | [`init/README.md`](init/README.md) |
| `lib/config/` | `.c2/config` and `c2 config`: store, state, validation | [`config/README.md`](config/README.md) |
| `lib/git-config/` | `c2 git-config` (`show`, `get`, `set`, `unset`, `list`, shared `common.sh`): Git settings through `git config`, never `.c2/config` | [`git-config/README.md`](git-config/README.md) |
| `lib/project/` | Shared by init and clone: profile, detect, select, setup, health, gitignore, env | [`project/README.md`](project/README.md) |
| `lib/clone/` | `c2 clone` only: workflow, remote, git, ui | [`clone/README.md`](clone/README.md) |
| `lib/info/` | `c2 info` only: collect (read Git), render (text, JSON) | [`info/README.md`](info/README.md) |
| `lib/status/` | `c2 status` only: collect (root, HEAD, operations, upstream relation), render (text, short, JSON) | [`status/README.md`](status/README.md) |
| `lib/detectors/` | Read-only stack detection (`detectors common` plus 20 detector modules) | — |
| `lib/changes/` | Changed-file lists shared by `status` and `staging` | — |
| `lib/doctor/` | `c2 doctor` checks and result store (the command is `workflows/doctor.sh`) | [`docs/commands/doctor.md`](../docs/commands/doctor.md) |

Dependencies point one way: `init` and `clone` → `project` and `config`; `config` → `project/profile`. `config` never depends on `init`.

Detector order (all run, no winner-takes-all): `node`, `python`, `java`, `flutter`, `dotnet`, `php`, `ruby`, `go`, `rust`, `cpp`, `swift`, `android`, `docker`, `kubernetes`, `terraform`, `ansible`, `helm`, `database`, `cloud`, `cicd`. Tests: `tests/detectors/test_detectors.sh`.

Prefixes: `c2_init_*`, `c2_config_*`, `c2_git_config_*`, `c2_project_*`, `c2_clone_*`, `c2_info_*`, `c2_status_*`, `c2_staging_*`, `c2_doctor_*` / `_c2_doctor_*`, `_c2_changes_*`. Private helpers add a leading `_`.

### Shared core helpers worth reusing

| Helper | File | Use |
|--------|------|-----|
| `c2_is_automation` | `core/ui.sh` | "No terminal, or `--yes`": never prompt |
| `c2_abs_dir` | `core/common.sh` | Physical absolute path of a directory (fails if it cannot be entered) |
| `c2_json_escape`, `c2_json_str`, `c2_json_bool`, `c2_json_num` | `core/ui.sh` | JSON values for `--json` output (doctor, info); unavailable is `null`, never `0` |
| `c2_redact_url` | `core/logger.sh` | Makes a remote URL safe to show (userinfo and secret query values hidden); `c2_redact` stays the general text masker |
| `c2_die_not_repo`, `c2_not_repo_options` | `core/validation.sh` | The one "not a Git repository" error (used by `c2_require_repo`, config, info; init prints the same options) |
| `c2_display_path` | `core/common.sh` | Path for people, home shown as `~` |
| `c2_current_branch [dir]` | `core/common.sh` | Current branch of the current repository, or of `dir` |
| `c2_die_unknown_option` | `core/errors.sh` | Uniform "Unknown option" usage error (exit 2) |
| `c2_require_option_value` | `core/errors.sh` | "Missing value for --path" usage error (exit 2) |
| `c2_panel`, `c2_kv`, `c2_divider`, `c2_status` | `core/ui.sh` | Summary panels and status lines (init and clone both use them) |
| `c2_load_settings`, `c2_settings_*` | `core/settings.sh` | Install-wide settings (not the project's `.c2/config`) |

### Shipped router commands

The router table `C2_IMPLEMENTED_ACTIONS` in [`lib/core/router.sh`](core/router.sh) decides what runs, and `c2 help` is built from it. User-facing list: [`docs/commands.md`](../docs/commands.md).

Project initialization: [`lib/init/init.sh`](init/init.sh). Stored configuration: [`lib/config/`](config/README.md). Git `git init`: [`lib/repository/init.sh`](repository/init.sh).

### Error handling vs `set -e`

`c2.sh` uses `set -Eeuo pipefail`. Library modules use explicit `return`, `c2_die`, and exit codes (`E_*`); do not rely on `set -e` inside sourced modules.

Add another support file only when **two or more** commands in that group share the same logic.

## 3. Commands (`lib/<group>/<action>.sh`)

Router loads one file per user action. Each defines:

- `c2_<group>_<action>`
- `c2_<group>_<action>_help`

`workflows/doctor.sh` is only the command (options, report, exit status, JSON). Its checks and result store are in `lib/doctor/`. There is no `c2 repository doctor`.

Example: `repository/status.sh` is **only** `c2 status` (options, order of work, exit status). It loads `status/collect` and `status/render`; those load `changes/files` for the parser.

Staging (`stage.sh`, `unstage.sh`, `restore.sh`) loads `staging/common` (which loads `changes/files`) and runs `git add` / `restore` / etc.

## Rule of thumb

| Question | Put code in |
|----------|-------------|
| Generic UI or Git one-liner? | `lib/core/` |
| “Which files changed?” shared by status + staging? | `lib/changes/files.sh` |
| “Stage these files” / menus / mutations? | `lib/staging/stage.sh` (shared parts: `lib/staging/common.sh`) |
| Detect / setup / health, used by init **and** clone? | `lib/project/` |
| Read or write the saved `.c2/config`? | `lib/config/` |
| First-time project initialization? | `lib/init/` |
| Only about `git clone`? | `lib/clone/*` (router: `repository/clone.sh`) |
| Install-wide setting (`LOG_LEVEL`, …)? | `lib/core/settings.sh` |
| Code that more than one command group needs? | Its own support folder, never inside one of the groups |
| A new `c2 doctor` check? | A `_c2_doctor_check_*` function in `lib/doctor/checks.sh`, registered in `_c2_workflows_doctor_run_checks` (`lib/workflows/doctor.sh`). Project-level checks belong in `lib/project/health.sh` |
