# Workflows

A workflow is a guided, multi-step command. Six are built in, and you can
[define your own](#user-defined-workflows-c2-run).

| Workflow | What it does |
|----------|--------------|
| [`c2 save`](#c2-save) | Stage and commit in one step |
| [`c2 doctor`](#c2-doctor) | Health check of C2 and the project |
| [`c2 sync`](#c2-sync) | Pull, then push |
| [`c2 feature`](#c2-feature) | Start a feature branch from the base |
| [`c2 release`](#c2-release) | Tag a release and optionally publish the tag |
| [`c2 workflow cleanup`](#c2-workflow-cleanup) | Prune remotes, delete merged branches, run maintenance |

## The workflow contract

A built-in workflow is a thin orchestrator over operations that already exist.
Before one ships, it must define each of these, and `c2 save` below is the
reference that satisfies them:

| Dimension | What it must state |
|-----------|--------------------|
| Intention | The one outcome the user wants ("save my work") |
| Preconditions | What must be true first (inside a repo, has commits, no operation in progress) and the exit code when it is not |
| Required inputs | What it needs (e.g. a commit message) and where they come from (flag, prompt, or error) |
| Operations invoked | The **operation functions** it calls — never raw `git`, never a second copy of an operation |
| Interactive behavior | What it guides when prompting is allowed (`c2_interaction_may_prompt`) |
| Non-interactive behavior | What it does under `--direct`, `--yes`, or no terminal — it must never hang; a missing required input is an error that names the flag |
| Confirmations | Which steps are destructive and go through `c2_confirm_destructive` / `c2_confirm_force` |
| Failure & cancellation | Stop on the first failure, leave the repository in a recoverable state, and return the documented exit code (declined = 7) |
| Verification & reporting | Confirm the effect happened (e.g. HEAD moved) and report it |
| Recovery guidance | On stopping, print the next command the user should run |

**The reuse rule.** A workflow calls operation functions — `c2_staging_stage`,
`c2_commits_commit`, `c2_sync_pull`, `c2_sync_push` — and never shells
out to `git` or re-implements an operation. This keeps validation, safety and
error handling in one place. It is enforced for commit by
`tests/commits/test_commits.sh` (`test_one_commit_implementation`), which fails
if any module other than `lib/commits/commit.sh` runs `git commit` or if `save`
grows a fallback.

**Interaction mode.** A workflow decides *style* with the shared resolver
(`c2_interaction_may_prompt`), not by re-checking the terminal; it never uses
the mode to grant permission for a dangerous step (that always stays with the
confirmation helpers, which look at `--yes`). See
[preferences.md](commands/preferences.md).

## `c2 save`

```bash
c2 save [-m MESSAGE] [--allow-secrets]
c2 workflow save [-m MESSAGE]
```

"Save my work": prepare the changes and commit them.

### Steps

1. Check that you are inside a Git repository (otherwise exit 8 with hints).
2. If there is nothing to save, say so and stop (exit 0).
3. **Prepare the changes** (`c2 stage`):
   - with a terminal: the interactive guide asks what to include;
   - without a terminal, or with `--yes`: everything is prepared (`c2 stage --all`).
4. **Look for passwords and keys** in what you added. If something is found, `save` asks on a terminal; without one, or with `--yes`, it stops (exit 4). `--allow-secrets` skips this check.
5. **Commit message.** `-m` if given; otherwise you are prompted. Without a terminal and without `-m`, `save` stops with a usage error (exit 2). An empty answer cancels (exit 7).
6. Commit the prepared changes with [`c2 commit`](commands.md) (the same code `c2 commit -m` runs). A failing Git hook exits 5 and leaves the changes staged.
7. Show the new commit, its files, and how to take it back (`c2 undo`).

### What gets confirmed

Preparing and committing are easy to undo, so `save` does not ask extra questions beyond the staging guide and the message, unless it finds what looks like a password or key. `--yes` skips the guide, but not that question.

### Dry run

`c2 --dry-run save -m "msg"` prints the Git commands instead of running them, and changes nothing.

### Examples

```bash
c2 save
c2 save -m "WIP: login form"
c2 --yes save -m "automated save"
```

### Exit codes

| Code | When |
|------|------|
| 0 | Saved, or nothing to save |
| 2 | Unknown option, or no message without a terminal |
| 4 | Something looks like a password or key, and it could not ask |
| 5 | The Git commit failed |
| 7 | Cancelled (empty message, or cancelled in the guide) |
| 8 | Not a Git repository |

## `c2 doctor`

A read-only health check of C2 and the project. It has its own page: [commands/doctor.md](commands/doctor.md).

## `c2 sync`

```bash
c2 sync [remote] [branch] [--rebase | --merge | --ff-only] [--no-push]
```

Bring your current branch level with its remote: **pull** the remote's commits
in, then **push** yours. It is a thin orchestrator — it calls `c2 pull` then
`c2 push` and reimplements neither — so the same safety rules apply.

- Authorizes the network **once** (confirm, or `--yes`; no terminal and no
  `--yes` exits 2), then runs the steps without re-prompting.
- Pull follows the [`SYNC_STRATEGY`](configuration.md) setting, fast-forward only
  unless you change it; `--rebase`/`--merge`/`--ff-only` override it. A diverged
  branch or a conflict **stops before push** with that operation's guidance —
  nothing is force-pushed or auto-aborted.
- A branch that is on no remote yet: on a terminal, C2 offers to publish it.
  Otherwise it exits 8 and shows the command.
- Never force-pushes; `--no-push` pulls only. Never changes Git config.

Exit codes mirror `pull`/`push`: 0 synced; 2 no terminal and no `--yes`; 7
declined; 8 not a repo / detached / no upstream / diverged; 4/5 remote or Git
errors. Tests: `tests/workflows/test_sync.sh`.

## `c2 feature`

```bash
c2 feature [name] [--base B] [--no-switch]
```

Start a feature branch from the base branch. The name is normalized —
`"Login Page"` becomes `feature/login-page`; a name that already contains a `/`
(e.g. `fix/crash`) is kept as-is. It reuses `c2 branch create`, so the name is
validated and an existing branch is refused. `--base` chooses the start point
(default `DEFAULT_BASE_BRANCH`); `--no-switch` creates it but stays put. No
network call, no Git-config change.

Exit codes mirror `branch create`: 0 created; 2 missing name without a terminal;
4 invalid/duplicate name or base not found; 8 not a repo. Tests:
`tests/workflows/test_feature.sh`.

## `c2 release`

```bash
c2 workflow release [version] [--draft]     # shortcut: c2 release
```

Prepares a release by composing existing operations — it reimplements no Git.
Steps: require a **clean working tree** and at least one commit; decide the
`version` (the argument, or a suggested next version — the latest plain `vX.Y.Z` tag
with its patch bumped, ignoring pre-releases such as `v1.0.0-rc1`, `v0.1.0` if none — prompted on a terminal, required
explicitly otherwise); run `RELEASE_CHECK_COMMAND` if configured; create an
annotated tag via `c2 tag create`; then offer to publish it via `c2 tag push`.

`RELEASE_CHECK_COMMAND` is shown and **confirmed before it runs**, because it is an
arbitrary shell command. It comes from [your C2 settings](configuration.md),
never from a project's `.c2/config`. A non-zero check blocks the
release before anything is tagged. Publishing asks first; nothing is pushed
without a yes (or `--yes`).

Once the tag is published, C2 offers a **GitHub release** when you are on a
terminal, `gh` is logged in and the remote is GitHub. `--draft` creates a draft
release, with generated notes, and checks for `gh` before tagging. `--yes` alone
never creates a GitHub release.

Exit codes: 0; 2 (no version and no terminal); 4 (invalid/duplicate version, or
a failed check); 5 (publish failed — the tag still exists locally); 6 (the GitHub release failed — the tag stays published); 7 (declined
the check); 8 (not a repo, no commits, a dirty tree, or an operation in
progress). Tests: `tests/workflows/test_release_cleanup.sh`.

## `c2 workflow cleanup`

```bash
c2 workflow cleanup [--base B]
```

Tidies stale Git state, composing existing operations: prune remote-tracking
refs for deleted branches (`c2 fetch --prune`, which authorizes the network
itself; skipped with no remote), delete local branches already merged into the
base (`c2 branch cleanup`, which confirms once and never removes the base,
current or protected branches), prune stale worktree entries, and run
`git maintenance` when available. Every deletion still asks first; a declined or
unauthorized step is skipped and the rest continue. `--base` sets the merge base
(default `DEFAULT_BASE_BRANCH`); `--dry-run` shows the plan and changes nothing.

Exit codes: 0; 2 (bad usage); 4 (base not found); 8 (not a repo or an operation
in progress). Tests: `tests/workflows/test_release_cleanup.sh`.

## User-defined workflows (`c2 run`)

Beyond the built-in workflows, you can define your own: a file of C2 commands
run in order, in `.c2/workflows/<name>` (project) or
`${XDG_CONFIG_HOME:-$HOME/.config}/c2/workflows/<name>` (global). See
[commands/run.md](commands/run.md). Steps run in order. Read-only steps
(`status`, `info`, `diff`, `doctor`, `log`, `reflog`, `search`) always run; steps
that change the repository (`stage`, `unstage`, `commit`, `save`) are confirmed
once for the whole workflow; destructive and network steps are refused. C2 validates every step before running
any, stops at the first failure with resume guidance, and `--dry-run` prints the
plan without running it. There is no scripting language and no `eval`; each step
is dispatched as a normal `c2` command, so it can only do what you could by hand.
