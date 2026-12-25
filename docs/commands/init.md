# C2 init

## Command

```bash
c2 init [path] [options]
```

**`c2 init`** initializes a Git project for C2. It inspects the repository, detects the stack, writes `.c2/config`, and can run optional setup and a health check.

It does not create a Git repository. That is `c2 git-init`.

After the file exists, view or change it with [`c2 config`](config.md). `c2 config init` is not a command.

## Options

| Flag | Purpose |
|------|---------|
| `--path DIR` | Resolve Git root from directory |
| `--yes` / `-y` | Non-interactive: save the detected configuration |
| `--no-setup` | Skip optional setup (default for automation) |
| `--setup` | Non-interactive: run env + gitignore setup after save |
| `--redetect` | With `--yes`: replace a valid configuration using fresh detection |
| `-v` / `--verbose` | Detailed detector checklist |

`c2 init --yes` does not install dependencies or start containers. `--setup` runs environment and gitignore checks only. Missing dependencies are a warning when setup did not try to install them, and a failure when an install was attempted and did not finish.

Invalid, unreadable, or unsupported `.c2/config` files are not replaced automatically. `--redetect` updates a valid file only.

## Automatic bootstrap

`c2 save`, `c2 sync` and `c2 doctor` run this same workflow in-process when `.c2/config` is missing, then continue. `c2 init` itself does not bootstrap again.

| Command | Bootstrap |
|---------|-----------|
| `c2 init` | Exempt (owns the workflow) |
| `c2 config` | Exempt (stored file only; does not initialize) |
| `c2 clone` | Exempt; writes config after clone |
| `c2 git-init` | Exempt |
| `c2 save`, `c2 sync`, `c2 doctor` | Run it when `.c2/config` is missing |
| `c2 status`, `stage`, `restore`, … | Not required (Git-only) |

## Exit codes

| Code | Name | When |
|------|------|------|
| 0 | success | Configuration saved; no blocking failure |
| 1 | general | Write, setup, or blocking health failure |
| 2 | usage | Unknown flag |
| 4 | validation | Invalid, unsupported, or unreadable `.c2/config` |
| 7 | cancelled | Interactive cancel |
| 8 | repository state | Not a Git work tree, or a bare repository |

Blocking health-check failures return non-zero. The final panel is **`C2 INIT COMPLETE`**, or **`C2 INIT FAILED`** after a blocking failure. (`C2 READY` belongs to `c2 clone` only.)
