# lib/project

The project lifecycle helpers shared by `c2 init` and `c2 clone`. Not router commands.

All of them work on the in-memory profile (`_C2_PROJECT_PROFILE`) and on a project directory on disk.
Nothing here asks "which command am I serving"; the callers decide.

| Module | Load | Role |
|--------|------|------|
| `profile.sh` | `c2_load_module project profile` | The profile: `c2_project_profile_set/get/add/reset/merge_manual`, `c2_project_profile_is_generic`, `c2_project_profile_panel` |
| `detect.sh` | `project detect` | Run the detectors into the profile. `c2_project_detect`, `c2_project_detect_checklist`, `c2_project_detect_pick_package_manager` |
| `select.sh` | `project select` | Manual project-type menu. `c2_project_select_type` |
| `setup.sh` | `project setup` | `.env` from a template, `.gitignore` audit, dependency install. `c2_project_setup_basic` (no installs), `c2_project_setup_interactive`, `c2_project_setup_env`, `c2_project_setup_deps` |
| `health.sh` | `project health` | Health checklist. `c2_project_health_check` (titled, for init and clone), `c2_project_health_run <root> [all\|project]` (checks only), counters `C2_HEALTH_*`. Read-only. Results go to `c2_status` unless `C2_HEALTH_REPORTER` names a function `reporter <status> <label> [detail] [remedy]`; `c2 doctor` uses that to collect them. Scope `project` leaves out the repository and config-file checks that doctor reports itself |
| `gitignore.sh` | `project gitignore` | Is `.env` ignored. Marker `# Added by C2` |
| `env.sh` | `project env` | Find `.env.example` / sample / template (read-only) |

Detectors themselves live in `lib/detectors/` (file fingerprints only, no UX).

## Setup state

| Variable | Meaning |
|----------|---------|
| `C2_SETUP_DEPS_ATTEMPTED` | A dependency install was tried. A missing dependency is then a **failure** in health, otherwise a warning |
| `C2_SETUP_RESULT` | `skipped`, `completed` or `failed` (read by `c2_init_ui_finish`) |

`c2_project_setup_reset_flags` resets both.
