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

## Entry points

| Function | Used by |
|----------|---------|
| `c2_init_init` | `c2 init` |
| `c2_init_workflow_run` | `c2_init_init` (full journey) |

No other command runs init. Invalid, unsupported or unreadable files are **never**
overwritten.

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
