#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/validation.sh
#
# PURPOSE
#   Shared library used by every command module. Not dispatched from c2.sh directly.
#
# GROUP CONTEXT
#   Shared foundation (not a routed command group).
#
# WHEN EDITING CORE
#   - No business logic for a single command — only reusable primitives.
#   - Mutations: c2_run / c2_git. Reads: c2_run_read / c2_git_read.
#   - See BLUEPRINT.md section 3 (Core API contract).
#
# IMPLEMENTATION STATUS
#   Maintained core file — see inline HOW TO USE comments below.
# ==============================================================================
#
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_VALIDATION_LOADED:-}" ]]; then return 0; fi
_C2_VALIDATION_LOADED=1

# ==============================================================================
# PREDICATES (return 0 = valid, 1 = invalid; print nothing)
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_is_valid_branch_name
#   What:    Checks that a string is a legal local branch name.
#   Why:     Catch typos before Git produces a cryptic error.
#   Args:    $1 - candidate name
#   Returns: 0 if valid, 1 otherwise. Rejects: empty, leading "-" (would be
#            read as an option), "HEAD", "@", and anything
#            `git check-ref-format` rejects (spaces, "..", "~", "^", ":",
#            "?", "*", "[", "\", trailing ".lock" or "/", "@{", ...).
#   Runs:    git check-ref-format refs/heads/<name>
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_valid_branch_name() {
    local name="${1:-}"
    if [[ -z "$name" || "$name" == -* || "$name" == "HEAD" || "$name" == "@" ]]; then
        return 1
    fi
    git check-ref-format "refs/heads/$name" >/dev/null 2>&1
}

# ------------------------------------------------------------------------------
# c2_is_valid_tag_name
#   What:    Checks that a string is a legal tag name.
#   Args:    $1 - candidate name
#   Returns: 0 if valid, 1 otherwise (same rules as branch names).
#   Runs:    git check-ref-format refs/tags/<name>
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_valid_tag_name() {
    local name="${1:-}"
    if [[ -z "$name" || "$name" == -* || "$name" == "HEAD" || "$name" == "@" ]]; then
        return 1
    fi
    git check-ref-format "refs/tags/$name" >/dev/null 2>&1
}

# ------------------------------------------------------------------------------
# c2_is_valid_remote_name
#   What:    Checks that a string is a sensible remote name (origin, upstream).
#   Args:    $1 - candidate name
#   Returns: 0 if it matches ^[A-Za-z0-9][A-Za-z0-9._-]*$, 1 otherwise.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_valid_remote_name() {
    [[ "${1:-}" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]
}

# ------------------------------------------------------------------------------
# c2_is_valid_url
#   What:    Checks that a string is a usable Git remote location.
#   Why:     Reject garbage early, and reject values starting with "-" which
#            Git could interpret as an option (e.g. --upload-pack=...).
#   Args:    $1 - candidate URL or path
#   Returns: 0 for:
#              https://... http://... ssh://... git://... file://...
#              scp-like user@host:path   (git@github.com:owner/repo.git)
#              an existing local directory (e.g. a bare repository)
#            1 otherwise. Other transports (e.g. ext::) are rejected.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_valid_url() {
    local url="${1:-}"
    local re_scheme='^(https?|ssh|git|file)://[^[:space:]]+$'
    local re_scp='^[A-Za-z0-9._-]+@[A-Za-z0-9.-]+:[^[:space:]]+$'

    if [[ -z "$url" || "$url" == -* ]]; then return 1; fi
    if [[ "$url" =~ $re_scheme || "$url" =~ $re_scp ]]; then return 0; fi
    [[ -d "$url" ]]
}

# ------------------------------------------------------------------------------
# c2_is_positive_int
#   What:    Checks for an integer >= 1 without leading zeros.
#   Args:    $1 - candidate
#   Returns: 0 if valid, 1 otherwise.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_positive_int() {
    [[ "${1:-}" =~ ^[1-9][0-9]*$ ]]
}

# ------------------------------------------------------------------------------
# c2_is_valid_semver
#   What:    Checks for a semantic version, optionally prefixed with "v".
#   Why:     Release workflow suggests and checks version tags.
#   Args:    $1 - candidate, e.g. v1.2.3 or 1.2.3-rc.1
#   Returns: 0 if it matches v?MAJOR.MINOR.PATCH[-PRERELEASE], 1 otherwise.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_is_valid_semver() {
    local re='^v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z.-]+)?$'
    [[ "${1:-}" =~ $re ]]
}

# ==============================================================================
# INPUT ENFORCERS (exit on failure)
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_require_arg
#   What:    Exits if a required argument is empty.
#   Args:    $1 - human label (e.g. "Branch name"), $2 - value
#   Returns: 0 if non-empty; otherwise exits E_USAGE.
#   Runs:    Nothing external.
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_require_arg() {
    if [[ -z "${2:-}" ]]; then
        c2_die "$E_USAGE" "Missing required argument: ${1:-value}" \
            "" "Run the command with --help to see its syntax."
    fi
}

# ------------------------------------------------------------------------------
# c2_require_ref_arg
#   What:    Exits when a name would not reach Git as a plain name.
#   Why:     Git allows branches called "--mirror" or "+main". As an argument of
#            git push or git pull, the first is an option (some options run a
#            command) and the second a forced update. A cloned repository can
#            bring such a name with it, as its default branch.
#   Args:    $1 - what it is, e.g. "branch"; $2 - the name
#   Returns: 0, or exits with E_VALIDATION.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_require_ref_arg() {
    if [[ "$2" != [-+]* && "$2" != *:* ]]; then return 0; fi
    c2_display_escape "$2"
    c2_die "$E_VALIDATION" "Refusing to use this $1 name: $C2_DISPLAY_OUT" \
        "" "Git would read it as an option or a forced update, not as a name." \
        "If you did not choose it, be careful with this repository."
}

# ------------------------------------------------------------------------------
# c2_validate_branch_name
#   What:    Exits with an explanation if a branch name is invalid.
#   Args:    $1 - name
#   Returns: 0 if valid; otherwise exits E_VALIDATION.
#   Runs:    git check-ref-format
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_validate_branch_name() {
    if ! c2_is_valid_branch_name "${1:-}"; then
        c2_die "$E_VALIDATION" "Invalid branch name: '${1:-}'" \
            "" "Branch names must not:" \
            "  - be empty, start with '-', or be 'HEAD'" \
            "  - contain spaces or any of: ~ ^ : ? * [ \\" \
            "  - contain '..' or '@{', or end with '/', '.' or '.lock'" \
            "" "Example: feature/login-form"
    fi
}

# ------------------------------------------------------------------------------
# c2_validate_tag_name
#   What:    Exits with an explanation if a tag name is invalid.
#   Args:    $1 - name
#   Returns: 0 if valid; otherwise exits E_VALIDATION.
#   Runs:    git check-ref-format
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_validate_tag_name() {
    if ! c2_is_valid_tag_name "${1:-}"; then
        c2_die "$E_VALIDATION" "Invalid tag name: '${1:-}'" \
            "" "Tag names follow the same rules as branch names." \
            "Example: v1.2.0"
    fi
}

# ------------------------------------------------------------------------------
# c2_validate_remote_name
#   What:    Exits if a remote name is invalid.
#   Args:    $1 - name
#   Returns: 0 if valid; otherwise exits E_VALIDATION.
#   Runs:    Nothing external.
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_validate_remote_name() {
    if ! c2_is_valid_remote_name "${1:-}"; then
        c2_die "$E_VALIDATION" "Invalid remote name: '${1:-}'" \
            "" "Use letters, digits, '.', '_' or '-' (for example: origin, upstream)."
    fi
}

# ------------------------------------------------------------------------------
# c2_validate_url
#   What:    Exits with the accepted formats if a URL is invalid.
#   Args:    $1 - URL or path
#   Returns: 0 if valid; otherwise exits E_VALIDATION.
#   Runs:    Nothing external.
#   Danger:  Terminates the command on failure. The URL is redacted in the
#            message in case it contains credentials.
# ------------------------------------------------------------------------------
c2_validate_url() {
    if ! c2_is_valid_url "${1:-}"; then
        c2_die "$E_VALIDATION" "Invalid repository URL: '$(c2_redact "${1:-}")'" \
            "" "Accepted formats:" \
            "  https://github.com/owner/repo.git" \
            "  git@github.com:owner/repo.git" \
            "  ssh://git@host/owner/repo.git" \
            "  /path/to/existing/repository"
    fi
}

# ------------------------------------------------------------------------------
# c2_validate_positive_int
#   What:    Exits if a value is not a positive integer.
#   Args:    $1 - label (e.g. "--depth"), $2 - value
#   Returns: 0 if valid; otherwise exits E_VALIDATION.
#   Runs:    Nothing external.
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_validate_positive_int() {
    if ! c2_is_positive_int "${2:-}"; then
        c2_die "$E_VALIDATION" "${1:-Value} must be a positive whole number (got '${2:-}')."
    fi
}

# ------------------------------------------------------------------------------
# c2_validate_repo_path
#   What:    Validates a directory path for a repository.
#   Why:     init/clone/worktree must not write into the wrong place.
#   Args:    $1 - path
#            $2 - optional "--new": the path will be created, so it must NOT
#                 exist (or be an empty directory) and its parent must exist
#                 and be writable. Without --new the directory must exist.
#   Returns: 0 if acceptable; otherwise exits E_VALIDATION.
#   Runs:    Nothing external (file tests and a glob only).
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_validate_repo_path() {
    local path="${1:-}" mode="${2:-}" parent
    local -a entries=()

    c2_require_arg "Path" "$path"

    if [[ "$mode" != "--new" ]]; then
        if [[ ! -d "$path" ]]; then
            c2_die "$E_VALIDATION" "Directory does not exist: $path"
        fi
        return 0
    fi

    if [[ -e "$path" && ! -d "$path" ]]; then
        c2_die "$E_VALIDATION" "Path exists and is not a directory: $path"
    fi
    if [[ -d "$path" ]]; then
        # Glob including hidden files; nullglob/dotglob scoped to a subshell.
        mapfile -t entries < <(shopt -s nullglob dotglob; for e in "$path"/*; do printf '%s\n' "$e"; done)
        if ((${#entries[@]} > 0)); then
            c2_die "$E_VALIDATION" "Directory is not empty: $path" \
                "" "Choose a new or empty directory."
        fi
        return 0
    fi

    parent="$(dirname -- "$path")"
    if [[ ! -d "$parent" ]]; then
        c2_die "$E_VALIDATION" "Parent directory does not exist: $parent"
    fi
    if [[ ! -w "$parent" ]]; then
        c2_die "$E_VALIDATION" "Parent directory is not writable: $parent"
    fi
}

# ------------------------------------------------------------------------------
# c2_require_dependencies
#   What:    Exits if any required command (git, awk, sed, ...) is missing.
#   Args:    None.
#   Returns: 0 if all present; otherwise exits E_DEPENDENCY with the list.
#   Runs:    command -v (via c2_missing_dependencies).
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_require_dependencies() {
    local -a missing=()
    mapfile -t missing < <(c2_missing_dependencies)
    if ((${#missing[@]} > 0)); then
        c2_die "$E_DEPENDENCY" "Required commands are missing: ${missing[*]}" \
            "" "Install them with your package manager, then try again."
    fi
}

# ==============================================================================
# REPOSITORY STATE ENFORCERS (exit on failure)
# ==============================================================================

# ------------------------------------------------------------------------------
# c2_require_repo
#   What:    Exits unless the current directory is inside a Git work tree.
#   Args:    None.
#   Returns: 0 inside a repository; otherwise exits E_REPO_STATE.
#   Runs:    git rev-parse --is-inside-work-tree
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_require_repo() {
    if ! c2_is_git_repo; then
        c2_die_not_repo "This command needs a Git repository." \
            "" \
            "Current folder:" \
            "  $(c2_cwd)" \
            "" \
            "C2 works inside your project, not the C2 install folder." \
            "Or cd into your existing project and run the command again."
    fi
}

# ------------------------------------------------------------------------------
# c2_not_repo_options
#   What:    Prints the standard "what you can do" lines for a folder that is
#            not a Git repository (only commands that exist).
#   Why:     One wording for require_repo, init, config and info.
#   Args:    None.
#   Returns: 0. Prints to stdout.
#   Runs:    Nothing external.
#   Danger:  None.
# ------------------------------------------------------------------------------
c2_not_repo_options() {
    printf '%s\n' \
        "Available options:" \
        "  c2 clone       Clone an existing repository" \
        "  c2 git-init    Initialize a new repository"
}

# ------------------------------------------------------------------------------
# c2_die_not_repo
#   What:    Fatal "not a Git repository" error with the standard options.
#   Args:    $1 - message (default: "No Git repository was found in the current
#                 directory.")
#            $2.. - optional detail lines, printed before the options
#   Returns: Never returns; exits E_REPO_STATE.
#   Runs:    Nothing external.
#   Danger:  Terminates the command.
# ------------------------------------------------------------------------------
c2_die_not_repo() {
    local message="${1:-No Git repository was found in the current directory.}"
    local -a lines=() options=()
    shift || true
    lines=("$@")
    mapfile -t options < <(c2_not_repo_options)
    c2_die "$E_REPO_STATE" "$message" \
        "${lines[@]+"${lines[@]}"}" \
        "" \
        "${options[@]}" \
        "" \
        "Nothing was changed."
}

# ------------------------------------------------------------------------------
# c2_require_commits
#   What:    Exits if the repository has no commits yet.
#   Args:    None.
#   Returns: 0 if HEAD is a commit; otherwise exits E_REPO_STATE.
#   Runs:    git rev-parse --verify HEAD
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_require_commits() {
    c2_require_repo
    if ! c2_has_commits; then
        c2_die "$E_REPO_STATE" "This repository has no commits yet." \
            "" "Create the first commit with:" "  c2 stage" "  c2 commit"
    fi
}

# ------------------------------------------------------------------------------
# c2_require_branch
#   What:    Exits if HEAD is detached (no branch checked out).
#   Why:     Push, pull, sync, rebase and amend need a branch.
#   Args:    None.
#   Returns: 0 on a branch; otherwise exits E_REPO_STATE.
#   Runs:    git symbolic-ref HEAD, git rev-parse --short HEAD
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_require_branch() {
    c2_require_repo
    if [[ -z "$(c2_current_branch)" ]]; then
        c2_die "$E_REPO_STATE" "HEAD is detached at $(c2_head_short); no branch is checked out." \
            "" "Switch to a branch:" "  c2 branch switch <name>" \
            "or create one here:" "  c2 branch create <name>"
    fi
}

# ------------------------------------------------------------------------------
# c2_require_no_operation
#   What:    Exits if a merge, rebase, cherry-pick, revert, bisect or am is
#            in progress, explaining how to continue or abort it.
#   Args:    $@ - optional operations that are allowed (e.g. "merge" for the
#                 commit command, which can conclude a merge)
#   Returns: 0 if nothing (or only an allowed operation) is in progress;
#            otherwise exits E_REPO_STATE.
#   Runs:    git rev-parse --absolute-git-dir (via c2_operation_in_progress)
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_require_no_operation() {
    local op allowed
    c2_require_repo
    op="$(c2_operation_in_progress)"
    if [[ -z "$op" ]]; then return 0; fi
    for allowed in "$@"; do
        if [[ "$allowed" == "$op" ]]; then return 0; fi
    done

    local -a hints=()
    case "$op" in
        merge) hints=("  c2 merge conflicts    show conflicted files"
            "  c2 merge continue     after resolving and staging"
            "  c2 merge abort        go back to before the merge") ;;
        rebase) hints=("  c2 rebase continue    after resolving and staging"
            "  c2 rebase skip        drop the current commit"
            "  c2 rebase abort       go back to before the rebase") ;;
        cherry-pick) hints=("  c2 cherry-pick --continue"
            "  c2 cherry-pick --abort") ;;
        revert) hints=("  git revert --continue"
            "  git revert --abort") ;;
        bisect) hints=("  c2 bisect reset       end the bisect session") ;;
        am) hints=("  git am --continue"
            "  git am --abort") ;;
    esac

    c2_die "$E_REPO_STATE" "A $op is in progress. Finish or abort it first." \
        "" "Options:" "${hints[@]}"
}

# ------------------------------------------------------------------------------
# c2_require_clean_worktree
#   What:    Exits if there are uncommitted changes, listing them.
#   Why:     Release, rebase and some workflows must start from a clean tree.
#   Args:    $1 - optional "--allow-untracked" to ignore untracked files
#   Returns: 0 if clean; otherwise exits E_REPO_STATE.
#   Runs:    git status --porcelain / --short
#   Danger:  Terminates the command on failure.
# ------------------------------------------------------------------------------
c2_require_clean_worktree() {
    local -a status_args=(status --short)
    local changes

    c2_require_repo
    if [[ "${1:-}" == "--allow-untracked" ]]; then
        if ! c2_is_dirty --no-untracked; then return 0; fi
        status_args+=(--untracked-files=no)
    elif ! c2_is_dirty; then
        return 0
    fi

    # awk reads all input, so git never gets SIGPIPE (unlike `| head`).
    changes="$(git "${status_args[@]}" 2>/dev/null | awk 'NR <= 20 { print "  " $0 } NR == 21 { print "  ..." }')"
    c2_die "$E_REPO_STATE" "You have uncommitted changes:" \
        "$changes" \
        "" "Commit them:      c2 commit" \
        "or stash them:    c2 stash create" \
        "or discard them:  c2 restore --all   (destructive)"
}
