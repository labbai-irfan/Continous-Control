# C2 hooks

The `hooks` group installs and manages Git hooks from C2's example templates.
Shipped: **status**, **install**, **manage**. Alias: `c2 hook`; bare `c2 hooks`
runs `status`. All local. C2 ships templates for three hooks:

| Hook | Blocks | Only warns |
|------|--------|------------|
| `pre-commit` | credential-like file names; added lines with a private key, AWS key, GitHub token or conflict marker; files over the size limit | |
| `commit-msg` | empty messages; non-conventional messages, when turned on | |
| `pre-push` | pushing during an unfinished merge or rebase | pushing to `main`/`master`, deleting a remote branch or tag. Also uploads Git LFS files when LFS is set up |

`pre-commit` prints file and line, never the matching text, and looks only at
added lines, so old content does not block an unrelated edit. It is a safety net
for obvious mistakes, not a complete secret scanner: it does not catch, for
example, `password = "..."` lines (`c2 security secrets` does).

## Settings

The hooks run without C2, so they read **Git config**, not the C2 settings
(`CONVENTIONAL_COMMITS` and `LARGE_FILE_THRESHOLD_MB` do not affect them):

| Git setting | Effect |
|-------------|--------|
| `c2.maxFileSizeMB` | Size limit for `pre-commit` (default 10) |
| `c2.preCommitCommand` | Command to run before a commit, e.g. `make lint`; failing blocks it |
| `c2.conventionalCommits` | `true` makes `commit-msg` require `type(scope): text` |
| `c2.prePushCommand` | Command to run before a push, e.g. `make test`; failing blocks it |

```bash
git config c2.prePushCommand "make test"
```

Installed hooks carry a `managed-by: c2` marker so C2 can tell them apart from
your own. Skip hooks once with `git commit --no-verify` or `git push --no-verify`.
If you installed them before the checks existed, run `c2 hooks install --all` again.

## c2 hooks status

```bash
c2 hooks status
```

Read-only. For each template hook, shows whether it is installed (and executable,
and c2-managed), disabled, or not installed. Exit: 0, 8 (not a repo).

## c2 hooks install

```bash
c2 hooks install [NAME | --all]
```

Copies the example hook(s) into `.git/hooks` and marks them executable. A hook
C2 already manages is updated in place; a **different** existing hook is backed
up (`<name>.bak.<time>`) after you confirm — decline and that hook is left alone.
Refused when `HOOKS_ENABLED=false` (exit 2). Exit: 0, 2 (no name/`--all`, or
hooks disabled), 4 (no such template), 7 (declined a backup in `--direct` only;
normally it just skips), 8 (not a repo). `--dry-run` writes nothing.

## c2 hooks manage

```bash
c2 hooks manage enable|disable|remove|show <NAME>
```

- **show** — print the hook (installed or disabled).
- **disable** — rename it to `<name>.disabled` so Git stops running it.
- **enable** — rename it back.
- **remove** — delete it after confirmation, keeping a `<name>.removed.<time>`
  backup.

Exit: 0, 2 (missing/unknown action or missing name), 4 (hook not installed), 7
(declined a remove), 8 (not a repo). `--dry-run` / `--yes` as elsewhere.

## Tests

`tests/hooks/test_hooks.sh`: status (none installed); install dry-run (no file) /
pre-commit (file + executable + marker) / re-install no-op / `--all` / unknown→4;
status shows managed; manage show / disable (renames) / enable / already-enabled /
missing→4; remove decline→7, `--yes` deletes + keeps a backup, show-removed→4;
no-action→2, unknown-action→2; installing over a user hook backs it up;
`HOOKS_ENABLED=false` refuses with exit 2.

`tests/hooks/test_hook_templates.sh`: what each hook blocks, warns about and
accepts, using real commits and pushes to a local bare remote.
