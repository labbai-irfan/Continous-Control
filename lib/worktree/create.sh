#!/usr/bin/env bash
# ==============================================================================
# C2 — worktree group | c2 worktree create <path> [branch] | --new-branch NAME
# Router: c2 worktree create  ->  c2_worktree_create
#
# Checks out a branch in a second folder so two branches can be worked on at
# once. With a branch name, checks out that existing branch; with --new-branch,
# creates a new branch (optionally from a start point). A branch can only be
# checked out in one worktree at a time (Git enforces this).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_worktree_create_help() {
    cat <<'HELP'
Usage:
  c2 worktree create <path> [branch]
  c2 worktree create <path> --new-branch NAME [start]

Check out a branch in a second folder, so you can work on two branches
at the same time.

Options:
  -b, --new-branch NAME  Create branch NAME for the new worktree
  -h, --help             Show this help

Examples:
  c2 worktree create ../hotfix hotfix/crash
  c2 worktree create ../experiment --new-branch experiment main

Warnings:
  None. A branch can only be checked out in one worktree at a time.
HELP
}

c2_worktree_create() {
    local new_branch=""
    local -a positional=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -b | --new-branch) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--new-branch needs a name." "Run: c2 worktree create --help"
                new_branch="$1"; shift ;;
            --new-branch=*) new_branch="${1#--new-branch=}"; shift ;;
            -h | --help) c2_worktree_create_help; return 0 ;;
            --) shift; positional+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 worktree create --help" ;;
            *) positional+=("$1"); shift ;;
        esac
    done

    local path="${positional[0]:-}" second="${positional[1]:-}"
    [[ -n "$path" ]] || c2_die "$E_USAGE" "Give a path for the new worktree." \
        "Use: c2 worktree create <path> [branch]"
    ((${#positional[@]} <= 2)) || c2_die "$E_USAGE" "Unexpected argument: ${positional[2]}" "Run: c2 worktree create --help"

    c2_require_repo
    [[ -e "$path" ]] && c2_die "$E_VALIDATION" "Path already exists: $path" \
        "" "Choose a folder that does not exist yet."

    local -a gargs=(worktree add)
    local label=""
    if [[ -n "$new_branch" ]]; then
        c2_validate_branch_name "$new_branch"
        c2_branch_exists "$new_branch" && c2_die "$E_VALIDATION" "A branch named '$new_branch' already exists." \
            "" "Check it out without --new-branch:  c2 worktree create $path $new_branch"
        gargs+=(-b "$new_branch" "$path")
        [[ -n "$second" ]] && gargs+=("$second")
        label="$new_branch (new)"
    else
        [[ -n "$second" ]] || c2_die "$E_USAGE" "Name the branch to check out, or use --new-branch NAME." \
            "Use: c2 worktree create $path <branch>"
        git rev-parse -q --verify "$second" >/dev/null 2>&1 ||
            c2_die "$E_VALIDATION" "No such branch: $second" "" "Create it here instead:  c2 worktree create $path --new-branch $second"
        gargs+=("$path" "$second")
        label="$second"
    fi

    c2_section "Create worktree"
    c2_kv "Path" "$path"
    c2_kv "Branch" "$label"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git ${gargs[*]}"
        return 0
    fi

    local rc=0
    c2_git_try "${gargs[@]}" || rc=$?
    if ((rc != 0)); then
        c2_die "$E_GIT" "Could not create the worktree (git exit $rc)." \
            "" "A branch can be checked out in only one worktree at a time; see the message above."
    fi
    c2_success "Created worktree at $path.  Open that folder to work on '$label'."
}
