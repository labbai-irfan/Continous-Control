# How to Write a C2 Module: Beginner Guide

This guide explains how a command file (a "module") like `lib/staging/stage.sh` fits into C2, what you can reuse from `lib/core`, and how to build every other module the same way.

Read it once from top to bottom, then keep **section 4 (toolbox)** and **section 7 (template)** open while you code.

---

## 1. The big picture

C2 is built like a restaurant:

| Part | File(s) | Role |
|------|---------|------|
| Front door | `bin/c2` | Finds the project and starts `c2.sh` |
| Waiter | `c2.sh` (router) | Reads what you typed (`c2 stage src/`) and calls the right function |
| Kitchen stations | `lib/<group>/<action>.sh` (modules) | Each does ONE job (stage, commit, push, ...) |
| Shared tools | `lib/core/*.sh` | Knives and pans every station uses: colors, prompts, confirmations, running git, errors |
| Support libraries | `lib/<group>/<name>.sh` (not in router) | Reusable code for several commands in a group — load with `c2_load_module <group> <name>` |

**Example support library:** `lib/changes/files.sh` holds changed-file lists.  
`c2 status` and staging (`stage`, `unstage`, …) both load it. It is **not** its own menu command.

When you type `c2 stage src/app.js`:

```
c2.sh
 ├─ source lib/core/common.sh        ← loads ALL core tools
 ├─ c2_bootstrap                     ← settings, colors, error handling
 ├─ source lib/staging/stage.sh      ← loads YOUR file
 └─ c2_staging_stage src/app.js      ← calls YOUR function with the arguments
```

Three important facts follow from this:

1. **Your file only defines functions.** It never runs anything by itself. The router calls your function.
2. **The core tools are already loaded** when your function runs. You never `source` core files yourself.
3. **The function name must be exact:** `c2_<group>_<action>`. For `lib/staging/stage.sh` that's `c2_staging_stage`. The router looks for that name; `stage_changes` will never be called.

---

## 2. What must exist before a module works

| Needed | Status | Notes |
|--------|--------|-------|
| `lib/core/*.sh` | ✅ done | The toolbox. See section 4. |
| `c2.sh` (router) | ✅ done | The entry point and router ship today, so `c2 stage` runs. |
| `bin/c2` (launcher) | ✅ done | Lets you type `c2` from any folder. |
| Your module | ✏️ per command | e.g. `lib/staging/stage.sh` (shipped) |

**The router ships**, so a finished module runs as `c2 <group> <action>`. Section 8 also shows how to exercise a module directly while you are still writing it.

---

## 3. The rules every module follows

1. **Header comment block** at the top. It already exists in every skeleton; keep it.
2. **Library guard:** stop if someone runs the file directly instead of sourcing it.
3. **Main function** named `c2_<group>_<action>`, which receives the user's arguments in `"$@"`.
4. **Help function** named `c2_<group>_<action>_help`. The router calls it for `--help`.
5. **Arguments first, questions second.** `c2 stage src/` must work with no questions asked. Ask only when something required is missing, which is what happens when the menu runs the command.
6. **No menus inside a module.** The main menu (in `c2.sh`) already lets the user pick "Staging → stage". A module does one job.
7. **Use core tools, not raw `echo`, `read` and `git`.** That gives you colors, `--dry-run`, `--yes`, logging and readable errors for free.
8. **Exit with the standard codes** (section 6), never random numbers.

---

## 4. The toolbox: what you can use

Everything below is already loaded when your function runs.

### Output (`ui.sh`, `logger.sh`)

| Instead of… | Use | Result |
|-------------|-----|--------|
| `echo "=== Stage Changes ==="` | `c2_section "Stage changes"` | Colored title + line |
| `echo "✓ Done"` | `c2_success "Done"` | Green ✔ Done |
| `echo "Note: ..."` | `c2_info "..."` | Blue ℹ |
| `echo "Careful: ..."` | `c2_warn "..."` | Yellow ⚠ |
| `echo "✗ Failed"` (not fatal) | `c2_error "..."` | Red ✖ |
| aligned `Key: value` lines | `c2_kv "Branch" "$branch"` | `  Branch      main` |
| progress | `c2_step 2 5 "Staging"` | `[2/5] Staging` |
| a table | `c2_table $'NAME\tSIZE' $'a.txt\t3 KB'` | Aligned columns |
| check lines in reports | `c2_status ok "Git installed" "2.55"` | ✔ / ⚠ / ✖ line |

### Input (`ui.sh`, `confirmation.sh`)

| Instead of… | Use |
|-------------|-----|
| `printf "Enter file: "; read file` | `c2_prompt file "File path"` |
| asking only when no argument was given | `c2_prompt_required file "File path" "${1:-}"` |
| a numbered `case` menu | `c2_menu choice "Title" "Option A" "Option B"`, then `choice` is 1, 2 or 0 |
| `read -p "Sure? (y/n)"` | `if c2_confirm "Stage all changes?"; then ...` |
| "yes or stop" | `c2_confirm_or_cancel "Continue?"` |
| before deleting or discarding | `c2_confirm_destructive "Changes will be lost." "git restore -- $file"` |
| before force/irreversible | `c2_confirm_force "Commits will be lost." "git reset --hard HEAD~1"` |

### Running Git (`git.sh`)

| Instead of… | Use | When |
|-------------|-----|------|
| `git add .` then `if [ $? -eq 0 ]` | `c2_git add -A` | **Changes** something. Dies with a clear error if git fails. Prints instead of running in `--dry-run`. |
| `git merge x` where failure is normal (conflicts) | `if ! c2_git_try merge x; then ...` | Changes something; **you** handle the failure |
| `git status --short` | `c2_git_read status --short` | **Only reads**: always runs, even in `--dry-run` |
| capture output | `c2_git_capture diff --cached --stat`, then `$C2_CMD_STDOUT` | Read-only, output in variables |

> **Rule of thumb:** does it change the repo? Use `c2_git`. Does it only look? Use `c2_git_read`.

### Questions about the repository (`common.sh`)

| Question | Use |
|----------|-----|
| Am I in a repo? | `if c2_is_git_repo; then` |
| Current branch? | `branch="$(c2_current_branch)"` |
| Any uncommitted changes? | `if c2_is_dirty; then` |
| Anything staged? | `if ! git diff --cached --quiet; then` |
| Ahead/behind remote? | `read -r ahead behind <<<"$(c2_ahead_behind)"` |
| Merge/rebase in progress? | `op="$(c2_operation_in_progress)"` |
| Branch exists? | `if c2_branch_exists "$name"; then` |

### Guards that stop with a good message (`validation.sh`)

Put these at the **start** of your function:

| Guard | Stops when |
|-------|-----------|
| `c2_require_repo` | Not inside a Git repo (prints the "requires a Git repository" help) |
| `c2_require_commits` | Repo has no commits yet |
| `c2_require_branch` | HEAD is detached |
| `c2_require_no_operation` | A merge/rebase/cherry-pick is half-finished |
| `c2_require_clean_worktree` | There are uncommitted changes |
| `c2_require_arg "File" "$file"` | A required value is empty |
| `c2_validate_branch_name "$name"` | Invalid branch name |
| `c2_require_command git-lfs "brew install git-lfs"` | A tool isn't installed |

### Stopping on purpose (`errors.sh`)

```bash
c2_die "$E_VALIDATION" "File does not exist: $file" "" "Check the path and try again."
```
Prints `ERROR: ...` plus the extra lines, then exits with that code.

### Settings you can read (`config/defaults.conf`)

`$DEFAULT_REMOTE`, `$DEFAULT_BASE_BRANCH`, `$HISTORY_LIMIT`, `$AUTO_FETCH`, `$CONVENTIONAL_COMMITS`, ... (all listed in `config/defaults.conf`). Booleans: `if c2_is_true "$AUTO_FETCH"; then`.

---

## 5. Your `stage.sh`, reviewed

Your function works as a stand-alone script. Here's what changes to make it a C2 module. Your file is unchanged; this is only a comparison.

| Your code | Problem | C2 way |
|-----------|---------|--------|
| `stage_changes()` | The router looks for `c2_staging_stage`, so this is never called | Rename to `c2_staging_stage` |
| Menu 1/2/3/4 inside the function | `c2 stage src/` can't work: it always asks. The main menu already picked "stage". | Take paths from `"$@"`. No paths → ask "Stage all changes?" |
| No repo check | Outside a repo you get git's raw `fatal:` message | `c2_require_repo` first |
| `git add .` | Stages only the **current folder** and below, not the whole repo when you're in a subfolder | `c2_git add -A` (whole repo) |
| `git add ...` then `if [ $? -eq 0 ]` | C2 runs with `set -e`: if git fails, the script stops **before** the `if`, so your ✗ message never shows | `c2_git add ...` handles the failure for you |
| `[ -f "$file" ]` check | Fails for a **deleted** file, which you also need to stage | Let git decide: `c2_git add -- "$file"` gives a clear error |
| `read stage_choice` | Without `-r`, backslashes are lost; no end-of-input handling | `c2_prompt` / `c2_menu` |
| `echo "✓ ..."` / `echo "✗ ..."` | No colors, ✓ breaks on some terminals, errors go to the wrong stream | `c2_success` / `c2_die` |
| No "nothing to stage" check | Runs `git add` for nothing | `if ! c2_is_dirty; then c2_info "Nothing to stage."; return 0; fi` |
| No help function | `c2 stage --help` shows nothing | Add `c2_staging_stage_help` |
| Final `git diff --cached --stat` | ✅ good idea | Keep it, as `c2_git_read diff --cached --stat` |

---

## 6. Exit codes

Use the names; they're already defined.

| Code | Name | Use when |
|-----:|------|----------|
| 0 | `E_SUCCESS` | Worked (or nothing to do) |
| 1 | `E_GENERAL` | Unexpected problem |
| 2 | `E_USAGE` | Wrong/missing arguments |
| 3 | `E_DEPENDENCY` | Tool not installed |
| 4 | `E_VALIDATION` | Bad input (name, path, URL) |
| 5 | `E_GIT` | A git command failed |
| 6 | `E_GITHUB` | A gh command failed |
| 7 | `E_CANCELLED` | User said no |
| 8 | `E_REPO_STATE` | Repo in wrong state (no repo, dirty, merge in progress) |

`return 0` = success. Errors: `c2_die "$E_..." "message"`.

---

## 7. The module template

Copy this into any skeleton file **below the existing comment block** and fill in the `TODO`s.

```bash
# ---- 1. Library guard: refuse to run directly -------------------------------
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library; run it through c2." >&2
    exit 2
fi

# ---- 2. Help ----------------------------------------------------------------
c2_GROUP_ACTION_help() {
    cat <<EOF
Usage: c2 TODO-command [options] [args]

TODO: one or two sentences describing what it does.

Options:
  --example       TODO: what this option does
  -h, --help      Show this help

Examples:
  c2 TODO-example

Warnings:
  TODO: or "None."
EOF
}

# ---- 3. Main function -------------------------------------------------------
c2_GROUP_ACTION() {
    # 3a. Local variables (always `local` inside functions)
    local flag_example="false"
    local -a items=()

    # 3b. Read arguments
    while (($# > 0)); do
        case "$1" in
            --example) flag_example="true" ;;
            --) shift; items+=("$@"); break ;;
            -*) c2_die "$E_USAGE" "Unknown option: $1" "Run: c2 TODO-command --help" ;;
            *) items+=("$1") ;;
        esac
        shift
    done

    # 3c. Guards
    c2_require_repo

    # 3d. Nothing to do?
    # if ...; then c2_info "Nothing to do."; return 0; fi

    # 3e. Ask only for what's missing / confirm risky steps
    # c2_confirm_or_cancel "Do the thing?"

    # 3f. Do the work
    # c2_git TODO ...

    # 3g. Report
    c2_success "TODO: done message"
}
```

Replace `GROUP_ACTION` with the real name, for example `staging_stage`, `branches_create` or `recovery_cherry_pick` (hyphens become underscores).

### Template filled in for `stage`

A reference so you can see every piece in use. Compare it with yours and write your own version.

```bash
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library; run it through c2." >&2
    exit 2
fi

c2_staging_stage_help() {
    cat <<EOF
Usage: c2 stage [paths...] [--all] [--patch]

Stage changes for the next commit.

Options:
  --all        Stage every change in the repository (default when no paths)
  --patch      Choose pieces of changes interactively (git add -p)
  -h, --help   Show this help

Examples:
  c2 stage                 # asks, then stages everything
  c2 stage src/app.js      # stage one file
  c2 stage src/ docs/      # stage folders
  c2 stage --patch         # pick hunks interactively

Warnings:
  None. Staging does not change your files.
EOF
}

c2_staging_stage() {
    local all="false" patch="false"
    local -a paths=()

    while (($# > 0)); do
        case "$1" in
            --all) all="true" ;;
            --patch | -p) patch="true" ;;
            --) shift; paths+=("$@"); break ;;
            -*) c2_die "$E_USAGE" "Unknown option: $1" "Run: c2 stage --help" ;;
            *) paths+=("$1") ;;
        esac
        shift
    done

    c2_require_repo

    if ! c2_is_dirty; then
        c2_info "Nothing to stage. Working tree is clean."
        return 0
    fi

    if [[ "$patch" == "true" ]]; then
        if ! c2_is_interactive; then
            c2_die "$E_USAGE" "--patch needs an interactive terminal."
        fi
        c2_git add -p -- "${paths[@]}"
    elif ((${#paths[@]} > 0)); then
        c2_git add -- "${paths[@]}"
    else
        c2_section "Changes"
        c2_git_read status --short
        if [[ "$all" != "true" ]]; then
            c2_confirm_or_cancel "Stage all changes?"
        fi
        c2_git add -A
    fi

    c2_section "Staged"
    c2_git_read diff --cached --stat
    c2_success "Changes staged."
}
```

---

## 8. Testing a module before it is on the router list

The router refuses an action until it is in `C2_IMPLEMENTED_ACTIONS` (`lib/core/router.sh`). Until then, call the function directly.

Make a playground repo once:

```bash
mkdir -p ~/c2-playground && cd ~/c2-playground
git init -q && echo hi > a.txt && git add a.txt && git commit -qm first
echo change >> a.txt && echo new > b.txt
```

Save this helper in `~/.bashrc` (adjust the path if you rename the folder):

```bash
c2try() {   # usage: c2try <group> <action> [args...]
    local root="$HOME/c2"
    bash -c 'set -Eeuo pipefail
             source "$0/lib/core/common.sh"; c2_bootstrap
             c2_load_module "$1" "$2"
             fn="$(c2_module_function "$1" "$2")"; shift 2
             "$fn" "$@"' "$root" "$@"
}
```

Then, from inside the playground:

```bash
c2try staging stage                 # asks, then stages all
c2try staging stage a.txt           # stages one file
DRY_RUN=true c2try staging stage    # shows what WOULD run, changes nothing
c2try staging stage --nonsense      # should print a usage error (exit 2)
echo $?                             # check the exit code
```

Once the action is on the list, these become `c2 stage`, `c2 stage a.txt`, `c2 --dry-run stage`.

---

## 9. Checklist for every new module

- [ ] Function named `c2_<group>_<action>` (hyphens → underscores)
- [ ] Library guard at the top
- [ ] `_help` function with Usage, description, Options, Examples, Warnings
- [ ] Works with arguments and **no questions**
- [ ] Asks only for missing required values (`c2_prompt_required`)
- [ ] Starts with the right guard(s) (`c2_require_repo`, ...)
- [ ] Changing commands use `c2_git`; reading commands use `c2_git_read`
- [ ] Risky steps use the right confirmation level
- [ ] "Nothing to do" case returns 0 with a message
- [ ] Tested: normal, `--help`, bad option, `DRY_RUN=true`, answering "n"
- [ ] `bash -n lib/<group>/<action>.sh` shows no errors

---

## 10. Going further

**Suggested order** (easy → hard, see ROADMAP.md):
`staging/diff` → `repository/status` → `branches/list` → `commits/commit` → `branches/create` → `sync/push` → ...

**Reusing another module** (for example, a workflow that stages):

```bash
c2_load_module staging stage
c2_staging_stage --all
```

Never copy code between modules. If two modules need the same helper, it belongs in `lib/core`.

**Which confirmation?**

| The command… | Use |
|--------------|-----|
| only reads | none |
| changes something easy to undo (stage, commit, create branch) | `c2_confirm` (or none) |
| can lose uncommitted work or delete things (restore, clean, branch -d, stash drop) | `c2_confirm_destructive` |
| can lose commits or rewrites shared history (reset --hard, force push, branch -D) | `c2_confirm_force` |

**Where to look things up:**
- What each module should do: the comment block inside its file.
- Exact git commands and rules: `BLUEPRINT.md` section 5.
- Bash traps that cause sudden exits: `BLUEPRINT.md` section 11.

---

## Writing your own command wrapper (`lib/core/git.sh`, `lib/core/github.sh`)

Under `set -e` (which C2 uses), a bare `cmd; local status=$?` stops the shell on the first line when `cmd` fails, so the second line never runs. A wrapper that wants to print a friendly error must catch the failure on the same line:

```bash
local status=0
c2_run git "$@" || status=$?
```

`c2_git`, `c2_gh` and `c2_run_or_die` already do this. Copy the pattern if you add another wrapper that reports its own error.

Where the wrappers live: `command.sh` (generic: `c2_run`, `c2_run_read`, `c2_capture`), `git.sh` (`c2_git*`), `github.sh` (`c2_gh*`).
