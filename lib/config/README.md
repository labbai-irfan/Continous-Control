# lib/config

The stored project configuration: **`.c2/config`** and **`c2 config`**.

This folder reads, writes and checks the file. It never detects a project and never initializes one.
That is `c2 init` ([`lib/init/`](../init/README.md)).

| Command | Module |
|---------|--------|
| `c2 config` (`show`, `get`, `set`, `validate`) | `config.sh` |
| `c2 init` | `lib/init/init.sh` |

`c2 config init` is not a command; it exits 2 and points to `c2 init`.

| File | Role |
|------|------|
| `config.sh` | Router entry `c2_config_config` |
| `store.sh` | `.c2/config` v2 persistence: parse, atomic write, backup and restore, print, editable keys |
| `state.sh` | `c2_config_state` (`configured`, `not_configured`, `invalid`, `unsupported`, `inaccessible`), `c2_config_state_error`, `c2_config_state_reason` (the validator's one-line reason, read-only, used by `c2 doctor`), `c2_config_load`, `c2_config_get` |
| `validation.sh` | Git root resolution, bare-repo check, writable `.c2` directory check |

## Rules

- `.c2/config` is **parsed as data**. It is never sourced or evaluated.
- Writes are atomic (temp file, validate, backup, rename, verify, restore on failure).
- A symlinked `.c2` is refused.
- Versions 1 and 2 are accepted. Any other version is unsupported and is not reinterpreted.
- The "no configuration / invalid / unsupported / unreadable" message exists once, in `c2_config_state_error`.

## Not here

| Topic | Where |
|-------|-------|
| Install-wide settings (`LOG_LEVEL`, `DEFAULT_REMOTE`, ...) | `lib/core/settings.sh` and `config/defaults.conf` |
| Git settings (`user.name`, `user.email`, ...) | `c2 git-config` ([`lib/git-config/`](../git-config/README.md)). `c2 config` never reads or writes Git configuration. |
| Creating a Git repository | `c2 git-init` |
| Auto-initialization for `c2 save` and friends | `lib/init/bootstrap.sh` |

User docs: [`docs/commands/config.md`](../../docs/commands/config.md).
