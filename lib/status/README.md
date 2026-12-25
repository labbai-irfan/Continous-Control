# Status modules

`c2 status`: where the work stands. Read-only, no network, no `.c2/config`.

User documentation: [`docs/commands/status.md`](../../docs/commands/status.md).

| File | Owns |
|------|------|
| [`../repository/status.sh`](../repository/status.sh) | The command: options, order of work, exit status, help. The router loads this file |
| `collect.sh` | `c2_status_collect`: checks this is a work tree (bare repositories and non-repositories exit 8), reads `git status` once through `changes/files.sh`, then adds root, HEAD, operations in progress and the upstream relation to the `_C2_STATUS_*` store |
| `render.sh` | Prints the store as text (`c2_status_print_text [long]`), short (`c2_status_print_short`) or JSON (`c2_status_print_json`). Never runs Git, except the raw `git status` text that `--long` appends |

Flow: `c2_repository_status` parses options, then `c2_status_collect`, then one of the `c2_status_print_*` functions.

Rules:

- The parser of `git status --porcelain=v1 -z --branch` is `lib/changes/files.sh`. It is shared with `stage`, `unstage`, `restore` and `diff`, so it is not in this folder.
- A value that cannot be known is `unknown` / `null`, never 0.
- Text output escapes control characters in file names (`c2_display_escape`, `lib/core/ui.sh`). JSON is exact (`c2_json_escape`).
- Only commands that exist are suggested, and only ones that fit the state.
