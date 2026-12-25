#!/usr/bin/env bash
# ==============================================================================
# C2 — Core layer
# File: lib/core/git.sh
#
# PURPOSE
#   Git execution wrappers: c2_git (mutations), c2_git_read, c2_git_capture,
#   c2_git_try, version checks, c2_git_switch, c2_git_non_interactive.
#
# SPLIT FROM
#   lib/core/command.sh (generic runner: c2_run, c2_run_read, c2_capture, ...).
#   These wrappers build on that runner and are loaded right after it by
#   lib/core/common.sh.
#
# WHEN EDITING CORE
#   - Mutations: c2_git. Reads: c2_git_read / c2_git_capture.
#   - Never add command-specific logic here.
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    printf '%s\n' "ERROR: lib/core/git.sh is a library and must be sourced." >&2
    exit 2
fi

if [[ "${_C2_CORE_GIT_LOADED:-false}" == "true" ]]; then
    return 0
fi
_C2_CORE_GIT_LOADED="true"


# ==============================================================================
# c2_git
# ==============================================================================
#
# What:
#   Executes a MUTATING Git command.
#
# Why:
#   Provides one centralized entry point for Git mutations.
#
# Args:
#   $@ - Git arguments.
#
# Returns:
#   0 - Success.
#   Does not normally return on failure because c2_die is used.
#
# Runs:
#   git <arguments>
#
# Danger:
#   May modify repository history, files, branches, remotes, tags, etc.
#
# Example:
#
#   c2_git add .
#   c2_git commit -m "message"
#   c2_git push origin main
#
# ==============================================================================

c2_git() {
    c2_require_command git \
        "macOS: brew install git" \
        "Debian/Ubuntu/WSL: sudo apt install git" \
        "Windows: winget install --id Git.Git"

    if c2_is_dry_run; then
        c2_run git "$@"
        return $?
    fi

    # `|| status=$?` keeps errexit from stopping the shell on this line, so the
    # friendly E_GIT message below is reachable.
    local status=0
    c2_run git "$@" || status=$?

    if [[ "$status" -eq 0 ]]; then
        return 0
    fi

    if c2_command_require_function c2_die; then
        c2_die E_GIT \
            "Git command failed.
Command: $(c2_command_display git "$@")
Exit code: $status
Directory: $(pwd)"
    fi

    return "$status"
}


# ==============================================================================
# c2_git_try
# ==============================================================================
#
# What:
#   Executes a MUTATING Git command but returns failure to the caller.
#
# Why:
#   Some Git failures are expected control-flow events.
#
#   Examples:
#     - merge conflict
#     - rebase conflict
#     - cherry-pick conflict
#     - rejected push
#
# Args:
#   $@ - Git arguments.
#
# Returns:
#   Actual Git exit code.
#
# Runs:
#   git <arguments>
#
# Danger:
#   Can modify repository state.
#
# ==============================================================================

c2_git_try() {
    c2_require_command git \
        "macOS: brew install git" \
        "Debian/Ubuntu/WSL: sudo apt install git" \
        "Windows: winget install --id Git.Git"

    c2_run git "$@"
}


# ==============================================================================
# c2_git_read
# ==============================================================================
#
# What:
#   Executes a read-only Git command.
#
# Why:
#   Read operations should work even during dry-run mode.
#
# Args:
#   $@ - Git arguments.
#
# Returns:
#   Actual Git exit code.
#
# Runs:
#   git <arguments>
#
# Danger:
#   Intended only for read-only Git operations.
#
# Examples:
#
#   c2_git_read status
#   c2_git_read log --oneline
#   c2_git_read branch --show-current
#
# ==============================================================================

c2_git_read() {
    c2_require_command git \
        "macOS: brew install git" \
        "Debian/Ubuntu/WSL: sudo apt install git" \
        "Windows: winget install --id Git.Git"

    c2_run_read git "$@"
}


# ==============================================================================
# c2_git_read_safe
# ==============================================================================
#
# What:
#   c2_git_read for output that shows repository content, filtered through
#   c2_sanitize_stream.
#
# Args:
#   $1 - "colour" when Git colours this output on a terminal, "page" for the
#        same through Git's pager on a terminal, else "plain".
#   $@ - Git arguments.
#
# Returns:
#   Git exit code; 0 when the reader stopped early (| head).
#
# Danger:
#   Intended only for read-only Git operations.
# ==============================================================================

c2_git_read_safe() {
    local mode="$1" keep="" pager=""
    shift
    local -a colour=() st=()

    # Git sees a pipe now, so ask it what it would have done on the terminal.
    if [[ "$mode" != plain && -t 1 ]] &&
        [[ "$(git config --get-colorbool color.diff true 2>/dev/null)" == true ]]; then
        colour=(-c color.ui=always -c color.diff=always)
        keep=colour
    fi

    if [[ "$mode" == page && -t 1 ]]; then pager="$(_c2_git_pager "$1")"; fi

    if c2_git_read "${colour[@]+"${colour[@]}"}" "$@" | _c2_git_show_safe "$keep" "$pager"; then
        return 0
    else
        st=("${PIPESTATUS[@]}")
    fi
    if ((st[0] == 141 || st[1] == 141)); then return 0; fi
    if ((st[0] != 0)); then return "${st[0]}"; fi
    return "${st[1]}"
}

# The pager Git would use for this command ("" for none).
_c2_git_pager() {
    local own="" pager=""
    own="$(git config --get "pager.$1" 2>/dev/null)" || own=""
    case "${own,,}" in
        false | no | off | 0) return 0 ;;
        "" | true | yes | on | 1) pager="$(git var GIT_PAGER 2>/dev/null)" || pager="" ;;
        *) pager="$own" ;;
    esac
    if [[ "$pager" != cat ]]; then printf '%s' "$pager"; fi
}

# Filters stdin, then shows it in the pager $2, if any. The pager is a shell
# command, and LESS and LV get the defaults that Git gives them.
_c2_git_show_safe() {
    if [[ -z "$2" ]]; then
        c2_sanitize_stream "$1"
    else
        c2_sanitize_stream "$1" | LESS="${LESS-FRX}" LV="${LV--c}" sh -c "$2"
    fi
}


# ==============================================================================
# c2_git_capture
# ==============================================================================
#
# What:
#   Executes a read-only Git command and returns its stdout through
#   C2_CMD_STDOUT.
#
# Why:
#   Provides a clear Git-specific interface for data retrieval.
#
# Args:
#   $@ - Git arguments.
#
# Returns:
#   Git exit code.
#
# Runs:
#   git <arguments>
#
# Danger:
#   Intended for read-only commands.
#
# Example:
#
#   c2_git_capture branch --show-current
#   branch="$C2_CMD_STDOUT"
#
# ==============================================================================

c2_git_capture() {
    c2_require_command git \
        "macOS: brew install git" \
        "Debian/Ubuntu/WSL: sudo apt install git" \
        "Windows: winget install --id Git.Git"

    c2_capture git "$@"
}


# ==============================================================================
# c2_git_version
# ==============================================================================
#
# What:
#   Returns the installed Git version as numeric major.minor.patch.
#
# Why:
#   Git feature availability depends on Git version.
#
# Args:
#   None.
#
# Returns:
#   Prints version.
#
# Runs:
#   git --version.
#
# Danger:
#   None.
# ==============================================================================

c2_git_version() {
    c2_require_command git \
        "macOS: brew install git" \
        "Debian/Ubuntu/WSL: sudo apt install git" \
        "Windows: winget install --id Git.Git"

    local version

    version="$(git --version)"

    version="${version#git version }"

    # Remove possible suffixes such as:
    #   2.43.0.windows.1
    #   2.39.2
    #
    # We only need the first three numeric components.
    version="$(printf '%s' "$version" | sed -E 's/^([0-9]+\.[0-9]+\.[0-9]+).*$/\1/')"

    printf '%s\n' "$version"
}


# ==============================================================================
# c2_git_version_ge
# ==============================================================================
#
# What:
#   Checks whether installed Git is greater than or equal to a requested
#   major/minor version.
#
# Why:
#   Allows feature compatibility checks.
#
# Args:
#   $1 - Required major version.
#   $2 - Required minor version.
#
# Returns:
#   0 - Installed version >= requested version.
#   1 - Installed version < requested version.
#   2 - Invalid arguments.
#
# Runs:
#   git --version through c2_git_version.
#
# Danger:
#   None.
#
# Example:
#
#   if c2_git_version_ge 2 23; then
#       ...
#   fi
#
# ==============================================================================

c2_git_version_ge() {
    local required_major="${1:-}"
    local required_minor="${2:-}"

    if [[ ! "$required_major" =~ ^[0-9]+$ ]] ||
       [[ ! "$required_minor" =~ ^[0-9]+$ ]]; then
        return 2
    fi

    local installed_version
    installed_version="$(c2_git_version)" || return $?

    local installed_major
    local installed_minor

    installed_major="${installed_version%%.*}"

    local remainder="${installed_version#*.}"
    installed_minor="${remainder%%.*}"

    if (( installed_major > required_major )); then
        return 0
    fi

    if (( installed_major < required_major )); then
        return 1
    fi

    if (( installed_minor >= required_minor )); then
        return 0
    fi

    return 1
}


# ==============================================================================
# c2_git_switch
# ==============================================================================
#
# What:
#   Provides a Git branch switching abstraction compatible with older Git
#   versions.
#
# Why:
#   `git switch` was introduced in Git 2.23.
#   Older versions require `git checkout`.
#
# Args:
#
#   c2_git_switch <branch>
#
#   c2_git_switch -c <branch>
#
#   c2_git_switch -c <branch> <start-point>
#
#   c2_git_switch -c <branch> <start-point> --no-track
#
# Returns:
#   Git command exit status.
#
# Runs:
#   Git 2.23+:
#       git switch ...
#
#   Older Git:
#       git checkout ...
#
# Danger:
#   Changes the current branch and/or creates a branch.
#
# ==============================================================================

c2_git_switch() {
    if [[ "$#" -eq 0 ]]; then
        printf 'ERROR: c2_git_switch requires arguments.\n' >&2
        return 2
    fi

    if c2_git_version_ge 2 23; then
        c2_git switch "$@"
        return $?
    fi

    local create_branch=false
    local branch=""
    local start_point=""
    local no_track=false

    while [[ "$#" -gt 0 ]]; do
        case "$1" in
            -c)
                create_branch=true
                shift
                ;;
            --no-track)
                no_track=true
                shift
                ;;
            --)
                shift
                break
                ;;
            -*)
                printf 'ERROR: Unsupported switch option for compatibility mode: %s\n' "$1" >&2
                return 2
                ;;
            *)
                if [[ -z "$branch" ]]; then
                    branch="$1"
                elif [[ -z "$start_point" ]]; then
                    start_point="$1"
                else
                    printf 'ERROR: Too many arguments for c2_git_switch.\n' >&2
                    return 2
                fi
                shift
                ;;
        esac
    done

    if [[ -z "$branch" ]]; then
        printf 'ERROR: Branch name is required.\n' >&2
        return 2
    fi

    local checkout_args=()

    if [[ "$create_branch" == "true" ]]; then
        checkout_args+=("-b")
    fi

    checkout_args+=("$branch")

    if [[ -n "$start_point" ]]; then
        checkout_args+=("$start_point")
    fi

    # `git checkout -b` does not have a direct equivalent to the modern
    # `git switch --no-track` behavior in every Git version.
    #
    # If --no-track was explicitly requested, use Git configuration to avoid
    # automatically creating upstream tracking when possible.
    #
    # We intentionally do not manipulate global configuration.
    if [[ "$no_track" == "true" ]]; then
        checkout_args+=("--no-track")
    fi

    c2_git checkout "${checkout_args[@]}"
}


# ==============================================================================
# c2_git_non_interactive
# ==============================================================================
#
# What:
#   Executes Git with terminal prompting disabled.
#
# Why:
#   Automation must not silently hang waiting for credentials.
#
# Args:
#   $@ - Git arguments.
#
# Returns:
#   Git exit status.
#
# Runs:
#   env GIT_TERMINAL_PROMPT=0 git <arguments>
#
# Danger:
#   Can perform mutating Git operations.
# ==============================================================================

c2_git_non_interactive() {
    c2_require_command git \
        "macOS: brew install git" \
        "Debian/Ubuntu/WSL: sudo apt install git" \
        "Windows: winget install --id Git.Git"

    c2_git_progress_args "$@"
    c2_run_redacted c2_command_run_with_env \
        GIT_TERMINAL_PROMPT=0 \
        -- \
        git "${C2_GIT_ARGS[@]}"
}

# ==============================================================================
# c2_git_progress_args
# ==============================================================================
#
# What:
#   Adds --progress to a clone, fetch, pull, push or submodule update when stderr
#   is a terminal.
#
# Why:
#   c2_run_redacted puts a pipe there, and Git then hides its progress.
#
# Args:
#   $@ - Git arguments.
#
# Returns:
#   0, with the arguments to use in C2_GIT_ARGS.
# ==============================================================================

C2_GIT_ARGS=()
c2_git_progress_args() {
    C2_GIT_ARGS=("$@")
    if [[ ! -t 2 ]] || c2_is_dry_run; then return 0; fi
    case "${1:-} ${2:-}" in
        "submodule update") C2_GIT_ARGS=(submodule update --progress "${@:3}") ;;
        "clone "* | "fetch "* | "pull "* | "push "*) C2_GIT_ARGS=("$1" --progress "${@:2}") ;;
    esac
}


# ==============================================================================
# c2_identity_missing
# ==============================================================================
#
# What:
#   Finds out whether the user has told Git their name and email.
#
# Returns:
#   0 when something is missing, with the keys in C2_IDENTITY_MISSING;
#   1 when both are set (in any Git config file, or in the environment).
# ==============================================================================

C2_IDENTITY_MISSING=()
c2_identity_missing() {
    C2_IDENTITY_MISSING=()
    if [[ -z "$(git config --get user.name 2>/dev/null || true)" ]] &&
        [[ -z "${GIT_AUTHOR_NAME:-}" || -z "${GIT_COMMITTER_NAME:-}" ]]; then
        C2_IDENTITY_MISSING+=(user.name)
    fi
    if [[ -z "$(git config --get user.email 2>/dev/null || true)" && -z "${EMAIL:-}" ]] &&
        [[ -z "${GIT_AUTHOR_EMAIL:-}" || -z "${GIT_COMMITTER_EMAIL:-}" ]]; then
        C2_IDENTITY_MISSING+=(user.email)
    fi
    ((${#C2_IDENTITY_MISSING[@]} > 0))
}


# ==============================================================================
# c2_require_identity
# ==============================================================================
#
# What:
#   Makes sure a commit can say who made it. On a terminal it asks for what is
#   missing and stores it; otherwise it stops only when Git cannot commit.
#
# Args:
#   $1 - what to run again afterwards, for the message.
#
# Returns:
#   0 when Git can commit. Exits E_CANCELLED when no answer is given, E_USAGE when
#   it cannot ask.
#
# Danger:
#   Writes user.name and user.email, to the global Git config only after a yes.
# ==============================================================================

c2_require_identity() {
    local again="$1" key="" name="" email="" scope="--global" value=""
    if c2_is_dry_run || ! c2_identity_missing; then return 0; fi

    if ! c2_interaction_may_prompt || c2_is_true "${ASSUME_YES:-false}"; then
        # Git may know a usable name and email from the system.
        if git var GIT_AUTHOR_IDENT >/dev/null 2>&1; then return 0; fi
        c2_die "$E_USAGE" "Git does not know your name and email yet." \
            "" "Tell it once:" \
            "  c2 --yes git-config set --global user.name \"Your Name\"" \
            "  c2 --yes git-config set --global user.email you@example.com" \
            "Then run again:  $again"
    fi

    c2_info "Git does not know who you are yet. Every commit has a name and an email in it,"
    c2_info "and everyone who gets the project can see them."
    for key in "${C2_IDENTITY_MISSING[@]}"; do
        while true; do
            value=""
            if [[ "$key" == user.name ]]; then
                c2_prompt value "Your name" "" || true
            else
                c2_prompt value "Your email" "" || true
            fi
            if [[ -z "$value" ]]; then c2_cancelled "No answer given; nothing was changed."; fi
            if [[ "$value" == *[[:cntrl:]\<\>]* ]]; then
                c2_warn "Please leave out < and > and special keys."
            elif [[ "$key" == user.email && ! "$value" =~ ^[^[:space:]@]+@[^[:space:]@]+$ ]]; then
                c2_warn "That does not look like an email address."
            else
                break
            fi
        done
        if [[ "$key" == user.name ]]; then name="$value"; else email="$value"; fi
    done
    if ! c2_confirm "Use this for all your projects on this computer?" "Y"; then scope="--local"; fi

    # Not through c2_run: the log should not hold the email.
    if { [[ -n "$name" ]] && ! git config "$scope" user.name "$name"; } ||
        { [[ -n "$email" ]] && ! git config "$scope" user.email "$email"; }; then
        c2_die "$E_GIT" "Git could not store your name and email; its message above says why."
    fi
    c2_success "Stored. Change it later with:  c2 git-config set $scope user.name \"...\" (or user.email)"
}
