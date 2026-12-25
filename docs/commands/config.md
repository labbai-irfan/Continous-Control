# C2 config

## Command

```bash
c2 config [path] [show]
c2 config get KEY
c2 config set KEY VALUE
c2 config validate
```

**`c2 config`** works with the configuration already stored in `.c2/config`.

It does not initialize a project. To detect the stack and create the file, run [`c2 init`](init.md). `c2 config init` is rejected.

This is not `git init` and not `git config`. For Git settings such as `user.name` and `user.email`, use [`c2 git-config`](git-config.md). `c2 config` never reads or changes Git configuration, and `c2 git-config` never touches `.c2/config`.

## Options

| Flag | Purpose |
|------|---------|
| `--path DIR` | Repository directory (default: current directory) |
| `-h` / `--help` | Show help |

## Actions

| Action | What it does |
|--------|----------------|
| `show` (default) | Print the stored profile and the file |
| `get KEY` | Print one stored value |
| `set KEY VALUE` | Update one stored field and rewrite the file |
| `validate` | Check that the stored file is readable and supported |

If `.c2/config` is missing, `c2 config` stops and tells you to run `c2 init`. It does not create the file.

Invalid, unreadable, or unsupported files are not replaced.

`version`, `initialized`, and `timestamp` are managed by initialization. `set` accepts the stored stack fields (`languages`, `package_managers`, `type_id`, and the other profile keys).

## `.c2/config` (v2)

Plain **KEY=VALUE** file under `.c2/config`. **Never** `source` or `eval` this file — C2 parses it as data.

| Key | Meaning |
|-----|---------|
| `version` | Schema version (`2`) |
| `initialized` | `true` when valid |
| `timestamp` | UTC save time |
| `type_id` | Project type id |
| `confidence` | Detection confidence `0–100` |
| `runtimes` | Detected runtimes |
| `languages` | Detected languages |
| `frameworks` | Detected frameworks |
| `package_managers` | Package managers |
| `databases` | Databases |
| `containers` | Docker / Compose |
| `cicd` | CI/CD platforms |
| `infrastructure` | Infra tooling |
| `build_tools` | Build tools |
| `cloud` | Cloud targets |
| `structure` | Layout hints |
| `platform` | Platforms (Android, iOS, Web, …) |
| `environment_file` | Detected env template |

Legacy v1 `C2_*` keys are read for migration. Version `1` and `2` are accepted. Any other version is unsupported and is not reinterpreted.

Writes are atomic (temp file in `.c2/`, validate, rename). A failed write restores the previous file.

`.c2/config` is project metadata, not a secret. C2 does not rewrite an existing `.gitignore` just to ignore it.

## Exit codes

| Code | Name | When |
|------|------|------|
| 0 | success | Shown, read, updated, or validated |
| 1 | general | Write failed |
| 2 | usage | Unknown flag, missing key, or `c2 config init` |
| 4 | validation | Missing, invalid, unsupported, or unreadable `.c2/config` |
| 8 | repository state | Not a Git work tree, or a bare repository |

## Related

- [`c2 init`](init.md) — create `.c2/config`
- `c2 git-init` — create a Git repository
- [`c2 git-config`](git-config.md) — Git settings (separate command)
