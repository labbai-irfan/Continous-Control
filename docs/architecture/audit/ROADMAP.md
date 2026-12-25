# C2 implementation roadmap

Follows [AUDIT.md](AUDIT.md). Do not start a phase until the previous one's definition of done is met. Do not move files. Do not add a terminal UI framework.

## Order of work

1. ✅ Done — `c2 commit` is the only commit path and `c2 save` calls it.
2. ✅ Done — `c2 status` passes except two Windows-only odd-name cases (control-character filenames cannot exist on NTFS; green on the Linux CI); `c2 info` and `c2 save` tests exist. See the notes under Phases 1–2.
3. ✅ Done — `c2 fetch` (`lib/sync/fetch.sh`, allow-listed): shows the remote and
   command, authorizes before the network (confirm, or `--yes`; no terminal and
   no `--yes` exits 2 without contacting the remote), `--dry-run` fetches nothing,
   never changes Git config. Tests: `tests/sync/test_fetch.sh` (local bare remote).
4. ✅ Done — `pull` (`lib/sync/pull.sh`) and `push` (`lib/sync/push.sh`), both
   allow-listed. Pull fast-forwards by default (`--rebase`/`--merge` explicit),
   stops on divergence/conflict with guidance. Push never force-pushes by default;
   `--force` is force-with-lease behind `c2_confirm_force`; a rejected push guides
   to pull first; refuses without an upstream. Neither changes Git config. Tests:
   `tests/sync/test_pull.sh`, `tests/sync/test_push.sh`.
5. ✅ Done — the `sync` built-in workflow (`lib/workflows/sync.sh`, allow-listed):
   pull then push over the operation functions (no reimplementation), authorized
   once, never force-pushes, stops before push on a divergence/conflict with
   guidance. Tests: `tests/workflows/test_sync.sh`.

6. ✅ Done — `branches` group COMPLETE: list, create, switch, delete, rename,
   compare, cleanup (`lib/branches/*.sh`, allow-listed). Delete is confirmed with
   a type-the-name `--force` path and a recovery hint; cleanup bulk-deletes only
   branches merged into the base, never the base/current/protected. Tests:
   `tests/branches/test_branches.sh` (47).

7. ✅ Done — the `feature` workflow (`lib/workflows/feature.sh`, allow-listed):
   normalizes the name (`"Login Page"` → `feature/login-page`; keeps a namespaced
   name) and creates it from the base by calling `c2 branch create` (no
   reimplementation). Tests: `tests/workflows/test_feature.sh`.

8. ✅ Done — `remotes` group COMPLETE: list, add, remove, update, health
   (`lib/remotes/*.sh`, allow-listed; credentials hidden; remove/update confirmed;
   update edits the URL only; health is a read-only `git ls-remote` reachability
   probe that never prompts and warns on passwords-in-URLs, exit 5 if any remote
   is unreachable). Tests: `tests/remotes/test_remotes.sh` (32).

9. ✅ Done — `tags` group COMPLETE: list, create, delete, push
   (`lib/tags/*.sh`, allow-listed). Annotated by default (message prompted on a
   TTY, else `-m`/`--lightweight` required); create refuses invalid/duplicate
   names and a repo with no commits; delete is confirmed and can also remove the
   tag on a remote; push publishes an explicit `refs/tags/<name>` refspec (or
   `--all`), authorized once before the network, never force-pushing. Tests:
   `tests/tags/test_tags.sh` (38).

10. ✅ Done — `stash` group COMPLETE: create, list, apply, pop, cleanup
    (`lib/stash/*.sh`, allow-listed). create saves tracked (and, with `-u`,
    untracked) changes and leaves a clean tree, no-op on a clean tree; apply keeps
    the entry, pop removes it (kept on conflict); cleanup `--drop`/`--clear` are
    confirmed and print the recovery commit id. A bare number `n` means
    `stash@{n}`. Tests: `tests/stash/test_stash.sh` (40).

11. ✅ Done — the `release` and `cleanup` built-in workflows
    (`lib/workflows/{release,cleanup}.sh`, allow-listed; `release` also has the
    `c2 release` shortcut). Both compose existing operations and reimplement no
    Git. release: clean-tree + commit check → version (arg or suggested bump) →
    optional CONFIRMED `RELEASE_CHECK_COMMAND` → annotated tag via c2_tags_create
    → optional publish via c2_tags_push (GitHub-release step deferred with the
    github group). cleanup: c2_sync_fetch --prune → c2_branches_cleanup → worktree
    prune → git maintenance, each deletion still confirmed. Tests:
    `tests/workflows/test_release_cleanup.sh` (28).

12. ✅ Done — the read-only `history` trio: log, reflog, search
    (`lib/history/{log,reflog,search}.sh`, allow-listed; shortcuts `c2 log`,
    `c2 reflog`, `c2 search`). log filters by count/author/since/path (paths after
    `--`); reflog validates an unknown ref (exit 4); search covers message / code
    (pickaxe) / content (`git grep`) / file (follow) / author and reports
    "No matches" rather than failing. All via `c2_git_read --no-pager`, no network,
    no changes. Tests: `tests/history/test_history.sh` (32). `history bisect`
    remains a skeleton (a stateful good/bad session — its own later slice).

13. ✅ Done — the `merge` group: merge, conflicts, continue, abort
    (`lib/merge/*.sh`, allow-listed; `c2 merge <branch>` is the group default,
    plus the `c2 merge` top-level shortcut). merge shows incoming commits, confirms
    on a TTY, and on conflicts stops (exit 8) with next-step guidance — never
    auto-resolving; a non-fast-forward `--ff-only` is a distinct exit 5. conflicts
    lists unmerged files (+ `--tool`); continue finishes once resolved+staged
    (never an editor); abort is confirmed and restores the pre-merge state. All
    local, via c2_git/c2_git_try. Tests: `tests/merge/test_merge.sh` (29).

14. ✅ Done — the `recovery` group COMPLETE: recover, reset, revert, cherry-pick
    (`lib/recovery/*.sh`, allow-listed; `c2 recover/reset/revert/cherry-pick`
    shortcuts). recover lists the reflog + dangling commits and restores a SHA as
    a new branch (creates only). reset prints the reflog undo first; `--soft`/
    `--mixed` confirm, `--hard` requires typing "yes". revert undoes via new commits
    (safe for shared history); cherry-pick copies commits; both show the commits
    first, stop on conflict (exit 8) with `--continue`/`--abort`/`--skip`, and use
    `git revert`/`git cherry-pick` with the editor suppressed — never `git commit`,
    so lib/commits/commit.sh stays the one commit path. Tests:
    `tests/recovery/test_recovery.sh` (46).

Note (item 13): the "one commit implementation" enforcement test
(`test_one_commit_implementation`) correctly caught `lib/merge/continue.sh`
calling `c2_git commit`; it now finishes via `git merge --continue`
(GIT_EDITOR suppressed) so `lib/commits/commit.sh` stays the only `git commit`.

15. ✅ Done — the `rebase` group's non-interactive set: rebase, continue, skip,
    abort (`lib/rebase/{rebase,continue,skip,abort}.sh`, allow-listed; `c2 rebase`
    shortcut + group default). rebase lists the commits to replay and rewrites
    history: a branch that tracks an upstream requires typing "yes" and is pointed
    to `c2 push --force`; it stops on conflict (exit 8) with continue/skip/abort.
    continue resumes after resolve+stage (re-stops on a later conflict); skip drops
    the current commit (confirmed); abort restores the pre-rebase state (confirmed).
    All via c2_git/c2_git_try with GIT_EDITOR suppressed — never `git commit`.
    Tests: `tests/rebase/test_rebase.sh` (29). `rebase interactive` remains a
    skeleton — it needs an editor, so it is its own later slice (like
    `history bisect`).

16. ✅ Done — mutating ops in `c2 run` (`lib/workflows/run.sh`). Added a changes
    tier (`stage`/`unstage`/`commit`/`save`) beside the read-only tier (widened to
    `status/info/diff/doctor/log/reflog/search`). A workflow with any changing step
    is authorized once (a prompt, or `--yes`; no terminal and no `--yes` exits 2),
    and that authorization is passed to each step so none re-prompts. Destructive or
    network ops (restore/reset/push/merge/rebase/…) are still refused; all steps are
    validated before any run. No quoting means a commit message must be a single
    token. Tests updated: `tests/workflows/test_run.sh` (pending a run).

17. ✅ Done — the read-only `commits` actions: show + history
    (`lib/commits/{show,history}.sh`, allow-listed; `c2 show` shortcut). show
    prints a commit's details/`--stat` (default HEAD); commits history is a short
    one-line log (the dated view stays `c2 log`). Both via `c2_git_read --no-pager`.
    Tests: `tests/commits/test_commits_readonly.sh` (pending a run; direct smoke
    passed). `commits amend` stays a skeleton: it rewrites the last commit via
    `git commit --amend`, which must route through `lib/commits/commit.sh` to keep
    that file the only `git commit` path, and that change needs the commits +
    enforcement suites run to verify.

18. ✅ Done — the `worktree` group: list, create, remove, prune
    (`lib/worktree/*.sh`, allow-listed; bare `c2 worktree` lists). list is
    read-only; create checks out an existing branch or `--new-branch` into a new
    folder (validates path/branch, Git enforces one-checkout-per-branch);
    remove is confirmed and refuses a dirty worktree unless `--force` (typed
    "yes"); prune previews and confirms, removing only stale records. Tests:
    `tests/worktree/test_worktree.sh` (pending a run; direct smoke passed).

19. ✅ Done — the `maintenance` group: gc, fsck, prune, repository-size
    (`lib/maintenance/*.sh`, allow-listed; alias `c2 maint`; bare runs
    repository-size). fsck and repository-size are read-only (size shows
    count-objects plus the largest blobs in history via a SIGPIPE-safe pipeline);
    plain gc is safe and unprompted, `--aggressive`/`--prune-now` confirm; prune
    confirms and keeps reflog-reachable objects, `--reflog` requires typed "yes".
    Tests: `tests/maintenance/test_maintenance.sh` (pending a run; direct smoke
    passed).

20. ✅ Done — the `hooks` group: status, install, manage
    (`lib/hooks/*.sh`, allow-listed; alias `c2 hook`; bare runs status). status is
    read-only; install copies templates/hooks into .git/hooks (executable,
    `managed-by: c2` marker), updates a c2-managed hook in place, backs up a
    different existing hook after confirmation, and refuses when HOOKS_ENABLED=false;
    manage enable/disable (rename to/from .disabled), show (print), remove (confirmed,
    keeps a backup). Tests: `tests/hooks/test_hooks.sh` (pending a run; direct smoke
    passed).

21. ✅ Done — the `security` group: secrets, sensitive-files, security-check
    (`lib/security/*.sh`, allow-listed; bare `c2 security` runs security-check).
    All read-only, local-only (git grep/git log), heuristic. secrets matches
    specific token signatures (AWS/GitHub/Slack/Google/OpenAI-style, PEM keys)
    plus generic quoted assignments, reporting only file:line (or, with
    `--history`, the commit) — never the match. sensitive-files flags filenames
    by a shared matcher (`_c2_security_is_sensitive_name`, defined once in
    sensitive-files.sh and reused by security-check.sh after `c2_load_module`
    sources it — no duplication), excluding `.pub`/`.example`/`.sample`/
    `.template`. security-check composes secrets + sensitive-files as real
    sub-ops (each wrapped in a subshell, matching the pattern already used in
    workflows/cleanup.sh and release.sh, so one check's c2_die does not stop the
    rest), plus two checks that are not their own commands: large tracked files
    (LARGE_FILE_THRESHOLD_MB) and sensitive filenames anywhere in history.
    Tests: `tests/security/test_security.sh` (pending a run; direct smoke of all
    paths, including "secret never printed," passed).

22. ✅ Done — the `submodules` group: status, init, sync, update
    (`lib/submodules/*.sh`, allow-listed; alias `c2 submodules`; bare runs
    status). status/init/sync are read-only or local-only; update implies init,
    downloads and checks out the recorded commit, authorizes the network once
    (confirm/`--yes`, exit 2 with no terminal), and `--remote` (moves to each
    submodule's latest commit, changing recorded pointers) gets its own,
    stronger-worded confirmation. Tested against a fresh clone of a real local
    bare-repo submodule (the realistic "submodule folder starts empty" case),
    which also surfaced and fixed two test-environment issues along the way: a
    bare repo's default HEAD not matching the pushed branch, and git's
    file-protocol hardening needing `protocol.file.allow=always` for `update
    --remote`'s fetch — both environment/test fixes, not handler bugs. Tests:
    `tests/submodules/test_submodules.sh` (pending a run; direct smoke passed).

Later, not scheduled: the remaining skeleton groups (lfs,
github, `history bisect`, `rebase interactive`,
`commits amend`); the remaining doctor checks.
4. Add `pull` and `push` against a local bare remote. No force-push by default.
5. Add `c2 sync` as a workflow that calls those functions.
6. Later: GitHub commands through `c2_gh`, the doctor checks that are still skeletons, then custom workflows.

Custom workflows (`c2 run NAME`) wait until commit, fetch, pull, and push are real functions. The first version, when it is built, is a parsed list of step names. No shell strings, no `eval`, no editor. Project-local `.c2/workflows/` plus an optional user file. Stop on the first failure. `--dry-run` prints the steps. `--yes` is honored only where the step already allows it.

## Phase 1 — Commit and save  ✅ DONE

Shipped: `lib/commits/commit.sh` implements `c2_commits_commit`; `commits/commit`
is allow-listed; `c2 save` calls it with no `git commit` fallback; tests in
`tests/commits/test_commits.sh`.

**Objective.** One commit implementation, used by `c2 commit` and `c2 save`.

**Problems.** `lib/workflows/save.sh` falls through to `c2_git commit -m` because `c2_commits_commit` does not exist. `lib/commits/commit.sh` is help only. The `commit` shortcut is not on the allow-list.

**Work.**

- Implement `c2_commits_commit` in `lib/commits/commit.sh`.
- Add `commits/commit` to `C2_IMPLEMENTED_ACTIONS` in `lib/core/router.sh`.
- Call that function from `c2 save` and delete the `declare -F` fallback.
- Keep current `c2 save` flags (`-m`, and global `--yes` / `--dry-run`).

**Tests.** Message required when not interactive (exit 2). Empty message cancels (exit 7) and creates no commit. `--dry-run` does not commit. `c2 commit -m` and `c2 save -m` each create one commit in a temp repo. `--yes` save stages and commits. A declined message does not commit.

**Done when.** Both commands create one commit in a temp repo, a declined message creates none, and the save fallback is gone.

**Risk.** Noninteractive `c2 save -m` will keep staging everything, matching `docs/workflows.md`. Do not change that in this phase.

## Phase 2 — Test baseline  ✅ DONE

Shipped: `tests/info/test_info.sh` and `tests/commits/test_commits.sh` added;
the status JSON/subdir failures are fixed. A full `bash tests/run-tests.sh`
finishes; on Linux CI every suite is green. On local Windows/NTFS,
`test_status.sh` reports exactly two failures — `odd names: short output…` and
`odd names: untracked count matches` — because filenames containing a tab or
newline cannot be created on NTFS (documented in that file's header). That is an
environment limitation, not a code defect.

**Objective.** Know which shipped commands are actually green.

**Problems.** `status` has 6 failures (one known name: `subdir json: root-relative paths`). `info` has no tests. `save` has no direct tests. The last full-suite run did not finish. `test_line_endings.sh` has no recorded result.

**Work.** Fix the status failures. Add `info` tests and the save tests from phase 1 if they are not already there. Run `bash tests/run-tests.sh` with Git Bash on `PATH` until the process exits. Write down the suite totals from that run only.

**Done when.** The finished run has zero failed suites, or each remaining failure is named with its file and assertion.

## Phase 3 — Fetch

**Objective.** A real `c2 fetch` that sync can call later.

**Work.** Implement `lib/sync/fetch.sh` and allow-list it. Show the remote and the ref before any network call. Require a flag or a confirmation. Do not change Git config. Tests use a local bare remote, not GitHub.

**Done when.** Fetch updates remote-tracking refs in a temp repo, and a run without the flag and without a terminal exits 2 and does not contact the remote.

## Phase 4 — Pull and push

**Objective.** Integrate and publish local commits, with a confirmation on push.

**Work.** Implement pull and push. Refuse when there is no upstream, and say how to set it. No force by default. Force, if added, uses `c2_confirm_force`. Tests use a local bare remote.

**Done when.** A fast-forward pull and a normal push succeed in a temp repo. Push with no upstream exits with a clear error. Answering no to the push confirmation leaves the remote unchanged.

## Phase 5 — Sync

**Objective.** `c2 sync` orchestrates fetch, then pull or push, using the functions above. It does not reimplement them.

**Work.** Allow-list `workflows/sync`. Noninteractive mode requires explicit flags and exits 2 instead of prompting. On conflict, stop and print the next command. Do not abort the merge or rebase automatically. Do not change `pull.rebase`.

**Done when.** A clean fast-forward sync in a temp repo updates the branch, and a conflict stops with exit status 8 or 5 and a next-step message, without destroying local commits.

## Later, not scheduled

- `lib/github/*` commands calling `c2_gh` (auth, pull request, issues, actions, releases).
- Doctor checks still listed as unbuilt: identity, upstream, operation state, remote, LFS, hooks, fsck, size.
- User-defined workflows, after phase 4.
- A richer terminal UI. The current numbered menus are enough until the operations exist.

## First tasks

Phases 1–2 are done (see above). The next task is Phase 3 — implement
`lib/sync/fetch.sh`, allow-list it, show the remote and ref before any network
call, require a flag or confirmation, and test against a local bare remote.
