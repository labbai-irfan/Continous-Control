#!/usr/bin/env bash
# ==============================================================================
# C2 — workflows group | c2 run NAME  (user-defined workflow runner)
# Router: c2 run NAME  ->  c2_workflows_run
#
# Runs a named, user-defined workflow: a plain file listing C2 commands, one per
# line, run in order. This is the v1 engine — SEQUENTIAL only. There is no
# scripting language, no conditionals, no editor, and no `eval`: each line is
# split into words and dispatched as a normal `c2` command (which re-checks its
# own allow-list, confirmations and dry-run), so a workflow can only do what the
# user could already do by hand.
#
# DEFINITION FILES (first match wins)
#   <repo>/.c2/workflows/<name>                         project-local
#   ${XDG_CONFIG_HOME:-$HOME/.config}/c2/workflows/<name>   global (this machine)
#
# FORMAT
#   - one step per line; blank lines and lines starting with # are ignored
#   - a step is a C2 command and simple arguments, e.g.  diff --stat
#   - no quoting: arguments are split on whitespace (keep steps simple)
#
# SAFETY
#   - Only approved operations may appear in a step: a read-only tier (always
#     allowed) and a changes tier (stage/unstage/commit/save). Destructive or
#     network operations are never allowed in a workflow.
#   - A workflow containing any changing step is authorized ONCE before it runs
#     (a prompt, or --yes; no terminal and no --yes exits 2). The authorization
#     is then passed to each step so they do not prompt again.
#   - All steps are validated before any step runs.
#   - Execution stops at the first step that fails, and prints how to resume.
#   - --dry-run prints the planned steps and runs nothing.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then exit 2; fi

# Operations a workflow step may invoke. Read-only ops are always allowed; the
# changes tier is allowed but authorizes the whole workflow once (see above).
# Anything not listed here (restore, reset, push, merge, rebase, ...) is refused.
_C2_RUN_READONLY="status info diff doctor log reflog search"
_C2_RUN_MUTATING="stage unstage commit save"

_c2_run_user_dir() {
    printf '%s' "${XDG_CONFIG_HOME:-${HOME:-}/.config}/c2/workflows"
}

# Print the definition file for NAME (project beats global), or return 1.
_c2_run_find() {
    local name="$1" root="" f=""
    root="$(c2_repo_root)"
    if [[ -n "$root" && -f "$root/.c2/workflows/$name" ]]; then
        printf '%s' "$root/.c2/workflows/$name"
        return 0
    fi
    f="$(_c2_run_user_dir)/$name"
    if [[ -f "$f" ]]; then
        printf '%s' "$f"
        return 0
    fi
    return 1
}

# List available workflow names from both locations, deduped.
_c2_run_list_names() {
    local root="" d=""
    root="$(c2_repo_root)"
    {
        if [[ -n "$root" && -d "$root/.c2/workflows" ]]; then
            ls -1 "$root/.c2/workflows" 2>/dev/null || true
        fi
        d="$(_c2_run_user_dir)"
        if [[ -d "$d" ]]; then
            ls -1 "$d" 2>/dev/null || true
        fi
    } | grep -v '^[[:space:]]*$' | sort -u || true
}

# Echo "read" or "mutate" for an allowed op; echo nothing for a disallowed one.
_c2_run_classify() {
    local w=""
    for w in $_C2_RUN_READONLY; do [[ "$w" == "$1" ]] && { printf 'read'; return 0; }; done
    for w in $_C2_RUN_MUTATING; do [[ "$w" == "$1" ]] && { printf 'mutate'; return 0; }; done
    return 0
}

c2_workflows_run_help() {
    cat <<'HELP'
Usage:
  c2 run [NAME]

Run a user-defined workflow: a file of C2 commands, one per line, run in order.

With no NAME, lists the workflows you can run.

Definition files (first match wins):
  <repo>/.c2/workflows/<name>                           project-local
  ${XDG_CONFIG_HOME:-$HOME/.config}/c2/workflows/<name>  global (this machine)

Format:
  One step per line. Blank lines and lines starting with # are ignored.
  A step is a C2 command and simple, unquoted arguments, e.g.  diff --stat

Allowed operations:
  read-only (always):   status, info, diff, doctor, log, reflog, search
  changes (ask once):   stage, unstage, commit, save
  (destructive/network ops like reset, push, merge, rebase are not allowed.)

Behavior:
  All steps are checked before any run. If a workflow changes the repository it
  shows the steps and asks once before running (or pass --yes before the command; no terminal and no
  --yes exits 2). Execution stops at the first failing step and tells you how to
  resume. --dry-run prints the steps and runs nothing.
  No quoting: a commit message must be a single word, e.g.  commit -m wip

Example (.c2/workflows/review):
  # quick review before saving
  status
  diff --stat

  c2 run review
  c2 --dry-run run review
HELP
}

c2_workflows_run() {
    local name=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                c2_workflows_run_help
                return 0
                ;;
            --)
                shift
                [[ $# -gt 0 ]] && name="$1"
                break
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 run --help"
                ;;
            *)
                if [[ -z "$name" ]]; then
                    name="$1"
                else
                    c2_die "$E_USAGE" "Run one workflow at a time: unexpected '$1'." \
                        "Run: c2 run --help"
                fi
                shift
                ;;
        esac
    done

    # No name: list what is available.
    if [[ -z "$name" ]]; then
        local names="" n=""
        names="$(_c2_run_list_names)"
        c2_section "Workflows you can run"
        if [[ -z "$names" ]]; then
            c2_info "No workflows found."
            c2_info "Create one: add step lines to .c2/workflows/<name> (project)"
            c2_info "or $(_c2_run_user_dir)/<name> (global)."
            return 0
        fi
        while IFS= read -r n; do
            [[ -n "$n" ]] && printf '  %s\n' "$n"
        done <<<"$names"
        c2_info "Run one with: c2 run <name>"
        return 0
    fi

    if [[ "$name" == */* || "$name" == .* ]]; then
        c2_die "$E_USAGE" "A workflow name has no folder in it: $name" "" "List workflows: c2 run"
    fi
    local file=""
    if ! file="$(_c2_run_find "$name")"; then
        c2_die "$E_USAGE" "No workflow named '$name'." \
            "" "List workflows: c2 run"
    fi

    # A project workflow may come from whoever wrote the repository.
    local from_project=false global_file=""
    global_file="$(_c2_run_user_dir)/$name"
    if [[ "$file" != "$global_file" ]]; then
        from_project=true
        local dir="${file%/*}"
        if [[ -L "$file" || -L "$dir" || -L "${dir%/*}" ]]; then
            c2_die "$E_VALIDATION" "This workflow is a symbolic link, so C2 will not read it: $file"
        fi
        if [[ -f "$global_file" ]]; then
            c2_warn "This repository has its own workflow '$name'. It is used instead of yours in $global_file."
        fi
    fi

    # Parse and validate every step before running any of them.
    local -a steps=() words=()
    local line="" lineno=0 first="" kind="" has_mutating=false
    while IFS= read -r line || [[ -n "$line" ]]; do
        lineno=$((lineno + 1))
        line="${line%$'\r'}"
        line="${line#"${line%%[![:space:]]*}"}" # strip leading whitespace
        [[ -z "$line" || "${line:0:1}" == "#" ]] && continue
        read -ra words <<<"$line"
        first="${words[0]}"
        kind="$(_c2_run_classify "$first")"
        if [[ -z "$kind" ]]; then
            c2_display_escape "$first"
            first="$C2_DISPLAY_OUT"
            c2_die "$E_VALIDATION" \
                "Workflow '$name' uses an operation not allowed in a workflow: $first" \
                "  at $file:$lineno" \
                "" "Allowed read-only: $_C2_RUN_READONLY" \
                "Allowed changes:   $_C2_RUN_MUTATING"
        fi
        [[ "$kind" == "mutate" ]] && has_mutating=true
        steps+=("$line")
    done <"$file"

    if ((${#steps[@]} == 0)); then
        c2_info "Workflow '$name' has no steps to run."
        return 0
    fi

    c2_section "Workflow: $name"
    c2_kv "File" "$file"

    local i=0
    local -a shown=()
    for ((i = 0; i < ${#steps[@]}; i++)); do
        c2_display_escape "${steps[$i]}"
        shown+=("$C2_DISPLAY_OUT")
    done
    if c2_is_dry_run; then
        for ((i = 0; i < ${#steps[@]}; i++)); do
            c2_info "[dry-run] step $((i + 1))/${#steps[@]}: c2 ${shown[$i]}"
        done
        [[ "$has_mutating" == true ]] && c2_info "[dry-run] This workflow changes the repository; it would ask once (or need --yes)."
        c2_info "[dry-run] Nothing was run."
        return 0
    fi

    # A changing workflow is authorized once; that authorization is then passed
    # to each step (so none of them prompts again).
    local authorized=false
    if [[ "$has_mutating" == true ]]; then
        for ((i = 0; i < ${#steps[@]}; i++)); do
            printf '  %s. c2 %s\n' "$((i + 1))" "${shown[$i]}"
        done
        if c2_interaction_may_prompt; then
            if [[ "$from_project" == true ]]; then
                c2_warn "These steps come from the repository, not from you."
            fi
            c2_confirm_or_cancel "This workflow changes your repository. Run all ${#steps[@]} step(s) now?" \
                "$([[ "$from_project" == true ]] && echo N || echo Y)"
            authorized=true
        elif c2_is_true "${ASSUME_YES:-false}"; then
            authorized=true
        else
            c2_die "$E_USAGE" "Workflow '$name' changes the repository, and there is no terminal to confirm." \
                "" "Re-run allowing it (the flag goes before the command):  c2 --yes run $name"
        fi
    fi

    local rc=0
    for ((i = 0; i < ${#steps[@]}; i++)); do
        c2_step "$((i + 1))" "${#steps[@]}" "c2 ${shown[$i]}"
        read -ra words <<<"${steps[$i]}"
        local -a cmd=("$BASH" "$C2_ROOT/c2.sh")
        ((${#C2_GLOBAL_FLAG_ARGS[@]})) && cmd+=("${C2_GLOBAL_FLAG_ARGS[@]}")
        [[ "$authorized" == true ]] && cmd+=(--yes)
        cmd+=("${words[@]}")
        rc=0
        "${cmd[@]}" || rc=$?
        if ((rc != 0)); then
            c2_die "$rc" \
                "Workflow '$name' stopped at step $((i + 1)): c2 ${shown[$i]} (exit $rc)" \
                "" "Fix the problem, then run it again: c2 run $name"
        fi
    done

    c2_success "Workflow '$name' finished (${#steps[@]} steps)."
}
