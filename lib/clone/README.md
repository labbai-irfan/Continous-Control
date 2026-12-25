# Clone feature layout (`c2 clone`)

One command for users; one folder for maintainers.

## User vs code

| User runs | Code entry |
|-----------|------------|
| `c2 clone` | `c2.sh` → `lib/repository/clone.sh` → `c2_repository_clone` |

Requires the **`c2.sh`** router (shortcuts include `clone` → `repository clone`).

Only what is specific to cloning lives in **`lib/clone/`**. Detecting the stack, choosing the type, setup and health checks are shared with `c2 init` and live in [`lib/project/`](../project/README.md).

## Folder map

```text
lib/repository/clone.sh     <- thin router only

lib/clone/
  README.md                 <- you are here
  workflow.sh               <- interactive + CLI orchestration (c2_clone_execute_plan)
  ui.sh                     <- errors, clone summary, C2 READY panel
  remote.sh                 <- URL + ls-remote (no prompts)
  git.sh                    <- builds and runs `git clone`

lib/project/                <- shared with c2 init
  profile.sh detect.sh select.sh setup.sh health.sh gitignore.sh env.sh

lib/detectors/              <- file fingerprints only (no UX)
  common.sh                 <- registry
  node.sh python.sh ...     <- _c2_detector_<name>_run
```

## Naming rules

| Layer | Prefix | Example |
|-------|--------|---------|
| Clone API | `c2_clone_` | `c2_clone_remote_probe`, `c2_clone_git` |
| Private helpers | `_c2_clone_` | `_c2_clone_expand_path` |
| Shared project helpers | `c2_project_` | `c2_project_detect_checklist`, `c2_project_profile_set language "Go"` |
| Detectors | `_c2_detector_` | `_c2_detector_node_run` |

## After a successful clone

`c2_clone_execute_plan` writes `.c2/config` with the config store. It does not start `c2 init` and does not require a local configuration before `git clone`. A failed clone, a failed config write, or a blocking health check exits non-zero and does not print `C2 READY`. `--no-setup` (the CLI default) skips dependency installation; missing dependencies are then a warning, not a failure.

## How to load

From the router:

```bash
c2_load_module clone workflow
```

`workflow.sh` loads the other clone files and the `project` modules it uses.

## Where to implement

1. `remote.sh` → `git.sh`
2. `workflow.sh` (`c2_clone_execute_plan`)
3. `ui.sh`
4. Shared behaviour belongs in `lib/project/`, not here.

Full copy-paste examples: `docs/clone-full-reference.md` (design reference; see the path mapping at the top of that file).
