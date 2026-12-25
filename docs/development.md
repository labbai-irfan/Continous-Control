# Working on C2

For people who change C2 itself. To use it, start with the [README](../README.md).

## Layout

`c2.sh` loads `lib/core`, resolves the command in `lib/core/router.sh`, and dispatches one module.

| Folder | Owns |
|--------|------|
| `lib/init/` | `c2 init`: workflow, screens, diff |
| `lib/config/` | `.c2/config` and `c2 config`: store, state, validation |
| `lib/git-config/` | `c2 git-config` (`show`, `get`, `set`, `unset`, `list`): Git settings through `git config`, never `.c2/config` |
| `lib/project/` | Shared by init and clone: profile, detect, select, setup, health |
| `lib/clone/` | `c2 clone` only |
| `lib/info/` | `c2 info` only: collect (read Git) and render (text, JSON) |
| `lib/workflows/` | Guided commands: `save`, `doctor` (options, report, exit status) |
| `lib/doctor/` | The `c2 doctor` checks and result store (a library, not a command) |
| `lib/changes/` | Changed-file lists shared by `status` and the staging commands |
| `lib/core/settings.sh` | Install-wide settings (`LOG_LEVEL`, ...), separate from the project's `.c2/config` |

Router group folders (`repository`, `staging`, `workflows`, ...) hold commands only; anything shared lives in a support folder. See [lib/LIBRARY.md](../lib/LIBRARY.md).

## Testing

```bash
bash tests/run-tests.sh
shellcheck --severity=warning c2.sh   # or any other script; CI checks them all
```

CI runs ShellCheck and the suite on Linux, macOS and Windows for every push and pull request. All must pass. The suite is split into parts there; `bash tests/run-tests.sh 2/6` runs the second of six.

## More

- [Library layout](../lib/LIBRARY.md)
- [Init modules](../lib/init/README.md), [config modules](../lib/config/README.md),
  [project modules](../lib/project/README.md), [clone layout](../lib/clone/README.md)
- [Module guide](../MODULE-GUIDE.md), [blueprint](../BLUEPRINT.md),
  [checklist](../CHECKLIST.md), [roadmap](../ROADMAP.md)
