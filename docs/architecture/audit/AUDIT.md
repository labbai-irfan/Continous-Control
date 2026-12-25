# C2 architecture audit — bucket list

> **Historical.** Written when 18 actions were built; most items below are done
> since. For the current state see [ROADMAP.md](../../../ROADMAP.md) and
> [CHECKLIST.md](../../../CHECKLIST.md).

Code-verified snapshot of the repository as it exists. Verified against the
code itself (router allow-list, handler functions, test files, renderers), not
against the other docs. Read-only report; it changes no command behavior. The
phased build plan is in [ROADMAP.md](../../../ROADMAP.md).

> This file replaces the earlier audit whose §§1-9 had gone stale
> (they described a pre-stabilization state the code no longer matches).

---

## 1. Done — shipped with a real handler + on router allow-list (18 actions)

`C2_IMPLEMENTED_ACTIONS` (`lib/core/router.sh:179-188`) and matching handlers:

| Command | File:handler |
|---|---|
| `c2 init` | `lib/init/init.sh:47` |
| `c2 config` | `lib/config/config.sh:75` |
| `c2 git-config show/get/set/unset/list` | `lib/git-config/{show,get,set,unset,list}.sh` |
| `c2 clone` | `lib/repository/clone.sh:43` (engine `lib/clone/`) |
| `c2 git-init` (`repository init`) | `lib/repository/init.sh:112` |
| `c2 status` | `lib/repository/status.sh:92` (engine `lib/status/`, `lib/changes/`) |
| `c2 info` | `lib/repository/info.sh:106` (engine `lib/info/`) |
| `c2 stage/unstage/restore/diff` | `lib/staging/*.sh` |
| `c2 commit` | `lib/commits/commit.sh:64` |
| `c2 save` | `lib/workflows/save.sh:36` (calls `c2_commits_commit`, no raw-git fallback) |
| `c2 doctor` | `lib/workflows/doctor.sh:245` (engine `lib/doctor/`) |

Zero broken wiring: every allow-list entry has a live handler.

## 2. Pending — skeleton only (76 files, `--help` works, body refused)

Every action in these groups is help-text only and blocked by the allow-list
with "Command not implemented yet": `branches`, `remotes`, `sync` (fetch/pull/push),
`merge`, `rebase`, `stash`, `history`, `recovery`, `tags`, `worktree`,
`submodules`, `lfs`, `hooks`, `security`, `maintenance`, `github` (all),
plus `commits amend/history/show` and `workflows sync/feature/release/cleanup`.
Build order is laid out in `ROADMAP.md` Phases 4-9 (recommended next slice:
`sync` = fetch → pull → push, which unblocks `workflows sync`).

## 3. Needs more work — shipped but with a gap

- **`repository/doctor` declared, file missing.** `C2_GROUP_ACTIONS[repository]`
  (`router.sh:71`) lists `doctor`, but there is no `lib/repository/doctor.sh`.
  Not allow-listed so it never dispatches — but it is a dangling declaration.
  Fix: drop `doctor` from that group list (the real command is `c2 doctor` →
  `workflows/doctor`), or add the file.
- **`c2 restore` has zero tests** — the one shipped *destructive* command with no
  coverage (`lib/staging/restore.sh`). Add a test: answer "no" → exit 7, nothing
  changed; `--dry-run` changes nothing.
- **`--json` asymmetry.** Only `status`, `info`, `doctor` emit JSON. `git-config
  list/show` and `config` are the obvious candidates; either add `--json` or
  document why only report commands expose it.

## 4. UI not perfect — inconsistent rendering

- **Three report commands, three heading styles.** `info` uses `c2_section` for
  every subsection (`lib/info/render.sh`); `status` uses a private
  `_c2_status_heading` with no rule; `doctor` hand-rolls headers with raw
  `printf '%s%s%s' "$C_BOLD"`. Pick one shared heading helper and apply to all.
- **`info` prints two rules back-to-back** — `c2_section "C2 INFO"` immediately
  followed by `c2_section "Repository"` (`lib/info/render.sh:38-40`).
- **`git-config list` diverges from `show` inside one group.** `list.sh` emits raw
  `printf '%-7s %s=%s'` with no section header and does not use `c2_table`, while
  `show.sh` uses `c2_section` + `c2_kv`. A scope/name/value table is exactly what
  `c2_table` is for.

## 5. Bad / fragile logic

- **Fragile Git-error string parsing.** "not a repo" is detected by grepping
  Git's English output `[[ "$msg" == *"not a git repository"* ]]`
  (`lib/status/collect.sh:48`, `lib/info/collect.sh:102`). `LC_ALL=C` mitigates
  locale but it still depends on wording — and it is duplicated (see 7d).
- **Unreachable error fallback** — `lib/detectors/common.sh:157`:
  `c2_load_module detectors "$mod" 2>/dev/null || { …; continue; }`.
  `c2_load_module` calls `c2_die` (exits) on a missing file; it never returns
  non-zero, so the `|| continue` is dead and a truly missing detector would abort
  the whole command. Latent only because all 20 detector files exist.
- **Bare capture under `errexit`** — `before="$(git diff --cached)"`
  (`lib/staging/common.sh:214,216`) is not `local` and not guarded with `|| rc=$?`;
  a `git diff` failure aborts the function. Theoretical in a validated repo, but
  inconsistent with the careful `|| rc=$?` style elsewhere (`commit.sh:132`).
- **External `tr` for lowercasing** — `lib/detectors/common.sh:170,173` forks
  `tr` twice per call where Bash 4.2 (the stated minimum) has `${x,,}` + `//`.

## 6. Waste / dead code

- **~76 skeleton files = roughly half the `lib` tree** (`grep -rl "PLANNED, NOT
  IMPLEMENTED"`). Deliberate scaffolding, but track it as debt; do not mistake it
  for coverage.
- **Copy-paste headers that misdescribe the file.** The skeleton template was
  pasted verbatim, so e.g. `lib/branches/list.sh:36-45` (a read-only lister)
  carries sync/push guidance ("No upstream: suggest `c2 push --set-upstream`")
  identical to `lib/sync/push.sh`. Rewrite each skeleton's header when its command
  is implemented.
- **Dead UI/progress API.** No callers: `c2_table` (`ui.sh:513`), `c2_step`
  (`ui.sh:479`), and the whole determinate-progress set `c2_progress_bar`,
  `c2_progress_bar_line`, `c2_progress_step`, `c2_loader_bar_run`
  (`lib/core/progress.sh`). Only indeterminate `c2_progress_bar_run` is reached.
  Keep `c2_table` (needed for the §4 fix); the determinate-bar feature is
  speculative — delete or defer.
- **7 skip-stub test files** assert nothing (`# C2_TEST_SKIP; exit 0`):
  `tests/{branches,sync,merge,github,recovery,remotes,rebase}/test_*.sh`. Correct
  (they map to unbuilt groups) but they are not coverage.

## 7. Connection / duplication — not using shared components

- **a. `repository/init.sh:165-172` bypasses `c2_git`** — raw `git init -b` /
  `git init` / `git -C … checkout -b` with a hand-rolled `[dry-run]` branch, the
  only implemented mutating command not routed through the Git wrapper (which
  already gives dry-run, logging, E_GIT handling).
- **b. Staged-file count duplicated** — `git diff --cached --name-only | grep -c .`
  at `lib/staging/common.sh:244` and `unstage.sh:209`, though `lib/changes/files.sh`
  already computes `_C2_CHANGES_N_STAGED` (and `common.sh:43` loads it).
- **c. Read-only git reads bypass `c2_git_read`** in `commits/commit.sh`
  (`:58,60,132,145,150`) and across `lib/staging/*`. Internal inconsistency:
  `info/collect.sh` uses `c2_git_read rev-parse…` while `status/collect.sh:46`
  runs the identical command raw.
- **d. Repo-identity probe duplicated** — the ~15-line `git rev-parse
  --absolute-git-dir --is-bare-repository --is-inside-work-tree` + "not a repo"
  detection appears in both `status/collect.sh:46-54` and `info/collect.sh:98-123`.
  Belongs in one `lib/core/common.sh` helper beside `c2_is_git_repo`.
- **e. Spinner vs progress plumbing duplicated** — `c2_spinner_*`
  (`lib/core/spinner.sh:88-148`) and `c2_progress_bar_*` (`progress.sh:123-176`)
  share a line-for-line copy of the background-loop + `-- cmd` arg parser; only the
  animation differs.

## 8. Docs out of sync (verified against code)

- **User docs are fine** — `docs/commands.md`, `docs/workflows.md` match the code
  (commit/save described correctly). Conservative: only shipped commands listed.
- **This file replaced a stale audit** — the old §§1-9 described a
  pre-stabilization state (save "commits via raw git", `declare -F` fallback,
  "info/save have no tests", "no CI config found"), all contradicted by the code.
  For the record: `.github/workflows/tests.yml` **does** exist (CI runs the suite
  on push/PR).
- **`MODULE-GUIDE.md` §2** claims `c2.sh` and `bin/c2` are "not yet" built — both
  exist and ship. Update the status table.
- **`docs/architecture/audit/ROADMAP.md`** Phase-0 to-dos ("make `c2 commit` the
  only commit path", "add info/save tests") are **done** but still written as open.
- **Incomplete per-command doc pages** — `docs/commands/` has pages for config,
  doctor, git-config, info, init, status only; `commit`, `save`, `stage`, `unstage`,
  `restore`, `diff`, `git-init` have overview-table entries but no detail page.

## 9. Confirmed healthy (not issues)

Core layer (`git.sh`, `command.sh`, `confirmation.sh`, `changes/files.sh`) is
well built: classic bash pitfalls largely avoided (no `local x=$(...)` exit
masking, SIGPIPE dodged via `awk` not `| head` at `validation.sh:458`, no `eval`
of config/messages, confirmations do not hang on EOF). Menus (`c2_menu`, `0`=back)
are consistent. JSON→stdout / prompts→stderr routing is correct.
Hyphen→underscore module mapping lines up for every current action (fragile only
for *future* hyphenated names).

---

## Suggested priority order (highest value first)

1. Add a test for `c2 restore` (§3) — riskiest untested command.
2. Fix dangling `repository/doctor` declaration (§3).
3. Route `repository/init.sh` through `c2_git` (§7a).
4. Collapse the duplicated repo-identity probe + staged-count into shared
   `lib/core` / `lib/changes` helpers (§7b, §7d).
5. Unify the three report-heading styles and fix `git-config list` rendering (§4).
6. Fix / delete the dead `|| continue` in `detectors/common.sh:157` (§5).
7. Refresh the other stale docs — `MODULE-GUIDE.md` §2,
   `docs/architecture/audit/ROADMAP.md` Phase 0 (§8).
8. (Ongoing) implement pending groups per ROADMAP, starting with `sync` (§2).
