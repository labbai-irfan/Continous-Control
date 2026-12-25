# Info modules

`c2 info`: what this repository is. Read-only, no network, no `.c2/config`.

User documentation: [`docs/commands/info.md`](../../docs/commands/info.md).

| File | Owns |
|------|------|
| [`../repository/info.sh`](../repository/info.sh) | The command: options, order of work, exit status, help. The router loads this file |
| `collect.sh` | Reads the facts with local Git queries into the `_C2_INFO_*` result store: identity, HEAD, latest commit, remotes (credentials redacted), counts |
| `render.sh` | Prints the result store as text, JSON, and warnings. Never runs Git |

Flow: `c2_repository_info` parses options, then `c2_info_collect`, then `c2_info_print_json` or `c2_info_print_text`, then `c2_info_print_warnings`.

Rules:

- An empty value in the store means "unavailable", never zero.
- Optional details that cannot be read become warnings (stderr). Damaged repositories end the command with `E_GIT`; a folder that is not a repository ends it with `E_REPO_STATE`.
- Remote URLs are redacted when they are stored (`c2_redact_url`, in `lib/core/logger.sh`), so no later code can print a raw one.
- Generic pieces live in core and are shared: `c2_json_str`/`c2_json_bool`/`c2_json_num`/`c2_json_escape` (`ui.sh`), `c2_redact_url` (`logger.sh`), `c2_die_not_repo` (`validation.sh`).
- Only read-only Git commands are used, through `c2_git_read`.

`c2 status` (working-tree state) and `c2 doctor` (environment health) are separate commands and are not called from here.
