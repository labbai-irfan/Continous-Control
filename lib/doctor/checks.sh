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
#
# READ-ONLY: nothing here writes a file, changes Git settings, installs
# anything, contacts a remote or runs project code. A check that finds a problem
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
# Minimum versions (docs/installation.md): Bash 4.2 is enforced at startup by
# lib/core/common.sh; Git 2.23 is where `git restore` appeared.
C2_DOCTOR_MIN_BASH_MAJOR=4
C2_DOCTOR_MIN_BASH_MINOR=2
C2_DOCTOR_MIN_GIT_MAJOR=2
C2_DOCTOR_MIN_GIT_MINOR=23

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
            c2_doctor_record "$C2_DOCTOR_SEC_CONFIG" config_exists fail "Configuration exists" \
                "no .c2/config in this project" "$ex_exists" "Run: c2 init"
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
    fi
    if [[ -n "$reason" ]]; then
        c2_doctor_record "$C2_DOCTOR_SEC_HEALTH" health skip "Project health" "$reason" \
            "Runtime, remote, branch, dependency and environment checks."
        return 0
    fi
    C2_HEALTH_REPORTER=_c2_doctor_health_reporter c2_project_health_run "$root" project || true
}
