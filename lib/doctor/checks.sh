#!/usr/bin/env bash
# ==============================================================================
# C2 — doctor engine | the individual diagnostic checks
# Load: c2_load_module doctor checks
#
# NOT A USER COMMAND. This is the library behind c2 doctor; the command itself
# (options, order, report, exit code) is lib/workflows/doctor.sh. Results go to
# the store in lib/doctor/results.sh. Project health is not duplicated here: it
# comes from lib/project/health.sh.
#
# CHECKS (each records its results and returns 0; a failure is a result, not an
# abort, so the report always completes)
#   _c2_doctor_check_bash [major minor]
#   _c2_doctor_check_git
#   _c2_doctor_check_utilities
#   _c2_doctor_check_github_cli
#   _c2_doctor_check_repository        sets C2_DOCTOR_ROOT / C2_DOCTOR_ROOT_REASON
#   _c2_doctor_check_config <root>     sets C2_DOCTOR_CONFIG_USABLE
#   _c2_doctor_check_project_health <root>
#   _c2_doctor_check_identity
#   _c2_doctor_check_repository_state <root> <full>   upstream, operation,
#       remotes, Git LFS, hooks, size; with full=true also reachability, fsck
#       and large files
#
# READ-ONLY: nothing here writes a file, changes Git settings, installs
# anything or runs project code. Only full=true contacts a remote. A check that finds a problem
# says what to do; it never does it.
#
# Presence tests go through c2_has_command (and c2_git_version) so tests can
# replace those functions instead of touching PATH.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi
if [[ -n "${_C2_DOCTOR_CHECKS_LOADED:-}" ]]; then return 0; fi
_C2_DOCTOR_CHECKS_LOADED=1

c2_load_module doctor results
c2_load_module config state
c2_load_module project profile
c2_load_module project health
c2_load_module lfs common
# Minimum versions (docs/installation.md): Bash 4.4 is enforced at startup by
# lib/core/common.sh; Git 2.23 is where `git restore` appeared.
C2_DOCTOR_MIN_BASH_MAJOR=4
C2_DOCTOR_MIN_BASH_MINOR=4
C2_DOCTOR_MIN_GIT_MAJOR=2
C2_DOCTOR_MIN_GIT_MINOR=23
C2_DOCTOR_NET_TIMEOUT=15
C2_DOCTOR_MAX_REPO_KIB=1048576

# ==============================================================================
# ENVIRONMENT CHECKS
# ==============================================================================

# True (0) when "major.minor" is at least "need_major.need_minor".
_c2_doctor_version_at_least() {
    local major="${1:-0}" minor="${2:-0}" need_major="${3:-0}" need_minor="${4:-0}"
    [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ ]] || return 1
    ((major > need_major || (major == need_major && minor >= need_minor)))
}

# _c2_doctor_check_bash [major minor]   (arguments are for tests)
_c2_doctor_check_bash() {
    local major="${1:-${BASH_VERSINFO[0]:-0}}" minor="${2:-${BASH_VERSINFO[1]:-0}}"
    local need="${C2_DOCTOR_MIN_BASH_MAJOR}.${C2_DOCTOR_MIN_BASH_MINOR}" found="" detail=""
    local explain="C2 is written for Bash ${need} or newer."
    found="${major}.${minor}"
    if _c2_doctor_version_at_least "$major" "$minor" "$C2_DOCTOR_MIN_BASH_MAJOR" "$C2_DOCTOR_MIN_BASH_MINOR"; then
        detail="$found"
        if [[ $# -eq 0 && -n "${BASH_VERSION:-}" ]]; then
            detail="${BASH_VERSION%%[!0-9.]*}"
        fi
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" bash ok "Bash version" "$detail" "$explain"
    else
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" bash fail "Bash version" \
            "found ${found}, requires ${need} or newer" "$explain" \
            "Install a newer Bash. macOS: brew install bash (then make sure it is first in PATH)."
    fi
}

_c2_doctor_check_git() {
    local version="" major="" minor="" need="${C2_DOCTOR_MIN_GIT_MAJOR}.${C2_DOCTOR_MIN_GIT_MINOR}"
    local install_hint="macOS: brew install git. Debian/Ubuntu/WSL: sudo apt install git. Windows: winget install --id Git.Git."
    local explain_installed="C2 runs Git for every repository operation."
    local explain_version="Git ${need} or newer is needed because c2 unstage and c2 restore use git restore."

    if ! c2_has_command git; then
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" git fail "Git installed" "not found on PATH" \
            "$explain_installed" "$install_hint"
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" git_version skip "Git version" \
            "Git is not installed" "$explain_version"
        return 0
    fi

    version="$(c2_git_version 2>/dev/null)" || version=""
    if [[ -z "$version" ]]; then
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" git fail "Git installed" \
            "found, but 'git --version' could not be run" "$explain_installed" \
            "Check that the git executable on your PATH works."
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" git_version skip "Git version" \
            "Git could not be executed" "$explain_version"
        return 0
    fi
    c2_doctor_record "$C2_DOCTOR_SEC_ENV" git ok "Git installed" "" "$explain_installed"

    if [[ "$version" =~ ^([0-9]+)\.([0-9]+) ]]; then
        major="${BASH_REMATCH[1]}"
        minor="${BASH_REMATCH[2]}"
        if _c2_doctor_version_at_least "$major" "$minor" "$C2_DOCTOR_MIN_GIT_MAJOR" "$C2_DOCTOR_MIN_GIT_MINOR"; then
            c2_doctor_record "$C2_DOCTOR_SEC_ENV" git_version ok "Git version" "$version" "$explain_version"
        else
            c2_doctor_record "$C2_DOCTOR_SEC_ENV" git_version fail "Git version" \
                "found ${version}, requires ${need} or newer" "$explain_version" \
                "Upgrade Git to ${need} or newer."
        fi
    else
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" git_version fail "Git version" \
            "could not determine the version from '${version}'" "$explain_version" \
            "Run 'git --version' yourself and check that it prints a version."
    fi
}

# Required tools other than Git (Git has its own checks above).
_c2_doctor_check_utilities() {
    local -a all_missing=() missing=() checked=()
    local cmd=""
    local explain="C2 scripts rely on these standard tools."
    for cmd in "${C2_REQUIRED_COMMANDS[@]}"; do
        [[ "$cmd" == git ]] && continue
        checked+=("$cmd")
    done
    mapfile -t all_missing < <(c2_missing_dependencies)
    for cmd in ${all_missing[@]+"${all_missing[@]}"}; do
        [[ "$cmd" == git ]] && continue
        missing+=("$cmd")
    done
    if ((${#missing[@]} > 0)); then
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" utilities fail "Required utilities" \
            "missing: ${missing[*]}" "$explain" \
            "Install the missing tools with your package manager, then run c2 doctor again."
    else
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" utilities ok "Required utilities" \
            "${checked[*]}" "$explain"
    fi
}

# Installation only. Authentication is deliberately not checked: it needs no
# network when absent, and C2 does not require a login to run.
_c2_doctor_check_github_cli() {
    local out="" version="" required=false
    local explain="The GitHub CLI (gh) is used by the GitHub commands. C2 does not check that you are logged in."
    if c2_is_true "${GITHUB_CLI_REQUIRED:-false}"; then
        required=true
    fi

    if c2_has_command gh; then
        out="$(gh --version 2>/dev/null)" || out=""
        out="${out%%$'\n'*}"
        if [[ -n "$out" ]]; then
            version="${out#gh version }"
            version="${version%% *}"
            c2_doctor_record "$C2_DOCTOR_SEC_ENV" gh ok "GitHub CLI" "$version" "$explain"
            return 0
        fi
    fi

    if [[ "$required" == true ]]; then
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" gh fail "GitHub CLI" "not installed (required)" \
            "$explain GITHUB_CLI_REQUIRED is true." \
            "Install it from https://cli.github.com, or set GITHUB_CLI_REQUIRED=false."
    else
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" gh warn "GitHub CLI" "not installed (optional)" \
            "$explain GITHUB_CLI_REQUIRED is false." \
            "Install it from https://cli.github.com if you want the GitHub commands."
    fi
}

# ==============================================================================
# PROJECT CHECKS
# ==============================================================================

# Finds the project root. Sets C2_DOCTOR_ROOT, or leaves it empty and sets
# C2_DOCTOR_ROOT_REASON (used as the reason for every skipped project check).
_c2_doctor_check_repository() {
    local explain="C2 works inside a Git work tree."
    C2_DOCTOR_ROOT=""
    C2_DOCTOR_ROOT_REASON=""

    if ! c2_has_command git; then
        C2_DOCTOR_ROOT_REASON="Git is not installed"
        c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" repository skip "Git repository" \
            "$C2_DOCTOR_ROOT_REASON" "$explain"
        return 0
    fi
    if c2_is_git_repo; then
        C2_DOCTOR_ROOT="$(c2_repo_root)"
    fi
    if [[ -n "$C2_DOCTOR_ROOT" ]]; then
        c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" repository ok "Git repository" "$C2_DOCTOR_ROOT" "$explain"
    else
        C2_DOCTOR_ROOT_REASON="not inside a Git repository"
        c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" repository fail "Git repository" \
            "$C2_DOCTOR_ROOT_REASON" "$explain" \
            "Run c2 doctor inside a project: cd path/to/project. Or create one with c2 git-init, or download one with c2 clone."
    fi
}

# _c2_doctor_check_config <root>
#   Existence, safe parsing, schema version, required fields (through the
#   configuration API; the file is never sourced) and the stored profile.
_c2_doctor_check_config() {
    local root="${1:-}" state="" reason="" version="" remedy="" label=""
    local ex_exists="C2 keeps one configuration file per project: .c2/config."
    local ex_valid="The file is read as plain KEY=VALUE text. It needs a supported version and initialized=true."
    local ex_profile="The detected project stack is stored in the configuration file."
    C2_DOCTOR_CONFIG_USABLE=false
    C2_DOCTOR_CONFIG_MISSING=false

    if [[ -z "$root" ]]; then
        c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_exists skip "Configuration exists" \
            "$C2_DOCTOR_ROOT_REASON" "$ex_exists"
        c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_valid skip "Configuration is valid" \
            "$C2_DOCTOR_ROOT_REASON" "$ex_valid"
        c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" profile skip "Project profile" \
            "$C2_DOCTOR_ROOT_REASON" "$ex_profile"
        return 0
    fi

    state="$(c2_config_state "$root")"
    case "$state" in
        configured)
            version="$(c2_config_get version "$root" 2>/dev/null || true)"
            version="${version//\"/}"
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_exists ok "Configuration exists" ".c2/config" "$ex_exists"
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_valid ok "Configuration is valid" \
                "format version ${version:-?}" "$ex_valid"
            if c2_config_load "$root"; then
                C2_DOCTOR_CONFIG_USABLE=true
                label="$(c2_project_profile_display_label)"
                if c2_project_profile_is_generic; then
                    label="generic project"
                fi
                c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" profile ok "Project profile" "$label" "$ex_profile"
            else
                c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" profile fail "Project profile" \
                    "could not be loaded from .c2/config" "$ex_profile" \
                    "Run c2 config to see the stored values."
            fi
            ;;
        not_configured)
            C2_DOCTOR_CONFIG_MISSING=true
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_exists skip "Configuration exists" \
                "not set up (optional)" "$ex_exists" "Run: c2 init"
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_valid skip "Configuration is valid" \
                "there is no configuration file" "$ex_valid"
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" profile skip "Project profile" \
                "there is no configuration file" "$ex_profile"
            ;;
        *)
            reason="$(c2_config_state_reason "$root")"
            case "$state" in
                unsupported)
                    remedy="The file was written by a different C2 version. Update C2, or move it aside (mv .c2/config .c2/config.bak) and run: c2 init"
                    ;;
                inaccessible)
                    remedy="Make .c2/config readable (check its permissions), then run c2 doctor again."
                    ;;
                *)
                    remedy="Fix the file by hand, or move it aside (mv .c2/config .c2/config.bak) and run: c2 init. C2 never replaces it automatically."
                    ;;
            esac
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_exists ok "Configuration exists" ".c2/config" "$ex_exists"
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_valid fail "Configuration is valid" \
                "${reason:-the file is ${state}}" "$ex_valid" "$remedy"
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" profile skip "Project profile" \
                "the configuration is not usable" "$ex_profile"
            ;;
    esac
}

# Receives each result of the shared health module (lib/project/health.sh).
_c2_doctor_health_reporter() {
    local status="${1:-}" label="${2:-}" detail="${3:-}" remedy="${4:-}" id="" explain=""
    id="${label,,}"
    id="health_${id//[^a-z0-9]/_}"
    case "$label" in
        Runtime | "Package manager") explain="Read from the stack saved in .c2/config." ;;
        Remote) explain="Looks for a Git remote named origin (credentials are hidden)." ;;
        Branch) explain="Reads the current branch name." ;;
        Dependencies) explain="Looks for node_modules or a Python virtual environment. Nothing is installed or run." ;;
        Environment) explain="Checks whether .env exists and is ignored by Git." ;;
        "Project structure") explain="Summarizes the stack saved in .c2/config." ;;
        *) explain="Read-only project check." ;;
    esac
    c2_doctor_record "$C2_DOCTOR_SEC_HEALTH" "$id" "$status" "$label" "$detail" "$explain" "$remedy"
}

# _c2_doctor_check_project_health <root>
#   Reuses lib/project/health.sh. Skipped when there is no usable stored
#   profile, because most of those checks are read from it.
_c2_doctor_check_project_health() {
    local root="${1:-}" reason=""
    if [[ -z "$root" ]]; then
        reason="$C2_DOCTOR_ROOT_REASON"
    elif [[ "$C2_DOCTOR_CONFIG_USABLE" != true ]]; then
        reason="the project configuration is not usable"
        if [[ "$C2_DOCTOR_CONFIG_MISSING" == true ]]; then reason="needs c2 init (optional)"; fi
    fi
    if [[ -n "$reason" ]]; then
        c2_doctor_record "$C2_DOCTOR_SEC_HEALTH" health skip "Project health" "$reason" \
            "Runtime, remote, branch, dependency and environment checks."
        return 0
    fi
    C2_HEALTH_REPORTER=_c2_doctor_health_reporter c2_project_health_run "$root" project || true
}

# ==============================================================================
# REPOSITORY CHECKS
# ==============================================================================

# Only "set or not" is reported: the name and email are never printed.
_c2_doctor_check_identity() {
    local explain="Git records your name and email in every commit."
    local -a missing=()
    local remedy="" key=""
    if ! c2_has_command git; then
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" identity skip "Git identity" "Git is not installed" "$explain"
        return 0
    fi
    if [[ -z "$(git config --get user.name 2>/dev/null || true)" ]] \
        && [[ -z "${GIT_AUTHOR_NAME:-}" || -z "${GIT_COMMITTER_NAME:-}" ]]; then
        missing+=(user.name)
    fi
    if [[ -z "$(git config --get user.email 2>/dev/null || true)" && -z "${EMAIL:-}" ]] \
        && [[ -z "${GIT_AUTHOR_EMAIL:-}" || -z "${GIT_COMMITTER_EMAIL:-}" ]]; then
        missing+=(user.email)
    fi
    if ((${#missing[@]} == 0)); then
        c2_doctor_record "$C2_DOCTOR_SEC_ENV" identity ok "Git identity" "user.name and user.email are set" "$explain"
        return 0
    fi
    for key in "${missing[@]}"; do
        remedy+="${remedy:+ ; }c2 git-config set --global ${key} \"<your ${key#user.}>\""
    done
    c2_doctor_record "$C2_DOCTOR_SEC_ENV" identity warn "Git identity" "not set: ${missing[*]}" \
        "$explain" "Run: $remedy"
}

# _c2_doctor_repo_record <id> <status> <name> [detail] [explain] [remedy]
_c2_doctor_repo_record() {
    c2_doctor_record "$C2_DOCTOR_SEC_REPO" "$@"
}

# The remote to suggest: origin when it exists, otherwise the first one.
_c2_doctor_default_remote() {
    local first=""
    if git remote get-url origin >/dev/null 2>&1; then
        printf 'origin'
        return 0
    fi
    first="$(git remote 2>/dev/null)"
    printf '%s' "${first%%$'\n'*}"
}

_c2_doctor_check_upstream() {
    local explain="The upstream is the remote branch that pull and push use."
    local branch="" upstream="" ahead="" behind="" remote=""
    branch="$(c2_current_branch)"
    if ! c2_has_commits; then
        _c2_doctor_repo_record upstream skip "Upstream branch" "there are no commits yet" "$explain"
        return 0
    fi
    if [[ -z "$branch" || "$branch" == HEAD ]]; then
        _c2_doctor_repo_record upstream skip "Upstream branch" "HEAD is detached" "$explain"
        return 0
    fi
    upstream="$(c2_upstream)"
    # A failed rev-parse can still echo its argument.
    if [[ -n "$upstream" && "$upstream" != *'@{'* ]]; then
        read -r ahead behind <<<"$(c2_ahead_behind)" || true
        _c2_doctor_repo_record upstream ok "Upstream branch" \
            "$upstream (ahead ${ahead:-?}, behind ${behind:-?})" "$explain"
        return 0
    fi
    remote="$(_c2_doctor_default_remote)"
    if [[ -n "$(git config --get "branch.${branch}.merge" 2>/dev/null || true)" ]]; then
        _c2_doctor_repo_record upstream warn "Upstream branch" \
            "the upstream of ${branch} is gone or was never fetched" "$explain" \
            "Run: c2 fetch. If it was deleted on the remote: git branch --unset-upstream"
    elif [[ -z "$remote" ]]; then
        _c2_doctor_repo_record upstream skip "Upstream branch" "no remote is configured" "$explain"
    else
        _c2_doctor_repo_record upstream warn "Upstream branch" "${branch} has no upstream" "$explain" \
            "Run: c2 push -u $(printf '%q %q' "$remote" "$branch")"
    fi
}

_c2_doctor_check_operation() {
    local explain="An unfinished merge, rebase or similar blocks other commands."
    local op="" names="" remedy="" fix="" detail="" conflicts=""
    local -a files=()
    while IFS= read -r op; do
        [[ -n "$op" ]] || continue
        case "$op" in
            merge | rebase) fix="c2 $op continue (or: c2 $op abort)" ;;
            cherry-pick | revert) fix="c2 $op --continue (or: c2 $op --abort)" ;;
            am) fix="git am --continue (or: git am --abort)" ;;
            bisect) fix="c2 bisect reset" ;;
            *) fix="git status" ;;
        esac
        names+="${names:+, }$op"
        remedy+="${remedy:+ ; }$fix"
    done < <(c2_operations_in_progress)

    conflicts="$(c2_conflicted_files)"
    if [[ -n "$conflicts" ]]; then
        mapfile -t files <<<"$conflicts"
    fi
    if [[ -z "$names" ]] && ((${#files[@]} == 0)); then
        _c2_doctor_repo_record operation ok "Operation in progress" "none" "$explain"
        return 0
    fi
    detail="$names"
    if ((${#files[@]} > 0)); then
        detail+="${detail:+; }${#files[@]} conflicted file(s)"
        [[ -n "$remedy" ]] || remedy="c2 merge conflicts"
    fi
    _c2_doctor_repo_record operation warn "Operation in progress" "$detail" "$explain" "Run: $remedy"
}

_c2_doctor_check_remote() {
    local explain="A remote is where the project is pushed to and pulled from."
    local names="" i=0
    names="$(git remote 2>/dev/null)"
    if [[ -n "$names" ]]; then
        _c2_doctor_repo_record remote ok "Remote configured" "${names//$'\n'/, }" "$explain"
        return 0
    fi
    # Project health already warns about a missing origin; report it once.
    for i in "${!_C2_DOCTOR_ID[@]}"; do
        if [[ "${_C2_DOCTOR_ID[$i]}" == health_remote && "${_C2_DOCTOR_STATUS[$i]}" == warn ]]; then
            _c2_doctor_repo_record remote skip "Remote configured" "none (see Remote above)" "$explain"
            return 0
        fi
    done
    _c2_doctor_repo_record remote warn "Remote configured" "no remote" "$explain" \
        "Run: c2 remote add origin <url>"
}

# _c2_doctor_run_bounded <seconds> <command...>
#   Runs a command silently with a time limit (macOS has no `timeout`). Returns
#   124 when it was stopped. The command gets its own process group, so that
#   helpers it started (ssh, git-remote-https) are stopped with it.
_c2_doctor_run_bounded() (
    limit="$1"
    shift
    set -m
    "$@" </dev/null >/dev/null 2>&1 &
    pid=$!
    set +m
    trap 'kill -KILL -- "-$pid" 2>/dev/null; exit 130' INT TERM
    SECONDS=0
    while kill -0 "$pid" 2>/dev/null; do
        if ((SECONDS >= limit)); then
            kill -KILL -- "-$pid" 2>/dev/null
            wait "$pid" 2>/dev/null
            exit 124
        fi
        sleep 0.2
    done
    wait "$pid"
)

# ls-remote that can neither prompt nor hang.
_c2_doctor_probe_remote() {
    local ssh_cmd="${GIT_SSH_COMMAND:-}"
    local -a vars=(GIT_TERMINAL_PROMPT=0 GIT_ASKPASS= SSH_ASKPASS= SSH_ASKPASS_REQUIRE=never GCM_INTERACTIVE=never)
    [[ -n "$ssh_cmd" ]] || ssh_cmd="$(git config --get core.sshCommand 2>/dev/null || true)"
    # A GIT_SSH program may not accept OpenSSH options; the time limit covers it.
    [[ -n "$ssh_cmd" || -n "${GIT_SSH:-}" ]] || ssh_cmd=ssh
    if [[ -n "$ssh_cmd" ]]; then
        vars+=("GIT_SSH_COMMAND=$ssh_cmd -oBatchMode=yes -oConnectTimeout=10")
    fi
    _c2_doctor_run_bounded "$C2_DOCTOR_NET_TIMEOUT" env "${vars[@]}" git ls-remote --quiet --heads "$1"
}

# Only remote names are printed, never URLs.
_c2_doctor_check_remote_reachable() {
    local full="${1:-false}" explain="Contacts each remote read-only (git ls-remote), without asking for a password."
    local name="" bad="" remedy="" rc=0 count=0
    local -a names=()
    if [[ "$full" != true ]]; then
        _c2_doctor_repo_record remote_reachable skip "Remote reachable" "needs c2 doctor --full" "$explain"
        return 0
    fi
    mapfile -t names < <(git remote 2>/dev/null)
    for name in ${names[@]+"${names[@]}"}; do
        [[ -n "$name" ]] || continue
        count=$((count + 1))
        rc=0
        _c2_doctor_probe_remote "$name" || rc=$?
        ((rc == 0)) && continue
        bad+="${bad:+, }$name"
        ((rc == 124)) && bad+=" (no answer in ${C2_DOCTOR_NET_TIMEOUT}s)"
        remedy+="${remedy:+ ; }c2 remote health $(printf '%q' "$name")"
    done
    if ((count == 0)); then
        _c2_doctor_repo_record remote_reachable skip "Remote reachable" "no remote is configured" "$explain"
    elif [[ -z "$bad" ]]; then
        _c2_doctor_repo_record remote_reachable ok "Remote reachable" "$count of $count" "$explain"
    else
        _c2_doctor_repo_record remote_reachable warn "Remote reachable" "unreachable: $bad" "$explain" \
            "Check the URL, your network and your access. Run: $remedy"
    fi
}

# The hooks directory as Git uses it (core.hooksPath is relative to the root).
_c2_doctor_hooks_dir() {
    local root="$1" dir=""
    dir="$(git -C "$root" rev-parse --git-path hooks 2>/dev/null)"
    [[ "$dir" == /* || "$dir" == [A-Za-z]:* ]] || dir="$root/$dir"
    printf '%s' "$dir"
}

_c2_doctor_uses_lfs() {
    local root="$1" info="" file=""
    local pattern='^[[:space:]]*[^#[:space:]].*[[:space:]]filter=lfs([[:space:]]|$)'
    info="$(git -C "$root" rev-parse --git-path info/attributes 2>/dev/null)"
    [[ "$info" == /* || "$info" == [A-Za-z]:* ]] || info="$root/$info"
    for file in "$root/.gitattributes" "$info"; do
        if [[ -f "$file" ]] && grep -Eq "$pattern" "$file" 2>/dev/null; then
            return 0
        fi
    done
    GIT_NO_LAZY_FETCH=1 git -C "$root" grep -q -E "$pattern" -- ':(top,glob)**/.gitattributes' 2>/dev/null
}

_c2_doctor_check_lfs() {
    local root="$1" hook="" remedy=""
    local explain="Git LFS keeps large files outside the repository; a pre-push hook uploads them."
    if ! _c2_doctor_uses_lfs "$root"; then
        _c2_doctor_repo_record lfs ok "Git LFS" "not used by this repository" "$explain"
        return 0
    fi
    if ! git lfs version >/dev/null 2>&1; then
        _c2_doctor_repo_record lfs fail "Git LFS" "used by this repository, but git-lfs is not installed" "$explain" \
            "Install git-lfs (macOS: brew install git-lfs; Debian/Ubuntu/WSL: sudo apt install git-lfs), then run: c2 lfs install"
        return 0
    fi
    if ! _c2_lfs_is_set_up; then
        _c2_doctor_repo_record lfs warn "Git LFS" "installed but not set up, so large files go into Git" "$explain" \
            "Run: c2 lfs install"
        return 0
    fi
    hook="$(_c2_doctor_hooks_dir "$root")/pre-push"
    if [[ ! -f "$hook" ]]; then
        _c2_doctor_repo_record lfs warn "Git LFS" "no pre-push hook, so a push leaves LFS files out" "$explain" \
            "Run: c2 hooks install pre-push"
    elif ! grep -q 'git lfs pre-push' "$hook" 2>/dev/null; then
        remedy="Run: c2 hooks install pre-push"
        if ! grep -q 'managed-by: c2' "$hook" 2>/dev/null; then
            remedy="Upload before each push: c2 lfs sync --push. Or replace the hook (asks, keeps a backup): c2 hooks install pre-push"
        fi
        _c2_doctor_repo_record lfs warn "Git LFS" "the pre-push hook does not upload LFS files" "$explain" "$remedy"
    elif [[ ! -x "$hook" ]]; then
        _c2_doctor_repo_record lfs warn "Git LFS" "the pre-push hook is not executable" "$explain" \
            "Run: chmod +x $(printf '%q' "$hook")"
    else
        _c2_doctor_repo_record lfs ok "Git LFS" "set up, pre-push hook uploads files" "$explain"
    fi
}

_c2_doctor_check_hooks() {
    local root="$1" dir="" name="" installed="" disabled="" broken="" paths="" detail="" custom=""
    local explain="Hooks are scripts Git runs before or after its commands."
    dir="$(_c2_doctor_hooks_dir "$root")"
    for name in applypatch-msg pre-applypatch post-applypatch pre-commit pre-merge-commit \
        prepare-commit-msg commit-msg post-commit pre-rebase post-checkout post-merge pre-push \
        post-rewrite pre-auto-gc; do
        if [[ -f "$dir/$name" ]]; then
            installed+="${installed:+, }$name"
            if grep -q 'managed-by: c2' "$dir/$name" 2>/dev/null; then
                installed+=" (c2)"
            fi
            if [[ ! -x "$dir/$name" ]]; then
                broken+="${broken:+, }$name"
                paths+=" $(printf '%q' "$dir/$name")"
            fi
        elif [[ -f "$dir/$name.disabled" ]]; then
            disabled+="${disabled:+, }$name"
        fi
    done
    custom="$(git -C "$root" config --get core.hooksPath 2>/dev/null || true)"
    detail="${installed:-none installed}"
    [[ -z "$disabled" ]] || detail+="; disabled: $disabled"
    [[ -z "$custom" ]] || detail+="; core.hooksPath: $custom"
    if [[ -n "$broken" ]]; then
        _c2_doctor_repo_record hooks warn "Git hooks" "not executable, so Git ignores: $broken" "$explain" \
            "Run: chmod +x$paths"
    else
        _c2_doctor_repo_record hooks ok "Git hooks" "$detail" "$explain" \
            "$([[ -n "$installed" ]] || printf 'Optional: c2 hooks install --all')"
    fi
}

_c2_doctor_check_integrity() {
    local root="$1" full="${2:-false}" explain="git fsck looks for missing or broken objects."
    if [[ "$full" != true ]]; then
        _c2_doctor_repo_record integrity skip "Repository integrity" "needs c2 doctor --full" "$explain"
        return 0
    fi
    if GIT_NO_LAZY_FETCH=1 git -C "$root" fsck --connectivity-only --no-progress --no-dangling >/dev/null 2>&1; then
        _c2_doctor_repo_record integrity ok "Repository integrity" "git fsck found no problems" "$explain"
    else
        _c2_doctor_repo_record integrity fail "Repository integrity" "git fsck reported problems" "$explain" \
            "Run: c2 maintenance fsck --full"
    fi
}

_c2_doctor_check_size() {
    local explain="Disk space used by the Git database (git count-objects)."
    local kib="" text=""
    kib="$(git count-objects -v 2>/dev/null | awk '$1 == "size:" || $1 == "size-pack:" { n += $2 } END { printf "%.0f", n }')" || kib=""
    if [[ -z "$kib" ]]; then
        _c2_doctor_repo_record size skip "Repository size" "git count-objects failed" "$explain"
        return 0
    fi
    text="$(awk -v k="$kib" 'BEGIN { if (k >= 1048576) printf "%.1f GB", k / 1048576; else printf "%.1f MB", k / 1024 }')"
    if ((kib > C2_DOCTOR_MAX_REPO_KIB)); then
        _c2_doctor_repo_record size warn "Repository size" "$text" "$explain" \
            "Run: c2 maintenance repository-size (largest files), and c2 maintenance gc (compact)"
    else
        _c2_doctor_repo_record size ok "Repository size" "$text" "$explain"
    fi
}

# Same limit as C2's pre-commit hook: c2.maxFileSizeMB, default 10.
_c2_doctor_check_large_files() {
    local root="$1" full="${2:-false}" limit="" out=""
    local explain="Scans history for files over c2.maxFileSizeMB (default 10)."
    if [[ "$full" != true ]]; then
        _c2_doctor_repo_record large_files skip "Large files" "needs c2 doctor --full" "$explain"
        return 0
    fi
    # Reading sizes in a partial clone would download the missing files.
    if [[ -n "$(git config --get-regexp '^remote\..*\.promisor$' 2>/dev/null || true)" ]]; then
        _c2_doctor_repo_record large_files skip "Large files" "this is a partial clone" "$explain"
        return 0
    fi
    limit="$(git config --get c2.maxFileSizeMB 2>/dev/null || true)"
    case "$limit" in
        '' | 0* | *[!0-9]*) limit=10 ;;
    esac
    if ! out="$(set -o pipefail
        git -C "$root" rev-list --objects --all 2>/dev/null \
            | git -C "$root" cat-file --batch-check='%(objecttype) %(objectsize) %(rest)' 2>/dev/null \
            | awk -v limit="$limit" '$1 == "blob" && $2 + 0 > limit * 1048576 {
                  n++
                  if ($2 + 0 > max) { max = $2 + 0; sub(/^[^ ]+ [0-9]+ ?/, ""); path = $0 }
              }
              END { if (n) printf "%d over %d MB in history, largest: %s (%.1f MB)", n, limit, path, max / 1048576 }')"; then
        _c2_doctor_repo_record large_files skip "Large files" "the history could not be read" "$explain"
    elif [[ -n "$out" ]]; then
        _c2_doctor_repo_record large_files warn "Large files" "${out//[[:cntrl:]]/?}" "$explain" \
            "Run: c2 maintenance repository-size. Store such files with LFS from now on: c2 lfs track \"*.<ext>\""
    else
        _c2_doctor_repo_record large_files ok "Large files" "none over ${limit} MB" "$explain"
    fi
}

# _c2_doctor_check_repository_state <root> <full>
_c2_doctor_check_repository_state() {
    local root="${1:-}" full="${2:-false}"
    if [[ -z "$root" ]]; then
        _c2_doctor_repo_record repository_state skip "Repository checks" "$C2_DOCTOR_ROOT_REASON" \
            "Upstream, operation, remote, Git LFS, hooks, integrity and size checks."
        return 0
    fi
    _c2_doctor_check_upstream
    _c2_doctor_check_operation
    _c2_doctor_check_remote
    _c2_doctor_check_remote_reachable "$full"
    _c2_doctor_check_lfs "$root"
    _c2_doctor_check_hooks "$root"
    _c2_doctor_check_integrity "$root" "$full"
    _c2_doctor_check_size
    _c2_doctor_check_large_files "$root" "$full"
}
