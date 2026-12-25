# C2 tag

The `tag` group marks points in history (usually releases). Shipped: **list**,
**create**, **delete**, **push**. Alias: `c2 tag` ≡ `c2 tags`; bare `c2 tag` runs
`list`. Tag names follow the same rules Git enforces for branches.

## c2 tag list

```bash
c2 tag list [pattern]
```

Read-only. Lists tags newest first (by creation date) with their date and, for
annotated tags, the message subject. A shell-glob `pattern` filters by name
(e.g. `"v1.*"`). Exit: 0, 8 (not a repo).

## c2 tag create

```bash
c2 tag create <name> [ref] [-m MSG] [-l | --lightweight] [-s | --sign]
```

Creates a tag on `HEAD`, or on `ref` (a branch, tag or commit). Tags are
**annotated** by default and carry a message: pass `-m`, or answer the prompt on
a terminal; with no terminal and no `-m`, C2 asks you to pass `-m` or
`--lightweight`. `--lightweight` makes a bare name with no message; `--sign`
makes a GPG-signed tag. Refuses an invalid or duplicate name, and a repo with no
commits. Exit: 0, 2 (missing name / message required), 4 (invalid name, duplicate,
or unknown ref), 7 (empty message at the prompt), 8 (not a repo / no commits).

Publish a tag with `c2 tag push`.

## c2 tag delete

```bash
c2 tag delete <name> [--remote | --remote=REMOTE]
```

Deletes a tag locally, after confirmation. `--remote` (or `--remote=REMOTE`)
also removes it from the remote — the same confirmation authorizes the network
delete, so with no terminal pass `--yes`. Prints how to recreate it. Exit: 0, 2
(missing name), 4 (no such tag, or unknown remote — then nothing is deleted), 5 (remote delete failed), 7 (declined), 8 (not a
repo).

> Deleting a published tag breaks anyone who relies on it.

## c2 tag push

```bash
c2 tag push [name | --all] [remote]
```

Publishes one tag (as an explicit `refs/tags/<name>` refspec — never a branch) or
every tag with `--all`, to `remote` (default: `DEFAULT_REMOTE`, i.e. `origin`).
It contacts the network, so it asks first; with no terminal or in `--direct`
mode pass `--yes`. Never force-pushes and never changes Git config. Exit: 0, 2
(no tag named and no `--all`, or no terminal to authorize), 4 (no such tag or
unknown remote), 5 (push failed), 8 (not a repo / no remotes).

## Tests

`tests/tags/test_tags.sh` (38): empty list; create annotated / duplicate→4 /
invalid-name / lightweight / no-`-m`-no-TTY→2 / at-a-ref / bad-ref→4 /
no-commits→8; list + pattern + bare-group default; dry-run create & delete make
no change; delete decline→7 / with `--yes` / missing→4; push no-remotes→8 /
no-`--yes`-no-TTY→2 / one tag / unknown→4 / `--all`; delete `--remote` removes it
locally and on a local bare remote.
