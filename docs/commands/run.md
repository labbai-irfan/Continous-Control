# C2 run

## Command

```bash
c2 run [NAME]
```

**`c2 run`** executes a **user-defined workflow**: a plain file listing C2
commands, one per line, run in order. With no `NAME` it lists the workflows you
can run.

This is the v1 engine — **sequential only**. There is no scripting language, no
conditionals, no editor, and no `eval`: each line is split into words and
dispatched as an ordinary `c2` command, which re-applies that command's own
allow-list, confirmations and `--dry-run`. A workflow can therefore only do what
you could already do by hand, one command at a time.

## Definition files

A `NAME` is looked up in two places; the first match wins:

| Location | Scope |
|----------|-------|
| `<repo>/.c2/workflows/<name>` | Project-local (committable with the repo) |
| `${XDG_CONFIG_HOME:-$HOME/.config}/c2/workflows/<name>` | Global (this machine) |

### Format

- One step per line. Blank lines and lines beginning with `#` are ignored.
- A step is a C2 command and simple, **unquoted** arguments, e.g. `diff --stat`.
  Arguments are split on whitespace; there is no quoting in v1, so keep steps
  simple (a step that needs a message with spaces is not a good fit yet).

### Allowed operations

Two tiers are allowed; anything else makes the whole workflow fail validation
**before any step runs** (so a disallowed step never runs even partway).

**Read-only (always allowed):**

```
status   info   diff   doctor   log   reflog   search
```

**Changes (allowed, but authorized once):**

```
stage   unstage   commit   save
```

C2 shows the steps of a workflow before it runs them. If a workflow contains any
changing step, C2 asks **once** before running and then runs every step without
prompting again. For a workflow that comes with the repository
(`.c2/workflows/`) the default answer is **No**: read the steps first. Without a terminal, pass `--yes` **before** the command
(`c2 --yes run NAME`); otherwise it refuses with exit 2 and changes nothing.
Destructive or network operations (`restore`, `reset`, `push`, `merge`,
`rebase`, …) are still **not** allowed in a workflow.

Because there is no quoting (see Format), a step's commit message must be a
single token: `commit -m wip` works, `commit -m "work in progress"` does not.

## Behavior

- **Validate first:** every step is checked before any step runs. An unknown
  operation or a malformed definition stops with exit 4 and nothing executes.
- **Sequential, stop on failure:** steps run top to bottom; the first step that
  returns non-zero stops the workflow, which exits with that step's code and
  prints how to resume (`c2 run <name>`).
- **Dry run:** `c2 --dry-run run NAME` prints the numbered step plan and runs
  nothing.
- Global flags (`-v`, `-q`, `--no-color`, `--interactive`, `--direct`) pass
  through to each step.

## Exit codes

| Code | When |
|------|------|
| 0 | All steps ran, or the plan was listed / dry-run printed |
| 2 | Bad arguments; no workflow named `NAME`; or a changing workflow with no terminal and no `--yes` |
| 4 | The definition uses an operation not allowed in a workflow |
| 7 | A changing workflow's confirmation was declined |
| *step's code* | A step failed; the workflow exits with that step's exit code (e.g. 5, 8) |

## Example

`.c2/workflows/review`:

```
# quick review before saving
status
diff --stat
```

```bash
c2 run                 # lists: review
c2 run review          # status, then diff --stat
c2 --dry-run run review
```

## Tests

`tests/workflows/test_run.sh`: valid read-only run, listing (project + global),
unknown workflow, disallowed-operation rejection (e.g. `push`), dry-run prints
nothing-run, a failing step stops with its exit code, a project definition
winning over a same-named global one, and the mutating tier — a changing
workflow refuses without `--yes` (exit 2, no commit), runs and commits with
`--yes`, its dry-run changes nothing, and a disallowed step is caught in
validation before any earlier changing step runs.
