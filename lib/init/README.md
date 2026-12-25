# lib/init

Project initialization: **`c2 init`**.

Detect the stack, write `.c2/config`, run optional setup, and report health.
Creating the Git repository is `c2 git-init`. Working with the saved file afterwards is `c2 config`.

| File | Role |
|------|------|
| `init.sh` | Router entry `c2_init_init`: parses flags, calls the workflow |
| `workflow.sh` | The journey: detect, review, save, setup, health. Interactive menus and the non-interactive path |
| `ui.sh` | Screens: header, entry panel, config state, health summary, final `C2 INIT COMPLETE` / `C2 INIT FAILED` panel |
| `diff.sh` | Stored profile versus fresh detection (`c2_init_diff_print`, `c2_init_diff_has_changes`) |
| `bootstrap.sh` | `c2_init_router_bootstrap` and `c2_init_ensure_project`: run the same workflow in-process for commands that need `.c2/config` |

## Entry points

| Function | Used by |
|----------|---------|
| `c2_init_init` | `c2 init` |
| `c2_init_workflow_run` | `c2_init_init` (full journey) |
| `c2_init_workflow_bootstrap` | `c2_init_ensure_project` (short journey) |
| `c2_init_router_bootstrap` | `c2.sh`, before commands that need a project |

## Automatic bootstrap

`c2 save`, `c2 sync` and `c2 doctor` need project metadata. When `.c2/config` is missing, `c2_init_router_bootstrap` runs the init workflow in-process, then the command continues.

- Invalid, unsupported or unreadable files are **never** overwritten.
- `C2_INIT_BOOTSTRAP_DEPTH` and `C2_SKIP_INIT_BOOTSTRAP` prevent recursion.
- `c2 doctor` is handled differently (`_c2_init_bootstrap_doctor`): it must be able to diagnose a broken setup. A missing `.c2/config` is still created once. An invalid file is **not** a stop here (`c2_init_ensure_project doctor report-only` returns 0 and doctor reports it). A missing Git, a missing required tool, or a folder that is not a repository skip the setup so doctor can report them. With `--json` the setup messages go to stderr. Unknown options and `--help` skip the setup.
- `init`, `config`, `clone` and `git-init` are exempt.

## What init reuses

| Need | Owner |
|------|-------|
| Detect, select type, setup, health | `lib/project/` |
| Read or write `.c2/config`, state check | `lib/config/` |
| Profile panel | `c2_project_profile_panel` (`lib/project/profile.sh`) |
| "Not configured / invalid" messages | `c2_config_state_error` (`lib/config/state.sh`) |
| No-questions mode | `c2_is_automation` (`lib/core/ui.sh`) |

Nothing in `lib/config/` depends on `lib/init/`. Dependencies point one way:
`init` → `project` and `config`; `config` → `project/profile`.

User docs: [`docs/commands/init.md`](../../docs/commands/init.md).
