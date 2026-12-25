# C2 merge

The `merge` group brings one branch's commits into another and helps you through
conflicts. Shipped: **merge**, **conflicts**, **continue**, **abort**. Bare
`c2 merge <branch>` runs the merge; `c2 merge` with no branch shows usage. All
local — no network, no Git-config change.

## c2 merge

```bash
c2 merge <branch> [--no-ff | --ff-only | --squash]
```

Merges `<branch>` into the current branch. The incoming commits are listed
first, and on a terminal it asks before merging. `--no-ff` always makes a merge
commit; `--ff-only` merges only if it is a fast-forward; `--squash` stages all
the changes as one (then run `c2 commit`). If the branch is already contained,
it does nothing and says so.

On conflicts it **stops** (exit 8) and prints the next steps — it never
auto-resolves or aborts for you. A `--ff-only` that is not a fast-forward is a
different outcome (exit 5): no merge is started.

Exit: 0; 2 (no branch, merging into itself, or bad usage); 4 (no such branch);
5 (merge failed / `--ff-only` not possible); 7 (declined); 8 (not a repo, an
operation already in progress, or conflicts to resolve). `--dry-run` shows the
command and starts nothing.

## c2 merge conflicts

```bash
c2 merge conflicts [--list | --tool]
```

Lists the files that have conflicts and how many conflict blocks each has. On a
terminal it then goes through them one by one. For each file you can:

- **keep mine** or **keep theirs**,
- **edit the file** in your editor. It counts as solved only when no conflict
  marks are left,
- show both versions, skip the file, or stop.

At the end it offers to finish the merge. It also works for a rebase,
cherry-pick, revert or stash that stopped on conflicts.

- "Mine" is always your own work. In a rebase, Git's own words "ours" and
  "theirs" mean the opposite.
- In a text file, keeping one side only decides the places that clash. Other
  changes from both sides stay. Binary files, links and files that are new on
  both sides are taken whole.
- If one side deleted the file, keeping that side deletes it. The menu says so.
- If you already edited the file, it asks before replacing your edits.
- To bring a solved conflict back before you finish: `git checkout -m -- <file>`.
- Conflicts in submodules are listed, but must be solved with Git.

`--list` only lists, as do `--yes`, `--dry-run` and running without a terminal.
`--tool` opens your configured merge tool (`git mergetool`).

Exit: 0, 2 (bad usage), 8 (not a repo). If you finish the operation from here, the
exit code is that of the finishing command.

## c2 merge continue

```bash
c2 merge continue [--no-edit]
```

Completes a merge once you have resolved and **staged** the conflicted files. It
never opens an editor (uses the default merge message), and refuses while any
conflict remains. Exit: 0, 5 (the commit failed), 8 (no merge in progress, or
conflicts still unresolved).

## c2 merge abort

```bash
c2 merge abort
```

Cancels an in-progress merge and restores the state from before it started.
**Destructive** — resolutions made so far are lost — so it confirms first. Exit:
0, 7 (declined), 8 (no merge in progress). `--dry-run` / `--yes` behave as
everywhere.

## Tests

`tests/merge/test_conflict_guide.sh`: the step-by-step guide.

`tests/merge/test_merge.sh` (29): unknown branch→4; merge-into-self→2;
fast-forward merge; nothing-to-merge; `--ff-only` non-fast-forward→5; dry-run
starts nothing; a full conflict → `conflicts` lists the file → `continue` refuses
while unresolved → resolve+stage → `continue` completes; `continue`/`abort` with
no merge→8; `abort` decline→7, `--yes` restores the pre-merge file; `conflicts`
with none says so.
